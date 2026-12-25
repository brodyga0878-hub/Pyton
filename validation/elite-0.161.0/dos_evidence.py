"""Cross-check D1699 messages and literal payment operands in the packaged source.

Usage: python3 dos_evidence.py path/to/Elite-0.161.0-source.zip
Requires the original project's data/ffe_mission_programs.json.
"""
from pathlib import Path
import hashlib
import json
import re
import sys
import zipfile


HERE = Path(__file__).resolve().parent
PROGRAMS = HERE.parents[1] / 'data/ffe_mission_programs.json'
ROOT = 'Elite-0.161.0/'
# DOS field index, offset of the literal-field selector relative to mission.
LITERALS = {
    'junior': (42, 0x7F9), 'furies': (44, 0x5989), 'duval': (50, 0xC319),
    'jen': (47, 0x4EFD), 'finn': (34, 0xDA17), 'thom': (40, 0x9795),
    'rock': (39, 0x3A17), 'til': (20, 0xB1E1), 'thr': (10, 0xA27D),
}
DIFFERENCES = {0xda46: 56, 0xda64: 84, 0x97ac: -1, 0x59b8: -3, 0xc348: -21}


def check(source):
    programs = json.loads(PROGRAMS.read_text())
    raw = bytes.fromhex(programs['regions']['mission']['hex'])
    assert len(raw) == programs['regions']['mission']['bytes'] == 57560
    with zipfile.ZipFile(source) as payload:
        commit = payload.comment.decode('ascii')
        code = payload.read(ROOT + 'scripts/dos_assignments.gd').decode()
        def data(name):
            return json.loads(payload.read(ROOT + 'data/ffe_story/' + name + '.json'))
        english, russian = data('voices'), data('voices_ru')
        fields = data('press')['mi_modules']
    assert len(english) == len(russian) == programs['mission_string_count'] == 468
    assert len(code.split('const ORDERS := {')[1].split('\n}')[0].strip().split('"voice":')) == 11
    report = {'source': commit, 'dos_exe_sha256': programs['source_executable_sha256'],
              'mission_region_sha256': hashlib.sha256(raw).hexdigest(),
              'basis': 'Field operands, game text and values. No complete DOS VM execution.',
              'payments': {}, 'relative_dates': [], 'mobile_balance': {'tj': 12000}}
    for key, (field, pos) in LITERALS.items():
        name, = [name for name, value in fields.items() if value == field]
        assert raw[pos:pos+12] == bytes([2, field, 0, 0, 0, 36, 2, 0xe5, 0xa8, 0, 0, 2])
        amount = int.from_bytes(raw[pos+12:pos+16], 'little')
        assert f'"amount":{amount}, "cash":{field},' in code.split(f'"{key}": ', 1)[1].splitlines()[0]
        report['payments'][key] = {'field': field, 'name': name, 'offset': pos, 'literal': amount}
    for pos, days in DIFFERENCES.items():
        assert raw[pos + 5:pos + 12] == bytes([36, 2, 0xdd, 0xa8, 0, 0, 54])
        assert raw[pos+12:pos+14] == bytes([13 if days > 0 else 14, 4])
        assert raw[pos+18] == 2 and int.from_bytes(raw[pos+19:pos+23], 'little') == abs(days) * 86400
        report['relative_dates'].append({'offset':pos, 'field':raw[pos+1], 'base_register':raw[pos+14], 'days':days})
    ids = set(map(int, re.findall(r'"voice":(\d+)',code.split('const LETTERS')[0])))
    letters = code.split('const LETTERS := {')[1].split('\n}')[0]
    ids.update(map(int, re.findall(r'":(\d+)',letters)))
    ids.update(range(458, 464))
    assert all(english[str(i)] and russian[str(i)] for i in ids)
    report['referenced_message_ids'] = sorted(ids)
    assert '"amount":12000, "cash":55' in code and raw[0xc190:0xc196] == bytes([2,55,0,0,0,21])
    return report


if __name__ == '__main__':
    print(json.dumps(check(Path(sys.argv[1])), indent=2))
