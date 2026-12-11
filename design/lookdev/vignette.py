# THROWAWAY look-dev spike for The Lighthouse Keepers. Not product code.
# blender -b --factory-startup --python vignette.py -- <style> <time> <cam> <w> <h> <out.png>
#   style: lowpoly | toon      time: dusk | night      cam: game | close | hero
import bpy, sys, math, random
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
STYLE, TIME, CAM, W, H, OUT = argv[0], argv[1], argv[2], int(argv[3]), int(argv[4]), argv[5]
NIGHT = TIME == "night"
TOON = STYLE == "toon"
random.seed(7)
HYBRID = STYLE == "hybrid"
INK = []

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete()
scene = bpy.context.scene


def lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hexc(h, a=1.0):
    h = h.lstrip("#")
    return (lin(int(h[0:2], 16) / 255), lin(int(h[2:4], 16) / 255), lin(int(h[4:6], 16) / 255), a)


_mats = {}


def mat(hexcol, emit=0.0, rough=0.85, alpha=1.0, metallic=0.0, emit_hex=None):
    key = (hexcol, emit, rough, alpha, metallic, emit_hex)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(hexcol)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    base = hexc(hexcol)
    if TOON and emit == 0.0 and alpha == 1.0:
        diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
        diff.inputs["Color"].default_value = (1, 1, 1, 1)
        s2r = nt.nodes.new("ShaderNodeShaderToRGB")
        bw = nt.nodes.new("ShaderNodeRGBToBW")
        ramp = nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.interpolation = "CONSTANT"
        e = ramp.color_ramp.elements
        e[0].position, e[0].color = 0.0, (0.30, 0.26, 0.46, 1)
        e[1].position, e[1].color = 0.10, (0.66, 0.62, 0.74, 1)
        e3 = e.new(0.55)
        e3.color = (1.0, 1.0, 1.0, 1)
        mul = nt.nodes.new("ShaderNodeMixRGB")
        mul.blend_type = "MULTIPLY"
        mul.inputs["Fac"].default_value = 1.0
        mul.inputs["Color1"].default_value = base
        tint = nt.nodes.new("ShaderNodeMixRGB")
        tint.blend_type = "MULTIPLY"
        tint.inputs["Fac"].default_value = 1.0
        tint.inputs["Color1"].default_value = base
        add = nt.nodes.new("ShaderNodeMixRGB")
        add.blend_type = "ADD"
        add.inputs["Fac"].default_value = 0.22
        em = nt.nodes.new("ShaderNodeEmission")
        nt.links.new(diff.outputs[0], s2r.inputs[0])
        nt.links.new(s2r.outputs["Color"], bw.inputs[0])
        nt.links.new(bw.outputs[0], ramp.inputs[0])
        nt.links.new(ramp.outputs["Color"], mul.inputs["Color2"])
        nt.links.new(s2r.outputs["Color"], tint.inputs["Color2"])
        nt.links.new(mul.outputs[0], add.inputs["Color1"])
        nt.links.new(tint.outputs[0], add.inputs["Color2"])
        nt.links.new(add.outputs[0], em.inputs["Color"])
        nt.links.new(em.outputs[0], out.inputs["Surface"])
    else:
        p = nt.nodes.new("ShaderNodeBsdfPrincipled")
        p.inputs["Base Color"].default_value = base
        p.inputs["Roughness"].default_value = rough
        p.inputs["Metallic"].default_value = metallic
        if emit > 0:
            p.inputs["Emission Color"].default_value = hexc(emit_hex or hexcol)
            p.inputs["Emission Strength"].default_value = emit
        if alpha < 1.0:
            p.inputs["Alpha"].default_value = alpha
            m.surface_render_method = "BLENDED"
        nt.links.new(p.outputs[0], out.inputs["Surface"])
    _mats[key] = m
    return m


def _fin(m, smooth=False, rot=None, scale=None):
    o = bpy.context.object
    o.data.materials.append(m)
    if rot:
        o.rotation_euler = rot
    if scale:
        o.scale = scale
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
    return o


def cone(r1, r2, depth, loc, m, verts=14, **kw):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc)
    return _fin(m, **kw)


def cyl(r, depth, loc, m, verts=14, **kw):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc)
    return _fin(m, **kw)


