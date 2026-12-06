#!/bin/sh
# Web build: the game (index.*) plus one content pack per map (map_<id>.pck, fetched when the map is picked; scripts/packs.gd).
# ./export_web.sh [outdir]   (default ../build/web)
set -e
cd "$(dirname "$0")"
OUT=${1:-../build/web}
mkdir -p "$OUT"
godot --headless --path . --export-release Web "$OUT/index.html"
for m in desert antarctic jungle tundra; do
  godot --headless --path . --export-pack "Map $m" "$OUT/map_$m.pck"
done
ls -la "$OUT"
