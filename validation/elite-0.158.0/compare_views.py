"""Verify poses and HUD pixels from the two unmodified flight_views.gd runs."""
from pathlib import Path
import argparse
import hashlib
import json
import re
import numpy as np
from PIL import Image

SIZES = [(1280, 720), (1544, 720), (3088, 1440)]
VIEWS = 'earth quality0 quality1 quality2 cockpit orbit stern quarter night sunrise thrust docking ring'.split()
KEEP = {1280: {'docking'}, 1544: {'earth', 'thrust', 'quarter', 'night', 'docking', 'ring', 'cockpit'},
        3088: {'earth', 'thrust'}}


def read_run(folder, version, width, height):
    text = (folder / f'{width}.log').read_text()
    assert 'ERROR:' not in text and 'Images · 13 complete frames · published ZIP unchanged.' in text
    assert f'Flight at ({width}, {height}) · 81 checks, 0 failures.' in text
    frames = {}
    for line in text.splitlines():
        if line.startswith('Capture '):
            filename, pose = line[8:].split(' · ', 1)
            label = filename.removeprefix(f'Elite-{version}-{width}-').removesuffix('.png')
            assert label in VIEWS and label not in frames
            pose, upper = pose.split(' · upper 60% SHA256 ')
            path = folder / filename
            with Image.open(path) as image:
                assert image.size == (width, height) and image.format == 'PNG'
                # The bottom fifth contains the active HD console on this voyage.
                pixels = image.convert('RGBA').tobytes()
                panel = hashlib.sha256(pixels[width * (height * 4 // 5) * 4:]).hexdigest()
                assert hashlib.sha256(pixels[:width * (height * 3 // 5) * 4]).hexdigest() == upper
            frames[label] = {'pose': pose, 'scene': upper, 'console': panel,
                             'file': filename, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest()}
    assert list(frames) == VIEWS
    assert frames['earth']['scene'] == frames['quality2']['scene']
    assert len({frames['quality'+str(n)]['scene'] for n in range(3)}) == 3
    flight = re.findall('^(?:Pilot |Thrust |docking ).*$', text, re.M)
    assert len(flight) == 3 and ' · 0.7 · ' in flight[1] and 'hull 100.0' in flight[2]
    return frames, flight


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('before', 'after', 'report', 'publish'):
        parser.add_argument(key, type=Path)
    args = parser.parse_args()
    pairs = []
    worst_panel = 0.0
    for w, h in SIZES:
        before, old = read_run(args.before, '0.157.0', w, h)
        after, new = read_run(args.after, '0.158.0', w, h)
        assert old == new
        for key in VIEWS:
            a, b = before[key], after[key]
            assert a['pose'] == b['pose'] and a['scene'] != b['scene'], (w, key, a, b)
            # The panel is translucent in places. Record the actual changes,
            # including any background light that passes through it.
            pixels = []
            for folder, frame in ((args.before, a), (args.after, b)):
                with Image.open(folder / frame['file']) as image:
                    pixels.append(np.asarray(image)[h*4//5:].astype(np.int16))
            delta = np.abs(pixels[0] - pixels[1]).max(axis=-1)
            b['panel_changed_pixels'] = int(np.count_nonzero(delta))
            b['panel_max_difference'] = int(delta.max())
            b['panel_changed_fraction'] = float(b['panel_changed_pixels'] / delta.size)
            worst_panel = max(worst_panel, b['panel_changed_fraction'])
            if key in KEEP[w]:
                (args.publish / b['file']).write_bytes((args.after / b['file']).read_bytes())
        pairs.append(dict(size=[w,h], before=before, after=after, flight=new, published=sorted(KEEP[w])))
    result = dict(versions=['0.157.0', '0.158.0'], engine='Godot 4.6.3, Linux, llvmpipe',
                  physical_android=False, checks_per_version=81*len(SIZES), pairs=len(SIZES)*len(VIEWS),
                  max_changed_fraction_bottom_fifth=worst_panel, same_pose_and_clock=True, changed_upper_60_percent=True,
                  captures=pairs)
    args.report.write_text(json.dumps(result, indent=2, ensure_ascii=False)+'\n')
    print("Maximum changed fraction of bottom fifth", worst_panel)
    print(f"Verified {result['pairs']} pairs. {sum(len(s) for s in KEEP.values())} new PNGs staged.")


if __name__ == '__main__':
    main()
