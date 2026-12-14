"""Block every slot machine bank in the casino's collision mask.

The painting draws four banks of five machines, but the mask only covered parts
of them: the hero could stand on a stool and walk through the cabinet beside it.
Each bank is painted blocked as one rectangle, cabinet and stool row together,
because the aisle in front of a bank and the floor below the lower banks are what
he is meant to walk. The aisle between the upper and lower banks is left open: it
is wide enough for the hero's feet and it is where he stands to play.

The rectangles come from tools/slot_banks.json, the same list the casino probe
reads, so a change there moves both.

    python3 tools/casino_slots_mask.py
    godot --headless --path . --import
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw

MASK = "assets/maps/casinoMAGENTA.png"
SOLID = (255, 0, 255)
BANKS_FILE = Path(__file__).parent / "slot_banks.json"


def load_banks() -> list:
    """The banks as (x0, y0, x1, y1) boxes in the painting's own pixels."""
    return [tuple(box) for box in json.loads(BANKS_FILE.read_text())["banks"]]


def main() -> None:
    banks = load_banks()
    mask = Image.open(MASK).convert("RGB")
    draw = ImageDraw.Draw(mask)
    for x0, y0, x1, y1 in banks:
        draw.rectangle((x0, y0, x1 - 1, y1 - 1), fill=SOLID)
    mask.save(MASK)
    print(f"{MASK}: {len(banks)} slot banks blocked")


if __name__ == "__main__":
    main()