def ball(r, loc, m, sub=2, **kw):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub, radius=r, location=loc)
    return _fin(m, **kw)


def box(size, loc, m, **kw):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = _fin(m, **kw)
    o.scale = size
    return o


def rock(r, loc, m, squash=0.7, sub=2):
    o = ball(r, loc, m, sub=sub)
    for v in o.data.vertices:
        v.co *= 1 + random.uniform(-0.22, 0.22)
    o.scale = (1, random.uniform(0.7, 1.0), squash)
    o.rotation_euler = (0, 0, random.uniform(0, 6.28))
    return o


def point(loc, hexcol, watts, radius=0.15):
    bpy.ops.object.light_add(type="POINT", location=loc)
    l = bpy.context.object
    l.data.color = hexc(hexcol)[:3]
    l.data.energy = watts
    l.data.shadow_soft_size = radius
    return l


# ---- palette (DESIGN.md section 6) -------------------------------------
CREAM, RED, YEL = "#ece2d0", "#c0473b", "#f2c14e"
DARK, DARK2 = "#3a3340", "#453c4a"
ROCK1, ROCK2, ROCK3, SAND = "#322c3d", "#3a3347", "#4d4560", "#565070"
GRASS1, GRASS2 = "#2f4a38", "#3d5f4c"
SEA1, SEA2, SEA3 = "#244b58", "#2c5d6b", "#3f818b"
SKIN, CORE, WARM = "#f2ae80", "#fff3c4", "#ffd97a"
CORAL1, CORAL2 = "#d2603f", "#e88a6a"

# ---- ground --------------------------------------------------------------
MOUNDS = [  # cx, cy, rx, ry, height
    (0.0, 0.0, 12.0, 8.5, 0.9),      # main sand
    (-15.5, -0.5, 4.6, 3.2, 0.45),   # the far sandbar (the tide takes this first)
    (3.5, 1.8, 6.0, 4.6, 1.5),       # the yard
]


def ground_z(x, y):
    z = 0.0
    for cx, cy, rx, ry, h in MOUNDS:
        d = 1 - ((x - cx) / rx) ** 2 - ((y - cy) / ry) ** 2
        if d > 0:
            z = max(z, h * math.sqrt(d))
    return z


def mound(i, m):
    cx, cy, rx, ry, h = MOUNDS[i]
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=24, radius=1, location=(cx, cy, 0))
    o = _fin(m, smooth=True)
    o.scale = (rx, ry, h)
    return o


sea = cyl(140, 0.02, (0, 0, -0.01), mat(SEA2, rough=0.3, emit=0.0 if NIGHT else 0.25), verts=64)
# shallows: the band the tide opens and closes
for cx, cy, rx, ry, col, z in [(0, 0, 14.2, 10.4, SEA3, 0.0), (-15.5, -0.5, 6.4, 4.8, SEA3, 0.0),
                               (-9.5, -0.3, 6.5, 3.4, SEA3, 0.0)]:
    o = cyl(1, 0.02, (cx, cy, z), mat(col, rough=0.25), verts=64)
    o.scale = (rx, ry, 1)
# wet sand rim
for i, grow in [(0, 1.04), (1, 1.07)]:
    cx, cy, rx, ry, h = MOUNDS[i]
    o = cyl(1, 0.04, (cx, cy, 0.01), mat(ROCK3), verts=64)
    o.scale = (rx * grow, ry * grow, 1)
mound(0, mat(SAND))
mound(1, mat(SAND))
mound(2, mat(GRASS1))

# tide pools
for x, y, r in [(-5.5, -2.6, 0.9), (-7.2, 1.2, 0.7), (-4.0, 3.4, 0.6)]:
    o = cyl(r, 0.03, (x, y, ground_z(x, y) + 0.01), mat(SEA1, rough=0.1), verts=18)
    o.scale = (1, 0.75, 1)
    for k in range(5):
        a = k * 1.3 + x
        rock(0.2 + 0.1 * (k % 2), (x + math.cos(a) * r, y + math.sin(a) * r * 0.75, ground_z(x, y)), mat(ROCK2))

