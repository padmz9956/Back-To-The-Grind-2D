"""The mask technique the map art scripts share.

house_mask.py and mart_mask.py both build a walkable mask the same way: grow it
from seeds inside the floor of the render, shrink it to map size, then correct it
with rectangles in map pixels. That technique lives here once. Each map script
keeps only its own tables: the source, the crop, the size, the seeds and the
rectangles.

Run the map scripts from the project root, then re-import the textures:

    python3 tools/house_mask.py
    python3 tools/mart_mask.py
    godot --headless --path . --import
"""
from collections import deque

from PIL import Image, ImageDraw, ImageFilter

DARK = 112                 # luminance below this is an outline: a wall or a fixture edge
SOLID = (255, 0, 255)      # magenta: blocked
WALK = (0, 0, 0)           # black: walkable


def grow(src: Image.Image, size: tuple, seeds: list, dark: int = DARK) -> list:
    """Flood the floor from the seeds, stopping at thick dark bands.

    The growth runs at the render's own resolution, where the outlines round the
    walls and the furniture are still two or three pixels wide and stop it.
    Growing at map size let the fill leak through the softened outlines.
    """
    p = src.load()
    w, h = src.size
    walk = [[False] * w for _ in range(h)]
    sx = w / size[0]
    sy = h / size[1]

    def is_dark(x: int, y: int) -> bool:
        r, g, b = p[x, y]
        return (r * 299 + g * 587 + b * 114) / 1000.0 < dark

    def blocked(x: int, y: int) -> bool:
        # Only thick dark bands stop the growth. The floor's own plank and grout
        # lines are one pixel wide, and treating them as walls cut the floor into
        # strips the hero could not walk along.
        if not is_dark(x, y):
            return False
        neighbours = 0
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                if is_dark(x + dx, y + dy):
                    neighbours += 1
        return neighbours >= 6

    for seed in seeds:
        x0, y0 = int(seed[0] * sx), int(seed[1] * sy)
        if walk[y0][x0] or blocked(x0, y0):
            continue
        walk[y0][x0] = True
        q = deque([(x0, y0)])
        while q:
            x, y = q.popleft()
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and not walk[ny][nx] and not blocked(nx, ny):
                    walk[ny][nx] = True
                    q.append((nx, ny))
    return walk


def build_mask(walk: list, size: tuple, solid_rects: list, walk_rects: list,
               despeckle_px: int = 0, widen_px: int = 0,
               close_px: int = 0) -> Image.Image:
    """Shrink the growth to map size, then apply the corrections.

    solid_rects are painted blocked, walk_rects walkable, in that order, so a
    walk rect can open a doorway the solid rects closed. A `despeckle_px` above
    zero then paints blocked specks smaller than that many map pixels walkable,
    and `widen_px` lets the walkable area eat that many pixels into the blocked
    area, so a floor strip too narrow for the hero's feet box is still a way
    through. A `close_px` above zero then fills any blocked line thinner than
    twice that many pixels, which takes out the rug borders and drawn shadows
    that would otherwise stand across open floor as invisible walls.
    """
    h = len(walk)
    w = len(walk[0])
    flat = bytearray(w * h)
    for y in range(h):
        row = walk[y]
        base = y * w
        for x in range(w):
            if row[x]:
                flat[base + x] = 255
    small = Image.frombytes("L", (w, h), bytes(flat)).resize(size, Image.BOX)
    mask = Image.new("RGB", size, SOLID)
    mask.paste(WALK, (0, 0, size[0], size[1]), small.point(lambda v: 255 if v > 127 else 0))
    paint_rects(mask, solid_rects, SOLID)
    paint_rects(mask, walk_rects, WALK)
    if despeckle_px > 0:
        despeckle(mask, despeckle_px)
    if close_px > 0:
        close_thin_walls(mask, close_px)
    for _ in range(widen_px):
        widen(mask)
    return mask


def paint_rects(mask: Image.Image, rects: list, fill: tuple) -> None:
    """Paint (x0, y0, x1, y1) rectangles, far edges excluded, in place."""
    draw = ImageDraw.Draw(mask)
    for x0, y0, x1, y1 in rects:
        draw.rectangle((x0, y0, x1 - 1, y1 - 1), fill=fill)


def close_thin_walls(mask: Image.Image, radius: int) -> None:
    """Remove blocked lines thinner than `radius * 2` map pixels, in place.

    The growth stops at every drawn line, including ones that are not walls: a
    rug's border, the shadow under a piece of furniture, the seam between two
    floorboards. Each of those becomes a thin wall across open floor, and a thin
    wall is the worst kind: the hero sees nothing and a step is still refused.

    Closing the walkable area (grow it, then shrink it back) fills the blocked
    cell between two walkable ones. It only ever makes blocked cells walkable,
    so it cannot shut a way that was open. Every real wall in these maps is
    thicker than this, and the thin furniture detail it eats sits inside a body
    the hero could not stand on anyway.
    """
    w, h = mask.size
    walk = Image.new("L", (w, h), 0)
    px = mask.load()
    closes = walk.load()
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            if r > 200 and b > 200 and g < 60:
                continue
            closes[x, y] = 255
    side = radius * 2 + 1
    filled = walk.filter(ImageFilter.MaxFilter(side)).filter(ImageFilter.MinFilter(side))
    filled_px = filled.load()
    for y in range(h):
        for x in range(w):
            if filled_px[x, y] > 127:
                px[x, y] = WALK


def widen(mask: Image.Image) -> None:
    """Let the walkable area grow one pixel into the blocked area, in place.

    The hero's feet box is 16x8 world pixels: about 11x5 map pixels on a 1.5x
    map. The growth stops at every drawn line two or three pixels wide, so a
    floor strip can come out walkable and still too narrow to walk along, which
    feels like an invisible wall in the middle of the room. One pixel of give on
    each side is invisible in play and far less than any wall in the art.
    """
    px = mask.load()
    w, h = mask.size
    grows = []
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            if r > 200 and b > 200 and g < 60:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h:
                    nr, ng, nb = px[nx, ny]
                    if nr > 200 and nb > 200 and ng < 60:
                        grows.append((nx, ny))
    for nx, ny in grows:
        px[nx, ny] = WALK


def despeckle(mask: Image.Image, max_area: int) -> None:
    """Paint blocked specks walkable, in place.

    The floor art is full of small dark details: plank knots, the seams between
    boards, the shadow along a rug. The growth flows around each one, so it ends
    up as an island of collision in the middle of open floor, and the hero has
    to walk a zig-zag round something he cannot see. Nothing on the floor is
    meant to be that small, so any blocked area below `max_area` map pixels is a
    detail and not an object.
    """
    px = mask.load()
    w, h = mask.size

    def is_solid(x: int, y: int) -> bool:
        r, g, b = px[x, y]
        return r > 200 and b > 200 and g < 60

    seen = [[False] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            if seen[y][x] or not is_solid(x, y):
                continue
            blob = [(x, y)]
            seen[y][x] = True
            i = 0
            while i < len(blob):
                cx, cy = blob[i]
                i += 1
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny][nx] and is_solid(nx, ny):
                        seen[ny][nx] = True
                        blob.append((nx, ny))
            # A blob that reaches the map edge is the outside of the building,
            # not a speck on the floor.
            if len(blob) >= max_area:
                continue
            if any(bx in (0, w - 1) or by in (0, h - 1) for bx, by in blob):
                continue
            for bx, by in blob:
                px[bx, by] = WALK
