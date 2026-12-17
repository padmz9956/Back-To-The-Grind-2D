"""Build the office ambience bed: assets/audio/office_ambience.wav.

Run from the project root:

    python3 tools/make_office_ambience.py

WHY A TOOL: the Audio desk's approved piece is the office ambience only. The
boss loop and the office music loop stay on hold until the boss fight is
playable, so this is a quiet bed of room tone and ventilation hum with no
melody and no drums. It loops cleanly: the noise is filtered around a ring so
its tail flows into its head, and every tone completes whole cycles in the
eight seconds.

The file is mono 16-bit at 22.05 kHz. The office plays it under the music and it
follows the Master volume slider like every other sound.
"""
import math
import random
import struct
import wave

OUT = "assets/audio/office_ambience.wav"
RATE = 22050
SECONDS = 8.0
# Peak the finished samples are scaled to, before the player's own volume.
PEAK = 0.32


def main() -> None:
    n = int(RATE * SECONDS)
    rng = random.Random(7)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]

    # Circular one-pole low-pass, run twice around the ring so the loop point
    # is seamless: the filter carries its state across the seam.
    state = 0.0
    air = [0.0] * n
    for _run in range(2):
        for i in range(n):
            state += 0.02 * (noise[i] - state)
            air[i] = state
    mean = sum(air) / n
    air = [v - mean for v in air]
    top = max(abs(v) for v in air) or 1.0
    air = [v / top for v in air]

    raw = []
    for i in range(n):
        t = i / RATE
        # 60, 120 and 180 Hz all complete whole cycles in the eight seconds.
        hum = (0.55 * math.sin(2.0 * math.pi * 60.0 * t)
               + 0.22 * math.sin(2.0 * math.pi * 120.0 * t + 0.7)
               + 0.10 * math.sin(2.0 * math.pi * 180.0 * t + 1.3))
        swell = 0.75 + 0.25 * math.sin(2.0 * math.pi * t / SECONDS)
        raw.append((0.05 * hum + 0.22 * air[i]) * swell)

    top = max(abs(v) for v in raw) or 1.0
    samples = [v * PEAK / top for v in raw]

    with wave.open(OUT, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(v * 32767.0)) for v in samples))
    rms = math.sqrt(sum(v * v for v in samples) / n)
    print("wrote", OUT, "%d s" % int(SECONDS), "peak %.2f rms %.3f" % (PEAK, rms))


if __name__ == "__main__":
    main()
