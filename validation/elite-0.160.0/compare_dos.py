"""Audit packaged tables and bilingual records using the owner's local FFE files."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from zipfile import ZipFile

here = Path(__file__).resolve().parent
repo = here.parents[1]
src = repo / "orbit-relay"

cli = argparse.ArgumentParser(description=__doc__)
cli.add_argument("firstenc", type=Path)
cli.add_argument("apk", type=Path)
cli.add_argument("output", type=Path)
args = cli.parse_args()
exe = args.firstenc / "FIRSTENC.EXE"
dat = args.firstenc / "MISSION.DAT"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(script, *args):
    out = subprocess.run([sys.executable, script, *args], text=True, capture_output=True)
    if out.returncode:
        raise RuntimeError(out.stderr or out.stdout)
    return out.stdout.splitlines()


checks = {
    "original": {f.name: digest(f) for f in [exe, dat]},
    "apk_sha256": digest(args.apk),
    "extraction": run(src / "tools/extract_ffe_story.py", args.firstenc, "--check"),
    "world": run(here.parent / "elite-0.159.0/check_world.py", exe),
    "trade": run(here.parent / "elite-0.159.0/check_goods.py", exe),
}

# Wiccan Ware: register 56 in module 6 and both display fields in
# module 72. Check the original file and the recovered mission region.
mission = bytes.fromhex(json.loads((repo / "data/ffe_mission_programs.json").read_text())["regions"]["mission"]["hex"])
exe_bytes = exe.read_bytes()
assert exe_bytes[0x69DC4:0x69DC4 + len(mission)] == mission
for offset, expected in {
    22398: "070d02e80300003202e80300000438000000",
    57004: "150406000000023f0000002402e5a80000043800000000",
    57050: "15040600000002410000002402e5a800000b043800000002640000000000",
}.items():
    row = bytes.fromhex(expected)
    assert mission[offset:offset + len(row)] == row
checks["wiccan_ware"] = {
    "mission_offset_in_exe": "0x69dc4", "mission_bytes": len(mission),
    "instruction_offsets": [22398, 57004, 57050], "prize_register": 56,
    "display_field_63": "1000 + F1476() % 1000", "display_field_65": "floor(field_63 / 100)",
    "scope": "Display only. Archive uses a stable pilot-derived word, no race payout or shared DOS RNG state.",
}

with tempfile.TemporaryDirectory() as temp:
    generated = Path(temp) / "dos_outfitting_data.gd"
    run(src / "tools/bake_dos_outfitting.py", exe, "--data", repo / "data", "--out", generated)
    assert generated.read_bytes() == (src / "scripts" / generated.name).read_bytes()
    checks["outfitting_table_sha256"] = digest(generated)

marker = re.compile(r'\[[A-Za-z]{2}[GLR]?[0-9]*(?:\([^()]*\))?')


def fields(text):
    # Sl translates the literals but preserves the selector and choice count.
    text = text.replace("[PlSyL3(A)", "[SyL3(A)")
    return sorted(item if not item.startswith("[Sl") else item.split("(")[0] + ":" + str(item.count('"'))
                  for item in marker.findall(text))


records = {}
with ZipFile(args.apk) as apk:
    for stem in ("press", "press_ru", "voices", "voices_ru"):
        path = Path("data/ffe_story") / f"{stem}.json"
        data = apk.read("assets/" + str(path))
        assert data == (src / path).read_bytes()
        records[stem] = json.loads(data)
        checks[path.name] = digest(src / path)

originals = records["press"]["articles"]
assert originals.keys() == records["press_ru"].keys() and len(originals) == 656
assert records["voices"].keys() == records["voices_ru"].keys() and len(records["voices"]) == 468
pairs = []
for k, (author, title, body) in originals.items():
    russian = records["press_ru"][k]
    assert len(russian) == 2 and all(re.search("[а-яА-ЯёЁ]", s) for s in russian)
    pairs.extend(zip([title, body], russian))
pairs.extend((v, records["voices_ru"][k]) for k, v in records["voices"].items())
for original, ru in pairs:
    assert ru.strip() and fields(original) == fields(ru)
    assert not re.search(r'853\d\d', ru)
checks.update({
    "articles": len(originals), "voices": len(records["voices"]),
    "title_body_message_pairs": len(pairs),
    "matching_fields": sum(len(fields(o)) for o, _ in pairs),
    "translation": {
        "method": "Offline Mozilla en-ru base-memory, @langle/mt-en-ru 2026.1125.0 and @browsermt/bergamot-translator 0.4.9, with manual replacements",
        "manual_article_bodies": [0, 1, 54, *range(250, 260), 368, 391, 392, 394, 405, 433, 450, 454, 530, 536, 562],
        "reviewed_headlines": 656,
        "reviewed_messages": 468,
        "unchanged_labels_and_fields": sorted(int(k) for k, s in records["voices"].items() if records["voices_ru"][k] == s),
        "machine_translated_article_bodies": 632,
        "complete_human_review": False,
    },
    "scope": "Record integrity, source extraction, reference controls and APK contents. Does not certify linguistic quality or identical gameplay."
})
args.output.write_text(json.dumps(checks, ensure_ascii=False, indent=2) + "\n")
