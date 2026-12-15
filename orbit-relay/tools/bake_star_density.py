"""Generate one scalar, longitude-periodic density map for the game sky.

Offline asset generator. Requires NumPy, SciPy and Pillow. No astronomy or
system-generator data is used. Vertical limits are masked before baking.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates

HEIGHT, WIDTH = 512, 4096
rng = np.random.default_rng(515855)
y, x = np.indices((HEIGHT, WIDTH), dtype=np.float32)


def field(cell, u=x, v=y):
    """Cubic interpolation of a tileable lattice. Scale divides both axes."""
    samples = rng.standard_normal((HEIGHT // cell, WIDTH // cell), dtype=np.float32)
    return map_coordinates(samples, (v / cell, u / cell), order=3, mode="grid-wrap")


warp = 29 * field(128) + 10 * field(32) + 3 * field(8)
h = y - HEIGHT / 2 + warp
depth = sum(weight * field(cell, x, y + warp * 0.62)
            for cell, weight in [(128, .36), (64, .29), (32, .23), (16, .19),
                                 (8, .14), (4, .11), (2, .08)])
lanes = np.exp(-((h + 11 * depth + 13 * field(64)) / 22) ** 2)
core = np.exp(-(h / 74) ** 2)
disc = np.exp(-(h / 143) ** 2)
light = (.55 * core + .22 * disc) * np.clip(.93 + depth, .12, 1.8)
light *= 1 - .84 * lanes
light += (rng.random(x.shape) ** 50) * (.13 * disc + .23 * core)
light *= np.clip((HEIGHT / 2 - abs(y - HEIGHT / 2)) / 58, 0, 1) ** 2
out = Path(__file__).resolve().parents[1] / 'assets' / 'materials' / 'star_density.png'
Image.fromarray(np.uint8(np.clip(light * 215, 0, 255))).save(out)