# shoreline + scattered rocks
for k in range(26):
    a = random.uniform(0, 6.28)
    rr = random.uniform(0.93, 1.06)
    x, y = math.cos(a) * 12 * rr, math.sin(a) * 8.5 * rr
    if -2 < x < 3.5 and y < -6:   # keep the jetty landing clear
        continue
    rock(random.uniform(0.3, 1.0), (x, y, 0.1), mat(random.choice([ROCK1, ROCK2, ROCK3])))
for x, y, r in [(18, -6, 1.6), (20.5, -4.6, 0.9), (-21, 5, 1.2), (8, -11, 0.8), (-12, 8.5, 1.4)]:
    rock(r, (x, y, 0.1), mat(ROCK1))

# grass tufts
for k in range(60):
    a, d = random.uniform(0, 6.28), random.uniform(0, 0.92)
    x, y = 3.5 + math.cos(a) * 6.0 * d, 1.8 + math.sin(a) * 4.6 * d
    if abs(x - 5.2) < 2.2 and abs(y - 3.2) < 2.0:
        continue
    cone(0.09, 0.0, random.uniform(0.25, 0.5), (x, y, ground_z(x, y) + 0.15), mat(GRASS2), verts=5)


TX, TY = 5.2, 3.4
# foam: a pale broken ring where the shallows meet the sand
FOAM = "#d8ecdf"
for cx, cy, rx, ry in [(0, 0, 12.75, 9.15), (-15.5, -0.5, 5.15, 3.65)]:
    n = 70
    for k in range(n):
        if random.random() < 0.62:
            continue
        a = k * 6.283 / n
        o = box((random.uniform(0.3, 0.6), 0.09, 0.02), (cx + math.cos(a) * rx * random.uniform(0.99, 1.03), cy + math.sin(a) * ry * random.uniform(0.99, 1.03), 0.03),
                mat(SEA3, emit=0.0 if NIGHT else 0.35), rot=(0, 0, a + math.pi / 2))
# glints out on the open water
for k in range(90):
    x, y = random.uniform(-34, 30), random.uniform(-20, 22)
    if ground_z(x, y) > 0 or (((x) / 15) ** 2 + ((y) / 11) ** 2) < 1 or (((x + 15.5) / 7) ** 2 + ((y + .5) / 5.4) ** 2) < 1:
        continue
    box((random.uniform(0.5, 1.4), 0.07, 0.01), (x, y, 0.02), mat(SEA3, emit=0.15))
# stepping stones from the door down to the jetty
for k in range(9):
    t = k / 8
    x = TX + (0.8 - TX) * t + 0.5 * math.sin(t * 5)
    y = (TY - 2.2) + (-6.6 - (TY - 2.2)) * t
    o = cyl(0.33, 0.06, (x, y, ground_z(x, y) + 0.02), mat(ROCK3), verts=7)
    o.scale = (1, 0.8, 1)
# a low fence along the yard
for k in range(7):
    x, y = 0.2 + k * 0.75, 3.9 - 0.55 * k * 0.3 - 4.9
    z = ground_z(x, y)
    cyl(0.05, 0.55, (x, y, z + 0.27), mat(DARK2), verts=6)
    if k < 6:
        box((0.78, 0.05, 0.06), (x + 0.37, y - 0.08, z + 0.42), mat(ROCK3), rot=(0, 0, -0.21))
# workbench by the cottage
wx, wy = 6.4, -0.9
wz = ground_z(wx, wy)
box((1.5, 0.7, 0.1), (wx, wy, wz + 0.62), mat(SAND))
for dx in (-0.65, 0.65):
    for dy in (-0.27, 0.27):
        box((0.1, 0.1, 0.6), (wx + dx, wy + dy, wz + 0.3), mat(DARK2))
box((0.3, 0.22, 0.2), (wx - 0.3, wy, wz + 0.77), mat(SEA3))

# ---- the tower -----------------------------------------------------------
tz = ground_z(TX, TY) - 0.1
rock(2.6, (TX, TY, tz - 0.2), mat(ROCK2), squash=0.45, sub=3)
tz += 0.7
cyl(1.95, 0.5, (TX, TY, tz + 0.25), mat(DARK2), verts=18)
tz += 0.5
SEGS, TH, R0, R1 = 5, 7.5, 1.7, 1.15
for i in range(SEGS):
    a, b = i / SEGS, (i + 1) / SEGS
    cone(R0 + (R1 - R0) * a, R0 + (R1 - R0) * b, TH / SEGS, (TX, TY, tz + TH * (a + b) / 2),
         mat(RED if i % 2 else CREAM), verts=18)
