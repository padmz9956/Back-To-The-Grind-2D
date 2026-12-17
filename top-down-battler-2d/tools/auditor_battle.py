"""Build the Auditor's battle sprite from the same drawing as his town sprite.

Run from the project root:

    python3 tools/auditor_battle.py

WHY A TOOL: the Auditor mini boss fight uses Takeda's battle-view layout (the
front view the street fighters and Takeda carry into a fight, 195 px tall with
the feet on the bottom edge), with the Auditor's own art: grey suit, green
eyeshade and clipboard. tools/auditor_sprite.py owns the drawing, so the man at
the plaza is the man in the fight. No outline: the battle art is drawn in the
illustrated style, not the pixel-outlined town style.
"""
from PIL import Image, ImageFilter

from auditor_sprite import full_figure

FRONT = "assets/battle/auditor_front.png"
# The same height as takeda_front.png, brawler_front.png and hoodlum_front.png.
HEIGHT = 195


def main() -> None:
    fig = full_figure(4)
    fig = fig.crop(fig.getbbox())
    w, h = fig.size
    target_w = max(1, round(w * HEIGHT / h))
    front = fig.resize((target_w, HEIGHT), Image.LANCZOS)
    front = front.filter(ImageFilter.UnsharpMask(radius=1.0, percent=110, threshold=2))
    front.save(FRONT)
    print("wrote", FRONT, front.size)


if __name__ == "__main__":
    main()
