"""Rebuild the mobile sector index from the extracted FFE 1.02 numeric tables.

Run from the repository root with Python 3 and NumPy. No original executable or
per-star catalogue is needed by the game. The prefix table counts only streamed
slots. The 1,024 pre-existing campaign systems occupy their own fixed locations.
"""
from collections import Counter
import hashlib
import json
from pathlib import Path
import struct
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
AUDIT = ROOT / 'validation/elite-0.149.0'
TARGET = ROOT / 'orbit-relay/data/galaxy/sector_index.bin'
SIZE = 8192
OFFSET = (5912, 5413)  # Sol is in (0,-1) in the flight catalogue
CORE = (4096, 4096)
SIDE = 20
DOS_SHA = '7fbe29040e6d0e69d175feb549cefe8fe3cf114e1867755cfee5c8b9cf71193d'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def original():
    raw = json.loads((ROOT / 'data/ffe_galaxy.json').read_text())
    tables = {int(k): bytes.fromhex(v) for k, v in raw['tables_hex'].items()}
    grid = b''.join(tables[i] for i in range(6806, 6812))
    rates = np.frombuffer(tables[6805], dtype='<u4')[:128]
    samples = np.frombuffer(grid, dtype='u1').astype(np.int32)
    field = np.zeros((SIZE, SIZE), dtype=np.uint8)
    x = np.arange(SIZE, dtype=np.int32)
    u = x & 63
    for y in range(SIZE):
        v = y & 63
        tile = (y >> 6) * 128 + (x >> 6)
        a, b, c, d = (samples[tile + i] for i in (0, 1, 128, 129))
        value = (a << 8) + 4 * ((b-a)*u + (c-a)*v) + (((d-b-c+a)*u*v) >> 4)
        sample = (((u*512+value) ^ (u*v*8)) >> 5) & 127
        field[y] = np.minimum(62, (value.astype(np.uint32) * rates[sample]) >> 26)
    starts = np.frombuffer(tables[6800] + tables[6801], dtype='<u4')
    special = {0: 0}
    for i, (sx, sy) in enumerate(np.frombuffer(tables[6799], dtype='<u2').reshape(-1, 2).tolist()):
        special[sx + sy*SIZE] = int(starts[i+1]-starts[i])
    for key, count in special.items():
        field.flat[key] = count
    assert digest(field) == DOS_SHA
    vectors = np.frombuffer(tables[6793]+tables[6794], dtype='i1').reshape(-1,6)
    # Keep only signed Q16 position components for the fixed 117 entries.
    fixed = b''
    for i, (sx, sy) in enumerate(np.frombuffer(tables[6799], dtype='<u2').reshape(-1, 2).tolist()):
        part = vectors[starts[i]:starts[i+1], [4,3,2]]
        fixed += struct.pack('<IB', sx + sy*SIZE, len(part)) + part.tobytes()
    return field, grid, rates, special, fixed


def stable_ordinal(x, y):
    dx, dy = x-128, y+48
    a, b = max(dx, -dx-1), max(dy, -dy-1)
    ring = max(a, b)
    rank = ring**2 + (b if a == ring else ring+1+a)
    return 56*rank + 14*((dx < 0)+2*(dy < 0))


def main():
    source, grid, rates, special, fixed = original()
    authored = Counter((x+OFFSET[0]) + (y+OFFSET[1])*SIZE for x,y in
                       (map(int, s.split()) for s in (AUDIT/'fixed-sectors.txt').read_text().splitlines()))
    assert sum(authored.values()) == 1024
    local = {x + OFFSET[0] + (y + OFFSET[1])*SIZE: stable_ordinal(x, y)
             for y in range(-SIDE, SIDE+1) for x in range(-SIDE, SIDE+1)}
    # Swap counts instead of adding stars. The full histogram, number of
    # empty cells and total number of addresses are exact invariants.
    field = source.copy()
    occupied = set(authored) | set(local) | set(special) | {CORE[0] + CORE[1]*SIZE}
    swaps = 0
    candidate = 0x31AF93
    for key in sorted(set(authored) | set(local)):
        minimum = authored[key] + (14 if key in local else 1)
        if int(field.flat[key]) == minimum or (key not in local and field.flat[key] >= minimum):
            continue
        for _ in range(SIZE*SIZE):
            candidate = (candidate + 0x157A791) % (SIZE*SIZE)
            if candidate not in occupied and field.flat[candidate] == minimum:
                break
        else:
            raise ValueError(f'No donor for {minimum}')
        field.flat[key], field.flat[candidate] = field.flat[candidate], field.flat[key]
        occupied.add(candidate)
        swaps += 1
    hist = np.bincount(field.ravel(), minlength=63)
    assert np.array_equal(hist, np.bincount(source.ravel(), minlength=63))
    # 16x16 mean in quarter units, preserving any nonzero patch.
    sums = field.reshape(512, 16, 512, 16).sum(axis=(1,3), dtype=np.uint32)
    image = np.maximum(sums > 0, (sums + 32)//64).astype(np.uint8)
    streamed = field.copy()
    for key, reserved in authored.items():
        streamed.flat[key] -= reserved
    blocks = streamed.reshape(-1, 64).sum(axis=1, dtype=np.uint32)
    starts = np.empty(blocks.size+1, dtype='<u4')
    starts[0] = 0
    np.cumsum(blocks, out=starts[1:])
    assert starts[-1] == 513932452
    changes = {int(k): int(streamed.flat[k]) for k in np.flatnonzero(streamed != source)}
    exceptions = special | changes
    # A self-inverse permutation preserves every campaign address in the
    # 41x41 launch area and ordinal zero for the central navigation anchor.
    pairs = []
    for key, saved in [*local.items(), (CORE[0] + CORE[1]*SIZE, 0)]:
        base = int(starts[key // 64]) + int(streamed.ravel()[key&~63:key].sum())
        length = 14 if key in local else 1
        assert length <= streamed.flat[key]
        pairs.extend([(saved, base, length), (base, saved, length)])
    pairs.sort()
    assert all(a+n <= b for (a, _, n),(b, _, _) in zip(pairs, pairs[1:]))
    inverse = set(pairs)
    assert all(b+n <= starts[-1] and (b,a,n) in inverse for a,b,n in pairs)
    header = struct.pack('<4sIII', b'EG01', len(grid), len(exceptions), len(pairs))
    blob = b''.join((header, grid, rates.tobytes(), image.tobytes(), starts.tobytes(),
                     b''.join(struct.pack('<IB', k, n) for k,n in sorted(exceptions.items())),
                     b''.join(struct.pack('<IIB', a,b,n) for a,b,n in pairs), fixed))
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_bytes(blob)
    report = dict(systems=int(field.sum()), streamed=int(starts[-1]), empty=int(hist[0]),
                  occupied=SIZE**2-int(hist[0]), sectors=SIZE**2, histogram=hist.tolist(),
                  fixed_systems=sum(authored.values()), original_counts_sha256=digest(source),
                  campaign_counts_sha256=digest(field), streamed_counts_sha256=digest(streamed),
                  swapped_pairs=swaps, changed_counts=int(np.count_nonzero(field != source)),
                  index_bytes=len(blob), sha256=digest(blob), local_fixed_slots=14*len(local))
    (AUDIT/'density.json').write_text(json.dumps(report,indent=2)+'\n')
    print({k:v for k,v in report.items() if k != 'histogram'})


if __name__ == '__main__':
    main()