top = tz + TH
cyl(1.75, 0.18, (TX, TY, top + 0.09), mat(DARK), verts=18)                       # gallery deck
bpy.ops.mesh.primitive_torus_add(major_radius=1.7, minor_radius=0.035, location=(TX, TY, top + 0.6),
                                 major_segments=18, minor_segments=6)
_fin(mat(DARK))
for k in range(9):
    a = k * 6.283 / 9
    cyl(0.03, 0.5, (TX + math.cos(a) * 1.7, TY + math.sin(a) * 1.7, top + 0.38), mat(DARK), verts=6)
LAMP_Z = top + 0.9
cyl(0.9, 1.3, (TX, TY, LAMP_Z), mat(WARM, emit=2.5 if NIGHT else 1.6, alpha=0.55, rough=0.1), verts=10)
ball(0.38, (TX, TY, LAMP_Z), mat(CORE, emit=30.0), smooth=True)
for k in range(10):
    a = k * 6.283 / 10
    cyl(0.035, 1.3, (TX + math.cos(a) * 0.9, TY + math.sin(a) * 0.9, LAMP_Z), mat(DARK), verts=6)
cone(1.15, 0.08, 1.0, (TX, TY, LAMP_Z + 1.15), mat(RED), verts=10)
ball(0.12, (TX, TY, LAMP_Z + 1.7), mat(DARK))
point((TX, TY, LAMP_Z), WARM, 9000 if NIGHT else 2500, radius=0.4)
# door + windows, facing the camera (south)
box((0.75, 0.2, 1.3), (TX, TY - R0 + 0.02, tz + 0.65), mat(DARK))
box((0.3, 0.2, 0.3), (TX, TY - R0 + 0.0, tz + 1.0), mat(WARM, emit=6.0))
for zz, rr in [(tz + 3.2, 1.47), (tz + 5.6, 1.3)]:
    box((0.4, 0.2, 0.6), (TX, TY - rr + 0.03, zz), mat(WARM, emit=7.0))
    box((0.56, 0.16, 0.08), (TX, TY - rr + 0.0, zz - 0.36), mat(DARK))
# the beam: a soft warm cone going out over the water
bm = cone(0.35, 4.2, 46, (TX - 23, TY, LAMP_Z), mat(CORE, emit=1.2 if NIGHT else 0.5, alpha=0.10 if NIGHT else 0.05),
          verts=24, rot=(0, math.radians(90), 0))
bm.rotation_euler = (0, math.radians(90), math.radians(-128))
bm.location = (TX - 23 * math.cos(math.radians(52)), TY + 23 * math.sin(math.radians(52)), LAMP_Z)
bm.visible_shadow = False
if CAM != "hero":
    bm.hide_render = True

# ---- keeper's cottage ----------------------------------------------------
CX, CY = 8.3, 2.3
cz = ground_z(CX, CY) - 0.05
box((2.6, 2.0, 1.5), (CX, CY, cz + 0.75), mat(CREAM))
bpy.ops.mesh.primitive_cylinder_add(vertices=3, radius=1.32, depth=2.9, location=(CX, CY, cz + 1.88))
roof = _fin(mat(DARK), rot=(0, math.radians(90), 0))
roof.rotation_euler = (math.radians(90), math.radians(30), math.radians(90))
roof.scale = (1, 0.72, 1)
box((0.4, 0.4, 0.9), (CX + 0.8, CY + 0.3, cz + 2.4), mat(ROCK3))
box((0.55, 0.12, 0.95), (CX - 0.6, CY - 1.0, cz + 0.5), mat(DARK))
box((0.6, 0.12, 0.5), (CX + 0.5, CY - 1.0, cz + 0.9), mat(WARM, emit=7.0))
box((0.04, 0.14, 0.5), (CX + 0.5, CY - 1.02, cz + 0.9), mat(DARK))
box((0.6, 0.14, 0.04), (CX + 0.5, CY - 1.02, cz + 0.9), mat(DARK))
point((CX + 0.5, CY - 1.5, cz + 0.9), WARM, 120 if NIGHT else 40)

