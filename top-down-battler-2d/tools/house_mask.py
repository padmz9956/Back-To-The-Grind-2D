"""Rebuild Theodore's house map art and its magenta collision mask.

Run from the project root, then re-import the textures:

    python3 tools/house_mask.py
    godot --headless --path . --import

Both outputs are generated; edit the tables below, not the files.

The art is a plain resample of the 1099x960 render to 420x367: same aspect,
nothing cropped or painted over it, so the floor is one consistent design.

The mask is grown from floor seeds by tools/mask_build.py, then corrected in map
pixels: walls and furniture the outlines leave open are painted solid, rugs and
floor strips the growth misses are painted walkable, small specks are removed,
thin drawn lines are closed and the walkable edge grows a pixel. Furniture is
painted solid once more after the walk rects, so a rug rect never opens the bed
or chair standing on it.
"""
from PIL import Image

from mask_build import SOLID, build_mask, grow, paint_rects

SRC = "tools/New_Theodore_Interior.jpeg"
ART = "assets/maps/theodore_house.png"
MASK = "assets/maps/theodore_houseMAGENTA.png"

SIZE = (420, 367)

# Two points on bare floor are enough: the kitchen floor reaches every open
# room, and the bedroom floor is a small pocket between the bed and the wardrobe.
SEEDS = [
    (110, 100),     # bedroom floor below the wardrobe
    (390, 300),     # kitchen and dining floor
]

# Walls and fixtures painted solid.
SOLID_RECTS = [
    (250, 0, 418, 62),      # bathroom top wall, shower wall, window and mirror
    (0, 175, 147, 226),     # living room back wall, pictures and rail
]

# Furniture is painted solid with the walls so the corrections below see it as
# furniture, then again after the walk rects, which could otherwise open the
# bed, chair or table standing on a rug.
FURNITURE = [
    (4, 56, 52, 131),       # the bed and its quilt
    (53, 50, 82, 95),       # its nightstand and lamp
    (97, 28, 147, 96),      # the wardrobe
    (163, 40, 221, 95),     # the study's desk, monitor and tower
    (179, 78, 209, 113),    # the study's chair
    (210, 90, 307, 161),    # the big cabinet in the hall
    (189, 130, 217, 172),   # the plant by the hall
    (9, 218, 42, 263),      # the plant in the living room
    (46, 217, 138, 271),    # the television, its stand and the shelf
    (10, 265, 52, 340),     # the sofa
    (57, 279, 88, 334),     # the coffee table
    (262, 185, 414, 266),   # the kitchen counter, cooker and fridge
    (262, 266, 293, 296),   # the peninsula under the bowl, a pixel in from its edge
    (331, 300, 383, 333),   # the dining table
    (311, 301, 330, 337),   # the left chair, a pixel in from its edge
    (385, 301, 408, 337),   # the right chair
    (391, 269, 412, 295),   # the kitchen bin
    (261, 62, 338, 108),    # the bathtub
    (333, 62, 362, 109),    # the toilet
    (365, 62, 400, 103),    # the vanity and sink
    (399, 56, 418, 108),    # the bin by the sink and the wall corner
    (382, 126, 415, 166),   # the laundry basket
]

# Blocked specks left on the floor are painted walkable: plank knots, board
# seams and rug shadows become islands the growth flows around. Real objects in
# this house are far bigger than 120 map pixels.
DESPECKLE_PX = 120

# One pixel of give on each side of every walkable edge, so the hero's feet box
# fits down strips the growth stopped short of.
WIDEN_PX = 1

# Blocked lines thinner than twice this are filled in: rug borders and drawn
# shadows come out of the growth as invisible walls across open floor. No wall
# in this house is thinner than six map pixels.
CLOSE_PX = 3

# Walkable areas the growth misses: the rugs, whose border stops it, and strips
# the render's shadows or tile edges cut off.
WALK_RECTS = [
    (18, 92, 93, 153),      # bedroom rug, its border included
    (146, 331, 190, 356),   # the door mat, so leaving is a step out, not a hop
    (155, 87, 215, 128),    # study rug, its border included
    (40, 276, 114, 339),    # living room rug, its border included
    (280, 266, 410, 336),   # kitchen and dining tile floor, and the lane into it
    (225, 158, 302, 196),   # hall floor under the shadow band, out to the passage
    (100, 132, 128, 170),   # the pinch between the bed and the bedroom's east wall
    (296, 154, 330, 186),   # the tiled wedge where the bathroom floor meets the hall
    (148, 150, 189, 185),   # hall floor between the living room wall and the plant
    (367, 103, 403, 124),   # the bath mat
]


def main() -> None:
    src = Image.open(SRC).convert("RGB")
    src.resize(SIZE, Image.LANCZOS).save(ART)
    mask = build_mask(
        grow(src, SIZE, SEEDS), SIZE, SOLID_RECTS + FURNITURE, WALK_RECTS,
        despeckle_px=DESPECKLE_PX, widen_px=WIDEN_PX, close_px=CLOSE_PX,
    )
    paint_rects(mask, FURNITURE, SOLID)
    mask.save(MASK)
    print("wrote", ART, "and", MASK)


if __name__ == "__main__":
    main()
