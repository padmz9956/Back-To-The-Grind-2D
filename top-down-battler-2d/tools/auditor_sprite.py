"""Build the Auditor's world sprite and talk portrait.

Run from the project root:

    python3 tools/auditor_sprite.py

WHY A TOOL: The Auditor is the boss arc's mini boss. He stands at the plaza and
faces Theodore in a conversation, so he needs the same two pieces Takeda and the
Boss carry: a 56 px outlined world body and a 192x236 chest-up portrait.

There is no photo for him, so the figure is drawn here from flat shapes: a grey
suit, white shirt, dull red tie, grey hair, a green eyeshade and a clipboard.
The same drawing feeds tools/auditor_battle.py, so the man at the plaza is the
man in the fight. The world body is shrunk to 54 px of figure and outlined by
samurai_sprite.outlined(), which adds the 1 px ring for the 56 px height.
"""
from PIL import Image, ImageDraw, ImageFilter

from samurai_sprite import outlined

BODY = "assets/sprites/auditor_overworld.png"
PORTRAIT = "assets/sprites/auditor_portrait.png"
PORTRAIT_SIZE = (192, 236)
HEIGHT = 54

SUIT = (86, 92, 102, 255)
SUIT_DARK = (62, 68, 78, 255)
SUIT_LIGHT = (112, 120, 132, 255)
SHIRT = (224, 226, 218, 255)
TIE = (122, 52, 52, 255)
SKIN = (206, 164, 132, 255)
SKIN_SHADOW = (176, 134, 104, 255)
HAIR = (168, 170, 168, 255)
SHOE = (42, 42, 46, 255)
VISOR = (64, 140, 74, 232)
VISOR_LIGHT = (128, 196, 128, 210)
VISOR_BAND = (44, 96, 52, 255)
PAPER = (238, 232, 206, 255)
BOARD = (128, 92, 52, 255)
CLIP = (176, 178, 182, 255)
INK = (110, 108, 98, 255)


