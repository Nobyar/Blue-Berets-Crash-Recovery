#!/bin/sh
# Rebuild the bodies (tools/bake_people.gd), three at a time: ./tools/bake_people.sh [key ...]
cd "$(dirname "$0")/.."
[ $# -eq 0 ] && set -- op_lead op_a1 op_a2 op_a3 op_tech grey insectoid reptilian reptilian_brute nordic
printf '%s\n' "$@" | xargs -P 3 -I{} sh -c 'timeout 60 xvfb-run -a godot --rendering-driver opengl3 --path . res://tools/bake_people.tscn -- {} > /tmp/bake_{}.log 2>&1; grep -E "^SCRIPT ERROR|no look|surfaces|at: .*res:" /tmp/bake_{}.log | grep -vE "ALSA|audio|init_output|vsync|status < 0"'
