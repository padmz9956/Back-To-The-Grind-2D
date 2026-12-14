"""Open the city mask where the art shows a pole or paint the hero walks through.

Complaints from play: the lamp posts, stoplights and the telephone pole at the
crossroads stopped him and he had to walk round them; the yellow paint on the
road stopped him, as if a line of dashes were a wall; and the casino's red carpet
stopped him short of its doors.

Only those three things are opened. Everything else that the mask blocks stays
blocked, because a bin, a bench, a planter or a car is an obstacle the player
sees and walks round:

  * A pole is at most 34 px wide and at least twice as tall as it is wide. That
    shape is what tells a post from a bin or a planter, which are nearly as wide
    as they are tall. 34 px is the telephone pole's crossbar.
  * Paint is a short, flat island of the marking's own cream colour. The mask's
    speckle is left as it was.
  * The carpet is opened by its own rectangle, from the rug up under the doors.

Run it on the shipped mask, or the numbers it prints mix with the last run.

    python3 tools/city_mask_fix.py
    godot --headless --path . --import
"""
from PIL import Image

MASK = "assets/maps/city1MAGENTA.png"
ART = "assets/maps/city1.png"
WALK = (0, 0, 0)

## A pole: at most this wide, at least this tall, at least twice as tall as it is
## wide, and no bigger than this. Anything thinner than three pixels is a seam in
## the art, not a thing the player can see and walk round.
POLE_WIDTH = 34
POLE_MIN_WIDTH = 3
POLE_HEIGHT = 16
POLE_AREA = 1400

## Road paint: a dash is 1 to 3 rows tall and a few pixels across, often broken
## into fragments by the mask's own edge. A fragment left solid still stops the
## hero's feet, so small pieces count too. Its colour is what keeps this from
## opening the speckle elsewhere: only a marking is cream, red well above blue.
PAINT_HEIGHT = 4
PAINT_WIDTH = 24
PAINT_MIN_AREA = 2
PAINT_RED_MIN = 150
PAINT_RED_OVER_BLUE = 40

## How far green has to run ahead of red and blue before a pixel counts as a
## plant. Foliage is never opened, whether it is a pole-shaped sapling or paint.
FOLIAGE = 12

# The casino's rug, up under the doors.
WALK_RECTS = [
    (710, 250, 772, 296),
]


def solid(r: int, g: int, b: int) -> bool:
    return r > 90 and b > 90 and g < 45


def bounds(cells) -> tuple:
    """(left, top, width, height) of an island, in map pixels."""
    xs = [x for x, _ in cells]
    ys = [y for _, y in cells]
    return min(xs), min(ys), max(xs) - min(xs) + 1, max(ys) - min(ys) + 1


def green_share(art_px, cells) -> float:
    green = 0
    for x, y in cells:
        r, g, b = art_px[x, y]
        if g > r + FOLIAGE and g > b + FOLIAGE:
            green += 1
    return float(green) / float(len(cells))


def pole_like(cells) -> bool:
    width, height = bounds(cells)[2:]
    return (POLE_MIN_WIDTH <= width <= POLE_WIDTH and height >= POLE_HEIGHT
            and height >= width * 2 and len(cells) <= POLE_AREA)


def paint_like(cells, art_px) -> bool:
    width, height = bounds(cells)[2:]
    if height > PAINT_HEIGHT or width > PAINT_WIDTH or len(cells) < PAINT_MIN_AREA:
        return False
    cream = 0
    for x, y in cells:
        r, g, b = art_px[x, y]
        if r >= PAINT_RED_MIN and r - b >= PAINT_RED_OVER_BLUE:
            cream += 1
    return cream * 2 > len(cells)


def open_islands(px, art_px, w: int, h: int) -> tuple:
    """Paint the poles and the paint walkable; return (poles, paint) opened."""
    seen = bytearray(w * h)
    poles = []
    paint = []
    for y in range(h):
        for x in range(w):
            if seen[y * w + x] or not solid(*px[x, y]):
                continue
            island = [(x, y)]
            seen[y * w + x] = 1
            i = 0
            while i < len(island):
                cx, cy = island[i]
                i += 1
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < w and 0 <= ny < h and not seen[ny * w + nx] and solid(*px[nx, ny]):
                        seen[ny * w + nx] = 1
                        island.append((nx, ny))
            is_pole = pole_like(island)
            if not is_pole and not paint_like(island, art_px):
                continue
            if green_share(art_px, island) > 0.5:
                continue
            for bx, by in island:
                px[bx, by] = WALK
            (poles if is_pole else paint).append(bounds(island))
    return poles, paint


def main() -> None:
    image = Image.open(MASK).convert("RGB")
    px = image.load()
    art_px = Image.open(ART).convert("RGB").load()
    w, h = image.size
    poles, paint = open_islands(px, art_px, w, h)
    for x0, y0, x1, y1 in WALK_RECTS:
        for y in range(y0, y1):
            for x in range(x0, x1):
                px[x, y] = WALK
    image.save(MASK)

    print(f"{MASK}: {len(poles)} poles and {len(paint)} paint marks opened, "
          f"{len(WALK_RECTS)} rects opened")
    for name, opened in (("pole", poles), ("paint", paint)):
        for x, y, pw, ph in opened:
            print(f"  {name:5} at ({x:4d},{y:4d}) {pw:2d}x{ph:3d}")


if __name__ == "__main__":
    main()
