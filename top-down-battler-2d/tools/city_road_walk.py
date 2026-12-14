"""Open the roadways and the pavements of the city collision mask.

The mask is a magenta/black picture, and magenta blocks. Much of it was painted
over ground the hero has to cross: the centre lines, the crosswalk bars, the
kerbs, the paving seams and the soft edge round every marking. Each one is an
invisible wall, and the hero stops dead in the middle of an empty street.

This script only ever opens ground. Nothing is made solid, and a pixel is opened
only when all three hold:

  * it is within `REACH` map pixels of ground that is walkable in the mask. That
    reach covers a painted line and the blend round it, and it cannot get inside
    a building, a shop floor or a car.
  * it is not painted as a drawn object: no strong colour of its own, no solid
    shadow. Fences, lamp posts, cars and shop windows stay solid.
  * it is painted as flat ground -- tarmac, a marking, a kerb, a paving tile --
    or it is a thin line with walkable ground on both sides.

Both of the last two parts are needed: the paint test takes the wide crosswalk
bars, the thin test takes the one-pixel blend at the edge of every marking.

Run from the project root, then re-import the texture:

    python3 tools/city_road_walk.py
    godot --headless --path . --import

The reach is measured from the mask as it is read, so run this once, on the
mask that came with the project. A second run reaches a little further.
"""
from collections import deque

from PIL import Image

ART = "assets/maps/city1.png"
MASK = "assets/maps/city1MAGENTA.png"

TARMAC = (121, 126, 130)    # the road's flat grey, and the room for its noise
TARMAC_SPREAD = 12
YELLOW = (170, 140, 150)    # a yellow line is at least R, G and at most B
YELLOW_MIN_R_B = 50         # and this far from grey
GROUND_LUM = 150            # light neutral paint: kerbs, paving tiles, white
GROUND_SPREAD = 22
OBJECT_SPREAD = 40          # a drawn object: strong colour of its own
OBJECT_LUM = 85             # or solid shadow
REACH = 4                   # map px from walkable ground
THIN = 4                    # map px either side of a line


def luminance(c):
    return (c[0] * 299 + c[1] * 587 + c[2] * 114) / 1000.0


def is_solid(c):
    return c[0] > 200 and c[2] > 200 and c[1] < 60


def is_ground_paint(c):
    """True for paint that lies flat on the ground: tarmac, markings, kerbs."""
    if all(abs(c[i] - TARMAC[i]) <= TARMAC_SPREAD for i in range(3)):
        return True
    if luminance(c) >= GROUND_LUM and max(c) - min(c) <= GROUND_SPREAD:
        return True
    return (c[0] >= YELLOW[0] and c[1] >= YELLOW[1] and c[2] <= YELLOW[2]
            and c[0] - c[2] >= YELLOW_MIN_R_B)


def is_object_paint(c):
    """A drawn object's own paint. A marking is ground paint, not this, even when
    it is a strong colour: the yellow centre line is a marking."""
    if is_ground_paint(c):
        return False
    return max(c) - min(c) >= OBJECT_SPREAD or luminance(c) < OBJECT_LUM


def ground_reach(solid, w, h):
    """Distance in map px to the nearest walkable pixel, up to REACH."""
    reach = [[REACH + 1] * w for _ in range(h)]
    queue = deque()
    for y in range(h):
        for x in range(w):
            if not solid[y][x]:
                reach[y][x] = 0
                queue.append((x, y))
    while queue:
        cx, cy = queue.popleft()
        step = reach[cy][cx] + 1
        if step > REACH:
            continue
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = cx + dx, cy + dy
            if 0 <= nx < w and 0 <= ny < h and reach[ny][nx] > step:
                reach[ny][nx] = step
                queue.append((nx, ny))
    return reach


def is_thin(solid, x, y, w, h):
    """True when walkable ground is close by on both sides of the pixel."""
    left = any(not solid[y][i] for i in range(max(0, x - THIN), x))
    right = any(not solid[y][i] for i in range(x + 1, min(w, x + THIN + 1)))
    up = any(not solid[i][x] for i in range(max(0, y - THIN), y))
    down = any(not solid[i][x] for i in range(y + 1, min(h, y + THIN + 1)))
    return (left and right) or (up and down)


def main() -> None:
    art = Image.open(ART).convert("RGB")
    art_px = art.load()
    w, h = art.size
    mask = Image.open(MASK).convert("RGB")
    mask_px = mask.load()

    solid = [[is_solid(mask_px[x, y]) for x in range(w)] for y in range(h)]
    reach = ground_reach(solid, w, h)

    # The verdicts are all read from `solid` as it stands, so opening one pixel
    # never changes the verdict on the next.
    opened = []
    for y in range(h):
        for x in range(w):
            if not solid[y][x] or reach[y][x] > REACH:
                continue
            if is_object_paint(art_px[x, y]) or not (
                    is_ground_paint(art_px[x, y]) or is_thin(solid, x, y, w, h)):
                continue
            opened.append((x, y))

    out_px = mask.load()
    for x, y in opened:
        out_px[x, y] = (0, 0, 0)
    mask.save(MASK)
    print("opened %d px" % len(opened))


if __name__ == "__main__":
    main()
