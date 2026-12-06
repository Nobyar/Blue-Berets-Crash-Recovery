#!/bin/sh
# Run the game (or a test mode) under a virtual display: ./run.sh -- --scene desert grey /tmp/out
cd "$(dirname "$0")" && timeout ${TMO:-900} xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . "$@" 2>&1 | grep -vE "ALSA|audio driver|^$|at: |V-Sync|status < 0|init_output_device|dummy driver"
