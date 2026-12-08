"""Minimal Godot 4.5 export data for release-tool tests."""

import hashlib
import struct


def pck_bytes(version=b"0.1.61", path=b"project.binary"):
    def blob(value):
        return struct.pack("<I", len(value)) + value

    value = struct.pack("<I", 4) + blob(version) + bytes(-len(version) % 4)
    settings = b"ECFG" + struct.pack("<I", 1) + blob(b"application/config/version") + blob(value)
    digest = hashlib.md5(settings, usedforsecurity=False).digest()
    entry = blob(path + bytes(-len(path) % 4)) + struct.pack("<QQ16sI", 0, len(settings), digest, 0)
    return struct.pack("<4s5I2Q", b"GDPC", 3, 4, 5, 1, 2, 112, 112 + len(settings)) \
        + bytes(72) + settings + struct.pack("<I", 1) + entry
