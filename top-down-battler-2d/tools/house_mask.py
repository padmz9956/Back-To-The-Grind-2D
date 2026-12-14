"""Rebuild Theodore's house map art and its magenta collision mask.

Run from the project root, then re-import the textures:

    python3 tools/house_mask.py
    godot --headless --path . --import

Both output files are generated. Do not edit them by hand: the next run
overwrites them. Change the tables below instead.

The art is a straight resample of the render: 1099x960 and 420x367 have the same
aspect, so nothing is cropped or padded.

The mask is grown from seeds inside each room by tools/mask_build.py, which holds
the technique both map scripts share. Corrections follow, all in map pixels: the
pale fixtures the outlines do not close are painted solid, the rugs are painted
walkable because their own border stops the growth, the specks left on the floor
are painted walkable, and blocked lines thinner than six pixels (the rugs'
borders, the drawn shadows) are filled in so no invisible wall stands on open
floor. The walkable area then grows a pixel into the walls so no floor strip is
too narrow for the hero's 16x8 feet box. The doorways are opened wide enough for
that box too.

Last of all, the house furniture is painted solid again. The quilt, the cushions
and the counter tops are the colour of the floor, so the growth flows over them,
and a rug rect painted after the solid rects would open a bed standing on it.
"""
from PIL import Image, ImageDraw

from mask_build import SOLID, build_mask, grow

SRC = "tools/New_Theodore_Interior.jpeg"
ART = "assets/maps/theodore_house.png"
MASK = "assets/maps/theodore_houseMAGENTA.png"

SIZE = (420, 367)

SEEDS = [
    (60, 130), (100, 140), (40, 150),                  # bedroom rug
    (110, 100), (110, 155), (30, 70),                  # bedroom floor
    (170, 120), (230, 140), (160, 150),                # study rug
    (230, 120), (230, 152), (160, 145),                # study floor
    (350, 100), (300, 160), (295, 172), (390, 150),    # bathroom and its passage
    (200, 250), (240, 200), (170, 300), (250, 300),    # hall
    (80, 250), (60, 300), (30, 320),                   # living room rug
    (125, 300), (60, 235), (30, 215),                  # living room floor
    (330, 250), (350, 320), (390, 300), (320, 220),    # kitchen and dining
]

# Pale fixtures the outlines do not close: painted solid.
SOLID_RECTS = [
    (262, 48, 332, 100),    # bathtub
    (334, 52, 370, 100),    # toilet
    (368, 52, 414, 142),    # vanity and sink
    (384, 126, 414, 166),   # laundry basket
    (318, 286, 402, 342),   # dining table
    (298, 298, 322, 334),   # chairs
    (398, 298, 420, 334),
]

# The rest of the furniture. It is painted solid twice: with the fixtures, so the
# despeckle, widen and close steps see it as furniture, and again after every walk
# rect, because a rug rect would otherwise open the bed or the sofa on it.
FURNITURE = [
    (2, 58, 72, 122),       # the bed and its quilt
    (70, 76, 98, 112),      # its nightstand and lamp
    (95, 52, 140, 102),     # the wardrobe
    (163, 58, 216, 132),    # the study's desk and chair
    (186, 130, 218, 174),   # the plant by the hall
    (0, 186, 28, 234),      # the plant in the living room
    (50, 186, 140, 232),    # the television, its stand and the shelf
    (0, 250, 48, 340),      # the sofa
    (58, 276, 100, 312),    # the coffee table
    (262, 210, 412, 256),   # the kitchen counter, cooker and fridge
    (256, 248, 322, 278),   # the top of the kitchen island
    (388, 272, 418, 302),   # the bin
]

# Blocked specks left on the floor are painted walkable: the render's plank
# knots, board seams and rug shadows become islands the growth flows around, and
# the hero then walks a zig-zag round things he cannot see. Every real object in
# this house is far bigger than 120 map pixels.
DESPECKLE_PX = 120

# One pixel of give on each side of every walkable edge. The hero's feet box is
# 11x5 map pixels here, and the growth stops two or three pixels early round the
# drawn furniture, which leaves strips he cannot walk along.
WIDEN_PX = 1

# Blocked lines thinner than twice this are filled in. The rugs' borders, the
# shadow bands under the bed and the wardrobe, and the seam lines across the
# study floor come out of the growth as thin walls: Theodore stops dead on the
# bedroom rug and cannot reach his bed or his closet, with nothing drawn in the
# way. No wall in this house is thinner than six map pixels.
CLOSE_PX = 3

