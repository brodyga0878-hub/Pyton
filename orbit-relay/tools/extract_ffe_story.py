#!/usr/bin/env python3
"""Read the player's FIRSTENC.EXE and MISSION.DAT. No executable is run.

Extract record boundaries (D2292/3), character packing (F78), author lines,
the two different F86/88 publication tables (D2280) and mission string IDs
(D1699). The story transitions and Russian adaptation live separately.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct

EXE = 'd919566140abfc298bc9929bc9141d92526586821f017be1336253a04bca1e72'
DAT = '3cf36755c7420f12281ca8a55f11dbc9787bacaeef49edc4584338f77dc94afc'
DELTA = 0x416400
JOURNAL = 0x8519C
OFFSETS = 0x85CC4
NAMES = 0x77E9C
STRINGS = 0x780BC
STRING_COUNT = 468
ROOT = Path(__file__).resolve().parents[1] / 'data' / 'ffe_story'


def checked(filename, digest):
    data = filename.read_bytes()
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f'Unsupported game edition: {filename.name}')
    return data


def string_table(exe):
    addresses = struct.unpack_from(f'<{STRING_COUNT}I', exe, STRINGS)
    entries = {}
    for i in range(STRING_COUNT):
        start = addresses[i] - DELTA
        assert 0x7908C <= start < 0x84616
        raw = exe[start:exe.index(0, start)]
        # 0xff introduces a command and a one-byte field number. Do not
        # treat control 0x0d within a field number as a paragraph break.
        commands = {0x30: 'Vn', 0x92: 'Vs', 0x85: 'Vt'}
        def field(match):
            op, slot = match[1]
            return f'[{commands[op]}L{slot}'.encode('ascii')
        raw = re.sub(rb'\xff(..)', field, raw, flags=re.DOTALL)
        assert not any(c < 32 and c != 13 for c in raw)
        entries[i] = raw.decode('cp437').replace('\r', '\n').strip()
    return entries


def names(exe):
    modules = {}
    for address, module in struct.iter_unpack('<II', exe[NAMES:STRINGS]):
        offset = address - DELTA
        assert 0x78DC0 <= offset < 0x7908C
        key = exe[offset:exe.index(0, offset)].decode('ascii').lower()
        assert key not in modules and module < 105
        modules[key] = module
    assert len(modules) == 68
    return modules


def audit(exe, archive, voices, metadata):
    """Compare native tables to the prior recovery and count Android guards."""
    graph = json.loads(metadata.read_text(encoding="utf-8"))
    assert graph['source_executable_sha256'] == EXE
    for region in graph['regions'].values():
        start = region['original_va_u32'] - DELTA
        assert exe[start:start+region['bytes']] == bytes.fromhex(region['hex'])
    assert len(graph['modules']) == 105 and len(graph['blocks']) == 337
    assert len(graph['mission_strings']) == len(voices)
    clauses = sum(len(row['clause_offsets_u32']) for row in graph['blocks'].values())
    print('DOS regions: 8 identical, modules: 105, blocks: 337, clauses:', clauses)
    for row in graph['names']:
        offset = row['offset_u32']
        name_data = bytes.fromhex(graph['regions']['names']['hex'])
        key = name_data[offset:name_data.index(0, offset)].decode('ascii').lower()
        assert archive['mi_modules'][key] == row['module_index_u32']
    body = json.dumps(archive['articles']) + json.dumps(voices)
    keys = set(re.findall(r'\[Mi[LR]\d?\(([^()]*)\)', body, re.I))
    missing = {key.lower() for key in keys} - archive['mi_modules'].keys()
    assert missing == {'name', 'til ship type', 'pn or npc', 'thr play id'}
    print('Mi markers without literal key matches:', ', '.join(sorted(missing)))
    for path in sorted((ROOT.parent / 'operations').glob('*.json')):
        task = json.loads(path.read_text(encoding="utf-8"))
        nodes = task['nodes']
        actions = [a for n in nodes.values() for a in n.get('actions', [])]
        for action in actions:
            assert action['next'] in nodes
        guards = set(g for a in actions for g in a.get('when', []))
        print(task['id'], task['limit'], len(nodes), len(actions), ','.join(sorted(guards)))


def unpack(block):
    # Every big-endian word contains four 7-bit letters and a nibble of
    # their top bits. Reset word alignment at each directory entry.
    return bytes(((word >> (j * 7)) & 127) | ((word >> (28 + j) & 1) << 7)
                 for word, in struct.iter_unpack('>I', block) for j in (3, 2, 1, 0))


def press(exe, dat):
    offsets = struct.unpack_from('<672I', exe, OFFSETS)
    assert offsets[0] == 1 and offsets[-1] == len(dat)
    texts = {}
    padding = []
    for i, (start, end) in enumerate(zip(offsets, offsets[1:])):
        block = dat[start:end]
        if len(block) == 1:
            padding.append(i)
            continue
        data = unpack(block).split(b'\0', 1)[0].decode('latin1')
        author, title, *paragraphs = data.replace('\x0e', '…').replace('\xd5', "'").split('\n')
        if not title.strip():
            assert i == 540 and not paragraphs
            continue
        # The DOS font replaces '&' with '+'. Unicode labels can render it.
        texts[i] = [author.strip(), title.strip(), '\n'.join(paragraphs).strip()]
    assert len(padding) == 14 and len(texts) == 656
    columns = [[] for _ in range(5)]
    for i in range(170):
        kind, payload, arg, weight = struct.unpack_from('<4I', exe, JOURNAL + i * 16)
        if kind == 0:
            articles = struct.unpack_from(f'<{arg * 5}i', exe, payload - DELTA)
            for cell, article in enumerate(articles):
                if article != -1:
                    columns[cell % 5].append(article)
        elif kind == 1:
            columns[arg].append(payload)
        else:
            raise ValueError('Unknown journal table tag')
    related = set().union(*columns)
    assert len(related) == 352 and related.issubset(texts)
    # Keep one article in both columns if the game lists it in both.
    return dict(exe_sha256=EXE, dat_sha256=DAT, directory_count=len(offsets)-1, padding=padding,
                author_only=540, mi_modules=names(exe), feeds=columns, archive=sorted(set(texts)-related), articles=texts)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='FIRSTENC directory')
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--audit', type=Path, help='Recovered ffe_mission_programs.json')
    args = parser.parse_args()
    exe = checked(args.source / 'FIRSTENC.EXE', EXE)
    dat = checked(args.source / 'MISSION.DAT', DAT)
    ROOT.mkdir(parents=True, exist_ok=True)
    archive = press(exe, dat)
    voices = string_table(exe)
    if args.audit:
        audit(exe, archive, voices, args.audit)
    for name, result in [('press', archive), ('voices', voices)]:
        dest = ROOT / (name + '.json')
        text = json.dumps(result, indent=1, ensure_ascii=False) + '\n'
        if args.check:
            if text.encode() != dest.read_bytes():
                raise SystemExit(f'Source mismatch in {dest.name}')
        else:
            dest.write_bytes(text.encode())
        print(dest.name, len(text.encode()), 'bytes', hashlib.sha256(text.encode()).hexdigest())


if __name__ == '__main__':
    main()
