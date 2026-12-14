"""Turn Theodore's walk GIFs into sprite strips for the overworld hero.

WHY A TOOL: Godot cannot import an animated GIF, so the pictures are cut out
here once and saved as three strips. Re-running it after the GIFs change is the
whole update.

Each GIF is 640x360 on a near-white matte, and the figure walks across the
frame instead of in place. Every frame is therefore cut out, centred on the
head and chest, and put on a matte of its own, so the strip loops in place.

The loop is cut at the frame the GIF repeats, read from the pictures: 14 on the
side walk, 24 head-on and 15 from behind for these GIFs.

    python3 tools/make_walk_sheets.py <gif dir> <out dir>
"""

import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageStat

HEIGHT = 62            # the hero's own height on the street, in screen pixels
MATTE = 236            # every channel this light, and nearly colourless, is matte
CHROMA = 18
FRAME_MS = 100


def cut_out(frame: Image.Image) -> Image.Image:
    """The figure on a see-through matte.

    One pass is enough: the ground is white and so are the faint marks the GIFs
    carry near an edge, and the figure itself has no pale, colourless part. A
    flood fill from the border was tried and changed nothing the eye can see.
    """
    out = frame.convert("RGBA")
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, _alpha = px[x, y]
            if min(r, g, b) >= MATTE and max(r, g, b) - min(r, g, b) <= CHROMA:
                px[x, y] = (r, g, b, 0)
    return out


def loop_frames(gif: Image.Image) -> int:
    """How many pictures the walk repeats over.

    The GIFs loop, so the picture closest to frame 0 is where frame 0 comes back,
    and that marks the end of the cycle. Cutting the whole GIF instead would play
    the same stride one and a half times.
    """
    gif.seek(0)
    first = gif.convert("RGB")
    best, best_diff = gif.n_frames, float("inf")
    for index in range(1, gif.n_frames):
        gif.seek(index)
        diff = sum(ImageStat.Stat(ImageChops.difference(gif.convert("RGB"), first)).mean) / 3
        if diff < best_diff:
            best, best_diff = index, diff
    return best


def build_strip(gif_path: Path, out_path: Path, cycle: int) -> None:
    gif = Image.open(gif_path)
    frames = []
    for index in range(cycle):
        gif.seek(index)
        frames.append(cut_out(gif))
    boxes = [f.getbbox() for f in frames]

    # The head and chest are the still part of a walk, so the figure is centred
    # on them rather than on the arms and the striding foot.
    anchors = []
    for frame, box in zip(frames, boxes):
        top = box[1]
        head_bottom = top + max(1, int((box[3] - box[1]) * 0.35))
        head = frame.crop((0, top, frame.width, head_bottom)).getbbox()
        anchors.append((head[0] + head[2]) // 2)
    half = max(max(abs(a - b[0]), abs(b[2] - a)) for a, b in zip(anchors, boxes)) + 1
    cell_h = max(b[3] - b[1] for b in boxes) + 2

    sheet = Image.new("RGBA", (half * 2 * len(frames), cell_h), (0, 0, 0, 0))
    for index, (frame, box) in enumerate(zip(frames, boxes)):
        x0 = anchors[index] - half
        y0 = box[3] - cell_h + 1
        sheet.alpha_composite(frame, (index * half * 2 - x0, -y0))

    # A strip is cut into pictures by dividing its width, so every picture must be
    # a whole number of pixels wide: an odd total leaves a hairline of the next
    # picture in each one, and no picture count can be checked against such a
    # file. The width is therefore rounded to a whole number of pictures.
    scale = HEIGHT / cell_h
    cell_w = max(1, round(half * 2 * scale))
    sheet = sheet.resize((cell_w * len(frames), HEIGHT), Image.LANCZOS)
    sheet.save(out_path)
    print(f"{out_path.name}: {len(frames)} frames of {sheet.height} px, "
          f"{cell_w} px wide, {FRAME_MS} ms each")


def main() -> None:
    source = Path(sys.argv[1] if len(sys.argv) > 1 else ".")
    out = Path(sys.argv[2] if len(sys.argv) > 2 else "top-down-battler-2d/assets/sprites")
    for gif_name, strip_name in (
        ("TheodoreWalking.gif", "theodore_walk_side.png"),
        ("TheodoreWalkingTowards.gif", "theodore_walk_front.png"),
        ("TheodoreWalkingAway.gif", "theodore_walk_back.png"),
    ):
        gif = Image.open(source / gif_name)
        build_strip(source / gif_name, out / strip_name, loop_frames(gif))


if __name__ == "__main__":
    main()
