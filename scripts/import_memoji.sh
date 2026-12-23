#!/bin/bash
# Copies your own Memoji sticker poses from this Mac into the app's images, replacing the ones in the repo.
# Stickers appear in the folder below after you open the Memoji sticker picker in Messages once.
set -euo pipefail
cd "$(dirname "$0")/../InterestingNotch/Assets.xcassets"
stickers="$HOME/Library/Application Support/Animoji/Stickers"
id="${1:-$(ls "$stickers" | grep -E '^[0-9A-F-]{36}_' | head -1 | cut -c1-36)}"  # pass a Memoji id to pick another one
for f in "$stickers/$id"_*.png; do
  name=$(basename "$f" .png | sed -E 's/.*_[0-9a-f]{32}_//; s/-/_/g')
  mkdir -p "memoji_$name.imageset"
  cp "$f" "memoji_$name.imageset/$name.png"
  printf '{"images":[{"filename":"%s.png","idiom":"universal"}],"info":{"author":"xcode","version":1}}\n' "$name" > "memoji_$name.imageset/Contents.json"
done
echo "Imported $(ls -d memoji_*.imageset | wc -l | tr -d ' ') poses. Now run: swift scripts/make_typing_eyes.swift"
