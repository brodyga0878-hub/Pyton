"""Run scripted Turner continuity checks on packaged game resources with Godot 4.6.3.

python3 story_upgrade.py old.apk new.apk --scratch /tmp --result story_upgrade.json

Each phase has private Godot paths. Only generated JSON saves and live ZIP
reports are copied to the second runtime. The temporary pilots are discarded.
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path, PurePosixPath
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent
PROBE = "checks/story_upgrade.gd"
OLD = "0.160.0"
NEW = "0.161.0"
SHA256 = {
    OLD: "3b46b5071819e3829b74e613d9af6fdf0e187fd30ba7327020f179356dcb8a1c",
    NEW: "f36566d6a3a2e1a136ae92d1b498151e643e80aa5c1239ba7890db5d34c6dfd4",
}


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def pack(apk, destination, version):
    if digest(apk) != SHA256[version]:
        raise ValueError(f"Unexpected APK for {version}")
    seen = set()
    with ZipFile(apk) as src, ZipFile(destination, "w") as out:
        if src.testzip() is not None:
            raise ValueError("APK CRC check failed")
        for entry in src.infolist():
            if entry.is_dir() or not entry.filename.startswith("assets/"):
                continue
            name = entry.filename.removeprefix("assets/")
            if name.startswith("dexopt/"):
                continue
            path = PurePosixPath(name)
            if path.is_absolute() or ".." in path.parts or name in seen or name == PROBE:
                raise ValueError(f"Unsafe or duplicate resource {name}")
            seen.add(name)
            out.writestr(name, src.read(entry))
        required = {"project.binary", "scripts/flight_sim.gdc", "scripts/ffe_investigation.gdc",
                    "scripts/session_io.gdc", "scripts/voyage_import.gdc"}
        if required - seen:
            raise ValueError(f"Missing packaged scripts {required - seen}")
        out.write(HERE / "story_upgrade.gd", PROBE)
    return len(seen)


def run_phase(work, version, apk):
    stage = work / version
    stage.mkdir(exist_ok=True)
    pack_path = stage / "game.zip"
    count = pack(apk, pack_path, version)
    env = os.environ | {"GODOT_SILENCE_ROOT_WARNING": "1", "HOME": str(stage)}
    for directory in ("config", "cache", "data", "state"):
        env["XDG_" + directory.upper() + "_HOME"] = str(stage / directory)
    command = ["godot", "--headless", "--main-pack", str(pack_path), "--script",
               "res://" + PROBE, "--", version]
    result = subprocess.run(command, env=env, cwd=stage, timeout=300, text=True,
                            capture_output=True)
    log = result.stdout + result.stderr
    lines = [line.removeprefix("STORY_RESULT ") for line in log.splitlines()
             if line.startswith("STORY_RESULT ")]
    if result.returncode or len(lines) != 1 or "ERROR:" in log:
        raise RuntimeError(log[-4500:])
    summary = json.loads(lines[0])
    if summary["failures"] or not summary["checkpoints"] or summary["version"] != version:
        raise RuntimeError("Incomplete checkpoint run")
    print(version, summary["checks"], "checks,", len(summary["checkpoints"]), "checkpoints", flush=True)
    return summary | {"apk_sha256": SHA256[version], "asset_entries": count}


def files(data):
    return {f.relative_to(data): digest(f) for f in data.rglob("turner-old-*") if f.is_file()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("old_apk", type=Path)
    parser.add_argument("new_apk", type=Path)
    parser.add_argument("--scratch", type=Path)
    parser.add_argument("--result", type=Path, required=True)
    args = parser.parse_args()
    version = subprocess.check_output(["godot", "--version"], text=True).strip()
    with tempfile.TemporaryDirectory(prefix="turner-apk-", dir=args.scratch) as root:
        work = Path(root).resolve()
        source, target = work / OLD / "data", work / NEW / "data"
        old = run_phase(work, OLD, args.old_apk)
        before = files(source)
        expected = {f"turner-old-{key}.{ext}" for key in old["checkpoints"]
                    for ext in ("json", "zip")}
        if len(before) != len(expected) or {path.name for path in before} != expected:
            raise ValueError("Incomplete or unexpected pilot files")
        for relative in before:
            (target / relative).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source / relative, target / relative)
        if files(target) != before:
            raise RuntimeError("Modified checkpoint during transfer")
        new = run_phase(work, NEW, args.new_apk)
        if files(source) != before or files(target) != before:
            raise RuntimeError("The test wrote to a previous pilot")
        if new["continued"].keys() != old["checkpoints"].keys() or len(set(old["checkpoints"].values())) != 34:
            raise RuntimeError("Not every 0.160.0 Turner stage was exercised")
        if old["checkpoints"] != new["checkpoints"]:
            raise RuntimeError("Mismatched checkpoint coverage")
        report = {"runtime": version, "mode": "headless APK assets, isolated user directories",
                  "positions": "controlled arrivals and real mission actions",
                  "android_install_test": False, "source_files_unchanged": len(before),
                  "distinct_old_stages": len(set(old["checkpoints"].values())),
                  "probe_sha256": digest(HERE / "story_upgrade.gd"),
                  "old": old, "new": new}
    args.result.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
