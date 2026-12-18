#!/usr/bin/env python3
"""What the "Addon releases" workflow publishes, as a JSON list of {path, tag, version}.

  OUTPUTS='<the release-please step's outputs as JSON>' tools/release-matrix.py     the releases it just made
  TAG=ada-v0.1.0 tools/release-matrix.py                                            one existing tag, by hand
"""
import json
import os
import sys

packages = json.load(open("release-please-addons.json", encoding="utf-8"))["packages"]
tag = os.environ.get("TAG")
found = []
if tag:
    for path, package in packages.items():
        prefix = package["component"] + "-v"
        if tag.startswith(prefix) and tag[len(prefix) :][:1].isdigit():
            found.append({"path": path, "tag": tag, "version": tag[len(prefix) :]})
    if not found:
        sys.exit(f"{tag} is no addon's tag")
else:
    outputs = json.loads(os.environ["OUTPUTS"])
    for path in json.loads(outputs.get("paths_released") or "[]"):
        found.append({"path": path, "tag": outputs[f"{path}--tag_name"], "version": outputs[f"{path}--version"]})
# an addon inside another's folder first: ADA requires ADA Data
found.sort(key=lambda release: -release["path"].count("/"))
print(json.dumps(found))
