"""Keep Godot QA runs out of the player's settings and saves."""

from contextlib import contextmanager
import os
import subprocess
import sys
from tempfile import TemporaryDirectory


@contextmanager
def isolated_godot_environment():
    # Godot 4.5.1 uses HOME on macOS, APPDATA on Windows, and XDG paths on Linux.
    keys = ("HOME", "APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME")
    with TemporaryDirectory(prefix="tempest-headless-qa-") as user_data:
        yield {**os.environ, **dict.fromkeys(keys, user_data)}


def main(argv):
    if len(argv) < 2 or argv[0] not in ("--headless", "--launch"):
        print("用法：headless_env.py (--headless | --launch) <Godot 程序> [参数…]", file=sys.stderr)
        return 2
    mode, executable, *args = argv
    if mode == "--headless":
        # Godot parses driver overrides in order, before the script's user arguments.
        separator = next((i for i, arg in enumerate(args) if arg in ("--", "++")), len(args))
        args.insert(separator, "--headless")
    try:
        with isolated_godot_environment() as env:
            return subprocess.run([executable, *args], env=env, check=False).returncode
    except OSError as error:
        print(f"无法运行隔离验收：{error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
