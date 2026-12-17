"""Build the company boss's world sprite and talk portrait from tools/BossNPC.jpg.

Run from the project root:

    python3 tools/boss_sprite.py

WHY A TOOL: the boss stands in the town plaza and faces the hero in a
conversation, so he needs the same two pieces Takeda carries: a 56 px world
body and a 192x236 chest-up portrait. Cutting both from one drawing keeps them
the same person and the same style as the hero and the shop keeper.

The drawing is on a white page. This cuts the page away, trims to the figure,
and then:

  - the body is shrunk to 54 px of figure and given a 1 px outline: 56 px with
    the outline, the same height as the hero and Takeda;
  - the portrait is the top of the figure, cut to the box's 192x236 so head and
    chest fill it like every other portrait.
"""
from PIL import Image, ImageFilter

from samurai_sprite import cut_page, outlined

SRC = "tools/BossNPC.jpg"
BODY = "assets/sprites/boss_overworld.png"
PORTRAIT = "assets/sprites/boss_portrait.png"

# The figure before the outline adds a pixel on each side: 54 + 2 = 56 tall.
HEIGHT = 54
PORTRAIT_SIZE = (192, 236)


def main() -> None:
    fig = cut_page(Image.open(SRC))
    fig = fig.crop(fig.getbbox())

    # The world body: the whole figure, shrunk and outlined like the hero.
    w, h = fig.size
    target_w = max(1, round(w * HEIGHT / h))
    body = fig.resize((target_w, HEIGHT), Image.LANCZOS)
    body = body.filter(ImageFilter.UnsharpMask(radius=1.0, percent=110, threshold=2))
    body = outlined(body)
    body.save(BODY)
    print("wrote", BODY, body.size)

    # The portrait: head and chest, in the shape of the portrait the box draws.
    crop_h = min(fig.height, round(fig.width * PORTRAIT_SIZE[1] / PORTRAIT_SIZE[0]))
    portrait = fig.crop((0, 0, fig.width, crop_h)).resize(PORTRAIT_SIZE, Image.LANCZOS)
    portrait.save(PORTRAIT)
    print("wrote", PORTRAIT, portrait.size)


if __name__ == "__main__":
    main()
