#!/bin/sh
# Runs all headless tests. Needs the pinned Godot version on the PATH as "godot"
# (or set GODOT=/path/to/godot). Exit code 0 = all passed.
cd "$(dirname "$0")" || exit 1
exec "${GODOT:-godot}" --headless --fixed-fps 60 --path . -s tests/run_tests.gd
