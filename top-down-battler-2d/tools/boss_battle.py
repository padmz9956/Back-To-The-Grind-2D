"""Build the company boss's battle sprite from tools/BossNPC.jpg.

Run from the project root:

    python3 tools/boss_battle.py

WHY A TOOL: the boss fight uses Takeda's battle-view layout (the front view the
street fighters and Takeda carry into a fight, 195 px tall with the feet on the
bottom edge), with a new sprite and its own palette. The drawing is the same one
the town body and talk portrait come from (tools/boss_sprite.py), so the man in
the office is the man in the fight.

The page is cut away by samurai_sprite.cut_page(); the figure is trimmed and
shrunk to the battle height. No outline: the battle art is drawn in the
illustrated style, not the pixel-outlined town style.
"""
from PIL import Image, ImageFilter

from samurai_sprite import cut_page

SRC = "tools/BossNPC.jpg"
FRONT = "assets/battle/boss_front.png"
# The same height as takeda_front.png, brawler_front.png and hoodlum_front.png.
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
