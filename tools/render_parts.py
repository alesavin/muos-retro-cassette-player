"""Renders the player's own parts with Blender into RetroCassette/game/assets/real:
the four keys in brushed aluminium, and the tape head.

    python3.11 tools/render_parts.py <android-retro-cassette-player checkout> [head]

Needs `pip install bpy pillow`; takes about a minute ("head": only the head). The lamp and the material
helpers are the Android app's (tools/render/model.py), so the parts lie under
the same light as the cassette. 5 canvas pixels to a millimetre. The keys' lower
ends are below the screen's edge (lib/keys.lua); their symbols are printed on
after rendering.
"""
import math
import os
import sys
import tempfile

sys.path.insert(0, os.path.join(sys.argv[1], "tools/render"))
import bpy  # noqa: E402
import bmesh  # noqa: E402  (comes with bpy)
from mathutils import Vector  # noqa: E402
from PIL import Image, ImageDraw  # noqa: E402
import model as M  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../RetroCassette/game/assets/real")
TMP = tempfile.mkdtemp()
PX = 5.0  # canvas pixels per millimetre
SS = 5  # rendered this much bigger
KEY_W, KEY_H = 110, 60
HEAD_W, HEAD_H = 54, 60
ICON = 18.0
CX, CY = 48.0, 18.0  # the symbol's middle on the key
INK = (28, 29, 33)


def brushed(name, colour, rough, scale, strength):
    """Metal with fine lines along x."""
    m = M.mat(name, M.srgb(colour), rough=rough, metal=1.0)
    nt = m.node_tree
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = scale
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = 1
    n.inputs["Detail"].default_value = 6
    bp = nt.nodes.new("ShaderNodeBump")
    bp.inputs["Strength"].default_value = strength
    bp.inputs["Distance"].default_value = 0.03
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    nt.links.new(mp.outputs["Vector"], n.inputs["Vector"])
    nt.links.new(n.outputs["Fac"], bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], nt.nodes["Principled BSDF"].inputs["Normal"])
    return m


def scene(w, h, samples):
    sc = M.reset()
    sc.cycles.samples = samples
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = w * SS, h * SS
    sc.render.image_settings.color_mode = "RGBA"
    return sc


def shoot(sc, w, name, ceiling):
    """Straight down, under the studio's lamps and two that only metal sees: a long strip and a pale ceiling."""
    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = max(sc.render.resolution_x, sc.render.resolution_y) / SS / PX
    cd.clip_end = 2000
    cam = M.link(bpy.data.objects.new("cam", cd))
    cam.location = Vector((0, 0, 400))
    sc.camera = cam
    M.studio_lights(0.8)
    a = M.area("strip", (0, 260, 300), 500, 9e5, (1, 0.98, 0.95), size_y=70)
    a.visible_diffuse = False
    a = M.area("ceiling", (-60, 40, 460), 420, ceiling, (0.95, 0.97, 1), size_y=300)
    a.visible_diffuse = False
    a.visible_camera = False
    sc.render.filepath = os.path.join(TMP, name + ".png")
    bpy.ops.render.render(write_still=True)
    return Image.open(sc.render.filepath).convert("RGBA")


def surface(w, y1, y0, height, metal):
    """A part as one smooth surface: height(x, v) over its width w, v from its far edge at y1 towards y0 (mm)."""
    nx, ny = 220, 200
    bm = bmesh.new()
    rows = []
    for j in range(ny + 1):  # finer towards the edges
        y = y1 - (y1 - y0) * (j / ny) ** 1.6
        row = []
        for i in range(nx + 1):
            u = -1 + 2 * i / nx
            x = math.copysign(1 - (1 - abs(u)) ** 1.8, u) * w / 2
            row.append(bm.verts.new((x, y, height(x, y1 - y))))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(nx):
            bm.faces.new((a[i], b[i], b[i + 1], a[i + 1]))
    bm.normal_update()
    me = bpy.data.meshes.new("part")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(metal)
    for p in me.polygons:
        p.use_smooth = True
    M.link(bpy.data.objects.new("part", me))


def outlined(img, draw):
    """Cuts the picture to an outline; draw(d, k) fills it, k picture pixels to a canvas pixel."""
    big = Image.new("L", (img.width * 4, img.height * 4), 0)
    draw(ImageDraw.Draw(big), SS * 4)
    img.putalpha(big.resize(img.size, Image.LANCZOS))
    return img


