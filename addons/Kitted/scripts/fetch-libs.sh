#!/usr/bin/env bash
# Kitted embeds no libraries yet. The script exists so the steps are the same as in the sibling addons and in CI:
#   bash scripts/fetch-libs.sh && luacheck . && busted && stylua --check .
set -euo pipefail
echo "Kitted: no libraries to fetch"
