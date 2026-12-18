"""Build the Auditor's world sprite and talk portrait.

Run from the project root:

    python3 tools/auditor_sprite.py

WHY A TOOL: The Auditor is the boss arc's mini boss. He stands on the city street and
faces Theodore in a conversation, so he needs the same two pieces Takeda and the
Boss carry: a 56 px outlined world body and a 192x236 chest-up portrait.

The drawing is tools/AuditorNPC.jpg, a Game Boy Advance style anime pixel
drawing: silver hair, a green eyeshade, a charcoal suit, a red tie and a
clipboard. The white page is cut away by samurai_sprite.cut_page(), the same cut
Takeda's art uses. The same drawing feeds tools/auditor_battle.py, so the man at
the city street is the man in the fight.
"""
from PIL import Image, ImageFilter

from samurai_sprite import cut_page, outlined

SRC = "tools/AuditorNPC.jpg"
BODY = "assets/sprites/auditor_overworld.png"
PORTRAIT = "assets/sprites/auditor_portrait.png"
PORTRAIT_SIZE = (192, 236)
# The figure inside the 1 px outline: 14 + 2 = 16 wide, 54 + 2 = 56 tall.
HEIGHT = 54
WIDTH = 14
# The arms and clipboard make the drawing wider than the face, so the portrait
# takes the middle 70% of its width to keep head and chest large in the box.
PORTRAIT_ZOOM = 0.70


def cut_figure() -> Image.Image:
    """The whole figure with the white page cut away and trimmed."""
    fig = cut_page(Image.open(SRC))
    return fig.crop(fig.getbbox())


def main() -> None:
    fig = cut_figure()

    # The world body: the whole figure, shrunk to fit the outline.
    body = fig.resize((WIDTH, HEIGHT), Image.LANCZOS)
    body = body.filter(ImageFilter.UnsharpMask(radius=1.0, percent=110, threshold=2))
    body = outlined(body)
    body.save(BODY)
    print("wrote", BODY, body.size)

    # The portrait: the top of the figure, centered on the head, in the box's
    # 192x236 shape.
    crop_w = round(fig.width * PORTRAIT_ZOOM)
    crop_h = min(fig.height, round(crop_w * PORTRAIT_SIZE[1] / PORTRAIT_SIZE[0]))
    x0 = round((fig.width - crop_w) / 2)
    portrait = fig.crop((x0, 0, x0 + crop_w, crop_h)).resize(PORTRAIT_SIZE, Image.LANCZOS)
    portrait.save(PORTRAIT)
    print("wrote", PORTRAIT, portrait.size)


if __name__ == "__main__":
    main()
