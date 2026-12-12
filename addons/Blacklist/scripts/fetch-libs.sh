#!/usr/bin/env bash
# Blacklist embeds no libraries. The script exists so the steps are the same as in the sibling addons and in CI:
#   bash scripts/fetch-libs.sh && luacheck . && busted && stylua --check .
set -euo pipefail
echo "Blacklist: no libraries to fetch"