# ---- jetty ---------------------------------------------------------------
for k in range(11):
    y = -7.2 - k * 0.55
    box((1.5, 0.45, 0.08), (0.8 + 0.03 * math.sin(k * 2.1), y, 0.55), mat(ROCK3 if k % 3 else SAND),
        rot=(0, 0, 0.04 * math.sin(k * 1.7)))
for y in (-7.6, -9.8, -12.4):
    for dx in (-0.65, 0.65):
        cyl(0.09, 1.3, (0.8 + dx, y, 0.2), mat(DARK2), verts=7)
# mooring lantern at the end of the jetty
cyl(0.05, 1.1, (1.45, -12.4, 1.2), mat(DARK), verts=6)
box((0.2, 0.2, 0.26), (1.45, -12.4, 1.85), mat(CORE, emit=14.0))
point((1.45, -12.4, 1.85), WARM, 220 if NIGHT else 60)

# ---- props ---------------------------------------------------------------
def crate(x, y, s=0.6, yaw=0.0):
    z = ground_z(x, y)
    box((s, s, s), (x, y, z + s / 2), mat(DARK2), rot=(0, 0, yaw))
    box((s * 1.04, s * 1.04, s * 0.12), (x, y, z + s * 0.25), mat(ROCK3), rot=(0, 0, yaw))
    box((s * 1.04, s * 1.04, s * 0.12), (x, y, z + s * 0.75), mat(ROCK3), rot=(0, 0, yaw))


crate(1.6, -3.9, 0.65, 0.3)
crate(2.4, -4.2, 0.5, -0.4)
crate(1.9, -4.0, 0.42, 0.9)
bpy.context.object.location.z += 0.6


def driftwood(x, y, yaw, n=3):
    z = ground_z(x, y)
    for k in range(n):
        cyl(0.09 + 0.03 * k, 1.5 - 0.3 * k, (x + 0.12 * k, y + 0.22 * k, z + 0.1 + 0.05 * k), mat(ROCK3 if k else SAND),
            verts=7, rot=(math.radians(90), 0, yaw + 0.25 * k))


driftwood(-15.2, -0.6, 0.6)
driftwood(-8.5, -3.6, 2.0, 2)
driftwood(-2.2, 4.6, 1.2, 2)
driftwood(6.5, -4.4, -0.4, 2)

# kelp
for x, y in [(-13.6, 0.9), (-6.4, -4.4), (-9.4, 2.4)]:
    z = ground_z(x, y)
    for k in range(4):
        o = box((0.16, 0.9, 0.03), (x + 0.12 * k, y + 0.06 * k, z + 0.03), mat(GRASS2 if k % 2 else GRASS1),
                rot=(0, 0, 0.5 * k + x))

# the bottle: a story object, so it is warm
BX, BY = -3.2, -5.2
bz = ground_z(BX, BY)
cyl(0.11, 0.42, (BX, BY, bz + 0.12), mat(SEA3, rough=0.1, emit=0.4), verts=8, rot=(math.radians(78), 0, 0.7))
ball(0.07, (BX, BY, bz + 0.14), mat(CORE, emit=10.0))
point((BX, BY, bz + 0.4), WARM, 35 if NIGHT else 12, radius=0.05)

