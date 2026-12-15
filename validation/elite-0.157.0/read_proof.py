"""Measure the two flight panels in the Earth replay from five recorded view runs."""
from pathlib import Path
import argparse
import hashlib
import json
import re
import subprocess
from PIL import Image, ImageChops

DISTRIBUTIONS = Path(__file__).resolve().parents[2] / "deliverables"
PREFIX = "Elite-0.157.0-"


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def inspect_run(folder, width, height):
    log = (folder / f'{width}.log').read_text()
    assert not re.search(r'^(SCRIPT ERROR|ERROR:)', log, re.M)
    result = re.search(r'Cockpit at \((\d+), (\d+)\) · (\d+) checks, 0 failures\.', log)
    assert result and (int(result[1]), int(result[2])) == (width, height)
    screen = {"checks": int(result[3]), "failures": 0, "captures": {}, "lights": []}
    for key in ["docking", "hive"]:
        m = re.search(key+r' · ([.\d]+) s · hull ([.\d]+) · Швартовка завершена. Станция «([^»]+)».', log)
        assert m and float(m[2]) == 100
        screen[key] = {"target": m[3], "hull": float(m[2]), "seconds": round(float(m[1]), 4)}
    for label, left, right, total in re.findall(r'Scanner (\w+) · red glass \[(\d+), (\d+)\] pixels / (\d+)', log):
        assert min(int(left), int(right)) > int(total) * .075
        screen.setdefault("radar", {})[label] = {"left_red": int(left), "right_red": int(right), "pixels": int(total)}
    for key, tint, lit, total in re.findall(r'Lamp (\w+) · (\w+) pixels (\d+) / (\d+)', log):
        assert int(lit) > int(total) * .15
        screen["lights"].append({"key": key, "color": tint, "lit": int(lit), "pixels": int(total)})
    assert len(screen["lights"]) == 6 and len(screen["radar"]) == 3
    for name in re.findall(r'^Capture ([\w.-]+\.png) ·', log, re.M):
        assert name.startswith(f"{PREFIX}{width}-")
        with Image.open(folder / name) as frame:
            assert frame.size == (width, height)
            frame.verify()
        screen["captures"][name] = digest(folder / name)
    assert len(screen["captures"]) == 15
    if height == 720:
        # Match only the instrument plate. The upper view contains the new weather material.
        prior = DISTRIBUTIONS / "elite-0.156.0" / f"Elite-0.156.0-{width}-earth.png"
        with Image.open(prior) as original, Image.open(folder / f"{PREFIX}{width}-dos.png") as dos:
            diff = ImageChops.difference(original.convert("RGB"), dos.convert("RGB"))
            assert diff.crop((0, height-151, width, height)).getbbox() is None
            screen["legacy_plate"] = {"reference": prior.name, "reference_sha256": digest(prior),
                                      "matching_rgb_pixels": 151*width, "rows": [569,719]}
    return screen


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path)
    parser.add_argument("apk", type=Path)
    parser.add_argument("video", type=Path)
    parser.add_argument("report", type=Path)
    args = parser.parse_args()
    if not __debug__:
        raise SystemExit("Run with assertions enabled")
    runs = {f"{w}x{h}": inspect_run(args.captures, w, h) for w,h in [(1280,720), (1544,720), (1920,900), (2316,1080), (3088,1440)]}
    video = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-count_frames", "-select_streams", "v:0", "-show_entries",
        "stream=codec_name,width,height,r_frame_rate,nb_read_frames,duration", "-of", "json", args.video
    ]))["streams"][0]
    assert video["codec_name"] == "h264" and video["r_frame_rate"] == "20/1"
    assert (video["width"], video["height"]) == (1280, 720)
    assert int(video["nb_read_frames"]) == 395
    video["sha256"] = digest(args.video)
    video["scope"] = "Desktop fixed-step cockpit demonstration, not device performance. Flight position held for menu tour. Docking simulation at 60 Hz."
    report = {"version": "0.157.0", "apk_sha256": digest(args.apk), "video": video, "screens": runs,
              "checks": sum(run["checks"] for run in runs.values()), "frames": sum(len(run["captures"]) for run in runs.values()),
              "failures": 0, "source": "Godot 4.6.3, APK assets, X11, Linux/Mesa llvmpipe."}
    args.report.write_text(json.dumps(report, indent=2, ensure_ascii=False)+'\n')
    print(report["checks"], "checks,", report["frames"], "captures recorded")


if __name__ == "__main__":
    main()
