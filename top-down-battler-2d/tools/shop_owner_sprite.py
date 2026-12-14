"""Build the shop owner's world sprite from the uploaded drawing.

Run from the project root:

    python3 tools/shop_owner_sprite.py

The drawing is 473x865 of painted detail: a cap, glasses, a grin and a green
apron. This cuts the white page away, trims the page down to the figure, and
shrinks it to 64 px tall, the hero's 56 px plus a little. At that size the apron
and the glasses still read, and a 1 px outline holds the shape against the busy
painted shop floor.

Do not replace this with hand-drawn pixel art: the shops use the uploaded
drawing everywhere else, and the keeper must be the same person there. The
portrait is the drawing cut to 192x236, where the detail fits.
"""
from collections import deque

from PIL import Image, ImageChops, ImageFilter, ImageOps

SRC = "tools/GenericShopOwner.jpeg"
OUT = "assets/sprites/shop_owner_overworld.png"

# The sprite is 64 px tall once outlined, against the hero's 56. HEIGHT is the
# figure before the outline adds a pixel on each side.
HEIGHT = 62
# Every channel above this is the drawing's white page. The shirt is light grey,
# so the cut goes by the darkest channel and stops before it.
PAGE = 232
# One transparent colour, so the shrink blends the figure's edge into the
# outline below instead of leaving a white halo round it.
OUTLINE = (30, 28, 32)


def cut_page(img: Image.Image) -> Image.Image:
    """Return the drawing with its white page turned transparent."""
    img = img.convert("RGB")
    w, h = img.size
    px = img.load()

    def is_page(x: int, y: int) -> bool:
        r, g, b = px[x, y]
        return min(r, g, b) >= PAGE

    # The page is one connected area round the figure, but the figure splits it
    # at the ankles, so flood in from every border pixel that is page.
    seen = [[False] * w for _ in range(h)]
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if not seen[y][x] and is_page(x, y):
                seen[y][x] = True
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            if not seen[y][x] and is_page(x, y):
                seen[y][x] = True
                q.append((x, y))
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < w and 0 <= ny < h and not seen[ny][nx] and is_page(nx, ny):
                seen[ny][nx] = True
                q.append((nx, ny))

    out = Image.new("RGBA", (w, h), OUTLINE + (0,))
    src = out.load()
    for y in range(h):
        row = seen[y]
        for x in range(w):
            r, g, b = px[x, y]
            src[x, y] = (r, g, b, 0) if row[x] else (r, g, b, 255)
    return out


def main() -> None:
    fig = cut_page(Image.open(SRC))
    fig = fig.crop(fig.getbbox())

    w, h = fig.size
    target_w = max(1, round(w * HEIGHT / h))
    fig = fig.resize((target_w, HEIGHT), Image.LANCZOS)
    # The shrink softens the glasses and the grin. Put some of the edge back, in
    # the figure's own colours, before the outline is drawn.
    fig = fig.filter(ImageFilter.UnsharpMask(radius=1.0, percent=110, threshold=2))
    # A transparent margin, so the outline below has room to sit outside the
    # figure instead of being cut off at the canvas edge.
    fig = ImageOps.expand(fig, 1, fill=OUTLINE + (0,))

    alpha = fig.split()[3].point(lambda v: 255 if v > 110 else 0)
    ring = ImageChops.subtract(alpha.filter(ImageFilter.MaxFilter(3)), alpha)
    outline = Image.new("RGBA", fig.size, OUTLINE + (0,))
    outline.putalpha(ring)
    fig = Image.alpha_composite(outline, fig)

    fig.save(OUT)
    print("wrote", OUT, fig.size)


if __name__ == "__main__":
    main()
