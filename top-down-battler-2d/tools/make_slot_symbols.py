"""Draw the six slot symbols at 32x32 and write them as PNGs.

The reels stack these tiles into one strip texture (see slot_screen.gd), so a
symbol is one square of art and nothing here knows about the machine's layout.
Colours are flat and outlined the way the map art is, so the reels read as part
of the same cabinet.

Run from the project folder:  python3 tools/make_slot_symbols.py
"""

from PIL import Image, ImageDraw

SIZE = 32
OUT = "assets/sprites/slots"

DARK = (26, 20, 32, 255)
RED = (214, 46, 46, 255)
RED_LIGHT = (250, 112, 96, 255)
GOLD = (250, 196, 72, 255)
GOLD_DARK = (168, 110, 34, 255)
GOLD_LIGHT = (255, 235, 156, 255)
CYAN = (104, 214, 236, 255)
CYAN_DARK = (40, 118, 148, 255)
CYAN_LIGHT = (206, 248, 255, 255)
GREEN = (78, 168, 78, 255)
GREEN_DARK = (38, 96, 46, 255)
PLATE = (58, 34, 30, 255)


def shape(draw, points, fill, edge=DARK):
    """Fill a polygon, then stroke its edge one pixel wide in the outline colour."""
    draw.polygon(points, fill=fill)
    draw.line(list(points) + [points[0]], fill=edge, width=1)


def seven():
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # A blocky 7: a wide top bar and a leg stepping down to the left.
    shape(d, [(5, 5), (27, 5), (27, 12), (19, 12), (13, 28), (5, 28), (11, 12), (5, 12)], RED)
    d.rectangle([8, 7, 23, 9], fill=RED_LIGHT)
    d.line([(17, 14), (12, 26)], fill=(150, 26, 26, 255), width=2)
    return img


def diamond():
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    shape(d, [(16, 4), (28, 14), (16, 28), (4, 14)], CYAN)
    # Facets: the top-left face is lit, the right side is in shade.
    shape(d, [(16, 4), (16, 14), (4, 14)], CYAN_LIGHT, CYAN_DARK)
    shape(d, [(16, 4), (28, 14), (16, 14)], CYAN, CYAN_DARK)
    shape(d, [(16, 14), (28, 14), (16, 28)], CYAN_DARK, CYAN_DARK)
    d.line([(4, 14), (28, 14)], fill=CYAN_LIGHT, width=1)
    return img


def bell():
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    shape(d, [(16, 4), (17, 7), (23, 11), (25, 19), (7, 19), (9, 11), (15, 7)], GOLD)
    shape(d, [(15, 7), (16, 4), (11, 9), (9, 14)], GOLD_LIGHT, GOLD)
    d.rectangle([5, 19, 27, 22], fill=GOLD_DARK)
    d.line([(5, 19), (27, 19)], fill=DARK, width=1)
    d.line([(5, 22), (27, 22)], fill=DARK, width=1)
    d.ellipse([13, 23, 19, 28], fill=GOLD, outline=DARK)
    return img


def bars():
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Three plates, the way the BAR symbol stacks on a real strip.
    for i in range(3):
        top = 4 + i * 8
        d.rectangle([4, top, 28, top + 6], fill=PLATE, outline=GOLD)
        d.line([(7, top + 3), (25, top + 3)], fill=GOLD_LIGHT, width=1)
    return img


def cherry():
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.line([(10, 20), (17, 8)], fill=GREEN_DARK, width=2)
    d.line([(22, 22), (17, 8)], fill=GREEN_DARK, width=2)
    shape(d, [(17, 8), (24, 4), (27, 9), (19, 12)], GREEN, GREEN_DARK)
    d.ellipse([4, 17, 16, 29], fill=RED, outline=DARK)
    d.ellipse([16, 19, 29, 31], fill=RED, outline=DARK)
    d.ellipse([7, 19, 9, 21], fill=RED_LIGHT)
    d.ellipse([19, 21, 21, 23], fill=RED_LIGHT)
    return img


def coin():
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([5, 5, 27, 27], fill=GOLD, outline=DARK)
    d.ellipse([9, 9, 23, 23], fill=GOLD_DARK, outline=GOLD_LIGHT)
    d.rectangle([15, 11, 17, 21], fill=GOLD_LIGHT)
    return img


SYMBOLS = {
    "seven": seven(),
    "diamond": diamond(),
    "bell": bell(),
    "bar": bars(),
    "cherry": cherry(),
    "coin": coin(),
}

if __name__ == "__main__":
    import os

    os.makedirs(OUT, exist_ok=True)
    for name, img in SYMBOLS.items():
        img.save("%s/%s.png" % (OUT, name))
        print("wrote %s/%s.png" % (OUT, name))
