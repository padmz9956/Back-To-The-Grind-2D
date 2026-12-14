"""Darken and grain the lawn under the village street lamps.

Run it from anywhere: python3 tools/lawn_patch.py

The night light adds a fixed amount of colour to whatever sits under it. On the
flat, light lawn that turned into a pale mint wash with no texture left, so the
village pool read hotter than the same light on the city's paved streets. This
paints a darker, grainy patch of lawn under each village lamp: the light keeps
the blades and the grid lines instead of flattening them.

The patch is drawn into gameMaptopdown.png, the visible map art only: collision
comes from gameMaptopdownMAGENTA.png, so nothing here can move a wall.

Darkening cannot be undone, so the script keeps a note of the lamps it has
already patched in tools/lawn_patch_state.json and skips them: run it again and
nothing changes. Add a lamp to LAMPS and the next run patches only that one. The
note also holds the art's checksum, so if the art changes under it the script
stops instead of darkening the same lawn twice; delete the note to start over.

Knobs: DARKEST is the brightness at the middle of a patch (0.62 is in use; 1.0
would leave the art alone), RADIUS is its size in map pixels (58 covers the 110
world pixel pool with a margin), and the blade loop count sets the grain.

Godot caches imported textures, so run the project once with --import after
this, or the game keeps drawing the old map.
"""
import hashlib
import json
import math
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
MAP = os.path.join(HERE, "..", "assets", "maps", "gameMaptopdown.png")
STATE = os.path.join(HERE, "lawn_patch_state.json")
LAMPS = [(428, 205), (857, 242), (512, 356), (160, 273)]
RADIUS = 58.0          # map px: the 110 world px pool is 44 map px, plus margin
DARKEST = 0.62         # brightness at the centre of the patch
STEP = 0.055           # palette step for the dithered ramp
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def digest(path):
    with open(path, "rb") as f:
        return hashlib.md5(f.read()).hexdigest()


state = {"patched": [], "art": None}
if os.path.exists(STATE):
    with open(STATE) as f:
        state = json.load(f)
patched = [tuple(p) for p in state["patched"]]
todo = [p for p in LAMPS if p not in patched]
if not todo:
    print("nothing to do: all %d lamps are patched" % len(LAMPS))
    raise SystemExit(0)
if state["art"] and state["art"] != digest(MAP):
    raise SystemExit("the map art changed since the last run, so this script cannot "
                     "tell which lawn is already dark; delete %s to start over" % STATE)

im = Image.open(MAP).convert("RGB")
px = im.load()


def is_lawn(c):
    r, g, b = c
    return g > 150 and g > r + 50 and 108 < b < 160 and r < 152


def scale(c, f):
    return (int(round(c[0] * f)), int(round(c[1] * f)), int(round(c[2] * f)))


# 1. Dither the darkening ramp so it stays pixel art: flat steps between
#    neighbouring levels, never a smooth gradient.
for lx, ly in todo:
    for y in range(int(ly - RADIUS), int(ly + RADIUS) + 1):
        for x in range(int(lx - RADIUS), int(lx + RADIUS) + 1):
            if not (0 <= x < im.width and 0 <= y < im.height):
                continue
            d = ((x - lx) ** 2 + (y - ly) ** 2) ** 0.5 / RADIUS
            if d >= 1.0:
                continue
            c = px[x, y]
            if not is_lawn(c):
                continue
            strength = (1.0 - d) ** 1.1
            want = (1.0 - DARKEST) * strength / STEP
            steps = int(want)
            if want - steps > (BAYER[y % 4][x % 4] + 0.5) / 16.0:
                steps += 1
            px[x, y] = scale(c, 1.0 - steps * STEP)

# 2. Fixed pseudo-random grain: short blades in a darker green and a few
#    lighter tips, so the lawn keeps a surface under the light.
def rnd(seed, n):
    v = seed * 1103515245 + 12345
    return (abs(v) >> 16) % n


for i, (lx, ly) in enumerate(todo):
    seed = 7919 * (i + 1)
    for k in range(220):
        seed = seed * 1103515245 + 12345
        ang = (abs(seed) >> 8) % 360
        a = math.radians(ang)
        rr = (abs(seed >> 12) % int(RADIUS * 100)) / 100.0
        rr = RADIUS * (rr / RADIUS) ** 0.8   # a little denser near the lamp
        tx = int(lx + math.cos(a) * rr)
        ty = int(ly + math.sin(a) * rr)
        if not (0 <= tx < im.width - 2 and 0 <= ty < im.height - 2):
            continue
        if not all(is_lawn(px[tx + dx, ty + dy]) for dx, dy in ((0, 0), (1, 1))):
            continue
        blade = scale(px[tx, ty], 0.82)
        px[tx, ty] = blade
        # Three blade shapes, picked per tuft, so the grain does not read as
        # parallel stripes across the lawn.
        shape = rnd(seed, 3)
        if shape == 0 and is_lawn(px[tx + 1, ty + 1]):
            px[tx + 1, ty + 1] = blade
        elif shape == 1 and is_lawn(px[tx - 1, ty + 1]):
            px[tx - 1, ty + 1] = blade
        elif is_lawn(px[tx, ty + 1]):
            px[tx, ty + 1] = blade
        if rnd(seed >> 3, 4) == 0 and is_lawn(px[tx + 1, ty]):
            px[tx + 1, ty] = blade

im.save(MAP)
with open(STATE, "w") as f:
    json.dump({"patched": [list(p) for p in patched + todo], "art": digest(MAP)}, f)
print("patched %d lamp(s): %s" % (len(todo), ", ".join(str(p) for p in todo)))
