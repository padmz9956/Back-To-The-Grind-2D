"""Block the casino furniture that the old mask boxes left on the floor.

The casino mask carried big rectangles round the cash machines, the big safe,
the lobby plants, the card tables, the sports book seats, the bar and the high
tables, so the hero stopped on plain floor beside them or walked over the
seats, the bar, the stools, the bucket and the ticket counter. It also left
several drawn wall faces open and cut the hotel corridor in half with an old
box for the east wall. This tool paints each piece as its own tight rectangle,
read off the picture in its own pixels, and leaves the floor round it to
tools/map_ground_open.py.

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
    # The west room bar: its five stools.
    (20, 160, 41, 201),     # bar stool 1
    (54, 160, 76, 201),     # bar stool 2
    (89, 160, 111, 201),    # bar stool 3
    (124, 160, 146, 201),   # bar stool 4
    (159, 160, 181, 201),   # bar stool 5
    (23, 419, 41, 449),     # bin on the west wall of the card room
    # The left room's card tables, each with its own stools.
    (70, 386, 161, 428),    # blackjack table, west
    (53, 408, 69, 430),     # stool, west
    (164, 408, 177, 430),   # stool, east
    (75, 430, 88, 449),     # stool, south west
    (108, 434, 120, 452),   # stool, south
    (140, 430, 153, 449),   # stool, south east
    (214, 386, 301, 430),   # blackjack table, east
    (196, 403, 209, 424),   # stool, west
    (216, 428, 230, 447),   # stool, south west
    (247, 433, 262, 452),   # stool, south
    (281, 429, 295, 447),   # stool, south east
    (44, 485, 101, 583),    # poker table
    (100, 492, 124, 580),   # poker stools
    (160, 488, 301, 550),   # roulette table
    (219, 546, 298, 568),   # roulette stools
    # The sports book seats: both blocks, tight to the leather.
    (530, 120, 592, 202),   # sports book seats, west block
    (616, 120, 681, 202),   # sports book seats, east block
    (796, 76, 815, 100),    # the bucket at the top of the sports book
    # The four high tables in the sports book.
    (721, 108, 752, 147),   # high table, north west
    (778, 108, 809, 147),   # high table, north east
    (721, 162, 752, 197),   # high table, south west
    (778, 162, 809, 197),   # high table, south east
    # Drawn wall faces the old mask left open, so the hero walked through them.
    # (The pale tiled passage at x 164-212 stays open: it is the way from the
    # booths into the west room.)
    (28, 272, 164, 352),    # wall face and shelf below the west room booths
    (216, 272, 362, 360),   # wall face and shelf below the west room booths, east
    (362, 216, 388, 314),   # wall side and gap between the west room and the hall
    (388, 216, 452, 313),   # chandelier wall face below the sealed nook
    (452, 268, 504, 304),   # wainscot below the old box, right of the nook
    (336, 563, 484, 612),   # snack wall above the lobby ticket counter
    # The sports book bar: both counters and every stool.
    (502, 233, 611, 272),   # bar counter, west
    (518, 266, 534, 289),   # bar stool, west 1
    (549, 266, 566, 289),   # bar stool, west 2
    (580, 266, 597, 289),   # bar stool, west 3
    (675, 234, 771, 272),   # bar counter, east
    (714, 266, 729, 289),   # bar stool, east
    # The ticket counter on the left of the lobby.
    (354, 608, 472, 676),   # its top and right arm
    (354, 676, 456, 690),   # its front, left of the round end
    # The wall below the sports book bar, east: its back bar shelf, the wood
    # frame, the chandelier wall face and the standing sign in front of it.
    (748, 204, 852, 291),   # back bar, wall frame and chandelier wall
    (797, 267, 822, 301),   # standing sign: its foot leaves the floor gap open
    # A sofa in the lounge at the end of the hotel corridor.
    (906, 484, 932, 540),   # lounge sofa
    # The bin in the hotel corridor, and the east wall with the restroom: its
    # toilets stay behind the wall, and the corridor floor beside it is walkable.
    (855, 257, 876, 284),   # corridor bin
    (925, 72, 953, 412),    # east wall and restroom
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
