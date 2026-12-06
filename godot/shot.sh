#!/bin/sh
# Render one still: ./shot.sh <map> <x> <z> <yaw> <pitch> <height> <tod> <out.png> [extra]
cd "$(dirname "$0")" && timeout ${TMO:-400} xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . -- --shot "$@" 2>&1 | grep -vE "ALSA|audio|^$|at: |V-Sync|status < 0"
