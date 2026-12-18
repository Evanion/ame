#!/usr/bin/env bash
# Fetch the embedded libraries into Libs/ for local development (the packager does the same from .pkgmeta).
# LibEditMode's licence allows shipping it unmodified inside an addon and nothing else: never commit or change it.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Libs .cache
clone() {
  local dir="$1" url="$2"
  if [ -d "$dir/.git" ]; then
    git -C "$dir" pull -q --ff-only
  else
    git clone -q --depth 1 "$url" "$dir"
  fi
}
# LibStub comes with Ace3's repository
if [ ! -f Libs/LibStub/LibStub.lua ]; then
  clone .cache/Ace3 https://github.com/WoWUIDev/Ace3.git
  rm -rf Libs/LibStub
  cp -r .cache/Ace3/LibStub Libs/LibStub
fi
clone Libs/LibEditMode https://github.com/p3lim-wow/LibEditMode.git
for lib in LibStub/LibStub.lua LibEditMode/LibEditMode.lua LibEditMode/embed.xml; do
  [ -f "Libs/$lib" ] && echo "Libs/$lib: ok" || echo "Libs/$lib: missing" >&2
done
