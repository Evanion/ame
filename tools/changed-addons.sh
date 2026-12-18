#!/usr/bin/env bash
# The addons CI checks, as a JSON list of folder names under addons/.
#   tools/changed-addons.sh              all of them
#   tools/changed-addons.sh <base>       those changed since <base>; all when something outside addons/ changed
# Markdown at the repository root changes no addon.
set -euo pipefail
cd "$(dirname "$0")/.."

all() { find addons -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort; }

base="${1:-}"
if [ -z "$base" ]; then
  picked=$(all)
else
  files=$(git diff --name-only --no-renames "$base...HEAD")
  if grep -vE '^addons/|^[^/]+\.md$' <<<"$files" | grep -q .; then
    picked=$(all)
  else
    # an addon that was removed has nothing to check
    picked=$(comm -12 <(sed -n 's|^addons/\([^/]*\)/.*|\1|p' <<<"$files" | sort -u) <(all))
  fi
fi
printf '%s\n' "$picked" | python3 -c 'import json, sys; print(json.dumps([l.strip() for l in sys.stdin if l.strip()]))'
