"""Build the EL01 inter-component routes for the indexed campaign.

Run with Python 3, NumPy and SciPy. --check compares the committed artifacts
without changing them. Inputs are the sector index, numerical FFE tables and
the reference counts/position hashes from the 0.149.0 APK. No APK, engine,
or game executable is needed here.

Ordinary radio connections have zero *additional* cost. Each paid link joins
the centers of two occupied sectors. These links form a minimum spanning tree
after contracting the ordinary connections. Equal distances are resolved by
ascending unordered pair of packed cell keys. A record is <II origin, target,
in raw DOS coordinates. Each undirected edge contributes both orientations.
"""
import argparse
import json
import struct

import numpy as np
from scipy import ndimage
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components, minimum_spanning_tree
from scipy.spatial import Delaunay, cKDTree

import build_elite_galaxy as index

AUDIT = index.ROOT / 'validation/elite-0.150.0'
TARGET = index.TARGET.with_name('links.bin')
SIZE = index.SIZE
LY = 8
HOME = index.OFFSET[::-1]


def sector_counts():
    """Unpack the streamed field and reinstate the 1,024 authored systems."""
    reference = json.loads((index.AUDIT / 'density.json').read_text())
    blob = index.TARGET.read_bytes()
    if index.digest(blob) != reference['sha256']:
        raise ValueError('Index changed. Recheck the radio network before building links.')
    magic, grid, exceptions, _ = struct.unpack_from('<4sIII', blob)
    assert magic == b'EG01'
    counts = index.original()[0]
    offset = 16 + grid + 128*4 + 512**2 + (SIZE**2//64 + 1)*4
    changes = np.frombuffer(blob, [('key', '<u4'), ('n', 'u1')], exceptions, offset)
    counts.ravel()[changes['key']] = changes['n']
    assert index.digest(counts) == reference['streamed_counts_sha256']
    for line in (index.AUDIT / 'fixed-sectors.txt').read_text().splitlines():
        x, y = map(int, line.split())
        row, col = y + index.OFFSET[1], x + index.OFFSET[0]
        assert counts[row, col] > 0
        counts[row, col] += 1
    assert index.digest(counts) == reference['campaign_counts_sha256']
    return counts


def boundary_positions(keys, counts):
    """Vector form of SectorDensity F861/F856 on the procedural fringe.

    The published reference verified that the boundary has no handcrafted
    positions, no protected local positions and no HYG stars. Check the
    byte-for-byte result against that actual Godot export in radio_components.
    """
    x, y = (keys % SIZE).astype('u4'), (keys // SIZE).astype('u4')
    first = (x << 16) | y
    second = x | (y << 16)
    center_x = (x.astype('i4') - index.OFFSET[0])*LY + 4
    center_y = (y.astype('i4') - index.OFFSET[1])*LY + 4
    starts = counts.cumsum(dtype=int) - counts
    positions = np.zeros((counts.sum(), 3), dtype='<f4')
    positions[starts, 0] = center_x
    positions[starts, 1] = center_y
    for slot in range(-3, int(counts.max())):
        total = first + second
        first = ((first << 3) | (first >> 29)) + total
        second = (total << 5) | (total >> 27)
        if slot <= 0:  # three warmups and the sector's navigation anchor
            continue
        take = counts > slot
        rows = starts[take] + slot
        random = first[take]
        dx = (random >> 1).astype('i1') >> 1
        dy = (random >> 8).astype('i1') >> 1
        dz = (random >> 16).astype('i1').astype('i4')
        positions[rows, 0] = center_x[take] + dx/16
        positions[rows, 1] = center_y[take] + dy/16
        positions[rows, 2] = (dz*512 - 511*(dz > 0))/8192
    return positions


def radio_components(field):
    """Reconstruct the validated ordinary 10.5 ly graph using only the fringe."""
    old = json.loads((index.AUDIT / 'connectivity.json').read_text())
    radio = old['radio']
    assert radio['radius'] == 10.5
    # All stars can see their local anchor. Cardinal neighbors see each
    # other at 8 ly. The axial component of the start is already connected.
    axial, count = ndimage.label(field)
    assert count == old['axial_components']
    exterior = (axial != 0) & (axial != axial[HOME])
    # Offsets beyond two sectors or (2,2) cannot have a 10.5 ly neighbor.
    stencil = np.ones((5, 5), dtype=bool)
    stencil[::4, ::4] = False
    keys = np.flatnonzero(ndimage.binary_dilation(exterior, stencil) & (axial != 0))
    counts = field.ravel()[keys]
    tags = np.repeat(axial.ravel()[keys], counts)
    points = boundary_positions(keys, counts)
    if index.digest(points) != radio['hash']:
        raise ValueError('Boundary positions differ from the APK reference.')
    pairs = cKDTree(points).query_pairs(10.5001, output_type='ndarray')
    pairs = pairs[tags[pairs[:, 0]] != tags[pairs[:, 1]]]
    dx, dy, dz = (points[pairs[:, 0]] - points[pairs[:, 1]]).T
    exact = pairs[dx*dx + dy*dy + dz*dz <= radio['radius']**2]
    assert len(exact) == radio['cross_component_star_pairs']
    graph = coo_matrix((np.ones(len(exact), dtype=bool), tuple(tags[exact].T)),
                       shape=(count+1, count+1))
    groups, find = connected_components(graph, directed=False)
    assert find[0] == 0 and groups-1 == radio['radio_components']
    labels = find[axial]
    assert int(field[labels == labels[HOME]].sum()) == radio['systems_in_sectors']
    return labels


def candidate_edges(labels):
    """Sufficient Euclidean edges without a complete 43 million node graph.

    A link between two non-home cells absent from their Delaunay triangulation
    cannot be needed. Unless the closed disk with that link as diameter is
    empty, another cell gives two strictly shorter edges. This argument also
    holds when some cells are already connected at zero cost. For each cell
    outside home only its nearest home cell can be needed, and that cell is
    on the axial boundary of home. Preserve the smallest key among ties.
    """
    inside = labels == labels[HOME]
    exterior = np.flatnonzero((labels != 0) & ~inside)
    boundary = np.flatnonzero(inside & ~ndimage.binary_erosion(inside))
    xy = np.column_stack(np.divmod(exterior, SIZE))
    nearest = cKDTree(np.column_stack(np.divmod(boundary, SIZE)))
    radii, _ = nearest.query(xy)
    ties = nearest.query_ball_point(xy, radii + 1e-8, return_sorted=True)
    home_keys = boundary[np.fromiter((group[0] for group in ties), int, count=len(xy))]
    del ties, nearest
    triangles = Delaunay(xy)
    if len(triangles.coplanar):
        raise ValueError('Triangulation omitted at least one exterior site.')
    starts, right = triangles.vertex_neighbor_vertices
    left = np.repeat(np.arange(len(exterior)), np.diff(starts))
    take = left < right
    return np.column_stack((np.concatenate((exterior, exterior[left[take]])),
                            np.concatenate((home_keys, exterior[right[take]]))))


def lengths_squared(edges):
    y, x = np.divmod(edges, SIZE)
    return (x[:, 0] - x[:, 1])**2 + (y[:, 0] - y[:, 1])**2


def spanning_forest(labels, candidates):
    """Kruskal order on contracted cells. Use unique ranks to break ties."""
    cells = np.sort(candidates, axis=1)
    ends = np.sort(labels.ravel()[cells], axis=1)
    assert ends.min() > 0
    cross = ends[:, 0] != ends[:, 1]
    cells, ends = cells[cross], ends[cross]
    order = np.lexsort((cells[:, 1], cells[:, 0], lengths_squared(cells)))
    a, b = ends[order].T
    size = int(labels.max()) + 1
    # Sparse conversion adds duplicate weights, so first keep only the best
    # edge between each pair of ordinary components.
    ranks = np.unique(a.astype(np.int64)*size + b, return_index=True)[1]
    graph = coo_matrix((ranks+1, (a[ranks], b[ranks])), shape=(size, size))
    tree = minimum_spanning_tree(graph)
    _, merged = connected_components(tree, directed=False)
    edges = cells[order[tree.data.astype(int)-1]]
    return edges, merged


def encode(edges):
    directed = np.vstack((edges, edges[:, ::-1])).astype('<u4')
    directed = directed[np.lexsort((directed[:, 1], directed[:, 0]))]
    return struct.pack('<4sI', b'EL01', len(directed)) + directed.tobytes()


def game_coordinates(key):
    y, x = divmod(int(key), SIZE)
    return [x-index.OFFSET[0], y-index.OFFSET[1]]


def audit(field, labels, blob):
    """Validate the serialized table, independently of the tree arrays."""
    magic, size = struct.unpack_from('<4sI', blob)
    groups = int(labels.max())
    assert magic == b'EL01' and len(blob) == 8 + size*8 and size == 2*(groups-1)
    records = np.frombuffer(blob, dtype='<u4', offset=8).reshape(-1, 2).astype(np.int64)
    keys = records[:, 0]*SIZE**2 + records[:, 1]
    assert (np.diff(keys) > 0).all() and (records < SIZE**2).all()
    edges = records[records[:, 0] < records[:, 1]]
    assert encode(edges) == blob
    a, b = labels.ravel()[edges].T
    assert (a != b).all() and min(a.min(), b.min()) > 0
    graph = coo_matrix((np.ones(len(a), dtype=bool), (a-1, b-1)), shape=(groups, groups))
    remaining = connected_components(graph, directed=False, return_labels=False)
    assert remaining == 1
    cells, degree = np.unique(records[:, 0], return_counts=True)
    d2 = lengths_squared(edges)
    lengths = np.sqrt(d2)*LY
    first = labels == labels[HOME]
    return dict(
        scope='Campaign sector centers and ordinary 10.5 ly radio components. Geometric connectivity only. Excludes HYG.',
        format='EL01, little-endian uint32 directed record count then ordered (uint32 source, uint32 target). Key = DOS x + 8192 * DOS y.',
        index_sha256=index.digest(index.TARGET.read_bytes()), bytes=len(blob), sha256=index.digest(blob),
        ordinary_components=groups, linked_components=int(remaining), directed_records=size,
        links=len(edges), occupied_endpoints=len(cells), max_degree=int(degree.max()),
        occupied_sectors=int((field > 0).sum()), reachable_before=int(field[first].sum()),
        reachable_after=int(field.sum()), additional_systems=int(field[~first].sum()),
        distance_min_ly=float(lengths.min()), distance_max_ly=float(lengths.max()),
        degree_histogram={str(int(n)): int(total) for n, total in zip(*np.unique(degree, return_counts=True))},
        distances=[dict(squared_cell_distance=int(n), light_years=float(np.sqrt(n)*LY), links=int(total))
                   for n, total in zip(*np.unique(d2, return_counts=True))],
        over_48_ly=[dict(a=game_coordinates(edges[i, 0]), b=game_coordinates(edges[i, 1]),
                         light_years=float(lengths[i])) for i in np.flatnonzero(lengths > 48)],
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='Verify both files without writing.')
    args = parser.parse_args()
    field = sector_counts()
    labels = radio_components(field)
    edges, merged = spanning_forest(labels, candidate_edges(labels))
    assert np.unique(merged[1:]).size == 1
    blob = encode(edges)
    report = audit(field, labels, blob)
    path = AUDIT / 'links.json'
    if args.check:
        if TARGET.read_bytes() != blob or json.loads(path.read_text()) != report:
            raise ValueError('Committed link data or audit differs from the deterministic build.')
    else:
        AUDIT.mkdir(exist_ok=True, parents=True)
        TARGET.write_bytes(blob)
        path.write_text(json.dumps(report, indent=2)+'\n')
    print(f"{report['links']} links, {report['linked_components']} component, SHA-256 {report['sha256']}")


if __name__ == '__main__':
    main()
