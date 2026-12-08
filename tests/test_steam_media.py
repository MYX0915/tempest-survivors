import struct
import unittest
import zlib
from pathlib import Path
from tempfile import TemporaryDirectory

from tools.check_steam_media import CAPSULES, PNG_SIGNATURE, decode_trailer, inspect

try:
    import av
except ImportError:
    av = None


def header_fixture(path, w, h, payload=b"metadata fixture"):
    # Deliberately exercise metadata, not raster decoding or gameplay provenance.
    ihdr = b"IHDR" + struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    path.write_bytes(PNG_SIGNATURE + struct.pack(">I", 13) + ihdr + struct.pack(">I", zlib.crc32(ihdr)) + payload)


class SteamMediaTests(unittest.TestCase):
    def test_missing_input_does_not_create_files(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp) / "not-captured-yet"
            result = inspect(root)
            self.assertFalse(result["file_checks_passed"])
            self.assertEqual(len(result["issues"]), 6)
            self.assertFalse(root.exists())

    def test_complete_local_metadata_does_not_claim_asset_review(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.populate(root)
            result = inspect(root)
            self.assertTrue(result["file_checks_passed"])
            self.assertEqual(result["unique_screenshots"], 5)
            for key in ("gameplay_provenance_checked", "video_format_checked", "image_decode_checked"):
                self.assertFalse(result[key])

    def test_wrong_capsule_size_and_duplicate_or_undersize_screenshots(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.populate(root)
            header_fixture(root / "capsules/small.png", 400, 174)
            header_fixture(root / "gameplay/4.png", 1920, 1080, b"0")
            header_fixture(root / "gameplay/3.png", 1280, 720)
            (root / "trailer/gameplay.mp4").write_bytes(b"")
            result = inspect(root)
            self.assertFalse(result["file_checks_passed"])
            self.assertEqual(result["unique_screenshots"], 3)
            self.assertEqual(len(result["issues"]), 5)

    @staticmethod
    def populate(root):
        for name in ("capsules", "gameplay", "trailer"):
            (root / name).mkdir()
        for key, size in CAPSULES.items():
            header_fixture(root / "capsules" / (key + ".png"), *size)
        for i in range(5):
            header_fixture(root / "gameplay" / f"{i}.png", 1920, 1080, str(i).encode())
        (root / "trailer/gameplay.mp4").write_bytes(b"presence fixture")


def png_fixture(path, w, h, shade=0, note=b"fixture"):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    ihdr = chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    rows = (b"\0" + bytes([shade]) * (w * 3)) * h
    path.write_bytes(PNG_SIGNATURE + ihdr + chunk(b"tEXt", b"Description\0" + note)
                     + chunk(b"IDAT", zlib.compress(rows, 1)) + chunk(b"IEND", b""))


def mp4_fixture(path, width=1920, height=1080, container="mp4", rate=30, layout="stereo", faststart=False):
    options = {"movflags": "+faststart"} if faststart else {}
    with av.open(str(path), "w", format=container, options=options) as movie:
        video = movie.add_stream("libx264", rate=rate)
        video.width, video.height, video.pix_fmt = width, height, "yuv420p"
        video.options = {"preset": "ultrafast"}
        audio = movie.add_stream("aac", rate=48000)
        audio.layout = layout
        for index in range(4):
            frame = av.VideoFrame(width, height, format="yuv420p")
            frame.pts = index
            for channel, plane in enumerate(frame.planes):
                plane.update(bytes([128 if channel else 16]) * plane.buffer_size)
            for packet in video.encode(frame):
                movie.mux(packet)
        for packet in video.encode(None):
            movie.mux(packet)
        samples = av.AudioFrame(format="fltp", layout=layout, samples=6400)
        samples.sample_rate = 48000
        for plane in samples.planes:
            plane.update(bytes(plane.buffer_size))
        for packet in audio.encode(samples):
            movie.mux(packet)
        for packet in audio.encode(None):
            movie.mux(packet)


@unittest.skipIf(av is None, "PyAV is only needed when running --decode")
class SteamMediaDecodeTests(unittest.TestCase):
    def test_decodes_valid_fixture_but_cannot_prove_provenance(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.populate(root)
            result = inspect(root, av)
            self.assertTrue(result["file_checks_passed"], result["issues"])
            self.assertTrue(result["image_decode_checked"])
            self.assertTrue(result["video_format_checked"])
            self.assertEqual(result["decoded_images"], 9)
            self.assertEqual(result["trailer_details"]["frames"], 4)
            self.assertFalse(result["gameplay_provenance_checked"])

    def test_header_only_and_metadata_only_duplicates_do_not_pass_decode(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.populate(root)
            header_fixture(root / "capsules/small.png", *CAPSULES["small"])
            png_fixture(root / "gameplay/4.png", 1920, 1080, 0, b"changed metadata")
            self.assertNotEqual((root / "gameplay/4.png").read_bytes(), (root / "gameplay/0.png").read_bytes())
            result = inspect(root, av)
            self.assertEqual(result["decoded_images"], 8)
            self.assertFalse(result["image_decode_checked"])
            self.assertEqual(result["unique_screenshots"], 4)
            self.assertFalse(result["file_checks_passed"])
            self.assertTrue(any("解码像素相同" in error for error in result["issues"]))

    def test_decodable_png_without_end_chunk_fails_submission_preflight(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.populate(root)
            for relative in ("capsules/main.png", "gameplay/4.png"):
                path = root / relative
                complete = path.read_bytes()
                path.write_bytes(complete[:-12])
            self.assertTrue(inspect(root)["file_checks_passed"])
            result = inspect(root, av)
            self.assertFalse(result["file_checks_passed"])
            self.assertFalse(result["image_decode_checked"])
            self.assertEqual(result["unique_screenshots"], 4)
            for relative in ("capsules/main.png", "gameplay/4.png"):
                self.assertTrue(any(error.startswith(relative + ":") and "IEND" in error
                                    for error in result["issues"]), result["issues"])

    def test_rejects_corrupt_or_nonstandard_trailer_inputs(self):
        with TemporaryDirectory() as tmp:
            path = Path(tmp) / "gameplay.mp4"
            path.write_bytes(b"nonempty but not a movie")
            with self.assertRaisesRegex(ValueError, "解码失败"):
                decode_trailer(path, av)
            for kwargs, error in (({"container": "mov"}, "仅改后缀"), ({"rate": 25}, "帧率"),
                                  ({"layout": "mono"}, "立体声"), ({"width": 1280, "height": 720}, "1080")):
                with self.subTest(kwargs=kwargs):
                    mp4_fixture(path, **kwargs)
                    with self.assertRaisesRegex(ValueError, error):
                        decode_trailer(path, av)

    def test_faststart_trailer_rejects_cut_media_even_with_decodable_prefix(self):
        with TemporaryDirectory() as tmp:
            path = Path(tmp) / "gameplay.mp4"
            mp4_fixture(path, faststart=True)
            original = path.read_bytes()
            self.assertLess(original.index(b"moov"), original.index(b"mdat"))
            self.assertEqual(decode_trailer(path, av)["frames"], 4)
            for cut in (32, 256):
                with self.subTest(cut=cut):
                    path.write_bytes(original[:-cut])
                    # The early sample index remains readable and both tracks
                    # still have a decodable prefix, but media bytes are missing.
                    with self.assertRaisesRegex(ValueError, "截断"):
                        decode_trailer(path, av)

    @staticmethod
    def populate(root):
        for name in ("capsules", "gameplay", "trailer"):
            (root / name).mkdir()
        for key, size in CAPSULES.items():
            png_fixture(root / "capsules" / (key + ".png"), *size)
        for index in range(5):
            png_fixture(root / "gameplay" / f"{index}.png", 1920, 1080, index)
        mp4_fixture(root / "trailer/gameplay.mp4")
