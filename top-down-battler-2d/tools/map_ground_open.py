"""Open the kerbs, seams, road paint and stray paint that the cell grid walls off.

THE PROBLEM: MapCollision averages a map's mask down to cells and calls a cell
solid when a third of it is magenta. A kerb is two or three pixels of light
stone between the road and the pavement, so it becomes a whole solid cell - a
wall of `cell_px * map_scale` world px along a pavement edge, with nothing drawn
that looks like a wall. The same happens with lane paint, the shadow a kerb
casts, and any old edit that left a solid rectangle over plain ground. Every map
builds its collision this way, so every map can have them.

WHAT THIS OPENS, map by map, on the cells the game really builds (the cell size
is the scene's own `cell_px`):

  1. flat ground paint - tarmac, light neutral stone, a marking - reached from
     open ground without crossing anything drawn,
  2. lane paint (a warm yellow, 50 to 80 redder than blue) with road beside it,
  3. a strip of dark neutral shadow one cell thick with walkable ground on both
     sides: a shadow is painted on the ground, not on an object,
  4. the cells inside a map's `open` rects.

Hedges, grass, benches, fences, cars, walls and building outlines are other
colours, or a mix that is not flat paint, so every pass stops at them. Flat paint
that is not ground - a flat roof, an awning, a glass front - is kept solid by the
`keep` rects of its map.

Run from the project root, then re-import the textures:

    python3 tools/map_ground_open.py            # every map
    python3 tools/map_ground_open.py city1      # one map
    godot --headless --path . --import
"""
import re
import sys
from collections import deque

from PIL import Image

## The maps and how far to open each one. The cell a map builds is read from its
## own scene, `cell_px` in scenes/<name>.tscn, so the number lives in one place;
## scripts/map_collision.gd makes it 4 when a scene does not set it.
##
## MODE "full" opens every flat-paint cell reached from open ground. Only the city
## uses it: its stale solid rectangles cover whole squares of road and pavement,
## which a thin-line test cannot see. MODE "thin" opens only a line of flat paint
## or road paint that has walkable ground on both sides, a few cells apart. The
## interiors are mostly flat floor and flat background, so the wide pass would
## open desks, counters and the wall outside the shop; a line between two
## walkable places is the only shape there that is certainly a kerb or a seam.
MAPS = [
    {"name": "city1", "art": "assets/maps/city1.png",
     "mask": "assets/maps/city1MAGENTA.png", "mode": "full",
          "keep": [
         # Flat paint that is not ground.
         (772, 532, 902, 610),    # the store's roof and air units
         (228, 112, 340, 140),    # the awning over the gas pumps
         (368, 366, 506, 428),    # the diner's roof
         # Thin dark or pale bands that the spread treats as ground or shadow.
         (92, 406, 190, 428),     # the roof edge of the house north of the west road
         (930, 205, 1022, 250),   # the office's glass front
         (368, 148, 402, 182),    # the glass roofs of the parked cars
         # The pale wooden walls of the house in the south east. The spread took
         # them for paving, and its rooms are already solid, so he stood in a
         # house wall.
         (984, 776, 1084, 862),
     ],
     "open": [
         # Plain public paving a stale edit left solid: the pavement on the south
         # side of the west road, and the kerb line above it.
         (64, 372, 228, 404),
         # A one-cell line of pale stone across the pavement in front of the shop
         # row on the north side: he can already stand on both sides of it, so it
         # is a kerb and not a wall. It runs east to the office plot, where the
         # art turns green; the green test keeps that part solid.
         (880, 288, 958, 298),
     ]},
    {"name": "overworld", "art": "assets/maps/gameMaptopdown.png",
     "mask": "assets/maps/gameMaptopdownMAGENTA.png", "mode": "thin",
     "keep": [], "open": []},
    {"name": "mart", "art": "assets/maps/mart.png",
     "mask": "assets/maps/martMAGENTA.png", "mode": "thin",
     "keep": [], "open": []},
    {"name": "casino", "art": "assets/maps/casino.png",
     "mask": "assets/maps/casinoMAGENTA.png", "mode": "thin",
     "keep": [], "open": []},
    {"name": "office", "art": "assets/maps/office.png",
     "mask": "assets/maps/officeMAGENTA.png", "mode": "thin",
     "keep": [], "open": []},
    {"name": "theodore_house", "art": "assets/maps/theodore_house.png",
     "mask": "assets/maps/theodore_houseMAGENTA.png", "mode": "thin",
     "keep": [], "open": []},
]

DEFAULT_CELL = 4
CELL_LINE = re.compile(r"^cell_px = (\d+)$", re.M)


def scene_cell(name):
    """The cell this map's scene builds: its own `cell_px`, or the default."""
    with open("scenes/%s.tscn" % name) as scene:
        found = CELL_LINE.search(scene.read())
    return int(found.group(1)) if found else DEFAULT_CELL


