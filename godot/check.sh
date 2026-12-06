#!/bin/sh
# Parse/compile-check every script (headless, no window).
cd "$(dirname "$0")" && timeout 90 godot --headless --path . -- --check 2>&1 | grep -E "ERROR|BAD|check done|Parse|Compile" | grep -v "Condition \"status < 0\"" 
