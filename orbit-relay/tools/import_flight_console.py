#!/usr/bin/env python3
"""Read the cockpit artwork from the supplied DOS release without running it.

python3 tools/import_flight_console.py --source /path/to/FIRSTENC.EXE [--check]

All file offsets are for the pinned 2 MiB FIRSTENC.EXE. The original bitmap
index starts at 0x19a29c, the console button records at 0xbe570 and the first
128 VGA colours at 0xeb590. No other game data is required at runtime.
"""
import argparse
import hashlib
from pathlib import Path
import struct

SOURCE_SHA256 = "d919566140abfc298bc9929bc9141d92526586821f017be1336253a04bca1e72"
OUTPUT = Path(__file__).resolve().parents[1] / "data/cockpit/console.bin"
SPRITES = (
    *range(40, 44), *range(97, 101), *range(102, 113), *range(127, 218),
    *range(234, 291), *range(343, 347),
)
BUTTONS = 82
PANEL_TOP = 158
ATLAS_WIDTH = 512


def bitmap(source: bytes, index: int) -> list[bytes]:
    address, = struct.unpack_from("<I", source, 0x19A29C + index * 4)
    start = address - 0x416400
    flags, height, width, x, y = struct.unpack_from("<BBHhh", source, start)
    pixels = source[start + 8:start + 8 + width * height]
    if flags not in (0, 1) or x or y or len(pixels) != width * height or max(pixels) >= 128:
        raise ValueError(f"Unexpected DOS sprite format at index {index}")
    rows = [pixels[offset:offset + width] for offset in range(0, len(pixels), width)]
    if flags:
        # Keep the DOS origin. Only transparent padding to the right and below
        # can be removed without displacing the icon relative to its button.
        width = max(len(row.rstrip(b"\0")) for row in rows)
        height = max(y for y, row in enumerate(rows, 1) if any(row))
        rows = [row[:width] for row in rows[:height]]
    else:
        # The opaque backplate uses real black at index 0. Reserve index 128
        # for that colour so colour key 0 remains transparent in the atlas.
        rows = [row.replace(b"\0", b"\x80") for row in rows]
    return rows


def generate(source: bytes) -> bytes:
    if hashlib.sha256(source).hexdigest() != SOURCE_SHA256:
        raise ValueError("FIRSTENC.EXE does not match the supported DOS release")
    palette = source[0xEB590:0xEB590 + 128 * 3]
    buttons = bytearray()
    for i in range(BUTTONS):
        # x, y, then the first two of ten DOS frames. A single-frame control
        # keeps its normal icon when held. Other equipment frames are indexed
        # directly by the cockpit, independently of the button state.
        x, y, normal, down = struct.unpack_from("<4I", source, 0xBE570 + i * 62)
        if normal not in SPRITES or (down and down not in SPRITES):
            raise ValueError(f"Missing sprite for button {i}")
        buttons.extend(struct.pack("<hhHH", x, y - PANEL_TOP, normal, down or normal))

    # Height-sorted shelves allow all instruments to share one GPU upload.
    tiles = [(index, bitmap(source, index)) for index in SPRITES]
    regions = bytearray()
    atlas = bytearray()
    x = y = 1
    for index, rows in sorted(tiles, key=lambda tile: -len(tile[1])):
        width, height = len(rows[0]), len(rows)
        if x + width >= ATLAS_WIDTH:
            x, y = 1, len(atlas) // ATLAS_WIDTH
        end = (y + height + 1) * ATLAS_WIDTH
        if end > len(atlas):
            atlas.extend(bytes(end - len(atlas)))
        regions.extend(struct.pack("<5H", index, x, y, width, height))
        for line, row in enumerate(rows, y):
            first = line * ATLAS_WIDTH + x
            atlas[first:first + width] = row
        x += width + 1
    header = struct.pack("<4s4H", b"EC01", BUTTONS, len(tiles), ATLAS_WIDTH, len(atlas) // ATLAS_WIDTH)
    return header + palette + buttons + regions + atlas


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    try:
        data = generate(args.source.read_bytes())
        if args.check:
            if OUTPUT.read_bytes() != data:
                parser.error(f"{OUTPUT.name} differs from the original cockpit")
        else:
            OUTPUT.parent.mkdir(parents=True, exist_ok=True)
            OUTPUT.write_bytes(data)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    print(f"{len(SPRITES)} sprites, {BUTTONS} buttons, {len(data)} bytes, SHA256 {hashlib.sha256(data).hexdigest()}")


if __name__ == "__main__":
    main()