SOLID_RATIO = 0.35

TARMAC = (121, 126, 130)
TARMAC_SPREAD = 14
GROUND_LUM = 145          # light neutral stone: kerbs, paving, white paint
GROUND_SPREAD = 30
DARK_LUM = 70             # below this is shadow or an outline, not paint

## A cell is flat paint when this many of its pixels are ground paint. A 2 px
## cell holds a 2 px kerb and its own outline, so it needs a lower share than a
## 4 px cell before the same kerb is paint rather than wall.
FLAT_PIXELS = 0.75
SMALL_CELL = 2
FLAT_PIXELS_SMALL = 0.5
MARKING_LUM = 130
## A dash is narrow, so the cells at its ends carry only a few of its pixels.
MARKING_PIXELS = 0.3


def luminance(c):
    return (c[0] * 299 + c[1] * 587 + c[2] * 114) / 1000.0


def ground_paint(c):
    """Flat paint on the ground: tarmac, a kerb, paving, a marking."""
    if all(abs(c[i] - TARMAC[i]) <= TARMAC_SPREAD for i in range(3)):
        return True
    if luminance(c) >= GROUND_LUM and max(c) - min(c) <= GROUND_SPREAD:
        return not (c[1] > c[0] + 12 and c[1] > c[2] + 12)
    return False


def build_grid(mask, cell):
    """The solid cells the game builds: the mask averaged down to `cell` pixels."""
    w, h = mask.size
    cols, rows = w // cell, h // cell
    small = mask.convert("RGB").resize((cols, rows), Image.BILINEAR)
    px = small.load()
    return [[px[x, y][0] > SOLID_RATIO * 255 and px[x, y][2] > SOLID_RATIO * 255
             and px[x, y][1] < SOLID_RATIO * 0.5 * 255 for x in range(cols)]
            for y in range(rows)]


def open_beside(grid, x, y, dx, dy, cols, rows):
    """True when a walkable cell stands within three cells of (x, y) along `d`."""
    for k in range(1, 4):
        nx, ny = x + dx * k, y + dy * k
        if 0 <= nx < cols and 0 <= ny < rows and grid[ny][nx]:
            return True
    return False


def feet_fit(solid, x, y, cols, rows):
    """True when a 16 by 8 world px foot box stands on this cell."""
    for dy in (-1, 0):
        for dx in (-1, 0, 1):
            gx, gy = x + dx, y + dy
            if gx < 0 or gy < 0 or gx >= cols or gy >= rows:
                return False
            if solid[gy][gx]:
                return False
    return True


