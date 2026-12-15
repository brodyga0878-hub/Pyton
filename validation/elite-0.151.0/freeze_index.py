"""Allocate append-only addresses from the 0.150.0 catalogue, before adding live FFE bodies."""
import json
from pathlib import Path
import sys

systems = json.loads(Path(sys.argv[1]).read_text())
assert systems["version"] == "0.150.0" and len(systems["systems"]) == 119
offset = 0
print('''extends RefCounted
## Frozen against 0.150.0. Append new ranges after the last offset.
## Each entry holds the packed DOS id, start offset, new site count and
## the original row -> existing site mapping retained for saved games.
const SYSTEMS := {''')
for system in sorted(systems["systems"], key=lambda s: s["live"]["id"]):
    profile, live = system["profile"], system["live"]
    reuse = {}
    stars = iter([r["id"] for r in live["rows"] if r["kind"] == "star"])
    physical = [row for row in profile["rows"] if row["kind"] != "barycenter"]
    for row in physical:
        if profile["name"] == "Sol":
            match = [r for r in live["rows"] if row["name"] == r["name"]]
            if match:
                reuse[row["index"]] = match[0]["id"]
        elif row["kind"] == "star":
            old = next(stars, None)
            if old is not None:
                reuse[row["index"]] = old
        elif profile["name"] == "Lave" and row["index"] == 2:
            reuse[row["index"]] = live["rows"][1]["id"]
    count = len(physical) - len(reuse)
    assert reuse and count > 0
    print(f'\t{live["id"]}: [{profile["id"]}, {offset}, {count}, {reuse}], # {profile["name"]}')
    offset += count
print('}')
print(f'const COUNT := {offset}')
