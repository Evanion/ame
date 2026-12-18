#!/usr/bin/env bash
# Build an addon's zip: addons/<Name>/dist/<Name>-<version>.zip, ready to unzip into Interface/AddOns.
#   tools/package.sh ReagentOrderingAndSupplyExchange 0.1.0
#   tools/package.sh LeagueOfLootAllocation/LeagueOfLootAllocation_Data 0.1.0   (in another's folder, zipped on its own)
# An addon with its own scripts/package.sh (AME) is built by that. The others follow their .pkgmeta: the tracked files,
# less what it ignores, plus the libraries it lists, which scripts/fetch-libs.sh has put in Libs/.
# Needs: bash, git, zip, luac5.1, lua5.1, python3.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD

ADDON="${1:?usage: tools/package.sh <addon> <version>}"
VERSION="${2:?usage: tools/package.sh <addon> <version>}"
DIR="$ROOT/addons/$ADDON"
NAME=$(basename "$ADDON")
[ -f "$DIR/$NAME.toc" ] || { echo "no addons/$ADDON/$NAME.toc" >&2; exit 1; }
[ -f "$DIR/scripts/package.sh" ] && exec bash "$DIR/scripts/package.sh" "$VERSION"

cd "$DIR"
STAGE="$DIR/.release"
rm -rf "$STAGE"
mkdir -p "$STAGE/$NAME" dist
python3 - "$STAGE/$NAME" <<'PY'
import os, re, shutil, subprocess, sys

stage = sys.argv[1]
ignored, libs, section = [], [], None
if os.path.exists(".pkgmeta"):
    for line in open(".pkgmeta", encoding="utf-8"):
        line = re.sub(r"\s+#.*", "", line.rstrip())
        if re.match(r"\S", line):
            section = line.split(":")[0]
        elif section == "ignore" and (m := re.match(r"\s+-\s+(\S+)$", line)):
            ignored.append(m[1])
        elif section == "externals" and (m := re.match(r"  (Libs/[^:\s]+):", line)):
            libs.append(m[1])

# in WSL, git can't follow a worktree made by Git for Windows: ask that git instead
git = "git" if subprocess.run(["git", "rev-parse"], capture_output=True).returncode == 0 else "git.exe"
tracked = subprocess.run([git, "ls-files", "-z"], check=True, capture_output=True).stdout.decode().split("\0")
for f in filter(None, tracked):
    # dotfiles are the repository's (.pkgmeta, .luacheckrc, ...), never the addon's
    if f.startswith(".") or any(f == i or f.startswith(i + "/") for i in ignored):
        continue
    target = os.path.join(stage, f)
    os.makedirs(os.path.dirname(target), exist_ok=True)
    shutil.copy(f, target)
for lib in libs:
    if not os.path.isdir(lib):
        sys.exit(f"missing {lib} - run scripts/fetch-libs.sh")
    skip = shutil.ignore_patterns(".*", "tests", "*.md", "*.textile")
    # what .pkgmeta ignores inside a library (its tools, old versions) stays out too
    shutil.copytree(
        lib,
        os.path.join(stage, lib),
        ignore=lambda d, names: skip(d, names) | {n for n in names if os.path.join(d, n).replace(os.sep, "/") in ignored},
    )
PY
sed -i "s/^## Version:.*/## Version: $VERSION/" "$STAGE/$NAME/$NAME.toc"

# checks: every Lua file parses, every file the TOC or an XML references is in the zip
find "$STAGE" -name '*.lua' -print0 | xargs -0 -n1 luac5.1 -p
lua5.1 "$ROOT/tools/check-package.lua" "$STAGE/$NAME/$NAME.toc"

ZIP="dist/$NAME-$VERSION.zip"
rm -f "$ZIP"
(cd "$STAGE" && zip -qr "../$ZIP" "$NAME")
echo "addons/$ADDON/$ZIP ($(du -h "$ZIP" | cut -f1)), $(unzip -l "$ZIP" | tail -1 | awk '{print $2}') files"
