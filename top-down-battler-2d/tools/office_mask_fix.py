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
# The sofa by the left room is not in this list. It stands across the only way
# into that room: the old mask let the hero cross it, and closing it leaves the
# kitchen and the cafeteria with no door. Making the room's way in comes first.
FURNITURE = [
    (145, 155, 250, 200),   # the boss's desk
    (52, 52, 132, 132),     # the bookcase on the left wall
    (232, 52, 292, 132),    # the bookcase beside the window
    (52, 288, 146, 332),    # the sofa in the boss's room
    # The cafeteria table's top row is the only way into the kitchen beside it:
    # the drawn doorway opens straight onto the table, so its body is blocked and
    # that strip is left walkable, or the kitchen has no door at all.
    (115, 514, 195, 560),   # the cafeteria table
    (452, 100, 640, 167),   # the meeting table
    (565, 250, 690, 310),   # the filing cabinets
    (430, 330, 520, 425),   # the middle desk cluster, left
    (595, 330, 685, 425),   # the middle desk cluster, right
    (855, 300, 955, 420),   # the desk cluster on the right wall
    (440, 505, 560, 560),   # the reception desk
    (612, 500, 648, 555),   # the water cooler
    (60, 545, 125, 575),    # the two bins by the door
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
