#!/usr/bin/env bash
# Runs the GUT suite headless. Usage: ./run_tests.sh [extra gut args]
# Set GODOT to your Godot 4.6 binary if it is not on PATH as "godot".
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"
# Import first: it refreshes the global class_name cache, which a plain script
# run does not do. Without it a newly added class is "not declared" in tests.
"$GODOT" --headless --import >/dev/null 2>&1 || true
exec "$GODOT" --headless -s addons/gut/gut_cmdln.gd -gconfig=.gutconfig.json "$@"
