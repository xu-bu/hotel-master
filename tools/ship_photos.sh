#!/bin/sh
# 把一种风格的照片放进游戏并压缩：sh tools/ship_photos.sh 风格 [更多风格]
# 从 art/styles/<风格>/ 复制到 assets/photos/<风格>/，每张压到大约 100–300 KB
set -e
cd "$(dirname "$0")/.."
for k in "$@"; do
	mkdir -p "assets/photos/$k"
	for n in exterior room lobby exterior_old room_old lobby_old gym_basic gym_luxe laundry_basic laundry_luxe pool_basic pool_luxe breakfast_basic breakfast_luxe lounge_basic lounge_luxe; do
		if [ -f "art/styles/$k/$n.png" ]; then cp "art/styles/$k/$n.png" "assets/photos/$k/"; fi
	done
done
godot --headless --path . --import >/dev/null 2>&1
for k in "$@"; do
	for f in assets/photos/"$k"/*.import; do
		sed -i '' -e 's/^compress\/mode=.*/compress\/mode=1/' -e 's/^compress\/lossy_quality=.*/compress\/lossy_quality=0.88/' -e 's/^mipmaps\/generate=.*/mipmaps\/generate=true/' "$f"
	done
done
godot --headless --path . --import >/dev/null 2>&1
for k in "$@"; do
	for f in assets/photos/"$k"/*.import; do
		ls -l "$(sed -n 's/^path="res:\/\/\(.*\)"/\1/p' "$f")" | awk '{print int($5/1024) " KB", $NF}'
	done
done
