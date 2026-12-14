"""Cross-check EL01 optimality by exhaustive short links and a complete quotient.

Recompute the radio groups from the pinned 0.149.0 data. This verifier never
uses Delaunay triangulation or SciPy's MST algorithm. It runs Kruskal on every
possible inter-group edge up to six cells, then checks every remaining pair
of clusters using its shortest center-to-center link. No files are modified.

Run from the root with PYTHONDONTWRITEBYTECODE=1 python3 validation/elite-0.150.0/verify_links.py
"""
from collections import defaultdict
import json
from pathlib import Path
import sys

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'tools'))
import build_galaxy_links as links

SIDE = links.SIZE
LIMIT = 6


class Forest:
    def __init__(self, labels):
        self.labels = labels.ravel()
        self.parent = list(range(int(labels.max()) + 1))
        self.edges = []

    def find(self, site):
        while self.parent[site] != site:
            self.parent[site] = self.parent[self.parent[site]]
            site = self.parent[site]
        return site

    def add(self, a, b):
        left = self.find(self.labels[a])
        right = self.find(self.labels[b])
        if left != right:
            self.parent[right] = left
            self.edges.append((min(a, b), max(a, b)))

    def groups(self):
        return np.fromiter((self.find(i) for i in range(len(self.parent))), dtype=np.int32)


def local_forest(labels, forest):
    steps = defaultdict(list)
    for y in range(-LIMIT, LIMIT + 1):
        for x in range(-LIMIT, LIMIT + 1):
            d2 = x*x + y*y
            if 1 < d2 <= LIMIT**2:
                steps[d2].append(y*SIDE + x)
    home = labels[links.HOME]
    sites = np.flatnonzero((labels != home) & (labels != 0))
    y, x = np.divmod(sites, SIDE)
    assert min(y.min(), x.min()) >= LIMIT and max(y.max(), x.max()) + LIMIT < SIDE
    tested = 0
    for d2 in sorted(steps):
        groups = forest.groups()
        # At least one endpoint must lie outside the current home component.
        sites = sites[groups[forest.labels[sites]] != groups[home]]
        tags = groups[forest.labels[sites]]
        pairs = []
        for offset in steps[d2]:
            other = sites + offset
            other_tags = groups[forest.labels[other]]
            choose = ((other_tags != 0) & (other_tags != tags)
                      & ((sites < other) | (other_tags == groups[home])))
            if choose.any():
                pairs.append(np.column_stack((sites[choose], other[choose])))
        if pairs:
            candidates = np.sort(np.vstack(pairs), axis=1)
            tested += len(candidates)
            order = np.lexsort((candidates[:, 1], candidates[:, 0]))
            for a, b in candidates[order].tolist():
                forest.add(a, b)
    return tested


def bridge_forest(labels, forest):
    current = forest.groups()[labels]
    main = current[links.HOME]
    remote = np.flatnonzero((current != main) & (current != 0))
    tags = current.ravel()[remote]
    parts = {g: remote[tags == g] for g in np.unique(tags)}
    inside = current == main
    parts[main] = np.flatnonzero(inside & ~ndimage.binary_erosion(inside))
    count = len(parts)
    assert count == 6
    edges = []
    for group in sorted(parts, key=lambda g: -len(parts[g])):
        cells = parts.pop(group)
        tree = cKDTree(np.column_stack(np.divmod(cells, SIDE)))
        for others in parts.values():
            points = np.column_stack(np.divmod(others, SIDE))
            distances, _ = tree.query(points)
            shortest = distances.min()
            rows = np.flatnonzero(distances == shortest)
            ties = tree.query_ball_point(points[rows], shortest + 1e-8, return_sorted=True)
            a, b = min(tuple(sorted((int(cells[ids[0]]), int(others[i])))) for i, ids in zip(rows, ties))
            d2 = (a//SIDE - b//SIDE)**2 + (a % SIDE - b % SIDE)**2
            assert d2 > LIMIT**2
            edges.append((d2, a, b))
    assert len(edges) == count*(count-1)//2
    for _, a, b in sorted(edges):
        forest.add(a, b)
    return len(edges)


def main():
    field = links.sector_counts()
    labels = links.radio_components(field)
    forest = Forest(labels)
    local_candidates = local_forest(labels, forest)
    short_links = len(forest.edges)
    long_candidates = bridge_forest(labels, forest)
    assert np.unique(forest.groups()[1:]).size == 1
    assert len(forest.edges) == labels.max()-1
    blob = links.encode(np.asarray(forest.edges))
    if blob != links.TARGET.read_bytes():
        raise ValueError('Exhaustive Kruskal check produced a different minimum tree.')
    print(json.dumps(dict(local_candidates_after_contraction=local_candidates,
                          long_candidates=long_candidates, links_up_to_48_ly=short_links,
                          longer_links=len(forest.edges)-short_links,
                          sha256=links.index.digest(blob), identical=True), indent=2))


if __name__ == '__main__':
    main()
