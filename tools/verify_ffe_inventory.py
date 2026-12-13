#!/usr/bin/env python3
"""Read-only checks on an owner-supplied DOS 1.02 tree and existing reference tables.

Usage: python3 tools/verify_ffe_inventory.py path/to/archive.rar extracted-parent
The second argument must contain FIRSTENC/. No DOS executable is run.
"""
import argparse
import csv
import hashlib
import json
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]
REFERENCE = ROOT / 'validation/parity-audit-2026-11-07/resource-inventory.json'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def check(ok, label):
    if not ok:
        raise ValueError(f'Unexpected DOS data: {label}')


def records(name):
    with (ROOT / 'data' / name).open(encoding='utf-8', newline='') as stream:
        return list(csv.DictReader(stream))


def name_at(exe, offset):
    return exe[int(offset, 16):].split(b'\0', 1)[0].decode('cp437')


def verify(archive, extracted):
    inventory = json.loads(REFERENCE.read_text())['archive']
    check(sha(archive.read_bytes()) == inventory['sha256'], 'archive SHA-256')
    actual = {p.relative_to(extracted).as_posix() for p in extracted.rglob('*')}
    check(actual == {e['path'] for e in inventory['entries']}, 'paths')
    count, size = 0, 0
    for entry in inventory['entries']:
        path = extracted / entry['path']
        check(not path.is_symlink() and path.is_dir() == (entry['type'] == 'directory'), entry['path'])
        if path.is_dir():
            continue
        data = path.read_bytes()
        check((len(data), f'{zlib.crc32(data):08X}', sha(data)) ==
              (entry['size_bytes'], entry['crc32'], entry['sha256']), entry['path'])
        count += 1
        size += len(data)

    exe = (extracted / 'FIRSTENC/FIRSTENC.EXE').read_bytes()
    check(b'English Release 1.02 - 21/04/95' in exe, 'DOS release')
    check(exe[0x1C464:0x1C467] == b'\x83\xfb\x21', 'F622 market bound')
    prices = [struct.unpack_from('<iiii', exe, 0xC7AB8 + 16 * i) for i in range(33)]
    check([i for i, row in enumerate(prices) if row[0] < 0] == [29, 30], 'negative tariffs')
    registry = json.loads((ROOT / 'data/ffe_ship_registry.json').read_text())
    check(sha(exe) == registry['source_sha256'], 'registry executable')
    for ship in registry['ships']:
        start = int(ship['spec_offset'], 16)
        check(sha(exe[start:start + 24]) == ship['spec_sha256'], ship['index'])
        check(name_at(exe, ship['name_offset']) == ship['name_en'], ship['index'])
    stock = set()
    for pool in registry['selection_pools']:
        start = int(pool['offset'], 16)
        entries = pool['entries']
        raw = exe[start:start + len(entries) * 4]
        check(sha(raw) == pool['bytes_sha256'] and
              list(struct.unpack(f'<{len(entries)}I', raw)) == entries, pool['index'])
        # Regular shipyard pool selection documented in docs/FFE_DOS_SHIPYARDS_RU.md.
        if pool['index'] in (*range(8), 13):
            stock.update(entries)
    check(stock == {int(s['model_id']) for s in records('ffe_dos_shipyard_catalog.csv')}, 'shipyard union')

    equipment = records('ffe_dos_equipment_catalog.csv')
    for item in equipment:
        start = int(item['record_file_offset'], 16)
        check(start == 0xC1674 + int(item['equipment_id']) * 22, item['equipment_id'])
        keys = ('base_buy_raw', 'base_sell_raw', 'mass_tonnes', 'minimum_tech_raw', 'price_modifier_route_raw')
        check(struct.unpack_from('<III7xBH', exe, start) == tuple(int(item[k]) for k in keys), item['equipment_id'])
        check(name_at(exe, item['name_file_offset']) == item['original_name'], item['equipment_id'])

    boundaries = struct.unpack_from('<672I', exe, 0x86740 - 671 * 4)
    check(boundaries[0] == 1 and boundaries[-1] == (extracted / 'FIRSTENC/MISSION.DAT').stat().st_size
          and all(a < b for a, b in zip(boundaries, boundaries[1:])), 'journal boundaries')
    return dict(archive_sha256=inventory['sha256'], executable_sha256=sha(exe),
                matches=count, directories=len(actual) - count, total_bytes=size,
                ship_specs=len(registry['ships']), ship_pools=len(registry['selection_pools']),
                regular_shipyard_models=len(stock), market_rows=len(prices), equipment_records=len(equipment),
                previously_classified_as_stock=sum(int(e['appears_in_stock_menu']) for e in equipment),
                journal_ranges=len(boundaries) - 1, journal_end=boundaries[-1])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('extracted', type=Path)
    args = parser.parse_args()
    print(json.dumps(verify(args.archive, args.extracted), indent=2))
