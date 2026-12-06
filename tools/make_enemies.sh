#!/bin/sh
# Rebuilds the 2D sections' enemy models (models/characters/enemy_*.glb) from
# the AI-made parts in art/generated/enemies (see tools/comfy/enemy_gen.py),
# then lets Godot import them. Usage: sh tools/make_enemies.sh [kind ...] [--sheets dir]
cd "$(dirname "$0")/.." || exit 1
BLENDER="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.3/blender.exe}"
command -v blender >/dev/null 2>&1 && BLENDER=blender
SHEETS=""
KINDS=""
while [ $# -gt 0 ]; do
	case "$1" in
		--sheets) SHEETS="$2"; shift ;;
		*) KINDS="$KINDS $1" ;;
	esac
	shift
done
[ -z "$KINDS" ] && KINDS="vette viking draug volve wolf"
for k in $KINDS; do
	script=tools/blender/enemy_build.py
	[ "$k" = wolf ] && script=tools/blender/enemy_wolf.py
	[ -f "$script" ] || continue
	if [ -n "$SHEETS" ]; then
		"$BLENDER" -b --python "$script" -- "$k" "$SHEETS/sheet_$k.png" 2>&1 | grep -E "^wrote|^sheet|Error|error|Traceback|line [0-9]+"
	else
		"$BLENDER" -b --python "$script" -- "$k" 2>&1 | grep -E "^wrote|Error|error|Traceback|line [0-9]+"
	fi
done
godot --headless --path . --import 2>&1 | grep -i "error" | head -5
exit 0
