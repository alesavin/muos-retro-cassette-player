"""Renders the chrome tape head that moves in to play, with Blender, into
RetroCassette/game/assets/real/head.png, and prints the maker's code on it.

    python3.11 tools/render_head.py <android-retro-cassette-player checkout>

Needs `pip install bpy pillow`; takes under a minute. The lamp and the material
helpers are the Android app's (tools/render/model.py). Sizes are real
millimetres, at the cassette's scale (lib/real.lua's MM). x runs from the
cassette's middle, y up from the head's face, z towards the eye.
"""
import math
import os
import sys
import tempfile

sys.path.insert(0, os.path.join(sys.argv[1], "tools/render"))
import bpy  # noqa: E402
import bmesh  # noqa: E402  (comes with bpy)
from mathutils import Vector  # noqa: E402
from PIL import Image, ImageDraw, ImageFont  # noqa: E402
import model as M  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../RetroCassette/game/assets/real")
FONT = os.path.join(OUT, "../fonts/print.ttf")
TMP = tempfile.mkdtemp()
PX = 685 / 100.4  # canvas pixels per millimetre
SS = 4  # rendered this much bigger
W, H = 100, 83  # head.png
FACE = 1  # the head's face is this far below the picture's top
ABOVE = 13  # rendered above that too, then cut off
TILT = 14  # degrees the eye leans, so the parts show their height
TOP = 5.6  # height of the head
CODE = (("3 D 2 4 N", 33), ("2 Y     4", 45.5))  # and how far below the picture's top


def chrome():
    """Polished metal with faint smudges."""
    m = M.mat("chrome", M.srgb((243, 243, 245)), rough=0.09, metal=1.0)
    nt = m.node_tree
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = 0.45
    n.inputs["Detail"].default_value = 5
    r = nt.nodes.new("ShaderNodeMapRange")
    r.inputs["To Min"].default_value = 0.083
    r.inputs["To Max"].default_value = 0.1
    nt.links.new(tc.outputs["Object"], n.inputs["Vector"])
    nt.links.new(n.outputs["Fac"], r.inputs["Value"])
    nt.links.new(r.outputs["Result"], nt.nodes["Principled BSDF"].inputs["Roughness"])
    return m


def head(metal, dark, w=9.6, depth=13, bow=1.1, dome=0.5, rc=0.45):
    """One piece of chrome: its face bowed towards the tape, its top a little domed, a hairline gap."""
    nx, ny = 90, 60

    def face(x):
        return -bow * (2 * x / w) ** 2

    bm = bmesh.new()
    rows = []
    for j in range(ny + 1):  # finer towards the edges
        t = (1 - math.cos(math.pi * j / ny)) / 2
        row = []
        for i in range(nx + 1):
            u = -math.cos(math.pi * i / nx)
            x = u * w / 2
            y = face(x) + t * (-depth - face(x))
            e = max(0, rc - min(w / 2 - abs(x), face(x) - y, y + depth))
            z = TOP - (rc - math.sqrt(max(0, rc * rc - e * e)))
            z -= 2 * dome * (1 - math.sqrt(1 - 0.8 * u * u)) + 0.10 * (2 * t - 1) ** 2
            row.append(bm.verts.new((x, y, z)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for k in range(nx):
            bm.faces.new((a[k], b[k], b[k + 1], a[k + 1])).smooth = True
    ring = rows[0] + [r[-1] for r in rows[1:]] + rows[-1][-2::-1] + [r[0] for r in rows[-2:0:-1]]
    low = [bm.verts.new((v.co.x, v.co.y, 0.8)) for v in ring]
    for k in range(len(ring)):
        n = (k + 1) % len(ring)
        bm.faces.new((ring[k], ring[n], low[n], low[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("head")
    bm.to_mesh(me)
    me.materials.append(metal)
    M.link(bpy.data.objects.new("head", me))
    M.box("gap", -0.05, 0.05, -1.1, 0.02, TOP - 0.6, TOP + 0.012, dark)


def scene(w, h):
    sc = M.reset()
    sc.cycles.samples = 96
    sc.render.film_transparent = True
    sc.render.resolution_x, sc.render.resolution_y = w * SS, h * SS
    sc.render.image_settings.color_mode = "RGBA"
    return sc


def shoot(sc, w, h, up_by):
    """From above, the eye leaning by TILT; what's up_by millimetres below the face, at the head's height, is in the middle."""
    cd = bpy.data.cameras.new("cam")
    cd.type = "ORTHO"
    cd.ortho_scale = max(w, h) / PX
    cd.clip_end = 2000
    cam = M.link(bpy.data.objects.new("cam", cd))
    a = math.radians(TILT)
    up = Vector((0, math.cos(a), math.sin(a)))
    cam.location = Vector((0, 0, TOP)) - up * up_by - Vector((0, math.sin(a), -math.cos(a))) * 400
    cam.rotation_euler = (a, 0, 0)
    sc.camera = cam
    M.studio_lights(0.75)
    M.area("soft", (-150, 120, 260), 130, 5.5e5, (1, 0.97, 0.93), size_y=90)
    # what only metal sees: strips, and a pale ceiling behind them
    for n, loc, size, power, colour, size_y in (
        ("strip", (60, 300, 260), 420, 5e5, (0.97, 0.98, 1), 60),
        ("ceiling", (-30, -40, 470), 260, 1.2e5, (0.97, 0.98, 1), 150),
        ("side", (330, 30, 160), 60, 2.2e5, (0.97, 0.98, 1), 300),
        ("top", (-60, 150, 400), 170, 3.2e5, (1, 0.99, 0.97), 150),
        ("pale", (0, 0, 620), 1500, 1.1e6, (0.93, 0.96, 1), 1500),
    ):
        o = M.area(n, loc, size, power, colour, size_y=size_y)
        o.visible_diffuse = False
        o.visible_camera = False
    sc.render.filepath = os.path.join(TMP, "head.png")
    bpy.ops.render.render(write_still=True)
    return Image.open(sc.render.filepath).convert("RGBA")


full = H + ABOVE
sc = scene(W, full)
black = M.mat("dark", (0.006, 0.006, 0.007, 1), rough=0.6)
head(chrome(), black)
ground = M.box("ground", -60, 60, -60, 60, -1, -0.02, black)
ground.is_shadow_catcher = True
img = shoot(sc, W, full, (full / 2 - ABOVE - FACE) / PX)
code = Image.new("RGBA", img.size, (0, 0, 0, 0))
d = ImageDraw.Draw(code)
font = ImageFont.truetype(FONT, 11 * SS)
for text, y in CODE:
    d.text((W * SS / 2, (ABOVE + y) * SS), text, font=font, fill=(30, 30, 34, 190), anchor="mm")
img.alpha_composite(code)
img = img.resize((W, full), Image.LANCZOS)
img.crop((0, ABOVE, W, full)).save(os.path.join(OUT, "head.png"))
