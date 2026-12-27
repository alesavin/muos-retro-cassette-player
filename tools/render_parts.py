"""Renders the player's own parts with Blender into RetroCassette/game/assets/real:
the four keys in brushed aluminium, and the tape head on its sled.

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
HEAD_W, HEAD_H = 110, 70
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
    cd.ortho_scale = w / PX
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


def key():
    """One blank key: flat with a crisp chamfer and a shallow hollow for the finger."""
    sc = scene(KEY_W, KEY_H, 64)
    metal = brushed("key", (236, 237, 240), 0.27, (0.12, 16, 1), 0.35)
    w, y1, y0, rc = KEY_W / PX - 0.4, KEY_H / PX / 2 - 0.2, -KEY_H / PX / 2 - 4, 1.2

    def height(x, v):
        dx = w / 2 - abs(x)
        d = rc - math.hypot(rc - dx, rc - v) if dx < rc and v < rc else min(dx, v)
        return 3 + min(0, max(d, 0) - 0.4) * 0.9 - 0.55 * math.exp(-(((v - 5) / 2.8) ** 2))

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
    me = bpy.data.meshes.new("key")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(metal)
    for p in me.polygons:
        p.use_smooth = True
    M.link(bpy.data.objects.new("key", me))
    img = shoot(sc, KEY_W, "key", 2.2e5)
    # its outline, with round corners at the far end
    big = Image.new("L", (img.width * 4, img.height * 4), 0)
    k = SS * 4
    ImageDraw.Draw(big).rounded_rectangle((k, k, (KEY_W - 1) * k, KEY_H * 2 * k), 6 * k, fill=255)
    img.putalpha(big.resize(img.size, Image.LANCZOS))
    return img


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
    """The tape head: a polished block with a round face and its gap, on a plain steel sled."""
    sc = scene(HEAD_W, HEAD_H, 96)

    def at(x, y):
        return (x - HEAD_W / 2) / PX, -(y - HEAD_H / 2) / PX

    def box(name, x0, y0, x1, y1, z0, z1, m, bevel=0.0):
        a, c = at(x0, y1), at(x1, y0)
        o = M.box(name, a[0], c[0], a[1], c[1], z0, z1, m)
        if bevel:
            M.bevel(o, bevel, 4)

    steel = brushed("steel", (176, 178, 184), 0.34, (0.15, 14, 1), 0.3)
    polished = M.mat("polished", M.srgb((238, 238, 242)), rough=0.14, metal=1.0)
    dark = M.mat("dark", (0.012, 0.012, 0.013, 1), rough=0.45)
    box("sled", 16, 40, 94, 90, 0, 1.6, steel, 0.35)
    arc = [at(55 - 25 * math.cos(math.pi * i / 24), 12 - 9 * math.sin(math.pi * i / 24)) for i in range(25)]
    block = M.prism("head", ([at(30, 50)] + arc + [at(80, 50)])[::-1], 1, 5.4, polished)
    M.bevel(block, 0.6, 5)
    box("gap", 54.4, 3, 55.6, 50, 5.0, 5.43, dark)
    return shoot(sc, HEAD_W, "head", 1.8e5).resize((HEAD_W, HEAD_H), Image.LANCZOS)


if "head" not in sys.argv[2:]:
    blank = key()
    for name, shapes in symbols().items():
        printed(blank, shapes).save(os.path.join(OUT, "key-%s.png" % name))
head().save(os.path.join(OUT, "head.png"))
