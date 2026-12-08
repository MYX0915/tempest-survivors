"""Check local Steam store media files without launching or publishing anything."""

import argparse
from fractions import Fraction
import hashlib
import json
import struct
import zlib
from pathlib import Path


CAPSULES = {"header": (920, 430), "small": (462, 174), "main": (1232, 706), "vertical": (748, 896)}
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
PNG_END = b"\x00\x00\x00\x00IEND\xaeB\x60\x82"
TRAILER_RATES = {Fraction(30), Fraction(60), Fraction(30000, 1001), Fraction(60000, 1001)}


def png_header(path, require_end=False):
    with path.open("rb") as stream:
        header = stream.read(33)
        if require_end:
            # FFmpeg can decode a complete raster even when the file itself was truncated.
            end_at = stream.seek(0, 2)
            if end_at < len(header) + len(PNG_END):
                raise ValueError("缺少完整的 PNG 结束块 IEND")
            stream.seek(-len(PNG_END), 2)
            if stream.read(len(PNG_END)) != PNG_END:
                raise ValueError("缺少完整的 PNG 结束块 IEND")
    if len(header) != 33 or header[:16] != PNG_SIGNATURE + b"\0\0\0\rIHDR":
        raise ValueError("缺少 PNG 文件头及 IHDR")
    width, height, *_ = struct.unpack(">IIBBBBB", header[16:29])
    if (not 0 < width < 2**31 or not 0 < height < 2**31
            or zlib.crc32(header[12:29]) != struct.unpack(">I", header[29:33])[0]):
        raise ValueError("PNG 尺寸或头部校验无效")
    if path.stat().st_size <= len(header):
        raise ValueError("PNG 不含图像数据")
    return width, height


