"""Block the casino furniture that the old mask boxes left on the floor.

The casino mask carried big rectangles round the cash machines, the big safe
and the lobby plants, so the hero stopped on plain floor in front of them. This
tool paints each piece as its own tight rectangle, read off the picture in its
own pixels, and leaves the floor round it to tools/map_ground_open.py.

Run tools/map_ground_open.py first (its `open` rects clear the old floor boxes),
then tools/casino_slots_mask.py, then this tool:

    python3 tools/map_ground_open.py casino
    python3 tools/casino_slots_mask.py
    python3 tools/casino_mask_fix.py
    godot --headless --path . --import
"""
from PIL import Image, ImageDraw

MASK = "assets/maps/casinoMAGENTA.png"
SOLID = (255, 0, 255)

# (x0, y0, x1, y1): the far edges are not included.
FURNITURE = [
    (794, 598, 822, 654),   # the left cash machine
    (824, 604, 852, 654),   # the right cash machine
    (868, 634, 906, 718),   # the big safe on the east wall
    (332, 706, 366, 768),   # lobby plant, west
    (450, 706, 477, 768),   # lobby plant, middle west
    (597, 706, 627, 768),   # lobby plant, middle east
    (737, 706, 765, 768),   # lobby plant, east
    (366, 726, 450, 752),   # velvet rope, west pair
    (627, 726, 737, 752),   # velvet rope, east pair
]


def main() -> None:
    mask = Image.open(MASK).convert("RGB")
    draw = ImageDraw.Draw(mask)
    for x0, y0, x1, y1 in FURNITURE:
        draw.rectangle((x0, y0, x1 - 1, y1 - 1), fill=SOLID)
    mask.save(MASK)
    print(f"{MASK}: {len(FURNITURE)} pieces of furniture blocked")


if __name__ == "__main__":
    main()
