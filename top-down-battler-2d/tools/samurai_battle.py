"""Build Takeda's battle sprite from the uploaded drawing.

Run from the project root:

    python3 tools/samurai_battle.py

WHY A TOOL: the duel with Takeda is a real battle, so he needs the same front
view the two street fighters carry into a fight (assets/battle/brawler_front.png
and hoodlum_front.png are both 195 px tall, feet on the bottom edge). The
drawing is the same source the town body and talk portrait come from
(tools/SamuraiNPC.png, through tools/samurai_sprite.py), so the man in the fight
is the man in the park.

The page is cut away by samurai_sprite.cut_page(); the figure is trimmed and
shrunk to the battle height. No outline: the battle art is drawn in the
illustrated style, not the pixel-outlined town style.
"""
from PIL import Image, ImageFilter

from samurai_sprite import cut_page

SRC = "tools/SamuraiNPC.png"
FRONT = "assets/battle/takeda_front.png"
# The same height as brawler_front.png and hoodlum_front.png.
HEIGHT = 195


def main() -> None:
    fig = cut_page(Image.open(SRC))
    fig = fig.crop(fig.getbbox())
    w, h = fig.size
    target_w = max(1, round(w * HEIGHT / h))
    front = fig.resize((target_w, HEIGHT), Image.LANCZOS)
    front = front.filter(ImageFilter.UnsharpMask(radius=1.0, percent=110, threshold=2))
    front.save(FRONT)
    print("wrote", FRONT, front.size)


if __name__ == "__main__":
    main()
