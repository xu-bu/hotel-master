#!/bin/sh
# 六个地段并行跑局：tools/batch_all.sh [局数] [周数]
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
for i in 0 1 2 3 4 5; do
  timeout 100 godot --headless --path . -s tools/batch.gd -- "${1:-12}" "${2:-52}" $i > "$T/$i" 2>&1 &
done
wait
for i in 0 1 2 3 4 5; do grep -v -e '^Godot' -e '^$' "$T/$i"; done
rm -r "$T"