# ---- the keepers ---------------------------------------------------------
def keeper(x, y, yaw, kind):
    z = ground_z(x, y)
    parts = []
    coat = YEL if kind == "a" else RED
    for dx in (-0.11, 0.11):                                         # legs + boots
        parts.append(cyl(0.085, 0.3, (dx, 0, 0.15), mat(DARK), verts=8))
        parts.append(box((0.17, 0.26, 0.1), (dx, -0.04, 0.05), mat(DARK2)))
    parts.append(cone(0.36, 0.2, 0.62, (0, 0, 0.56), mat(coat), verts=10))          # coat
    parts.append(cone(0.385, 0.36, 0.07, (0, 0, 0.27), mat(CORAL1 if kind == "b" else WARM), verts=10))  # hem
    parts.append(ball(0.25, (0, 0, 1.03), mat(SKIN), sub=3, smooth=True))            # head
    for dx in (-0.09, 0.09):                                                         # eyes
        parts.append(ball(0.032, (dx, -0.225, 1.05), mat(DARK)))
    if kind == "a":
        # sou'wester: long brim, tipped back
        parts.append(cone(0.46, 0.3, 0.07, (0, 0.1, 1.17), mat(YEL), verts=12, rot=(math.radians(-22), 0, 0)))
        parts.append(ball(0.265, (0, 0.06, 1.18), mat(YEL), sub=2, scale=(1, 1, 0.78)))
        # lantern arm, held forward
        parts.append(cyl(0.065, 0.4, (0.31, -0.14, 0.66), mat(coat), verts=7, rot=(math.radians(55), 0, 0)))
        parts.append(cyl(0.065, 0.36, (-0.3, 0, 0.6), mat(coat), verts=7, rot=(0, math.radians(18), 0)))
        parts.append(ball(0.07, (0.31, -0.31, 0.56), mat(RED)))
        parts.append(box((0.13, 0.13, 0.17), (0.31, -0.33, 0.36), mat(CORE, emit=16.0)))
        parts.append(box((0.16, 0.16, 0.03), (0.31, -0.33, 0.46), mat(DARK)))
        parts.append(box((0.16, 0.16, 0.03), (0.31, -0.33, 0.26), mat(DARK)))
    else:
        # hair + bun, scarf with a tail in the wind
        parts.append(ball(0.265, (0, 0.045, 1.07), mat(DARK), sub=2))
        parts.append(ball(0.13, (0, 0.2, 1.27), mat(DARK), sub=2))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.2, minor_radius=0.075, location=(0, 0, 0.84),
                                         major_segments=10, minor_segments=6)
        parts.append(_fin(mat(CREAM)))
        parts.append(box((0.13, 0.42, 0.05), (0.2, 0.26, 0.82), mat(CREAM), rot=(math.radians(-12), 0, math.radians(-25))))
        for dx, r in ((-0.3, 16), (0.3, -16)):
            parts.append(cyl(0.065, 0.36, (dx, 0, 0.6), mat(coat), verts=7, rot=(0, math.radians(r), 0)))
            parts.append(ball(0.07, (dx * 1.17, 0, 0.44), mat(CREAM)))
    bpy.ops.object.empty_add(location=(x, y, z))
    root = bpy.context.object
    for p in parts:
        p.parent = root
    INK.extend(parts)
    root.rotation_euler = (0, 0, yaw)
    if kind == "a":
        point((x + 0.2, y - 0.55, z + 0.45), WARM, 110 if NIGHT else 30, radius=0.06)
    return root


keeper(-1.5, -3.3, math.radians(-20), "a")
keeper(-0.2, -2.9, math.radians(25), "b")

# ---- the hermit crab -----------------------------------------------------
def crab(x, y, yaw, s=1.0):
    z = ground_z(x, y)
    parts = [
        ball(0.26, (0, 0.1, 0.27), mat(CORAL1), sub=2, scale=(1, 1, 0.9)),          # shell
        cone(0.2, 0.0, 0.3, (0.05, 0.22, 0.47), mat(CORAL2), verts=8, rot=(math.radians(-35), 0, 0)),
        ball(0.15, (0, -0.16, 0.14), mat(CORAL2), sub=2, scale=(1.2, 1, 0.7)),      # body
    ]
    for dx in (-0.07, 0.07):
        parts.append(cyl(0.018, 0.16, (dx, -0.24, 0.27), mat(CORAL2), verts=5))
        parts.append(ball(0.04, (dx, -0.24, 0.36), mat(DARK)))
    for dx in (-0.24, 0.24):
        parts.append(ball(0.1, (dx, -0.3, 0.12), mat(CORAL1), sub=1, scale=(1, 1.3, 0.8)))
        for k in range(2):
            parts.append(cyl(0.022, 0.2, (dx * (0.9 + 0.2 * k), -0.05 + 0.13 * k, 0.07), mat(CORAL2), verts=5,
                             rot=(0, math.radians(60 if dx > 0 else -60), 0)))
    bpy.ops.object.empty_add(location=(x, y, z))
    root = bpy.context.object
    for p in parts:
        p.parent = root
    INK.extend(parts)
    root.rotation_euler = (0, 0, yaw)
    root.scale = (s, s, s)


