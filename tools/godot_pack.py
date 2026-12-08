"""Read version metadata from this project's Godot 4.5 export packs."""

import hashlib
import io
import posixpath
import re
import struct


def validate_pack_version(path, version, platform):
    if not path.is_file():
        raise ValueError(f"{platform} 缺少独立 PCK：{path.name}")
    try:
        embedded = pack_version(path)
    except ValueError as error:
        raise ValueError(f"{platform} PCK 校验失败：{error}") from error
    if embedded != version:
        raise ValueError(f"{platform} PCK 内嵌版本 {embedded} 与请求版本 {version} 不符")


def read_exact(stream, size):
    data = stream.read(size)
    if len(data) != size:
        raise ValueError("PCK 的目录或项目配置不完整")
    return data


def read_uint(stream):
    return struct.unpack("<I", read_exact(stream, 4))[0]


def pack_version(path):
    """Read the game's unencrypted Godot 4.5 V3 export without loading scripts."""
    # Godot 4.5.1: core/io/file_access_pack.cpp, PackedSourcePCK::try_open_pack.
    length = path.stat().st_size
    with path.open("rb") as pack:
        magic, fmt, major, minor, _, flags, base, directory = struct.unpack("<4s5I2Q", read_exact(pack, 40))
        if (magic, fmt, major, minor) != (b"GDPC", 3, 4, 5) or flags not in (0, 2):
            raise ValueError("PCK 必须为未加密的 Godot 4.5 V3 独立资源包")
        if not 112 <= base <= directory <= length - 4:
            raise ValueError("PCK 的目录偏移无效")
        pack.seek(directory)
        count = read_uint(pack)
        if count > (length - pack.tell()) // 40:
            raise ValueError("PCK 的文件数量无效")
        settings = None
        for _ in range(count):
            size = read_uint(pack)
            if not 0 < size <= 4096:
                raise ValueError("PCK 的资源路径长度无效")
            name = read_exact(pack, size).rstrip(b"\0")
            offset, size, digest, entry_flags = struct.unpack("<QQ16sI", read_exact(pack, 36))
            if posixpath.normpath(name.removeprefix(b"res://")) != b"project.binary":
                continue
            if settings is not None or entry_flags or not 8 <= size <= 1024 * 1024 or base + offset + size > directory:
                raise ValueError("PCK 的 project.binary 条目无效")
            settings = base + offset, size, digest
        if settings is None:
            raise ValueError("PCK 缺少 project.binary")
        offset, size, digest = settings
        pack.seek(offset)
        data = read_exact(pack, size)
    if hashlib.md5(data, usedforsecurity=False).digest() != digest:
        raise ValueError("PCK 的 project.binary 与目录校验值不符")
    return project_binary_version(data)


def project_binary_version(data):
    # Godot 4.5.1: core/config/project_settings.cpp, _load_settings_binary.
    stream = io.BytesIO(data)

    def blob():
        size = read_uint(stream)
        if size > len(data) - stream.tell():
            raise ValueError("PCK 的项目属性长度无效")
        return read_exact(stream, size)

    if read_exact(stream, 4) != b"ECFG":
        raise ValueError("PCK 的项目配置没有 ECFG 包头")
    version = None
    for _ in range(read_uint(stream)):
        key, value = blob(), blob()
        if key != b"application/config/version":
            continue
        if version is not None or len(value) < 8:
            raise ValueError("PCK 的内嵌版本属性无效")
        kind, size = struct.unpack_from("<II", value)
        candidate = value[8:8 + size]
        if kind != 4 or len(value) != 8 + ((size + 3) & ~3) or not re.fullmatch(rb"[0-9]+\.[0-9]+\.[0-9]+", candidate):
            raise ValueError("PCK 的内嵌版本不是三段数字字符串")
        version = candidate.decode("ascii")
    if version is None or stream.tell() != len(data):
        raise ValueError("PCK 的项目配置缺少有效版本")
    return version