# Walkable areas the growth misses: the rugs, whose border stops it, the strip of
# kitchen floor above the table, and the render's own tiled passage, which is a
# diagonal wedge the growth only half covers.
WALK_RECTS = [
    (18, 94, 92, 154),      # bedroom rug, its border included
    (146, 331, 190, 356),   # the door mat, so leaving is a step out, not a hop
    (150, 95, 215, 130),    # study rug
    (40, 270, 110, 330),    # living room rug
    (300, 262, 412, 288),   # kitchen floor above the table
    (225, 158, 302, 196),   # hall floor under the shadow band, out to the passage
    (100, 132, 128, 170),   # the pinch between the bed and the bedroom's east wall
    (296, 154, 330, 186),   # the tiled wedge where the bathroom floor meets the hall
    # The kitchen floor is walled in by its own furniture: the island on one side,
    # the dining table on the other, and the door from the dining room opens into
    # the gap between them. This rect is cut through both pieces to make the gap
    # a walkable width; the furniture paint that follows takes back the overlap.
    (300, 266, 342, 302),
]

# Doorways: (opening, floor source, door leaf, mask padding).
# The render draws its doorways only a few pixels wide, which the hero cannot
# pass, so each one is cut through the wall here. The opening takes a patch of
# the same room's floor of the same size, so its tone matches. The leaf is drawn
# open, swung into the room the door serves. The padding widens the opening in
# the mask, because the collision rounds the jambs inward.
DOORS = [
    ((132, 165, 150, 182), (112, 140, 130, 157), (150, 165, 154, 183), 12),
    ((168, 164, 188, 182), (168, 146, 188, 164), (168, 182, 172, 200), 2),
    ((140, 238, 150, 260), (160, 240, 170, 262), (150, 238, 168, 242), 3),
    ((290, 280, 300, 302), (302, 280, 312, 302), (300, 280, 318, 284), 3),
]

WALL_DARK = (62, 42, 30)      # the outline round every wall in the render
DOOR_WOOD = (138, 92, 58)     # the door leaf, the same wood as the furniture
DOOR_LIGHT = (176, 126, 84)   # its lit edge
DOOR_KNOB = (214, 186, 120)   # the handle


def paint_doors(art: Image.Image) -> None:
    """Cut each doorway through its wall band and hang an open leaf in it."""
    p = art.load()
    for (x0, y0, x1, y1), (sx0, sy0, sx1, sy1), (lx0, ly0, lx1, ly1), _pad in DOORS:
        art.paste(art.crop((sx0, sy0, sx1, sy1)), (x0, y0))
        # Parquet running through a brown wall is nearly the same colour, so a
        # bare gap does not read as a doorway. A wooden leaf with an outline and
        # a lit edge does, and it matches the furniture, drawn the same way.
        for y in range(ly0, ly1):
            for x in range(lx0, lx1):
                p[x, y] = DOOR_WOOD
        for y in range(ly0, ly1):
            p[lx0, y] = WALL_DARK
            p[lx1 - 1, y] = WALL_DARK
        for x in range(lx0, lx1):
            p[x, ly0] = WALL_DARK
            p[x, ly1 - 1] = WALL_DARK
        if lx1 - lx0 > ly1 - ly0:      # a leaf lying across the opening
            for x in range(lx0 + 1, lx1 - 1):
                p[x, ly0 + 1] = DOOR_LIGHT
            p[lx1 - 4, ly1 - 2] = DOOR_KNOB
        else:                          # a leaf standing in the opening
            for y in range(ly0 + 1, ly1 - 1):
                p[lx0 + 1, y] = DOOR_LIGHT
            p[lx1 - 2, ly1 - 4] = DOOR_KNOB


def build_art(src: Image.Image) -> None:
    art = src.resize(SIZE, Image.LANCZOS)
    paint_doors(art)
    art.save(ART)


def paint_solid(mask: Image.Image, rects: list) -> None:
    """Paint rects blocked on a finished mask, after every walk correction."""
    draw = ImageDraw.Draw(mask)
    for x0, y0, x1, y1 in rects:
        draw.rectangle((x0, y0, x1 - 1, y1 - 1), fill=SOLID)


def main() -> None:
    src = Image.open(SRC).convert("RGB")
    build_art(src)
    # Each doorway is opened in the mask as well, padded because the collision
    # rounds the jambs inward.
    door_walk = [(x0 - pad, y0 - pad, x1 + pad, y1 + pad)
                 for (x0, y0, x1, y1), _src, _leaf, pad in DOORS]
    mask = build_mask(grow(src, SIZE, SEEDS), SIZE, SOLID_RECTS + FURNITURE,
                WALK_RECTS + door_walk,
                despeckle_px=DESPECKLE_PX, widen_px=WIDEN_PX,
                close_px=CLOSE_PX)
    paint_solid(mask, FURNITURE)
    mask.save(MASK)
    print("wrote", ART, "and", MASK)


if __name__ == "__main__":
    main()
