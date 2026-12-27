#!/usr/bin/env python3
"""Makes the app's cassette pictures from the Android app's Blender renders.

    python3 tools/pictures.py <android-retro-cassette-player checkout>

The Android app has them upright, bigger than the handheld's screen and as WebP,
which LÖVE 11 can't read. Here they are turned lying down, sized so that one
picture pixel is one of the 720x480 canvas, and saved to
RetroCassette/game/assets/real. The Android app's moving reflection stands
still here, so it is part of the front pictures. The keys and the tape head come
from render_parts.py. Needs pillow and numpy.
The sizes match lib/real.lua.
"""
import os
import sys

import numpy as np
from PIL import Image

SRC = os.path.join(sys.argv[1], "app/src/main/assets/real")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../RetroCassette/game/assets/real")
os.makedirs(OUT, exist_ok=True)

SHELLS = ["black", "smoke", "white", "red", "blue", "yellow", "chrome", "mint"]
CLEAR = ["smoke", "blue"]
MM = 685 / 100.4  # canvas pixels per millimetre in the player
CX, CY = 360, 222  # the cassette's middle on the canvas
W, H = 720, 480
SPINE = 6.9  # pixels per millimetre in the box
SPINE_TOP, SPINE_FACE = 6.0, 5.6
CAPSTANS, CAPSTAN_Y = (214, 505), 402  # where the deck picture's two pins land on the canvas


def load(name):
    return Image.open(os.path.join(SRC, name + ".webp")).convert("RGBA")


def save(im, name):
    im.save(os.path.join(OUT, name))


def lying(im, w, h, fill=(0, 0, 0, 0)):
    """An upright layer w x h mm, turned lying and laid on the canvas."""
    im = im.transpose(Image.ROTATE_90)
    pw, ph = round(h * MM), round(w * MM)
    im = im.resize((pw, ph), Image.LANCZOS)
    page = Image.new("RGBA", (W, H), fill)
    page.paste(im, (CX - pw // 2, CY - ph // 2))
    return page


def glare(gloss):
    """White light on the shiny parts, as the Android app draws it at rest (Walkman.kt)."""
    w, h = gloss.size
    x = (np.arange(w) + 0.5) / w * 76 - 38
    y = (np.arange(h) + 0.5) / h * 112 - 56
    s = (x[None, :] + 6) * 0.83 + (y[:, None] + 16) * 0.56
    g = lambda c, wd: np.exp(-(((s - c) / wd) ** 2) / 2)
    strip = np.clip((s - 10.5) / 0.8, 0, 1) * np.clip((15.5 - s) / 0.8, 0, 1)
    band = 0.08 * g(-9, 8) + 0.1 * strip + 0.07 * g(18.2, 0.35)
    a = np.asarray(gloss.getchannel("A")) * band
    out = np.full((h, w, 4), 255, np.uint8)
    out[..., 3] = np.clip(a + 0.5, 0, 255)
    return Image.fromarray(out, "RGBA")


# The player under the cassette: plain velvet, and on it only the two capstans.
# The head is a picture of its own (render_parts.py), as the app moves it
# against the tape; its rollers would be behind the keys.
deck = lying(load("deck"), 84, 172)
velvet = deck.crop((0, 0, W, 300)).resize((W, H))
for x in CAPSTANS:
    r = 8
    pin = deck.crop((x - r, CAPSTAN_Y - r, x + r, CAPSTAN_Y + r))
    yy, xx = np.mgrid[-r:r, -r:r] + 0.5
    round_ = np.clip(r - 0.5 - np.hypot(xx, yy), 0, 1) * 255
    velvet.paste(pin, (x - r, CAPSTAN_Y - r), Image.fromarray(round_.astype(np.uint8)))
save(velvet.convert("RGB"), "deck.png")

for s in SHELLS:
    save(lying(load("back-" + s), 76, 112), f"back-{s}.png")
    front = load("front-" + s)
    shine = glare(load("gloss-" + s)).resize(front.size, Image.BILINEAR)
    save(lying(Image.alpha_composite(front, shine), 76, 112), f"front-{s}.png")
    if s in CLEAR:
        save(lying(load("tint-" + s), 76, 112, (255, 255, 255, 255)).convert("RGB"), f"tint-{s}.png")
    spine = load("spine-" + s)
    cut = round((SPINE_TOP + SPINE_FACE) / 24 * spine.height)
    spine = spine.crop((0, 0, spine.width, cut))
    save(spine.resize((round(104 * SPINE), round((SPINE_TOP + SPINE_FACE) * SPINE)), Image.LANCZOS), f"spine-{s}.png")

for name, mm in (("pack", 50), ("hub", 24), ("roller", 10)):
    save(load(name).resize((round(mm * MM),) * 2, Image.LANCZOS), name + ".png")

# The label paper's grain, to lay over a label's colour.
save(load("paper").resize((600, 285), Image.LANCZOS), "paper.png")
