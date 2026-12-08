#!/bin/zsh
set -eu

cd -- "${0:A:h}"

engine=""
for binary in /Applications/Godot.app/Contents/MacOS/Godot \
	"$HOME/.cache/pixel-roguelike/Godot.app/Contents/MacOS/Godot"; do
	if [[ -x "$binary" ]]; then
		engine="$binary"
		break
	fi
done

if [[ -z "$engine" ]]; then
	engine="$(command -v godot4 || command -v godot || true)"
fi
if [[ -z "$engine" ]]; then
	print -u2 "没有找到 Godot 4.5 或更新的 Godot 4.x。请将 Godot.app 放到 /Applications 或将 godot 加入 PATH。"
	exit 1
fi

"$engine" --headless --path "$PWD" --editor --import --quit
exec "$engine" --path "$PWD" "$@"
