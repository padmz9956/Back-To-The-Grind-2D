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
    (449, 362, 539, 445),   # the middle desk cluster, left: the desk top
    (492, 331, 523, 357),   # its north chair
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
    # The kitchen: the fronts of the cabinets, the fridge, the vending machine
    # and the sink counter on the west wall were walkable.
    (58, 446, 180, 471),    # kitchen cabinets under the counter
    (185, 428, 223, 473),   # the fridge
    (231, 425, 284, 474),   # the vending machine
    (28, 446, 58, 558),     # west kitchen counter: sink and coffee maker
    # The lobby lounge: its armchairs, sofa, coffee table and plants were open.
    # The plant in the top left corner stays walkable: it stands in the only
    # gap into the kitchen (between the white door frame and the armchair), so
    # blocking it would seal the kitchen.
    (355, 565, 398, 613),   # lobby armchair, north
    (306, 600, 348, 677),   # lobby sofa, west
    (358, 619, 395, 672),   # lobby coffee table
    (311, 675, 347, 730),   # lobby plant, south west
    (355, 679, 398, 718),   # lobby armchair, south
    (580, 673, 651, 732),   # lobby plants, east pair
    # The bin between the east desks, and the outside wall below them: its two
    # windows were walkable, and the aisle between the desks opened onto them.
    (767, 552, 787, 581),   # bin between the east desks
    (660, 598, 953, 698),   # outside wall and windows below the east desks
    # The boss's office east wall: its white wall, beige window panel and rail
    # were open from the boss's floor straight to the main floor.
    (294, 209, 400, 306),   # wall and window panel, boss's office to main floor
    # The meeting room: the outside wall and whiteboard above it, and the chair
    # at the east end were walkable.
    (354, 40, 682, 78),     # outside wall and whiteboard above the meeting room
    (636, 110, 668, 172),   # meeting room chair, east end
    # The east cubicle of the middle desk cluster: its two chairs and desk top
    # were outside the old box and the old box stopped short of its right edge.
    (721, 330, 755, 366),   # east cubicle, north chair
    (714, 360, 771, 417),   # east cubicle desk top
    (721, 415, 755, 462),   # east cubicle south chair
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