def open_map(map_spec):
    cell = scene_cell(map_spec["name"])
    keep = map_spec["keep"]
    open_rects = map_spec["open"]
    art = Image.open(map_spec["art"]).convert("RGB")
    mask = Image.open(map_spec["mask"]).convert("RGB")
    solid = build_grid(mask, cell)
    rows = len(solid)
    cols = len(solid[0])
    art_px = art.load()
    free = [[feet_fit(solid, x, y, cols, rows) for x in range(cols)] for y in range(rows)]

    def in_rects(rects, x, y):
        """True when this cell's centre falls inside one of the map px rects."""
        px, py = x * cell + cell // 2, y * cell + cell // 2
        return any(x0 <= px < x1 and y0 <= py < y1 for x0, y0, x1, y1 in rects)

    def kept_solid(x, y):
        return in_rects(keep, x, y)

    def pixels(x, y):
        for py in range(y * cell, y * cell + cell):
            for px in range(x * cell, x * cell + cell):
                yield art_px[px, py]

    def paint_share():
        """How much of a cell must be paint before the cell counts as paint."""
        return FLAT_PIXELS_SMALL if cell <= SMALL_CELL else FLAT_PIXELS

    def flat(x, y):
        n = sum(1 for c in pixels(x, y) if ground_paint(c) and luminance(c) >= DARK_LUM)
        return n >= paint_share() * cell * cell

    def marking(x, y):
        """Lane paint: a warm yellow 50 to 80 redder than it is blue."""
        if not (0 <= x < cols and 0 <= y < rows):
            return False
        n = sum(1 for c in pixels(x, y)
                if c[0] >= MARKING_LUM and c[0] - c[2] >= 35 and c[2] <= 155
                and c[1] >= c[2] + 10)
        return n >= MARKING_PIXELS * cell * cell

    def road_cell(x, y):
        if not (0 <= x < cols and 0 <= y < rows):
            return False
        n = sum(1 for c in pixels(x, y)
                if all(abs(c[i] - TARMAC[i]) <= TARMAC_SPREAD for i in range(3)))
        return n >= 0.25 * cell * cell

    def dash(x, y):
        return sum(1 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                   if road_cell(x + dx, y + dy)) >= 2

    opened = set()
    seen = set()
    queue = deque()
    for y in range(rows):
        for x in range(cols):
            if not solid[y][x]:
                seen.add((x, y))
                queue.append((x, y))

    if map_spec["mode"] == "thin":
        # A line of flat paint with room for his feet on both sides of it, or
        # road paint with road beside it. Nothing thick can pass, so a desk, a
        # counter or the wall outside a shop keeps its collision.
        for _ in range(2):
            grew = 0
            for y in range(rows):
                for x in range(cols):
                    if not solid[y][x] or (x, y) in opened or kept_solid(x, y):
                        continue
                    if (not flat(x, y) and not (marking(x, y) and dash(x, y))):
                        continue
                    if (open_beside(free, x, y, 0, -1, cols, rows)
                            and open_beside(free, x, y, 0, 1, cols, rows)) \
                            or (open_beside(free, x, y, -1, 0, cols, rows)
                                 and open_beside(free, x, y, 1, 0, cols, rows)):
                        opened.add((x, y))
                        grew += 1
            if grew == 0:
                break
        report(map_spec, mask, opened)
        return

    while queue:
        x, y = queue.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if not (0 <= nx < cols and 0 <= ny < rows) or (nx, ny) in seen:
                continue
            if solid[ny][nx] and (not flat(nx, ny) or kept_solid(nx, ny)):
                continue
            seen.add((nx, ny))
            opened.add((nx, ny))
            queue.append((nx, ny))

    for y in range(rows):
        for x in range(cols):
            if not solid[y][x] or kept_solid(x, y):
                continue
            if marking(x, y) and dash(x, y):
                opened.add((x, y))

    def shadow(x, y):
        n = sum(1 for c in pixels(x, y)
                if 60 <= luminance(c) <= 150 and max(c) - min(c) <= 20
                and not (c[1] > c[0] + 8 and c[1] > c[2] + 8))
        return n >= paint_share() * cell * cell

    for _ in range(3):
        grew = 0
        # Rebuilt each round, and kept up to date as cells open in it.
        walk = [[(not solid[y][x]) or ((x, y) in opened) for x in range(cols)]
                for y in range(rows)]
        for y in range(rows):
            for x in range(cols):
                if not solid[y][x] or (x, y) in opened or kept_solid(x, y) or not shadow(x, y):
                    continue
                if (open_beside(walk, x, y, 0, -1, cols, rows)
                        and open_beside(walk, x, y, 0, 1, cols, rows)) \
                        or (open_beside(walk, x, y, -1, 0, cols, rows)
                            and open_beside(walk, x, y, 1, 0, cols, rows)):
                    opened.add((x, y))
                    walk[y][x] = True
                    grew += 1
        if grew == 0:
            break

    # A rect is a person's decision, so it clears every cell in it, solid on this
    # grid or not: a thin line can sit under the solid threshold of the grid it
    # is averaged on and still wall the walk in the game.
    for y in range(rows):
        for x in range(cols):
            if kept_solid(x, y):
                continue
            if not in_rects(open_rects, x, y):
                continue
            if any(c[1] > c[0] + 8 and c[1] > c[2] + 8 for c in pixels(x, y)):
                continue
            opened.add((x, y))

    report(map_spec, mask, opened)


def report(map_spec, mask, opened):
    """Clear the opened cells, save, and say what is left that still walls a walk."""
    cell = scene_cell(map_spec["name"])
    out = mask.load()
    for x, y in opened:
        for py in range(y * cell, y * cell + cell):
            for px in range(x * cell, x * cell + cell):
                out[px, py] = (0, 0, 0)
    mask.save(map_spec["mask"])

    # The count that matters: cells still standing between two walkable sides,
    # thin enough that the hero's feet are either side of them.
    after = build_grid(mask, cell)
    rows = len(after)
    cols = len(after[0])
    after_free = [[feet_fit(after, x, y, cols, rows) for x in range(cols)] for y in range(rows)]

    lines = sum(1 for y in range(rows) for x in range(cols)
                if after[y][x] and not after_free[y][x]
                and ((open_beside(after_free, x, y, 1, 0, cols, rows)
                      and open_beside(after_free, x, y, -1, 0, cols, rows))
                     or (open_beside(after_free, x, y, 0, 1, cols, rows)
                         and open_beside(after_free, x, y, 0, -1, cols, rows))))
    print("%-16s cell %d px: opened %d cells; %d thin walls left"
          % (map_spec["name"], cell, len(opened), lines))
    print("   free cells on this map: %d" % sum(1 for y in range(rows) for x in range(cols)
                                                if after_free[y][x]))


def main() -> None:
    wanted = sys.argv[1:]
    for map_spec in MAPS:
        if wanted and map_spec["name"] not in wanted:
            continue
        open_map(map_spec)


if __name__ == "__main__":
    main()
