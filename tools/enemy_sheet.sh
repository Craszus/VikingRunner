#!/bin/sh
# Pose sheet of one enemy's animations straight from Blender (no export):
#   sh tools/enemy_sheet.sh <kind> <out.png> [anim,anim,...] [columns] [--front]
cd "$(dirname "$0")/.." || exit 1
BLENDER="${BLENDER:-/c/Program Files/Blender Foundation/Blender 5.3/blender.exe}"
script=tools/blender/enemy_build.py
[ "$1" = wolf ] && script=tools/blender/enemy_wolf.py
SHEET_COLS="${4:-6}" "$BLENDER" -b --python "$script" -- "$1" "$(cygpath -w "$2" 2>/dev/null || echo "$2")" "$3" --noexport $5 2>&1 |
	grep -E "^wrote|^sheet|^pose|^slip|^speeds|^ears|Error|error|Traceback|line [0-9]+"
