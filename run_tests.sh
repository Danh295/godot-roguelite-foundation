#!/usr/bin/env bash
# Runs the GUT suite headless. Usage: ./run_tests.sh [extra gut args]
# Set GODOT to your Godot 4.6 binary if it is not on PATH as "godot".
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"
# The first run of a fresh clone must import once so class_name globals exist.
if [ ! -d .godot ]; then
	"$GODOT" --headless --import >/dev/null 2>&1 || true
fi
exec "$GODOT" --headless -s addons/gut/gut_cmdln.gd -gconfig=.gutconfig.json "$@"
