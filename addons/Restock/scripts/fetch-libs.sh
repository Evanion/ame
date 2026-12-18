#!/usr/bin/env bash
# Fetch the embedded libraries into Libs/ for local development (the packager does the same from .pkgmeta).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Libs
clone() {
  local dir="$1" url="$2"
  if [ -d "$dir/.git" ]; then
    git -C "$dir" pull -q --ff-only
  else
    git clone -q --depth 1 "$url" "$dir"
  fi
}
# LibStub and CallbackHandler-1.0 come with Ace3's repository
if [ ! -f Libs/LibStub/LibStub.lua ] || [ ! -f Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua ]; then
  clone .cache/Ace3 https://github.com/WoWUIDev/Ace3.git
  rm -rf Libs/LibStub Libs/CallbackHandler-1.0
  cp -r .cache/Ace3/LibStub Libs/LibStub
  cp -r .cache/Ace3/CallbackHandler-1.0 Libs/CallbackHandler-1.0
fi
[ -f Libs/LibDataBroker-1.1/LibDataBroker-1.1.lua ] ||
  git clone -q --depth 1 https://github.com/tekkub/libdatabroker-1-1.git Libs/LibDataBroker-1.1
# LibDBIcon-1.0 is SVN-only (WowAce): svn if available, otherwise copy Libs/LibDBIcon-1.0 from an installed addon
if [ ! -f Libs/LibDBIcon-1.0/LibDBIcon-1.0.lua ] && command -v svn >/dev/null; then
  svn export -q https://repos.wowace.com/wow/libdbicon-1-0/trunk/LibDBIcon-1.0 Libs/LibDBIcon-1.0
fi
for lib in LibStub CallbackHandler-1.0 LibDataBroker-1.1 LibDBIcon-1.0; do
  [ -f "Libs/$lib/$lib.lua" ] && echo "Libs/$lib: ok" || echo "Libs/$lib: missing" >&2
done
