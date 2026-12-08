#!/bin/bash
set -euo pipefail

project="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
target="${1:-all}"
case "$target" in
    macos|windows|macos-qa|windows-qa|balance-qa|all) ;;
    *) echo "用法：$0 [macos|windows|macos-qa|windows-qa|balance-qa|all]" >&2; exit 2 ;;
esac
output="$project/builds"
mkdir -p "$output"
touch "$output/.gdignore"

package_qa() {
    python3 - "$project" "$output" "$1" <<'PY'
from hashlib import sha256
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile

project, output = map(Path, sys.argv[1:3])
kind = sys.argv[3]
label = {"macos": "macOS", "windows": "Windows", "balance": "Balance"}[kind]
archive = output / f"TempestSurvivors-{label}-QA.zip"
checksum = archive.with_suffix(".zip.sha256")
if kind == "balance":
    paths = {name: project / "tools" / name for name in (
        "playtest_balance.gd", "read_unlock_progress.gd", "summarize_unlock_time.py",
        "run_balance_matrix.py", "godot_pack.py", "headless_env.py", "summarize_balance_playtest.py",
    )}
    paths["README-zh-CN.md"] = project / "docs/balance-playtest.md"
else:
    scripts = [
        "check_native_windows.py", "pack_windows.py", "headless_env.py", "godot_pack.py",
        "check_release_pack.gd", "check_profile_upgrade.gd",
    ]
    if kind == "macos":
        scripts.append("check_native_macos.py")
    paths = {name: project / "tools" / name for name in scripts}
    for name in ("combat_benchmark.gd", "frontier_stream_benchmark.gd", "frontier_state_benchmark.gd"):
        paths[name] = project / "tests" / name
    paths["README-zh-CN.txt"] = project / f"docs/{kind}-native-qa.txt"
    paths["ACCEPTANCE-zh-CN.md"] = project / "docs/manual-acceptance-record.md"
with TemporaryDirectory(dir=output) as scratch:
    candidate = Path(scratch) / archive.name
    candidate_checksum = Path(scratch) / checksum.name
    with ZipFile(candidate, "w", ZIP_DEFLATED) as bundle:
        for name, source in paths.items():
            bundle.write(source, name)
    with ZipFile(candidate) as bundle:
        if (broken := bundle.testzip()) is not None:
            raise ValueError(f"验收工具 ZIP 损坏：{broken}")
    digest = sha256(candidate.read_bytes()).hexdigest()
    candidate_checksum.write_text(f"{digest}  {archive.name}\n", encoding="ascii")
    candidate.replace(archive)
    candidate_checksum.replace(checksum)
print(f"验收工具：{archive}")
PY
}

case "$target" in
    macos-qa|windows-qa|balance-qa)
        package_qa "${target%-qa}"
        exit 0
        ;;
esac

engine="${GODOT_BIN:-}"
if [[ -z "$engine" ]]; then
    for candidate in /Applications/Godot.app/Contents/MacOS/Godot "${HOME}/.cache/pixel-roguelike/Godot.app/Contents/MacOS/Godot"; do
        if [[ -x "$candidate" ]]; then
            engine="$candidate"
            break
        fi
    done
fi
if [[ -z "$engine" ]]; then
    engine="$(command -v godot4 || command -v godot || true)"
fi
if [[ -z "$engine" ]] || [[ "$("$engine" --version)" != 4.5.1.stable.* ]]; then
    echo "请使用 Godot 4.5.1 stable 编辑器，必要时指定 GODOT_BIN。" >&2
    exit 1
fi

if [[ "$(uname -s)" != Darwin ]]; then
    echo "此脚本使用 macOS 的 ditto 打包，请在 macOS 运行。" >&2
    exit 1
fi

"$engine" --headless --path "$project" --editor --import --quit

check_pack() (
    local pack="$1" platform="$2"
    local sandbox
    sandbox="$(mktemp -d "${TMPDIR:-/tmp}/tempest-pack.XXXXXX")"
    trap 'rm -r -- "$sandbox"' EXIT
    mkdir "$sandbox/home"
    # Godot on the macOS build host resolves user:// from HOME.
    export HOME="$sandbox/home" XDG_DATA_HOME="$sandbox/home"
    local log="$output/check-$platform.log"
    "$engine" --headless --audio-driver Dummy --path "$sandbox" --main-pack "$pack" --fixed-fps 60 --quit-after 180 \
        --script "$project/tools/check_release_pack.gd" > "$log" 2>&1 || { cat "$log" >&2; exit 1; }
    if grep -Eq '^(ERROR|SCRIPT ERROR|SHADER ERROR|FAIL):' "$log" || ! grep -q '^PASS:' "$log"; then
        cat "$log" >&2
        exit 1
    fi
    cat "$log"
)

build() (
    local platform="$1" preset="$2" file="$3"
    local scratch stage archive
    scratch="$(mktemp -d "$output/.desktop-stage.XXXXXX")"
    trap 'rm -rf -- "$scratch"' EXIT
    stage="$scratch/TempestSurvivors-$platform"
    archive="$scratch/TempestSurvivors-$platform.zip"
    mkdir -p "$stage/licenses/PixelFX" "$stage/licenses/Godot"
    "$engine" --headless --path "$project" --export-release "$preset" "$stage/$file"
    if [[ "$platform" == macos ]]; then
        codesign --verify --deep --strict "$stage/$file"
        local executable
        executable="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$stage/$file/Contents/Info.plist")"
        check_pack "$stage/$file/Contents/Resources/$executable.pck" "$platform"
    else
        check_pack "$stage/${file%.exe}.pck" "$platform"
    fi
    cp "$project"/assets/licenses/GODOT-*.txt "$stage/licenses/Godot/"
    cp "$project"/assets/fx/PIXELFX-{LICENSE.txt,NOTICE.md} "$stage/licenses/PixelFX/"
    cp "$project/assets/fonts/licenses/NotoSansCJK-OFL.txt" "$stage/licenses/"
    if [[ "$platform" == macos ]]; then
        cp "$project/docs/desktop-playtest.txt" "$stage/试玩说明.txt"
        ditto -c -k --keepParent "$stage" "$archive"
    else
        cp "$project/docs/desktop-playtest.txt" "$stage/PLAYTEST-zh-CN.txt"
        python3 "$project/tools/pack_windows.py" "$stage" "$archive"
    fi
    unzip -tq "$archive"
    (cd "$scratch" && shasum -a 256 "${archive##*/}" > "${archive##*/}.sha256")
    mv -f "$archive" "$output/${archive##*/}"
    mv -f "$archive.sha256" "$output/${archive##*/}.sha256"
    printf '构建完成：%s\n' "$output/${archive##*/}"
)

if [[ "$target" != windows ]]; then
    build macos "macOS Local" "TempestSurvivors.app"
    package_qa macos
fi
if [[ "$target" != macos ]]; then
    build windows-x64 "Windows x64" "TempestSurvivors.exe"
    package_qa windows
fi
