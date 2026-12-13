"""Measure four-neighbor sector connectivity from the signed campaign index.

This counts a guaranteed geometric network of 8 ly axial links only. It does
not simulate fuel harvesting, or exhaust all possible jumps between stars.
"""
import hashlib
import json
from pathlib import Path
import struct
import sys
import subprocess
import tempfile
import zipfile

import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy import ndimage

AUDIT = Path(__file__).resolve().parent
ROOT = AUDIT.parents[1]
sys.path.insert(0, str(ROOT / 'tools'))
import build_elite_galaxy as index


def radio_graph(field, labels, groups, home, pack):
    # All streamed systems can see their own anchor. The maximum possible
    # distance is sqrt(4**2 + 4**2 + 8**2) ly. Cardinal neighbors of occupied
    # cells see each other. Only cross-component links need individual tests.
    row, col = np.where((labels != home) & (labels != 0))
    boundary = np.zeros_like(field, dtype=bool)
    assert 2 <= min(row.min(), col.min()) and max(row.max(), col.max()) < index.SIZE - 2
    for dy in range(-2, 3):
        for dx in range(-2, 3):
            if abs(dx) == abs(dy) == 2:
                continue
            boundary[row + dy, col + dx] = True
    keys = np.flatnonzero(boundary & (labels > 0)).astype('<i4')
    counts = field.ravel()[keys]
    tags = np.repeat(labels.ravel()[keys], counts)
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp)
        keys.tofile(path/'boundary.keys')
        run = subprocess.run(['godot','--headless','--path',tmp,'--main-pack',str(pack.resolve()),
            '--script',str(AUDIT/'boundary_points.gd'),'--',tmp], check=True, text=True, stdout=subprocess.PIPE)
        result = json.loads(run.stdout.splitlines()[-1])
        points = np.fromfile(path/'boundary.xyz', dtype='<f4').reshape(-1,3)
        assert len(points) == len(tags) == result['boundary_points']
        assert result['radius'] == 10.5
    # Use a slightly wider tree query, then the same float32 squared-distance
    # test as SectorCatalog._append_streamed_near.
    pairs = cKDTree(points).query_pairs(10.5001, output_type='ndarray')
    pairs = pairs[tags[pairs[:,0]] != tags[pairs[:,1]]]
    dx,dy,dz = (points[pairs[:,0]]-points[pairs[:,1]]).T
    exact = pairs[(dx*dx + dy*dy + dz*dz) <= 10.5**2]
    a,b = tags[exact].T
    graph = coo_matrix((np.ones(len(a), dtype=bool), (a,b)),shape=(groups+1,groups+1))
    count, connected = connected_components(graph, directed=False)
    selected = connected[labels] == connected[home]
    result.update(radio_components=int(count-1), cross_component_star_pairs=len(exact),
                  sectors=int(selected.sum()), systems_in_sectors=int(field[selected].sum()),
                  outside_sectors=int(np.count_nonzero(field) - selected.sum()),
                  outside_systems=int(field.sum() - field[selected].sum()))
    assert result['systems_in_sectors'] >= 513267466
    return result


def component(field, streamed):
    # Every occupied campaign sector must have an 8 ly navigation anchor.
    open_cells = streamed > 0
    assert np.array_equal(open_cells, field > 0)
    labels, groups = ndimage.label(open_cells, structure=ndimage.generate_binary_structure(2, 1))
    home = int(labels[index.OFFSET[1], index.OFFSET[0]])
    assert home > 0 and labels[index.CORE[1], index.CORE[0]] == home
    selected = labels == home
    sizes = np.bincount(labels.ravel())
    occupied = int(open_cells.sum())
    systems = int(field[selected].sum())
    streamed_count = int(streamed[selected].sum())
    assert sizes[home] == max(sizes[1:]) and systems - streamed_count == 1024
    sizes[0] = sizes[home] = 0
    # For 8 ly cells two stars farther than two cells apart in either axis,
    # or two cells apart on both axes, cannot be within 10.5 ly. Count only
    # sectors with no possible neighbor even under this generous bound.
    row, col = np.where((sizes[labels] == 1) & open_cells)
    candidates = np.zeros(len(row), dtype=bool)
    padded = np.pad(open_cells, 2)
    for dx in range(-2, 3):
        for dy in range(-2, 3):
            if (dx == 0 and dy == 0) or (abs(dx) == abs(dy) == 2):
                continue
            candidates |= padded[row + 2 + dy, col + 2 + dx]
    remote = (row[~candidates], col[~candidates])
    assert not np.any(selected[remote])
    network = {}
    if len(sys.argv) == 2:
        network = radio_graph(field, labels, groups, home, Path(sys.argv[1]))
    return dict(radio=network, axial_components=int(groups), occupied_sectors=occupied, includes_core=True,
                scan_radius_ly=10.5, isolated_sectors_lower_bound=len(remote[0]),
                systems_in_isolated_sectors_lower_bound=int(field[remote].sum()),
                sectors_in_home_component=int(selected.sum()), systems_in_those_sectors=systems,
                streamed_in_those_sectors=streamed_count,
                outside_sectors=occupied-int(selected.sum()), outside_systems=int(field.sum())-systems,
                largest_other_component_sectors=int(sizes.max()), one_sector_components=int((sizes == 1).sum()))


def main():
    apk = ROOT/'deliverables/elite-0.149.0/Elite-0.149.0-arm64.apk'
    with zipfile.ZipFile(apk) as package:
        blob = package.read('assets/data/galaxy/sector_index.bin')
    digest = json.loads((AUDIT/'density.json').read_text())
    assert hashlib.sha256(blob).hexdigest() == digest['sha256']
    magic, grid, corrections, pairs = struct.unpack_from('<4sIII', blob)
    assert magic == b'EG01' and pairs == 3364
    streamed, _, _, _, _ = index.original()
    cursor = 16 + grid + 128*4 + 512**2 + (1048576+1)*4
    for _ in range(corrections):
        key, count = struct.unpack_from('<IB', blob, cursor)
        streamed.flat[key] = count
        cursor += 5
    assert index.digest(streamed) == digest['streamed_counts_sha256']
    field = streamed.copy()
    for line in (AUDIT/'fixed-sectors.txt').read_text().splitlines():
        x, y = map(int, line.split())
        field[y+index.OFFSET[1], x+index.OFFSET[0]] += 1
    assert index.digest(field) == digest['campaign_counts_sha256']
    result = dict(apk_sha256=hashlib.sha256(apk.read_bytes()).hexdigest(),
                  campaign_sha256=index.digest(field), step_light_years=8,
                  scope='Campaign axial network and optional 10.5 ly geometric test with Godot boundary points. No HYG or fuel and flight simulation.',
                  **component(field, streamed))
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
