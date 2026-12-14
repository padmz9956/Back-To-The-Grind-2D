"""Rebuild the mart's map art and its magenta collision mask.

Run from the project root, then re-import the textures:

    python3 tools/mart_mask.py
    godot --headless --path . --import

Both output files are generated. Do not edit them by hand: the next run
overwrites them. Change the tables below instead.

The render is 1152x864 with a black margin round the shop. The shop itself is
954x779, so the art is that crop resized to 480x392, the same shape, and nothing
is stretched.

The crop stops at the shop's own floor edge, so the art holds the interior only.
The render's front wall, with its glass doors and windows, and the mat outside
them are left out: the hero enters by using the MART's door in the town, so the
inside never shows a second door.

The shop's front edge has no door in the art, so the mask keeps the whole front
edge walkable: the hero leaves by walking down over it.

The mask is grown from seeds in the aisles by tools/mask_build.py, which holds
the technique both map scripts share. The corrections below are in map pixels:
the fixtures the outlines do not close are painted solid, and the floor the
growth misses is painted walkable.
"""
from PIL import Image

from mask_build import build_mask, grow

SRC = "tools/Gas_Station_Interior.jpeg"
ART = "assets/maps/mart.png"
MASK = "assets/maps/martMAGENTA.png"

# The shop inside the black margin of the render, cut at the floor edge in front
# of the counter: the front wall and the outside mat are not part of the inside.
CROP = (99, 57, 1053, 673)
SIZE = (480, 310)
BACKDROP = (46, 38, 33)   # the scene's Background colour, for the black margin

SEEDS = [
    (240, 300), (150, 300), (330, 300),   # the front of the shop
    (240, 285),                           # the floor at the bottom edge
    (240, 185), (150, 180), (350, 180),   # the aisle between the two shelves
    (140, 130), (140, 230),               # the left aisle
    (360, 130), (360, 230),               # the right aisle
    (140, 110), (350, 110),               # the strip in front of the fridges
]

# Fixtures the outlines do not close: painted solid.
SOLID_RECTS = [
    (150, 30, 380, 100),    # the cold drink fridges
    (20, 30, 132, 122),     # coffee machines, oven and their counter
    (190, 112, 342, 178),   # the first shelf
    (190, 192, 342, 258),   # the second shelf
    (20, 192, 132, 302),    # the coffee counter and the checkout
    (440, 112, 476, 188),   # the tall shelf on the right
    (395, 190, 445, 305),   # the back room door
    (352, 245, 396, 305),   # the shelf by the back room
    (444, 84, 476, 126),    # the bin
    (395, 30, 445, 100),    # the restroom door
    (0, 0, 480, 30),        # the top wall
    (0, 0, 20, 310),        # the left wall
    (470, 0, 480, 310),     # the right wall
]

# Floor the growth misses: the bottom edge, and the mat at the counter's east
# end. Nothing may block the way to the bottom edge, because the hero leaves the
# shop over it.
WALK_RECTS = [
    (20, 302, 176, 310),    # in front of the counter
    (176, 298, 292, 310),   # in front of the shelves
    (290, 302, 470, 310),
    (128, 268, 152, 302),   # the mat at the counter's east end
]


def build_art(src: Image.Image) -> None:
    art = src.crop(CROP).resize(SIZE, Image.LANCZOS)
    # The render's black margin survives in the corners the building does not
    # fill. Paint it the scene's background colour so the shop sits on the
    # backdrop instead of on black squares.
    p = art.load()
    for y in range(SIZE[1]):
        for x in range(SIZE[0]):
            r, g, b = p[x, y]
            if r + g + b <= 24:
                p[x, y] = BACKDROP
    art.save(ART)


def main() -> None:
    src = Image.open(SRC).convert("RGB")
    build_art(src)
    build_mask(grow(src, SIZE, SEEDS), SIZE, SOLID_RECTS, WALK_RECTS).save(MASK)
    print("wrote", ART, "and", MASK)


if __name__ == "__main__":
    main()
