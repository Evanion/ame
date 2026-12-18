#!/usr/bin/env bash
# NORA embeds no libraries. The script exists so the steps are the same as in the sibling addons and in CI:
#   bash scripts/fetch-libs.sh && luacheck . && busted && stylua --check .
set -euo pipefail
echo "NORA: no libraries to fetch"