def fingerprint(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def decode_png(path, size, av):
    try:
        with path.open("rb") as source, av.open(source, format="png_pipe") as image:
            image.streams.video[0].codec_context.options = {"err_detect": "crccheck+explode"}
            frames = image.decode(video=0)
            frame = next(frames, None)
            if (frame is None or frame.is_corrupt or (frame.width, frame.height) != size
                    or next(frames, None) is not None):
                raise ValueError("不是可解码的单帧 PNG")
            rgba = frame.reformat(format="rgba").planes[0]
            if rgba.line_size == size[0] * 4:
                return hashlib.sha256(rgba).hexdigest()
            # SIMD row alignment can vary by platform and is not part of the image.
            data = memoryview(rgba)
            digest = hashlib.sha256()
            for row in range(0, rgba.line_size * size[1], rgba.line_size):
                digest.update(data[row:row + size[0] * 4])
            return digest.hexdigest()
    except (av.FFmpegError, IndexError) as error:
        raise ValueError("PNG 解码失败") from error


def _verify_mp4_box_bounds(path):
    # In fast-start files the index precedes the media. FFmpeg can decode the
    # surviving prefix without reporting a missing tail, even with err_detect.
    with path.open("rb") as stream:
        end = stream.seek(0, 2)
        offset = 0
        while offset < end:
            stream.seek(offset)
            header = stream.read(8)
            if len(header) != 8:
                raise ValueError("MP4 顶层数据块头被截断")
            size, kind = struct.unpack(">I4s", header)
            header_size = 8
            if size == 1:
                extended = stream.read(8)
                if len(extended) != 8:
                    raise ValueError("MP4 扩展数据块头被截断")
                size = struct.unpack(">Q", extended)[0]
                header_size += 8
            elif size == 0:
                size = end - offset
            if kind == b"uuid":
                header_size += 16
            if size < header_size:
                raise ValueError("MP4 顶层数据块长度无效")
            if size > end - offset:
                raise ValueError("MP4 顶层数据块被截断，文件可能未完整复制")
            offset += size


def decode_trailer(path, av):
    try:
        with path.open("rb") as source, av.open(source, format="mov") as video:
            brand = video.metadata.get("major_brand", "").strip()
            if brand not in {"isom", "mp41", "mp42", "avc1", "M4V", "MSNV"} and not (
                    len(brand) == 4 and brand.startswith("iso") and brand[-1].isdigit()):
                raise ValueError("需要 MP4 文件，不接受仅改后缀的影片")
            if len(video.streams.video) != 1 or len(video.streams.audio) != 1:
                raise ValueError("需要一条视频轨和一条音轨")
            visual, audio = video.streams.video[0], video.streams.audio[0]
            picture, sound = visual.codec_context, audio.codec_context
            if (picture.name != "h264" or (picture.width, picture.height) != (1920, 1080)
                    or visual.display_aspect_ratio not in (None, Fraction(16, 9))
                    or visual.average_rate not in TRAILER_RATES):
                raise ValueError("视频须为横版 1920×1080 H.264，帧率为 29.97、30、59.94 或 60")
            if sound.name != "aac" or sound.layout.name != "stereo" or sound.sample_rate not in (44100, 48000):
                raise ValueError("音频须为 AAC 立体声，采样率 44.1 或 48 kHz")
            _verify_mp4_box_bounds(path)
            for stream in (visual, audio):
                stream.codec_context.options = {"err_detect": "crccheck+explode"}
            frames = samples = 0
            for frame in video.decode(visual, audio):
                if frame.is_corrupt:
                    raise ValueError("音轨或视频轨存在损坏的帧")
                if isinstance(frame, av.VideoFrame):
                    if (frame.width, frame.height) != (1920, 1080) or getattr(frame, "rotation", 0) % 360:
                        raise ValueError("解码帧尺寸或旋转方向不符合横版 1080p")
                    frames += 1
                else:
                    samples += frame.samples
            if not frames or not samples:
                raise ValueError("未能解码出视频画面或音频采样")
            return {"frames": frames, "audio_samples": samples, "fps": str(visual.average_rate),
                    "audio_sample_rate": sound.sample_rate}
    except av.FFmpegError as error:
        raise ValueError("MP4 音轨或视频轨解码失败") from error


def inspect(root, av=None):
    issues = []
    sizes = {}
    decoded_images = 0
    for label, expected in CAPSULES.items():
        relative = f"capsules/{label}.png"
        try:
            actual = png_header(root / relative, require_end=av is not None)
            sizes[relative] = actual
            if av is not None and actual == expected:
                decode_png(root / relative, actual, av)
                decoded_images += 1
        except (OSError, ValueError) as error:
            issues.append(f"{relative}: {error}")
        else:
            if actual != expected:
                issues.append(f"{relative}: 要求 {expected[0]}×{expected[1]}")

    known = set()
    screenshots = sorted((root / "gameplay").glob("*.png"))
    for path in screenshots:
        relative = path.relative_to(root).as_posix()
        try:
            w, h = png_header(path, require_end=av is not None)
            sizes[relative] = (w, h)
            if w < 1920 or h < 1080 or w * 9 != h * 16:
                raise ValueError("至少 1920×1080 且为 16:9")
            digest = (w, h, decode_png(path, (w, h), av)) if av is not None else fingerprint(path)
            decoded_images += int(av is not None)
            if digest in known:
                raise ValueError("与其他截图的解码像素相同" if av is not None else "与其他截图字节相同")
            known.add(digest)
        except (OSError, ValueError) as error:
            issues.append(f"{relative}: {error}")
    if len(known) < 5:
        issues.append(f"有效且不同的截图至少需要 5 张，当前 {len(known)} 张")
    trailer = root / "trailer" / "gameplay.mp4"
    trailer_present = trailer.is_file() and trailer.stat().st_size > 0
    trailer_details = None
    if not trailer_present:
        issues.append("缺少非空的 trailer/gameplay.mp4")
    elif av is not None:
        try:
            trailer_details = decode_trailer(trailer, av)
        except (OSError, ValueError) as error:
            issues.append(f"trailer/gameplay.mp4: {error}")
    return {"file_checks_passed": not issues, "sizes": sizes, "unique_screenshots": len(known),
            "trailer_present": trailer_present, "gameplay_provenance_checked": False,
            "video_format_checked": trailer_details is not None, "trailer_details": trailer_details,
            "image_decode_checked": av is not None and decoded_images == len(CAPSULES) + len(screenshots),
            "decoded_images": decoded_images, "issues": issues}


def main():
    parser = argparse.ArgumentParser(description="只检查本地 Steam 素材尺寸与文件，不启动游戏或提交审核。")
    parser.add_argument("media", type=Path)
    parser.add_argument("--decode", action="store_true", help="使用 PyAV 解码 PNG 和预告片，核对提交规格")
    args = parser.parse_args()
    av = None
    if args.decode:
        try:
            import av
        except ImportError:
            parser.error("--decode 需要 PyAV；请在独立虚拟环境安装后重试")
    report = inspect(args.media, av)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0 if report["file_checks_passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
