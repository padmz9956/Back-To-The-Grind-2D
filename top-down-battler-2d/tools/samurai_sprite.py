"""Build Takeda's world sprite and talk portrait from the uploaded drawing.

Run from the project root:

    python3 tools/samurai_sprite.py

WHY A TOOL: the same drawing is used at two sizes, the 56 px body that stands in
the town and the 192x236 chest-up face in a conversation. Cutting both from one
source keeps them the same person and the same style as the hero and the shop
keeper (tools/shop_owner_sprite.py, tools/make_outfit_art.py).

The drawing is on a white page. This cuts the page away, trims to the figure,
and then:

  - the body is shrunk to 54 px of figure and given a 1 px outline: 56 px with
    the outline, the same height as the hero and the two fighters;
  - the portrait is the top of the figure, cut to the box's 192x236 so head and
    chest fill it like every other portrait.

Do not replace this with hand-drawn pixel art: the portrait and the world
sprite must be the same person.
"""
from collections import deque

from PIL import Image, ImageChops, ImageFilter, ImageOps

SRC = "tools/SamuraiNPC.png"
BODY = "assets/sprites/samurai_overworld.png"
PORTRAIT = "assets/sprites/samurai_portrait.png"

# The figure before the outline adds a pixel on each side: 54 + 2 = 56 tall.
HEIGHT = 54
PORTRAIT_SIZE = (192, 236)
# Every channel above this is the drawing's white page.
PAGE = 232
# One transparent colour, so the outline and the shrunk edge share a colour and
# no white halo is left round the figure.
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


def outlined(fig: Image.Image) -> Image.Image:
    """Ring the figure with a 1 px outline on a transparent margin."""
    # A transparent margin, so the outline has room to sit outside the figure
    # instead of being cut off at the canvas edge.
    fig = ImageOps.expand(fig, 1, fill=OUTLINE + (0,))
    alpha = fig.split()[3].point(lambda v: 255 if v > 110 else 0)
    ring = ImageChops.subtract(alpha.filter(ImageFilter.MaxFilter(3)), alpha)
    outline = Image.new("RGBA", fig.size, OUTLINE + (0,))
    outline.putalpha(ring)
    return Image.alpha_composite(outline, fig)


def main() -> None:
    fig = cut_page(Image.open(SRC))
    fig = fig.crop(fig.getbbox())

    # The world body: the whole figure, shrunk and outlined like the hero.
    w, h = fig.size
    target_w = max(1, round(w * HEIGHT / h))
    body = fig.resize((target_w, HEIGHT), Image.LANCZOS)
    # The shrink softens the face and the scabbard. Put some of the edge back in
    # the figure's own colours before the outline is drawn.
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
