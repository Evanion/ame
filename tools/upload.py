#!/usr/bin/env python3
"""Upload an addon's zip to its CurseForge project.

  tools/upload.py <addon> <version> <release|beta|alpha> <changelog.md>      after tools/package.sh <addon> <version>

The addon's TOC says where and how: X-Curse-Project-ID, Title, Interface (16001 -> game version 1.60.1), and
X-Curse-Requires and X-Curse-Optional, the slugs of the projects it needs or works with. The token comes from
CURSEFORGE_CI_API_TOKEN.
AME has its own scripts/release.sh.
"""
import json
import os
import re
import subprocess
import sys
import tempfile

API = "https://wow.curseforge.com/api"


def curl(*args):
    # the token goes in by stdin, so it is not in the process list
    done = subprocess.run(
        ["curl", "-sS", "--max-time", "300", "-w", "\n%{http_code}", "-K", "-", *args],
        input=f'header = "X-Api-Token: {os.environ["CURSEFORGE_CI_API_TOKEN"]}"\n',
        capture_output=True,
        text=True,
    )
    if done.returncode != 0:
        sys.exit(f"curl failed: {done.stderr.strip()}")
    body, _, code = done.stdout.rpartition("\n")
    return int(code), body


def game_version(interface):
    """16001 -> 1.60.1, as the game writes it."""
    return f"{int(interface[:-4])}.{int(interface[-4:-2])}.{int(interface[-2:])}"


def main():
    addon, version, release_type, changelog = sys.argv[1:5]
    name = os.path.basename(addon)
    folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "addons", addon)
    toc = dict(
        re.findall(r"^## ([\w-]+): *(.*?)\s*$", open(os.path.join(folder, name + ".toc"), encoding="utf-8").read(), re.M)
    )
    archive = os.path.join(folder, "dist", f"{name}-{version}.zip")
    if not os.path.isfile(archive):
        sys.exit(f"{archive} is not built")

    code, body = curl(f"{API}/game/versions")
    if code != 200:
        sys.exit(f"CurseForge said {code} for the token")
    wanted = {game_version(i.strip()) for i in toc["Interface"].split(",")}
    ids = [v["id"] for v in json.loads(body) if v["name"] in wanted]
    if not ids:
        sys.exit(f"no CurseForge game version is named {wanted}")

    meta = {
        "changelog": open(changelog, encoding="utf-8").read(),
        "changelogType": "markdown",
        "displayName": f"{toc['Title']} {version}",
        "gameVersions": ids,
        "releaseType": release_type,
    }
    related = [
        {"slug": slug, "type": kind}
        for key, kind in (("X-Curse-Requires", "requiredDependency"), ("X-Curse-Optional", "optionalDependency"))
        for slug in toc.get(key, "").replace(",", " ").split()
    ]
    if related:
        meta["relations"] = {"projects": related}

    def upload():
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as f:
            json.dump(meta, f)
        try:
            url = f"{API}/projects/{toc['X-Curse-Project-ID']}/upload-file"
            return curl("-F", f"metadata=<{f.name}", "-F", f"file=@{archive}", url)
        finally:
            os.unlink(f.name)

    code, body = upload()
    if code != 200 and related and "relation" in body.lower():
        # a project CurseForge has not approved yet can't be named as a dependency
        print(f"::warning::CurseForge refused the dependency on {', '.join(r['slug'] for r in related)} ({body}). Set it by hand.")
        del meta["relations"]
        code, body = upload()
    if code != 200:
        sys.exit(f"upload failed ({code}): {body}")
    print(f"uploaded {name} {version} as {release_type} (CurseForge file id {json.loads(body)['id']})")


if __name__ == "__main__":
    main()
