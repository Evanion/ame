#!/usr/bin/env bash
# Fetch the embedded libraries into Libs/ for local development; the packager does the same from .pkgmeta.
#   bash scripts/fetch-libs.sh && luacheck . && busted && stylua --check .
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Libs
if [ -d Libs/LibDataBroker-1.1/.git ]; then
  git -C Libs/LibDataBroker-1.1 pull -q --ff-only
else
  git clone -q --depth 1 https://github.com/tekkub/libdatabroker-1-1.git Libs/LibDataBroker-1.1
fi
# LibDeflate (zlib license): the soft reserves softres.it gives loot addons are zlib-compressed
if [ -d Libs/LibDeflate/.git ]; then
  git -C Libs/LibDeflate pull -q --ff-only
else
  git clone -q --depth 1 https://github.com/SafeteeWoW/LibDeflate.git Libs/LibDeflate
fi
# LibSerialize (MIT license): Gargul's messages are written with it (Core/Loot/Gargul.lua)
if [ -d Libs/LibSerialize/.git ]; then
  git -C Libs/LibSerialize pull -q --ff-only
else
  git clone -q --depth 1 https://github.com/rossnichols/LibSerialize.git Libs/LibSerialize
fi
# LibEditMode moves the roll cards in the game's Edit Mode (GroupLoot/UI/Frame.lua). Its licence allows shipping it
# unmodified inside an addon and nothing else: never commit or change it.
if [ -d Libs/LibEditMode/.git ]; then
  git -C Libs/LibEditMode pull -q --ff-only
else
  git clone -q --depth 1 https://github.com/p3lim-wow/LibEditMode.git Libs/LibEditMode
fi
# LibStub, CallbackHandler-1.0 and LibDBIcon-1.0 are SVN-only (WowAce): svn if available, otherwise a copy from a
# sibling addon that embeds them (AME's Libs/, after its own fetch-libs.sh)
svn_or_copy() {
  local lib="$1" url="$2" sibling="$3"
  [ -f "Libs/$lib/$lib.lua" ] && return
  if command -v svn >/dev/null; then
    svn export -q --force "$url" "Libs/$lib"
  elif [ -d "$sibling" ]; then
    cp -r "$sibling" "Libs/$lib"
  fi
}
svn_or_copy LibStub https://repos.wowace.com/wow/libstub/trunk ../AzerothMercantileExchange/Libs/Ace3/LibStub
svn_or_copy CallbackHandler-1.0 https://repos.wowace.com/wow/callbackhandler/trunk/CallbackHandler-1.0 \
  ../AzerothMercantileExchange/Libs/Ace3/CallbackHandler-1.0
svn_or_copy LibDBIcon-1.0 https://repos.wowace.com/wow/libdbicon-1-0/trunk/LibDBIcon-1.0 \
  ../AzerothMercantileExchange/Libs/LibDBIcon-1.0
for lib in LibStub CallbackHandler-1.0 LibDataBroker-1.1 LibDBIcon-1.0 LibDeflate LibSerialize LibEditMode; do
  [ -f "Libs/$lib/$lib.lua" ] && echo "Libs/$lib: ok" || { echo "Libs/$lib: missing (needs svn)" >&2; exit 1; }
done
