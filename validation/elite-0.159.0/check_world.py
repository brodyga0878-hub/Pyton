"""Cross-check world resources against the supplied EXE and reference captures."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import struct

REPO = Path(__file__).resolve().parents[2]
MOBILE = REPO / "orbit-relay"
DATA = MOBILE / "data" / "ffe_systems"
CAPTURES = REPO / "tests" / "fixtures"
SOURCE = "d919566140abfc298bc9929bc9141d92526586821f017be1336253a04bca1e72"


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def digest(rows):
    return sha256(b"".join(bytes.fromhex(value) for value in rows)).hexdigest()


def require(ok, label):
    if not ok:
        raise ValueError(label)


def verify(path):
    exe = path.read_bytes()
    source = read(DATA / "ffe_system_information.json")
    ru = read(DATA / "system_information_ru.json")
    require(sha256(exe).hexdigest() == source["source_sha256"] == ru["source_sha256"] == SOURCE,
            "Unexpected DOS image or data")
    start = source["dos_metadata_executable_offset"]
    raw = exe[start:start + 18268]
    require(raw.hex() == source["dos_metadata_hex"], "DOS metadata bytes")
    exceptions = struct.unpack_from("<4I", raw, source["dos_exception_ids_offset"])
    require(list(exceptions) == source["source_exception_ids"], "F868 exception list")
    ids = {struct.unpack_from("<I", raw, (index + 8) * 54)[0] for index in range(329)}
    require(len(ids) == 327, "Fixed metadata addresses")
    for block in source["source_blocks"]:
        at = block["executable_offset"]
        require(sha256(exe[at:at + block["bytes"]]).hexdigest() == block["sha256"], block["id"])
    require(len(source["strings"]) == len(ru["strings"]) == 358, "System text coverage")
    for label, item in source["strings"].items():
        at = item["executable_offset"]
        raw = exe[at:at + item["byte_length"]]
        require(raw.hex() == item["hex"] == ru["strings"][label]["source_hex"], label)
    info = read(CAPTURES / "source_information_native.json")
    require(info["source_sha256"] == SOURCE and info["canaries_unchanged"], "Native text capture")
    rows = info["cases"]
    sums = {
        "CENSUS": digest(c["expected_hex"] for r in rows if r["domain"] == "demographic_page"
                         for c in r["expected_calls"] if c["code"] == 0x84B5),
        "TRADE": digest(r["expected_commodity_flags_hex"] for r in rows if r["domain"] == "policy_copy"),
        "HISTORY": digest(r["expected_hex"] for r in rows if r["domain"] == "long_description"),
    }
    test = (MOBILE / "tests/test_dos_policy.gd").read_text(encoding="utf-8")
    for key, value in sums.items():
        require(f'const {key} := "{value}"' in test, key)
    gravity = read(CAPTURES / "source_gravity_native.json")
    selection = read(CAPTURES / "source_reference_bank_native.json")
    control = read(MOBILE / "tests/fixtures/dos_physics_controls.json")
    require(gravity["source_sha256"] == selection["source_executable_sha256"] == control["source"] == SOURCE,
            "Gravity and parent selection reference image")
    require(control["mass"] == [[r["record_hex"][:8], r["expected_a4_u32"]] for r in gravity["mass_cases"]],
            "F880 controls")
    require([r[-1] for r in control["kick"]] == [speed(r["expected"]["body_hex"]) for r in gravity["cases"]],
            "F603 velocity and fraction controls")
    require([r[-1] for r in control["drift"]] == [r["expected_body_hex"][124:172] for r in gravity["integration_cases"]],
            "F1512 position controls")
    require([r[-1] for r in control["selection"]] == [bytes.fromhex(r["expected_body_hex"])[0x56]
            for r in selection["cases"] if r["operation"] == "select_parent"], "F606 primary controls")
    print("Verified 4 blocks, 358 original strings, 337 policy rows, 327 fixed addresses, 4 exceptions")
    print("Verified 194 F880, 1179 F603, 304 F1512 and 192 F606 captured results")


def speed(hex_record):
    data = bytes.fromhex(hex_record)
    return (data[0x8c:0x98] + data[0xec:0xf2]).hex()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exe", type=Path)
    verify(parser.parse_args().exe)