def key():
    """One blank key: flat with a crisp chamfer and a shallow hollow for the finger."""
    sc = scene(KEY_W, KEY_H, 64)
    metal = brushed("key", (236, 237, 240), 0.27, (0.12, 16, 1), 0.35)
    w, rc = KEY_W / PX - 0.4, 1.2

    def height(x, v):
        dx = w / 2 - abs(x)
        d = rc - math.hypot(rc - dx, rc - v) if dx < rc and v < rc else min(dx, v)
        return 3 + min(0, max(d, 0) - 0.4) * 0.9 - 0.55 * math.exp(-(((v - 5) / 2.8) ** 2))

    surface(w, KEY_H / PX / 2 - 0.2, -KEY_H / PX / 2 - 4, height, metal)
    # round corners at the far end
    return outlined(shoot(sc, KEY_W, "key", 2.2e5), lambda d, k: d.rounded_rectangle((k, k, (KEY_W - 1) * k, KEY_H * 2 * k), 6 * k, fill=255))


def tri(x, y, dx, h):
    """A triangle pointing along dx from the line at x, h tall round y."""
    return [(x, y - h / 2), (x + dx, y), (x, y + h / 2)]


def rect(x, y, w, h):
    return [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]


def symbols():
    s, x, y = ICON, CX - ICON / 2, CY
    return {
        "rew": [tri(x + s, y, -s / 2, s), tri(x + s / 2, y, -s / 2, s)],
        "stop": [[(x, y + s * 0.1), (x + s, y + s * 0.1), (x + s / 2, y - s / 2)], rect(x, y + s * 0.25, s, s * 0.22)],
        "play": [tri(CX - 21, y, s * 0.85, s), rect(CX + 3, y - s / 2, s * 0.3, s), rect(CX + 3 + s * 0.55, y - s / 2, s * 0.3, s)],
        "ff": [tri(x, y, s / 2, s), tri(x + s / 2, y, s / 2, s)],
    }


def printed(blank, shapes):
    ink = Image.new("L", blank.size, 0)
    for pts in shapes:
        ImageDraw.Draw(ink).polygon([(x * SS, y * SS) for x, y in pts], fill=235)
    rgb = blank.convert("RGB")
    rgb.paste(Image.new("RGB", blank.size, INK), (0, 0), ink)
    rgb.putalpha(blank.getchannel("A"))
    return rgb.resize((KEY_W, KEY_H), Image.LANCZOS)


def head():
    """The tape head: one piece of polished metal, round across and at its face, with the hairline gap."""
    sc = scene(HEAD_W, HEAD_H, 128)
    metal = brushed("head", (240, 240, 243), 0.2, (14, 0.12, 1), 0.12)
    w = HEAD_W / PX - 0.4
    r = w / 2

    def face(x):  # how far the round face falls back at x
        return 2.4 * (1 - math.sqrt(max(0, 1 - (x / r) ** 2 * 0.96)))

    def height(x, v):
        d = max(0, min(r - abs(x), v - face(x), 0.7))
        z = 3 - 0.7 + math.sqrt(0.7**2 - (0.7 - d) ** 2)
        z += 2.2 * (math.sqrt(1 - 0.8 * (x / r) ** 2) - 1)  # round across: light runs off to its sides
        return z - 0.25 * math.exp(-((x / 0.09) ** 2))

    surface(w, HEAD_H / PX / 2 - 0.2, -HEAD_H / PX / 2 - 4, height, metal)

    def outline(d, k):
        n = 60
        pts = [(-r + 2 * r * i / n, face(-r + 2 * r * i / n)) for i in range(n + 1)]
        pts = [((x * PX + HEAD_W / 2) * k, (v * PX + 1) * k) for x, v in pts]
        d.polygon(pts + [(pts[-1][0], HEAD_H * k * 2), (pts[0][0], HEAD_H * k * 2)], fill=255)

    return outlined(shoot(sc, HEAD_W, "head", 1.8e5), outline).resize((HEAD_W, HEAD_H), Image.LANCZOS)


if "head" not in sys.argv[2:]:
    blank = key()
    for name, shapes in symbols().items():
        printed(blank, shapes).save(os.path.join(OUT, "key-%s.png" % name))
head().save(os.path.join(OUT, "head.png"))
