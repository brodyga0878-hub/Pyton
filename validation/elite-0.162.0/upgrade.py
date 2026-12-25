"""Check 0.161.0 -> 0.162.0 migrations in two isolated Godot 4.6.3 processes.

python3 upgrade.py OLD.apk NEW.apk --result upgrade.json
The old release directory must also hold the four published pilot ZIPs.
A Godot project directory in place of NEW.apk runs a source-only rehearsal.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import tempfile
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent
PROBE = "checks/upgrade.gd"
OLD = "0.161.0"
NEW = "0.162.0"
PRIOR = "f36566d6a3a2e1a136ae92d1b498151e643e80aa5c1239ba7890db5d34c6dfd4"
PILOTS = {
    "Convoy": "2831cf41b110c34ef7970815d885059a0c942627d964cd24dec88c04472f3a1d",
    "Junior": "70153c1b2f96f58203c969cb0a0c90891ba643524d2d4ca54ad9419593c60021",
    "Werner": "4ccb0f1535f1b3a4b61fc2daf98af64ae1b7d1ee62139f234b6bdada0e7edc0b",
    "Wiccan": "963fcbf42b051a3ba6f6edd05e581e0c34974f2632b7b6b5bfa24501fc5a0109",
}
CASES = {"Convoy", "Junior", "Wiccan", "Werner", "agent", "passenger", "race", "jump",
         "robbed", "defended", "intercepted", "economy"}


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def pack(apk, output, version):
    seen = set()
    with ZipFile(apk) as src, ZipFile(output, "w") as out:
        if src.testzip() is not None:
            raise ValueError(f"Bad APK CRC for {version}")
        for e in src.infolist():
            if e.is_dir() or not e.filename.startswith("assets/"):
                continue
            name = e.filename.removeprefix("assets/")
            if name.startswith("dexopt/"):
                continue
            path = PurePosixPath(name)
            if path.is_absolute() or ".." in path.parts or name == PROBE or name in seen:
                raise ValueError(f"Unsafe or duplicate resource {name}")
            seen.add(name)
            data = src.read(e)
            if name.endswith(".gdc") and not data.startswith(b"GDSC"):
                raise ValueError(f"Missing bytecode in {name}")
            out.writestr(name, data)
        required = {"project.binary", "scripts/flight_sim.gdc", "scripts/civilian_traffic.gdc",
                    "scripts/session_io.gdc", "scripts/voyage_import.gdc"}
        if version == NEW:
            required.update(f"scripts/{module}.gdc" for module in
                            ("pilot_roster", "hunters_guild", "underworld", "trade_director"))
        if required - seen:
            raise ValueError(f"Missing compiled resources {required - seen}")
        out.write(HERE / "upgrade.gd", PROBE)
    return len(seen)


def phase(root, version, path):
    stage = root / version
    stage.mkdir(exist_ok=True)
    env = os.environ | {"GODOT_SILENCE_ROOT_WARNING": "1", "HOME": str(stage),
                        "ELITE_DEMO_ROOT": str(root / "demos")}
    for d in ("config", "cache", "data", "state"):
        env["XDG_" + d.upper() + "_HOME"] = str(stage / d)
    command = ["godot", "--headless"]
    info = {"runtime": "source"}
    if path.is_dir() and version == NEW:
        command += ["--path", str(path.resolve()), "--script", str(HERE / "upgrade.gd")]
    else:
        bundle = stage / "game.zip"
        count = pack(path, bundle, version)
        info = {"runtime": "APK assets", "sha256": digest(path), "asset_entries": count}
        command += ["--main-pack", str(bundle), "--script", "res://" + PROBE]
    run = subprocess.run(command + ["--", version], env=env, cwd=stage, timeout=420,
                         text=True, capture_output=True)
    log = run.stdout + run.stderr
    records = [line.removeprefix("UPGRADE_RESULT ") for line in log.splitlines()
               if line.startswith("UPGRADE_RESULT ")]
    if run.returncode or "ERROR:" in log or len(records) != 1:
        raise RuntimeError(log[-8000:])
    result = json.loads(records[0])
    if result["version"] != version or result["failures"] or set(result["checkpoints"]) != CASES:
        raise RuntimeError("Checkpoint coverage is incomplete")
    print(version, result["checks"], "checks,", len(CASES), "checkpoints", flush=True)
    return info | result


def files(directory):
    return {f.relative_to(directory): digest(f) for f in directory.rglob("prior-*") if f.is_file()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("old_apk", type=Path)
    parser.add_argument("new_build", type=Path)
    parser.add_argument("--scratch", type=Path)
    parser.add_argument("--result", type=Path, required=True)
    args = parser.parse_args()
    if digest(args.old_apk) != PRIOR:
        parser.error("Expected the published 0.161.0 APK")
    version = subprocess.check_output(["godot", "--version"], text=True).strip()
    with tempfile.TemporaryDirectory(prefix="elite-upgrade-", dir=args.scratch) as root:
        work = Path(root).resolve()
        demos = work / "demos"
        demos.mkdir()
        for label, expected in PILOTS.items():
            src = args.old_apk.parent / f"Elite-{OLD}-{label}.zip"
            if digest(src) != expected:
                parser.error(f"Expected published {label} report")
            shutil.copyfile(src, demos / (label + ".zip"))
            with ZipFile(src) as z:
                if z.testzip() or z.namelist().count("flight.json") != 1:
                    raise ValueError(f"Damaged {src}")
                (demos / (label + ".json")).write_bytes(z.read("flight.json"))
        baseline = {f.name: digest(f) for f in demos.iterdir()}
        old = phase(work, OLD, args.old_apk)
        source, target = work / OLD / "data", work / NEW / "data"
        before = files(source)
        expected = {f"prior-{key}.{ext}" for key in CASES for ext in ("json", "zip")}
        if len(before) != len(expected) or {k.name for k in before} != expected:
            raise ValueError("Incomplete checkpoint transfer")
        for relative in before:
            (target / relative).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source / relative, target / relative)
        if files(target) != before:
            raise RuntimeError("Changed prior checkpoint during transfer")
        new = phase(work, NEW, args.new_build)
        if old["checkpoints"] != new["checkpoints"] or set(new["continued"]) != CASES:
            raise RuntimeError("Restored pilot summary disagrees with prior game")
        if files(target) != before or files(source) != before or baseline != {f.name: digest(f) for f in demos.iterdir()}:
            raise RuntimeError("Migration changed prior saves")
        report = {"godot": version, "android_install_test": False, "gameplay": "real controls and clock; "
                  "controlled final berths for passenger and agent", "prior_demo_sha256": PILOTS,
                  "unchanged_old_files": len(before), "unchanged_demo_files": len(baseline),
                  "probe_sha256": digest(HERE / "upgrade.gd"), "old": old, "new": new}
    args.result.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