crab(-4.2, -3.5, math.radians(55), 1.25)

# ---- light and sky -------------------------------------------------------
world = bpy.data.worlds.new("dusk")
scene.world = world
world.use_nodes = True
nt = world.node_tree
nt.nodes.clear()
tc = nt.nodes.new("ShaderNodeTexCoord")
sep = nt.nodes.new("ShaderNodeSeparateXYZ")
ramp = nt.nodes.new("ShaderNodeValToRGB")
mr = nt.nodes.new("ShaderNodeMapRange")
mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = -1.0, 1.0
bg = nt.nodes.new("ShaderNodeBackground")
wo = nt.nodes.new("ShaderNodeOutputWorld")
stops = ([(0.0, "#191536"), (0.5, "#33265a"), (0.62, "#47336d"), (1.0, "#191536")] if NIGHT else
         [(0.0, "#33265a"), (0.5, "#f2ae80"), (0.58, "#d98d78"), (0.68, "#ab6a85"), (0.82, "#61437e"), (1.0, "#33265a")])
els = ramp.color_ramp.elements
els[0].position, els[0].color = stops[0][0], hexc(stops[0][1])
els[1].position, els[1].color = stops[-1][0], hexc(stops[-1][1])
for p, c in stops[1:-1]:
    els.new(p).color = hexc(c)
bg.inputs["Strength"].default_value = 0.9 if NIGHT else 1.0
nt.links.new(tc.outputs["Generated"], sep.inputs[0])
nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
nt.links.new(mr.outputs[0], ramp.inputs[0])
nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
nt.links.new(bg.outputs[0], wo.inputs["Surface"])

bpy.ops.object.light_add(type="SUN", location=(0, 0, 30))
sun = bpy.context.object
if NIGHT:
    sun.data.color = hexc("#d8ecdf")[:3]
    sun.data.energy = 1.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(140))
else:
    sun.data.color = hexc("#f2ae80")[:3]
    sun.data.energy = 4.2
    sun.rotation_euler = (math.radians(68), 0, math.radians(-118))   # low, from the west
sun.data.angle = math.radians(4)

# ---- camera --------------------------------------------------------------
bpy.ops.object.camera_add()
cam = bpy.context.object
scene.camera = cam


def aim(pos, target):
    cam.location = pos
    cam.rotation_euler = (Vector(target) - Vector(pos)).to_track_quat("-Z", "Y").to_euler()


if CAM == "hero":
    cam.data.lens = 38
    aim((-17, -21, 3.2), (2.5, 1.5, 5.2))
else:
    cam.data.type = "ORTHO"
    target = Vector((-2.0, 1.2, 1.6)) if CAM == "game" else Vector((-0.8, -2.4, 1.6))
    cam.data.ortho_scale = 38 if CAM == "game" else 11.5
    back = Vector((0.0, -1.0, 0.95)).normalized() * 70      # top-down 3/4, looking north
    aim(tuple(target + back), tuple(target))
cam.data.clip_end = 400

# ---- render --------------------------------------------------------------
scene.render.engine = "BLENDER_EEVEE_NEXT"
scene.eevee.taa_render_samples = 48
scene.eevee.use_raytracing = not TOON
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.render.resolution_x, scene.render.resolution_y = W, H
scene.render.film_transparent = False
if W <= 640:
    scene.render.filter_size = 0.01
if (TOON or HYBRID) and W > 640:
    scene.render.use_freestyle = True
    scene.render.line_thickness = max(1.0, W / 900)
    ls = bpy.context.view_layer.freestyle_settings.linesets
    lineset = ls[0] if len(ls) else ls.new("ink")
    lineset.linestyle.color = hexc("#1f1b29")[:3]
    lineset.select_crease = False
    lineset.select_border = False
    if HYBRID:
        coll = bpy.data.collections.new("ink")
        scene.collection.children.link(coll)
        for o in INK:
            coll.objects.link(o)
        lineset.select_by_collection = True
        lineset.collection = coll
        scene.render.line_thickness = max(1.0, W / 1000)
scene.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("WROTE", OUT)
