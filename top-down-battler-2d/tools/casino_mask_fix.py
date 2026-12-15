"""Block the casino furniture that the old mask boxes left on the floor.

The casino mask carried big rectangles round the cash machines, the big safe,
the lobby plants, the card tables and the brown sports book seats, so the hero
stopped on plain floor beside them or walked over the seats. This tool paints
each piece as its own tight rectangle, read off the picture in its own pixels,
and leaves the floor round it to tools/map_ground_open.py.

Run tools/map_ground_open.py first (its `open` rects clear the old boxes), then
tools/casino_slots_mask.py, then this tool:

    python3 tools/map_ground_open.py casino
    python3 tools/casino_slots_mask.py
    python3 tools/casino_mask_fix.py
    godot --headless --path . --import
"""
from PIL import Image, ImageDraw

MASK = "assets/maps/casinoMAGENTA.png"
SOLID = (255, 0, 255)

# (x0, y0, x1, y1): the far edges are not included.
FURNITURE = [
    (794, 598, 822, 654),   # the left cash machine
    (824, 604, 852, 654),   # the right cash machine
    (868, 634, 906, 718),   # the big safe on the east wall
    (332, 706, 366, 768),   # lobby plant, west
    (450, 706, 477, 768),   # lobby plant, middle west
    (597, 706, 627, 768),   # lobby plant, middle east
    (737, 706, 765, 768),   # lobby plant, east
    (366, 726, 450, 752),   # velvet rope, west pair
    (627, 726, 737, 752),   # velvet rope, east pair
    # The left room's card tables, each with its own stools.
    (71, 386, 159, 426),    # blackjack table, west
    (53, 408, 69, 430),     # stool, west
    (164, 408, 177, 430),   # stool, east
    (75, 430, 88, 449),     # stool, south west
    (108, 434, 120, 452),   # stool, south
    (140, 430, 153, 449),   # stool, south east
    (211, 386, 284, 427),   # blackjack table, east
    (196, 403, 209, 424),   # stool, west
    (216, 428, 230, 447),   # stool, south west
    (247, 433, 262, 452),   # stool, south
    (281, 429, 295, 447),   # stool, south east
    (287, 392, 299, 406),   # stool, north east
    (44, 485, 101, 583),    # poker table
    (104, 498, 123, 568),   # poker stools
    (161, 490, 298, 550),   # roulette table
    (219, 546, 298, 568),   # roulette stools
    (616, 118, 675, 200),   # the brown sports book seats
]


def main() -> None:
    mask = Image.open(MASK).convert("RGB")
    draw = ImageDraw.Draw(mask)
    for x0, y0, x1, y1 in FURNITURE:
        draw.rectangle((x0, y0, x1 - 1, y1 - 1), fill=SOLID)
    mask.save(MASK)
    print(f"{MASK}: {len(FURNITURE)} pieces of furniture blocked")


if __name__ == "__main__":
    main()
