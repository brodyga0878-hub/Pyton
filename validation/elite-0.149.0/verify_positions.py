#!/usr/bin/env python3
"""Compare the game sector API with stored native F841/F856/F830 observations.

Run from anywhere with Python 3 and Godot 4.6. Redirect stdout to positions.json.
Only the list of addresses is passed to the temporary Godot project.
"""
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / 'orbit-relay'
FIXTURES = ROOT / 'tests/fixtures'
ORIGIN = (5912, 5413)
RUNNER = '''extends SceneTree
const Sectors := preload("res://scripts/sector_density.gd")
const Names := preload("res://scripts/sector_names.gd")

func _initialize() -> void:
	var requests: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://requests.json"))
	var counts := []
	var positions := []
	var names := []
	for sector: Array in requests.sectors:
		counts.append(Sectors.original_count(Vector2i(sector[0], sector[1])))
	for address: Array in requests.addresses:
		var point := Sectors.position_at(Vector2i(address[0], address[1]), int(address[2]))
		positions.append([point.x, point.y, point.z])
	for raw in requests.ids:
		var id := int(raw)
		names.append(Names.original(id & 8191, (id >> 13) & 8191, id >> 26))
	var report := {"counts": counts, "positions": positions, "names": names}
	var output := FileAccess.open("res://result.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(report, "", true, true))
	output.close()
	quit()
'''


def observe(request):
    with tempfile.TemporaryDirectory(prefix='elite-positions-') as name:
        work = Path(name)
        (work/'project.godot').write_text('config_version=5\n')
        (work/'scripts').mkdir()
        for filename in ['sector_density.gd', 'sector_names.gd']:
            shutil.copyfile(GAME/'scripts'/filename, work/'scripts'/filename)
        shutil.copytree(GAME/'data/galaxy', work/'data/galaxy')
        (work/'requests.json').write_text(json.dumps(request))
        (work/'observe.gd').write_text(RUNNER)
        run = subprocess.run(['godot', '--headless', '--path', str(work), '--script', 'res://observe.gd'],
                             cwd=work, env=dict(os.environ, XDG_DATA_HOME=name, XDG_CACHE_HOME=name,
                                                XDG_CONFIG_HOME=name), text=True, capture_output=True, timeout=60)
        if run.returncode or 'ERROR:' in run.stderr:
            raise RuntimeError(run.stdout + run.stderr)
        index = work / 'data/galaxy/sector_index.bin'
        return (json.loads((work/'result.json').read_text()), run.stdout.splitlines()[0],
                hashlib.sha256(index.read_bytes()).hexdigest())


def main():
    files = [FIXTURES / f'source_{module}_native.json' for module in ('galaxy', 'system_definition')]
    galaxy, definitions = [json.loads(path.read_bytes()) for path in files]
    sectors, counts, addresses, positions = [], [], [], []
    for case in galaxy['cases']:
        sector = (case['x'] - ORIGIN[0], case['y'] - ORIGIN[1])
        sectors.append(sector)
        counts.append(case['expected']['count'])
        for slot, star in enumerate(case['expected']['stars']):
            addresses.append((*sector, slot))
            # Q16 is measured in sectors of 8 ly. Convert in Python with no rounding.
            positions.append([q / 8192 - offset * 8 for q, offset in zip(star['position_q16'], (*ORIGIN, 0), strict=True)])
    ids = [row['id'] for row in definitions['cases']]
    names = [bytes.fromhex(row['name_hex']).removesuffix(b'\0').decode('ascii') if row['return_s32'] == 0 else ''
             for row in definitions['cases']]
    if (len(sectors), len(positions), len(names)) != (504, 4243, 4234) or galaxy['source_sha256'] != definitions['source_sha256']:
        raise ValueError('Native fixture version or length changed')
    # Slot requests run in descending order so they cannot depend on a preceding RNG call.
    actual, engine, index_hash = observe(dict(sectors=sectors, addresses=addresses[::-1], ids=ids))
    actual['positions'].reverse()
    failures, examples = Counter(), []
    for key, queries, expected in [('counts', sectors, counts), ('positions', addresses, positions), ('names', ids, names)]:
        failures[key] = 0
        for query, want, got in zip(queries, expected, actual[key], strict=True):
            if want != got:
                failures[key] += 1
                if len(examples) < 8:
                    examples.append(dict(test=key, address=query, expected=want, observed=got))
    result = {
        'scope': 'Original sector API. Counts, F856 coordinates from F841/F861 slots in reverse order, F830 names.',
        'engine': engine, 'source_sha256': galaxy['source_sha256'], 'sector_index_sha256': index_hash,
        'fixture_sha256': {path.name: hashlib.sha256(path.read_bytes()).hexdigest() for path in files},
        'sector_offset': ORIGIN, 'coordinate_tolerance_ly': 0, 'sectors': len(sectors),
        'distinct_sectors': len(set(sectors)), 'sector_groups': Counter(row['group'] for row in galaxy['cases']),
        'positions': len(positions), 'distinct_positions_by_id': len(set(addresses)),
        'valid_names': len(names) - names.count(''), 'invalid_ids': names.count(''),
        'mismatches': failures, 'examples': examples,
    }
    print(json.dumps(result, indent=2))
    raise SystemExit(int(any(failures.values())))


if __name__ == '__main__':
    main()
