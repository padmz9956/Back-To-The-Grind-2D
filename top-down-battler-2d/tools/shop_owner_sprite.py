"""Build the shop owner's world sprite from the uploaded drawing.

Run from the project root:

    python3 tools/shop_owner_sprite.py

The drawing is 473x865 of painted detail: a cap, glasses, a grin and a green
apron. This cuts the white page away, trims the page down to the figure, and
shrinks it to 56 px tall, like every other world body. At that size the apron
and the glasses still read, and a 1 px outline holds the shape against the busy
painted shop floor.

Do not replace this with hand-drawn pixel art: the shops use the uploaded
drawing everywhere else, and the keeper must be the same person there. The
portrait is the drawing cut to 192x236, where the detail fits.
"""
from PIL import Image, ImageFilter

from samurai_sprite import cut_page, outlined

SRC = "tools/GenericShopOwner.jpeg"
OUT = "assets/sprites/shop_owner_overworld.png"

# The figure before the outline adds a pixel on each side: 54 + 2 = 56 tall.
HEIGHT = 54


def main() -> None:
    fig = cut_page(Image.open(SRC))
    fig = fig.crop(fig.getbbox())

    w, h = fig.size
    target_w = max(1, round(w * HEIGHT / h))
    fig = fig.resize((target_w, HEIGHT), Image.LANCZOS)
    # The shrink softens the glasses and the grin. Put some of the edge back, in
    # the figure's own colours, before the outline is drawn.
    fig = fig.filter(ImageFilter.UnsharpMask(radius=1.0, percent=110, threshold=2))
    fig = outlined(fig)

    fig.save(OUT)
    print("wrote", OUT, fig.size)


if __name__ == "__main__":
    main()
