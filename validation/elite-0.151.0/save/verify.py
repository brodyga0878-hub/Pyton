"""Generate real 0.150.0 diagnostic saves and cold-load them in 0.151.0."""
import argparse
from collections import Counter
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
OLD_SHA = "a882016fc0987da10a8d02d3b6134ff81a34357cee2367e090a39249dedf41b0"


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def assets(apk, folder):
    folder.mkdir()
    pack = folder / "resources.zip"
    with ZipFile(apk) as src, ZipFile(pack, "w") as dst:
        if src.testzip() is not None:
            raise ValueError(f"Corrupt archive {apk}")
        names = set()
        for item in src.infolist():
            name = item.filename
            if item.is_dir() or not name.startswith("assets/") or name.startswith("assets/dexopt/"):
                continue
            path = PurePosixPath(name.removeprefix("assets/"))
            if path.is_absolute() or ".." in path.parts or path in names:
                raise ValueError(f"Invalid asset {name}")
            names.add(path)
            dst.writestr(path.as_posix(), src.read(item))
        if not {"project.binary", "scripts/flight_sim.gdc"}.issubset(dst.namelist()):
            raise ValueError("Missing compiled project")
    return ["--path", str(folder), "--main-pack", str(pack)]


def run(folder, step, resources, script):
    env = os.environ | {f"XDG_{key}_HOME": str(folder / step / key) for key in ("DATA", "CONFIG", "CACHE")}
    command = ["godot", "--headless", *resources, "--script", str(HERE / script), "--", str(folder)]
    proc = subprocess.run(command, env=env, capture_output=True, text=True, timeout=600)
    log = proc.stdout + proc.stderr
    (folder / f"{step}.log").write_text(log)
    if proc.returncode or re.search(r"^\s*(SCRIPT ERROR:|ERROR:)", log, re.M):
        raise RuntimeError(log[-2000:])
    result = proc.stdout.strip().splitlines()[-1]
    print(step, result, flush=True)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, help="New directory for all generated files")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--source", type=Path, help="Imported Godot project at 0.151.0")
    source.add_argument("--apk", type=Path, help="Trusted 0.151.0 APK")
    args = parser.parse_args()
    folder = args.output.resolve()
    folder.mkdir(parents=True)
    previous = REPO / "deliverables/elite-0.150.0/Elite-0.150.0-arm64.apk"
    if sha(previous) != OLD_SHA:
        raise ValueError("Unexpected 0.150.0 package")
    old = assets(previous, folder / "previous")
    if args.apk:
        manifest = args.apk.with_name("manifest.json")
        current_sha = sha(args.apk)
        if manifest.is_file() and json.loads(manifest.read_text())["files"][args.apk.name]["sha256"] != current_sha:
            raise ValueError("0.151.0 APK hash differs from manifest")
        new = assets(args.apk, folder / "current")
    else:
        current_sha = None
        new = ["--path", str(args.source.resolve())]
    clearance = json.loads(run(folder, "clearance", new, "clearance.gd"))
    run(folder, "plan", new, "plan.gd")
    cases = json.loads((folder / "plans.json").read_text())
    counts = dict(Counter(case["kind"] for case in cases))
    routes = {(p["origin"], p["destination"]) for p in cases if p["kind"] == "freight"}
    if counts != {"cruise": 20, "surface": 10, "freight": 38} or len(routes) != 38 or routes != {(b, a) for a, b in routes}:
        raise ValueError("Coverage changed")
    if run(folder, "write", old, "transfer.gd") != "0.150.0 successful 68":
        raise RuntimeError("Missing prior-version proof")
    original = {p.name: sha(p) for p in folder.glob("slot*")}
    archives = list(folder.glob("slot*.zip"))
    if len(archives) != 68 or len(original) != 106:
        raise ValueError("Missing archives or receipts")
    for path in archives:
        with ZipFile(path) as archive:
            if archive.testzip() is not None or json.loads(archive.read("flight.json"))["schema"] != 88:
                raise ValueError(f"Unexpected archive {path.name}")
    if run(folder, "read", new, "transfer.gd") != "0.151.0 successful 68":
        raise RuntimeError("Missing current-version proof")
    if original != {p.name: sha(p) for p in folder.glob("slot*")}:
        raise ValueError("Cold restore modified previous archives")
    report = {
        "previous_apk_sha256": OLD_SHA, "current_apk_sha256": current_sha,
        "scope": "Desktop Godot, 0.150.0 compiled APK resources to 0.151.0 " +
                 ("compiled APK resources" if current_sha else "project") +
                 ". Controlled starting coordinates. No Android device or continuous trip simulation.",
        "archives_unchanged": len(archives), "cases": counts,
        "freight_systems": sorted({int(p["system"]) for p in cases if p["kind"] == "freight"}),
        "clearance": clearance, "failures": 0,
    }
    (folder / "summary.json").write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()
