#!/usr/bin/env python3
"""Audit W03 in a source ZIP. Read DOS bytes if supplied. Never run the game or EXE."""

import argparse
import ast
from hashlib import sha256
import json
from pathlib import Path
import re
import struct
from zipfile import ZipFile


REFERENCE = Path(__file__).resolve().parents[2] / "tests/fixtures/source_system_definition_native.json"
DOS_SHA = "d919566140abfc298bc9929bc9141d92526586821f017be1336253a04bca1e72"
GATEWAY = 0x1AA51717
CENTER = 4096 | (4096 << 13)


def check(condition, message):
    if not condition:
        raise ValueError(message)


def read_index(source):
    rows = source.split("const SYSTEMS := {\n", 1)[1].split("\n}", 1)[0].splitlines()
    comments, campaign_ids = {}, set()
    for row in rows:
        match = re.fullmatch(r"\s*(\d+): \[(\d+), [^\n]+?\], # (.+)", row)
        check(match, f"Unexpected flight index row {row!r}")
        campaign, packed = map(int, match.group(1, 2))
        check(campaign not in campaign_ids and packed not in comments, f"Duplicate ID in {row}")
        campaign_ids.add(campaign)
        comments[packed] = match[3]
    return comments


def verify_block(data, block, exe):
    check(sha256(data).hexdigest() == block["sha256"], "Unexpected table digest")
    if exe is not None:
        start = block["executable_offset"]
        check(data == exe[start:start + len(data)], f"DOS block mismatch at {start}")


def inspect_tables(galaxy, metadata, exe):
    tables = {int(label): bytes.fromhex(value) for label, value in galaxy["tables_hex"].items()}
    for block in galaxy["source_blocks"]:
        data = b"".join(tables[n] for n in range(block["first_label"], block["exclusive_end_label"]))
        verify_block(data, block, exe)

    # 6799 gives the sector coordinates. Offsets in 6800/6801 are cumulative.
    sectors = list(struct.iter_unpack("<HH", tables[6799]))
    starts = [n for n, in struct.iter_unpack("<I", tables[6800] + tables[6801])]
    check(len(set(sectors)) == len(sectors) == 49, "Expected 49 distinct sectors")
    check(starts[0] == 0 and starts[49] == 117 and starts == sorted(starts), "Bad sector offsets")
    fixed = []
    for i, (x, y) in enumerate(sectors):
        size = starts[i + 1] - starts[i]
        check(x < 8192 and y < 8192 and size <= 62, f"Invalid sector {(x, y)}")
        fixed.extend(x | (y << 13) | (slot << 26) for slot in range(size))

    mapping = bytes.fromhex(metadata["handcrafted_mapping_hex"])
    verify_block(mapping, {"sha256": metadata["handcrafted_mapping_sha256"],
                           "executable_offset": metadata["handcrafted_mapping_executable_offset"]}, exe)
    entries = list(struct.iter_unpack("<II", mapping))
    check(len(entries) == 12 and entries[-1] == (0, 0), "Expected terminated F878 table")
    handcrafted = {address for address, _ in entries[:-1]}
    check(len(handcrafted) == 11 and handcrafted <= set(fixed), "Invalid F878 subset")
    return sectors, fixed, handcrafted


def read_labels(source, sectors):
    # Read literal data only. Do not execute GDScript from the ZIP.
    body = source.split("const FIXED_SECTORS := {", 1)[1].split("\n}", 1)[0]
    groups = ast.literal_eval("{" + body.replace("Vector2i(", "(") + "}")
    check(set(groups) == set(sectors), "Named sector keys differ from table 6799")
    return {x | (y << 13) | (slot << 26): label
            for (x, y), names in groups.items() for slot, label in enumerate(names)}


