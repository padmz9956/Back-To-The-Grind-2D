"""Block the office furniture the collision mask left open.

The office's mask was not grown by a script, and parts of its furniture came out
walkable: the hero could stand in the middle of the boss's desk, walk over the
lounge sofas, the bins and the water cooler, and clip through the desk chairs.
Each piece is painted blocked by its own rectangle, read off the picture in its
own pixels; the aisles between the desks are not touched.

    python3 tools/office_mask_fix.py
    godot --headless --path . --import
"""
from PIL import Image, ImageDraw

MASK = "assets/maps/officeMAGENTA.png"
SOLID = (255, 0, 255)

# (x0, y0, x1, y1): the far edges are not included. Each box is the piece's own
# top, not the floor round it: the chairs and the aisle beside a table are what
# the mask already blocks or what the hero walks, so they are left alone.
#
# These boxes were re-read off the picture cell by cell. The old boxes for the
# sofa, the cafeteria table, the desk clusters and the right wall desk covered
# the floor beside them, which felt like invisible walls.
#
# Run tools/map_ground_open.py first (its `open` rects clear the old floor
# boxes), then this tool.
FURNITURE = [
    (145, 155, 250, 200),   # the boss's desk
    (52, 52, 132, 132),     # the bookcase on the left wall
    (232, 52, 292, 132),    # the bookcase beside the window
    (72, 320, 158, 356),    # the sofa in the boss's room
    (158, 332, 186, 356),   # the stereo beside the sofa
    (114, 520, 191, 566),   # the cafeteria table
    (84, 527, 112, 581),    # cafeteria chair, west
    (136, 500, 160, 522),   # cafeteria chair, north
    (188, 530, 210, 581),   # cafeteria chair, east
    (130, 562, 166, 597),   # cafeteria chair, south
    # The two bins by the kitchen doorway stay walkable: they stand in the only
    # gap between the kitchen and the main floor, and blocking them seals the room.
    (452, 100, 640, 167),   # the meeting table
    (565, 250, 690, 310),   # the filing cabinets
    (444, 330, 521, 448),   # the middle desk cluster, left
    (423, 384, 444, 436),   # the drawers beside the left cluster
    (593, 360, 714, 448),   # the middle desk cluster, right
    (651, 334, 680, 362),   # the north chair of the right cluster
    (685, 336, 714, 362),   # the north wing of the right cluster
    (573, 486, 670, 602),   # the noticeboard nook and its wall
    (670, 526, 767, 602),   # the desk west of the lobby
    (858, 512, 932, 602),   # the desk on the right wall by the lobby
    (852, 298, 880, 322),   # the first printer on the right wall
    (900, 298, 936, 322),   # the second printer
    (876, 334, 944, 442),   # the desk cluster on the right wall
    (836, 412, 858, 442),   # the chair of the right wall desk
    (440, 507, 560, 588),   # the reception desk
    (612, 500, 648, 555),   # the water cooler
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
