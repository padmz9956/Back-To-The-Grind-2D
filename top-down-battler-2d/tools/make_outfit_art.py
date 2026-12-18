"""Cut a suit's drawings out of its uploaded pictures, ready for the game.

WHY A TOOL: the same uploads are used four ways — the walks cut from the three
GIFs, the still he stands in, the chest-up face in a conversation, and the back
view in a fight. Cutting them by hand each time would give four sizes that do not
agree; this cuts all of them to the sizes the game already draws at.

The files land in assets/sprites/outfits/<outfit id>/, which is where
Inventory.outfit_picture() looks for them, so a suit needs no line of code. A
walk's file name carries its picture count — side_24.png — so the count travels
with the art and cannot be left behind by a cut.

    python3 tools/make_outfit_art.py <upload dir> <outfit id>
"""

import sys
from pathlib import Path

from PIL import Image

# The walk cutting is the same cut the hero's own walks had, so it is one tool,
# not two: make_walk_sheets.py already knows the matte, the frame size, where the
# figure sits in a strip and how many pictures the GIF repeats over.
sys.path.insert(0, str(Path(__file__).resolve().parent))
from make_walk_sheets import build_strip, cut_out, loop_frames  # noqa: E402

ASSETS = Path("assets/sprites/outfits")
## Today's still is 56 px tall, and the sprite draws it at 1.1.
STILL_HEIGHT = 56
## Today's conversation portrait, which the dialogue box draws at its own size.
PORTRAIT = (192, 236)
## Battle art is 195 px tall, like every enemy, drawn with the feet on the floor.
BATTLE_HEIGHT = 195
## Below this the pixels are the faint marks an upload carries, not the figure.
ALPHA_FLOOR = 40

# The three walks, named after the pose the game asks for.
WALKS = (
    ("TheodoreVacationWalking.gif", "side"),
    ("TheodoreVacationWalkingTowards.gif", "front"),
    ("TheodoreVacationWalkingAway.gif", "back"),
)


def figure(image: Image.Image, matte: bool) -> Image.Image:
    """The figure alone, cut from its matte and cropped to what is drawn."""
    out = image.convert("RGBA")
    if matte:
        # A JPEG has no alpha, so its white ground is taken off the same way the
        # walk GIFs had theirs taken off.
        out = cut_out(out)
    alpha = out.getchannel("A").point(lambda a: 255 if a > ALPHA_FLOOR else 0)
    out.putalpha(alpha)
    box = alpha.getbbox()
    return out.crop(box) if box else out


def scaled(image: Image.Image, height: int) -> Image.Image:
    width = max(1, round(image.width * height / image.height))
    return image.resize((width, height), Image.LANCZOS)


def portrait_of(front: Image.Image) -> Image.Image:
    """Head and chest, in the shape of the portrait the box draws.

    The face is the part of a conversation a player looks at, so the cut keeps
    the top of the figure and stops below the chest instead of shrinking the
    whole body into the box.
    """
    crop_h = min(front.height, round(front.width * PORTRAIT[1] / PORTRAIT[0]))
    return front.crop((0, 0, front.width, crop_h)).resize(PORTRAIT, Image.LANCZOS)


def main() -> None:
    source = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    outfit = sys.argv[2] if len(sys.argv) > 2 else "vacation_outfit"
    out = ASSETS / outfit
    out.mkdir(parents=True, exist_ok=True)

    # The front upload already carries a see-through matte; the two back views
    # are JPEGs drawn on white, so they get the matte taken off.
    front = figure(Image.open(source / "ProtagonistVacationOutfit.png"), matte=False)
    scaled(front, STILL_HEIGHT).save(out / "stand.png")
    print(f"stand.png: {front.width}x{front.height} cut to {STILL_HEIGHT} px tall")

    portrait_of(front).save(out / "portrait.png")
    print(f"portrait.png: {PORTRAIT[0]}x{PORTRAIT[1]}")  # the shape the box draws

    for name, pose in (
        ("ProtagonistVacationOutfit_Backside.png", "battle_back"),
        ("ProtagonistVacationOutfit_BacksideDamage.jpeg", "battle_back_damage"),
    ):
        back = figure(Image.open(source / name), matte=True)
        scaled(back, BATTLE_HEIGHT).save(out / f"{pose}.png")
        print(f"{pose}.png: {back.width}x{back.height} cut to {BATTLE_HEIGHT} px tall")

    for name, pose in WALKS:
        gif = Image.open(source / name)
        frames = loop_frames(gif)
        # A NEWER CUT REPLACES EVERY OLDER ONE: two files for one pose, cut over
        # different cycles, would make the count a lottery. The count is in the new
        # name, so the old file and its import note both go.
        for old in out.glob(f"{pose}*.png"):
            old.unlink()
            Path(str(old) + ".import").unlink(missing_ok=True)
        build_strip(source / name, out / f"{pose}_{frames}.png", frames)
        print(f"{pose}_{frames}.png: {frames} of {gif.n_frames} pictures")


if __name__ == "__main__":
    main()