def full_figure(scale: int = 4) -> Image.Image:
    """The whole standing figure, 90x280 units at `scale` pixels each."""
    img = Image.new("RGBA", (90 * scale, 280 * scale), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def r(x0, y0, x1, y1, color):
        d.rectangle([x0 * scale, y0 * scale, x1 * scale, y1 * scale], fill=color)

    def poly(points, color):
        d.polygon([(x * scale, y * scale) for x, y in points], fill=color)

    def oval(x0, y0, x1, y1, color):
        d.ellipse([x0 * scale, y0 * scale, x1 * scale, y1 * scale], fill=color)

    # Shoes and trousers.
    r(24, 258, 40, 270, SHOE)
    r(50, 258, 66, 270, SHOE)
    r(26, 200, 40, 260, SUIT_DARK)
    r(50, 200, 64, 260, SUIT_DARK)
    # Jacket, shirt and tie.
    poly([(28, 92), (62, 92), (68, 200), (22, 200)], SUIT)
    poly([(38, 94), (52, 94), (45, 150)], SHIRT)
    poly([(43, 108), (47, 108), (49, 148), (45, 158), (41, 148)], TIE)
    poly([(38, 94), (30, 128), (41, 152), (45, 120)], SUIT_LIGHT)
    poly([(52, 94), (60, 128), (49, 152), (45, 120)], SUIT_LIGHT)
    # Arms.
    poly([(28, 96), (22, 104), (18, 168), (27, 172)], SUIT)
    poly([(62, 96), (68, 104), (72, 150), (64, 158)], SUIT)
    # The clipboard held in front of the left side.
    r(8, 148, 33, 208, BOARD)
    r(11, 153, 30, 203, PAPER)
    r(14, 148, 27, 155, CLIP)
    for i in range(4):
        r(15, 164 + i * 9, 27, 167 + i * 9, INK)
    oval(24, 146, 35, 159, SKIN)
    # Neck and head.
    r(40, 82, 50, 98, SKIN_SHADOW)
    oval(30, 26, 60, 86, SKIN)
    oval(31, 22, 59, 46, HAIR)
    oval(27, 48, 34, 62, SKIN_SHADOW)
    # The green eyeshade: band round the head, glass across the brow.
    r(28, 46, 62, 52, VISOR_BAND)
    r(23, 51, 65, 66, VISOR)
    r(26, 54, 62, 58, VISOR_LIGHT)
    # Nose and mouth.
    r(44, 66, 47, 74, SKIN_SHADOW)
    r(39, 78, 51, 81, (120, 80, 70, 255))
    return img


def portrait_image() -> Image.Image:
    """Chest-up portrait drawn at 3x and shrunk to the box's 192x236."""
    s = 3
    w, h = 100, 123
    img = Image.new("RGBA", (w * s, h * s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def r(x0, y0, x1, y1, color):
        d.rectangle([x0 * s, y0 * s, x1 * s, y1 * s], fill=color)

    def poly(points, color):
        d.polygon([(x * s, y * s) for x, y in points], fill=color)

    def oval(x0, y0, x1, y1, color):
        d.ellipse([x0 * s, y0 * s, x1 * s, y1 * s], fill=color)

    # Shoulders and jacket.
    poly([(2, 123), (16, 88), (38, 78), (62, 78), (84, 88), (98, 123)], SUIT)
    poly([(32, 80), (50, 123), (50, 96), (42, 82)], SUIT_LIGHT)
    poly([(68, 80), (50, 123), (50, 96), (58, 82)], SUIT_LIGHT)
    poly([(42, 82), (58, 82), (50, 108)], SHIRT)
    poly([(48, 90), (52, 90), (54, 116), (50, 123), (46, 116)], TIE)
    # Clipboard corner and hand at the right.
    poly([(76, 94), (98, 88), (100, 123), (72, 123)], BOARD)
    poly([(79, 99), (96, 95), (98, 123), (78, 123)], PAPER)
    r(82, 92, 92, 97, CLIP)
    for i in range(3):
        r(81, 104 + i * 6, 96, 106 + i * 6, INK)
    oval(68, 96, 82, 112, SKIN)
    # Neck and head.
    r(42, 62, 58, 86, SKIN_SHADOW)
    oval(26, 8, 74, 74, SKIN)
    oval(25, 5, 75, 34, HAIR)
    oval(21, 36, 29, 54, SKIN_SHADOW)
    oval(71, 36, 79, 54, SKIN_SHADOW)
    # Green eyeshade.
    r(24, 33, 76, 40, VISOR_BAND)
    r(17, 39, 83, 53, VISOR)
    r(21, 42, 79, 46, VISOR_LIGHT)
    # Brows, eyes, nose and mouth.
    r(34, 55, 43, 58, SKIN_SHADOW)
    r(57, 55, 66, 58, SKIN_SHADOW)
    oval(35, 57, 42, 62, (60, 50, 44, 255))
    oval(58, 57, 65, 62, (60, 50, 44, 255))
    r(48, 54, 52, 64, SKIN_SHADOW)
    r(40, 68, 60, 71, (120, 80, 70, 255))
    return img.resize(PORTRAIT_SIZE, Image.LANCZOS)


def main() -> None:
    fig = full_figure(4)
    fig = fig.crop(fig.getbbox())
    w, h = fig.size
    target_w = max(1, round(w * HEIGHT / h))
    body = fig.resize((target_w, HEIGHT), Image.LANCZOS)
    body = body.filter(ImageFilter.UnsharpMask(radius=1.0, percent=110, threshold=2))
    body = outlined(body)
    body.save(BODY)
    print("wrote", BODY, body.size)

    portrait = portrait_image()
    portrait.save(PORTRAIT)
    print("wrote", PORTRAIT, portrait.size)


if __name__ == "__main__":
    main()