def audit(args):
    with ZipFile(args.source) as archive:
        index, = [name for name in archive.namelist() if name.endswith("/scripts/dos_flight_index.gd")]
        root = index.split("scripts/dos_flight_index.gd")[0]
        comments = read_index(archive.read(index).decode())
        galaxy = json.loads(archive.read(root + "data/ffe_systems/ffe_galaxy.json"))
        metadata = json.loads(archive.read(root + "data/ffe_systems/ffe_system_metadata.json"))
        labels = archive.read(root + "scripts/sector_names.gd").decode()

    exe = args.dos.read_bytes() if args.dos else None
    if exe is not None:
        check(sha256(exe).hexdigest() == DOS_SHA, "Expected the original FIRSTENC.EXE build")
    reference = args.native.read_bytes()
    native = json.loads(reference)
    check(all(data["source_sha256"] == DOS_SHA for data in (native, galaxy, metadata)),
          "Different source EXE in reference and ZIP")
    sectors, fixed, handcrafted = inspect_tables(galaxy, metadata, exe)
    check(len(comments) == 119 and set(comments) == set(fixed) | {CENTER, GATEWAY},
          f"Missing or unexpected IDs {sorted(set(comments) ^ (set(fixed) | {CENTER, GATEWAY}))}")

    # Native F830 output includes generated Quena, which has no fixed DOS string.
    rows = [row for row in native["cases"] if row["id"] in comments]
    names = {row["id"]: bytes.fromhex(row["name_hex"]) for row in rows}
    check(len(rows) == len(names) == 119 and all(row["return_s32"] == 0 for row in rows),
          "Expected one successful F830 reference row per address")
    if exe is not None:
        # Offsets for this EXE digest are recorded in data/ffe_system_names.json.
        check(exe[850088:].split(b"\0", 117)[:117] == [names[key][:-1] for key in fixed],
              "Original fixed names differ from F830")
        check(exe[849976:849980] == struct.pack("<I", GATEWAY)
              and exe[849980:].startswith(names[GATEWAY]), "Original Gateway record differs from F830")
    fixed_labels = read_labels(labels, sectors)
    check(set(fixed_labels) == set(fixed), "Label addresses differ from sector offsets")
    for key, name in fixed_labels.items():
        check(name.encode("ascii") + b"\0" == names[key], f"Fixed label mismatch at {key}")
    differences = []
    for key, comment in comments.items():
        expected = names[key].removesuffix(b"\0").decode("ascii")
        check(comment.rstrip(" ") == expected.rstrip(" "), f"Index comment mismatch at {key}")
        if comment != expected:
            differences.append({"address": key, "comment": comment, "native": expected})

    return {
        "audit": "W03",
        "source_zip_sha256": sha256(args.source.read_bytes()).hexdigest(),
        "native_fixture_sha256": sha256(reference).hexdigest(),
        "dos_exe_sha256_verified": DOS_SHA if exe is not None else None,
        "dos_direct_name_checks": len(fixed) + 1 if exe is not None else 0,
        "sector_count": len(sectors),
        "fixed_addresses_in_index": len(fixed),
        "f878_subset_in_index": len(handcrafted),
        "f878_systems": {key: comments[key] for key in sorted(handcrafted)},
        "additional_addresses": {key: comments[key] for key in (GATEWAY, CENTER)},
        "unique_flight_addresses": len(comments),
        "fixed_labels_matching_f830_exactly": len(fixed_labels),
        "index_comments_matching_f830_exactly": len(comments) - len(differences),
        "index_comments_matching_f830_ignoring_trailing_spaces": len(comments),
        "comment_spacing_differences": differences,
        "scope": "Static address and name data. Quena uses native F830 output. No flight, orbit or display check.",
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="Elite source ZIP")
    parser.add_argument("--dos", type=Path, help="Also compare table bytes and 118 fixed names with FIRSTENC.EXE")
    parser.add_argument("--native", type=Path, default=REFERENCE, help="F830/F860 native reference JSON")
    print(json.dumps(audit(parser.parse_args()), ensure_ascii=False, indent=2))
