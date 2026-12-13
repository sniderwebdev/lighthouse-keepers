"""Builds every model the game currently uses. Run via tools/build_models.sh.

    blender -b --factory-startup --python art/blender/build_models.py

One function per model, one .glb per function. Re-running is the only supported
way to change a model (CLAUDE.md, Rendering & art law).
"""
import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lk  # noqa: E402
from lk import CORAL3, INK, RED2, SEA2, SEA4, WARM1  # noqa: E402,F401
from lk import (CORAL2, SEA3, CORAL1, CORE, CREAM, DARK, DARK2, GRASS1, GRASS2, RED, ROCK1, ROCK2, ROCK3, SAND,  # noqa: E402
                SEA1, SEA4, SKIN, WARM, YEL, ball, box, cone, cyl, mat, rock, torus)

R = math.radians


# ---- the keepers -------------------------------------------------------------
# Silhouette-first (DESIGN.md section 6): A is a sou'wester brim, a yellow coat and
# a lantern arm; B is a hair bun, a scarf tail and a red coat. Parts are grouped
# by what moves together, each with its pivot where it hinges, so the game can
# walk them without a rig: leg_l, leg_r, arm_l, arm_r, body.
HIP_Z, SHOULDER_Z = 0.30, 0.74


def keeper(kind):
    lk.reset()
    coat = YEL if kind == "a" else RED
    root = lk.empty("keeper_" + kind)

    body = [
        cone(0.36, 0.2, 0.62, (0, 0, 0.56), mat(coat), verts=10),
        cone(0.385, 0.36, 0.07, (0, 0, 0.27), mat(WARM if kind == "a" else CORAL1), verts=10),
        ball(0.25, (0, 0, 1.03), mat(SKIN), sub=3, smooth=True),
    ]
    # A face you can read from the camera's distance: eyes big enough to be
    # eyes, a catch-light in each, cheeks, a nose. Then what the coat is done
    # up with.
    # Kept out of the body mesh so the ink hull does not wrap each eye and
    # button in a black blob: the line belongs to the silhouette.
    face = []
    for sx in (-1, 1):
        face.append(ball(0.046, (sx * 0.095, -0.215, 1.05), mat(DARK)))
        face.append(ball(0.05, (sx * 0.165, -0.18, 0.96), mat(CORAL2), scale=(1, 0.5, 0.7)))
    face.append(ball(0.03, (0, -0.25, 0.99), mat(lk.SKY[7]), sub=1))
    for bz, by in ((0.66, -0.255), (0.5, -0.3)):
        face.append(ball(0.03, (0, by, bz), mat(DARK if kind == "a" else CREAM), sub=1))
    if kind == "a":
        # A sou'wester: short in front and tipped up off the face, long behind.
        body.append(cone(0.43, 0.3, 0.07, (0, 0.15, 1.18), mat(YEL), verts=12, rot=(R(-30), 0, 0)))
        body.append(ball(0.265, (0, 0.06, 1.18), mat(YEL), sub=2, scale=(1, 1, 0.78)))
        # The red scarf (DESIGN section 6: keeper reds), with a tail to the wind.
        body.append(torus(0.2, 0.07, (0, 0, 0.84), mat(RED)))
        scarf = (box((0.12, 0.05, 0.36), (-0.17, -0.2, 0.7), mat(RED), rot=(R(12), 0, R(10))), (-0.17, -0.2, 0.86))
    else:
        body.append(ball(0.265, (0, 0.045, 1.07), mat(DARK), sub=2))
        body.append(ball(0.13, (0, 0.2, 1.27), mat(DARK), sub=2))
        body.append(torus(0.2, 0.075, (0, 0, 0.84), mat(CREAM)))
        scarf = (box((0.13, 0.42, 0.05), (0.2, 0.26, 0.82), mat(CREAM), rot=(R(-12), 0, R(-25))), (0.12, 0.07, 0.85))
    groups = [lk.join("body", body, (0, 0, HIP_Z), root)]

    for name, dx in (("leg_l", -0.11), ("leg_r", 0.11)):
        parts = [cyl(0.085, 0.3, (dx, 0, 0.15), mat(DARK), verts=8),
                 box((0.17, 0.26, 0.1), (dx, -0.04, 0.05), mat(DARK2))]
        groups.append(lk.join(name, parts, (dx, 0, HIP_Z), root))

    for name, dx in (("arm_l", -0.3), ("arm_r", 0.3)):
        if kind == "a" and name == "arm_r":
            # The lantern arm: held forward, and it carries the light.
            parts = [
                cyl(0.065, 0.4, (0.31, -0.14, 0.66), mat(coat), verts=7, rot=(R(55), 0, 0)),
                ball(0.085, (0.31, -0.31, 0.56), mat(RED)),
                ball(0.036, (0.25, -0.33, 0.6), mat(RED), sub=1),
                cyl(0.078, 0.06, (0.31, -0.25, 0.6), mat(CREAM), verts=7, rot=(R(55), 0, 0)),
                box((0.13, 0.13, 0.17), (0.31, -0.33, 0.36), mat(CORE, emit=6.0)),
                box((0.16, 0.16, 0.03), (0.31, -0.33, 0.46), mat(DARK)),
                box((0.16, 0.16, 0.03), (0.31, -0.33, 0.26), mat(DARK)),
            ]
        else:
            lean = 18 if dx < 0 else -18
            parts = [cyl(0.065, 0.36, (dx, 0, 0.6), mat(coat), verts=7, rot=(0, R(lean), 0)),
                     # A mitten, not a ball: a thumb, and a cuff where the sleeve ends.
                     ball(0.085, (dx * 1.17, 0, 0.43), mat(RED if kind == "a" else CREAM), scale=(1, 1, 1.2)),
                     ball(0.036, (dx * 1.17, -0.075, 0.46), mat(RED if kind == "a" else CREAM), sub=1),
                     cyl(0.078, 0.06, (dx * 1.14, 0, 0.52), mat(CREAM if kind == "a" else RED), verts=7, rot=(0, R(lean), 0))]
        groups.append(lk.join(name, parts, (dx * 0.87, 0, SHOULDER_Z), root))

    for g in groups:
        lk.ink(g)
    lk.bpy.context.view_layer.update()
    lk.join("face", face, (0, 0, HIP_Z), groups[0])
    # The scarf's tail is its own part, hinged at the neck, so the wind can
    # take it (keeper3d.gd). It rides the body.
    tail = lk.join("scarf", [scarf[0]], scarf[1], groups[0])
    lk.ink(tail)
    if kind == "b":
        # Elio's second lantern, at her belt. Its own object: the game shows it
        # only once the sea chest has been carried home (CONTENT.md).
        lamp = [box((0.12, 0.12, 0.16), (-0.33, -0.2, 0.42), mat(CORE, emit=6.0)),
                box((0.15, 0.15, 0.03), (-0.33, -0.2, 0.51), mat(DARK)),
                box((0.15, 0.15, 0.03), (-0.33, -0.2, 0.33), mat(DARK)),
                cyl(0.012, 0.12, (-0.33, -0.2, 0.58), mat(DARK), verts=4)]
        lk.join("second_lantern", lamp, (-0.33, -0.2, 0.42), root)
    lk.export("keeper_" + kind)


def keeper_a():
    keeper("a")


def keeper_b():
    keeper("b")


# ---- props -------------------------------------------------------------------
def crate():
    lk.reset()
    s = 0.7
    parts = [box((s, s, s), (0, 0, s / 2), mat(DARK2)),
             box((s * 1.05, s * 1.05, s * 0.12), (0, 0, s * 0.25), mat(ROCK3)),
             box((s * 1.05, s * 1.05, s * 0.12), (0, 0, s * 0.75), mat(ROCK3))]
    lk.join("crate", parts)
    lk.export("crate")


def heavy_crate():
    """The thing it takes two to carry: longer than a crate, roped, with a
    handle at each end — where to stand is drawn on it."""
    lk.reset()
    parts = [box((1.5, 0.8, 0.7), (0, 0, 0.35), mat(DARK2)),
             box((1.56, 0.86, 0.1), (0, 0, 0.2), mat(ROCK3)),
             box((1.56, 0.86, 0.1), (0, 0, 0.55), mat(ROCK3)),
             box((0.1, 0.86, 0.74), (-0.45, 0, 0.36), mat(CREAM)),
             box((0.1, 0.86, 0.74), (0.45, 0, 0.36), mat(CREAM))]
    for dx in (-0.8, 0.8):
        parts.append(torus(0.16, 0.035, (dx, 0, 0.42), mat(CREAM), seg=8, rot=(0, R(90), 0)))
    lk.join("heavy_crate", parts)
    lk.export("heavy_crate")


def sea_chest():
    """Elio's sea chest. A story object, so it is allowed warmth: brass bands
    and a brass lock. A handle at each end, because it takes two."""
    lk.reset()
    parts = [box((1.5, 0.82, 0.55), (0, 0, 0.275), mat(DARK2)),
             box((1.56, 0.88, 0.08), (0, 0, 0.04), mat(DARK))]
    lid = cyl(0.41, 1.5, (0, 0, 0.55), mat(DARK2), verts=10, rot=(0, R(90), 0))
    lid.scale = (0.62, 1, 1)
    parts.append(lid)
    for dx in (-0.5, 0.5):
        band = cyl(0.43, 0.1, (dx, 0, 0.55), mat(YEL), verts=10, rot=(0, R(90), 0))
        band.scale = (0.64, 1, 1)
        parts.append(band)
        parts.append(box((0.1, 0.86, 0.56), (dx, 0, 0.28), mat(YEL)))
    parts.append(box((0.16, 0.06, 0.2), (0, -0.44, 0.5), mat(WARM, emit=1.2)))
    for dx in (-0.8, 0.8):
        parts.append(torus(0.16, 0.035, (dx, 0, 0.36), mat(CREAM), seg=8, rot=(0, R(90), 0)))
    lk.join("sea_chest", parts)
    lk.export("sea_chest")


def carry_mark():
    """Where the heavy crate is wanted: four corner stones."""
    lk.reset()
    parts = []
    for dx in (-1, 1):
        for dy in (-1, 1):
            parts.append(box((0.4, 0.12, 0.06), (dx * 0.75, dy * 0.52, 0.03), mat(CREAM)))
            parts.append(box((0.12, 0.4, 0.06), (dx * 0.89, dy * 0.38, 0.03), mat(CREAM)))
    lk.join("carry_mark", parts)
    lk.export("carry_mark")


def crank():
    """The lamp crank. Its handle is warm: it is the one thing here that is a
    story object, and the eye should find it."""
    lk.reset()
    root = lk.empty("crank")
    base = [cyl(0.34, 0.14, (0, 0, 0.07), mat(DARK), verts=10),
            cyl(0.1, 1.0, (0, 0, 0.6), mat(DARK2), verts=8),
            box((0.26, 0.3, 0.26), (0, 0, 1.12), mat(ROCK3))]
    lk.join("post", base, (0, 0, 0), root)
    wheel = [torus(0.34, 0.04, (0, -0.2, 1.12), mat(DARK), seg=12, rot=(R(90), 0, 0)),
             box((0.66, 0.05, 0.05), (0, -0.2, 1.12), mat(DARK)),
             box((0.05, 0.05, 0.66), (0, -0.2, 1.12), mat(DARK)),
             cyl(0.045, 0.22, (0.3, -0.31, 1.12), mat(YEL, emit=1.5), verts=7, rot=(R(90), 0, 0))]
    lk.join("wheel", wheel, (0, -0.2, 1.12), root)
    lk.export("crank")


# ---- the feel room -----------------------------------------------------------
# Ground height is ONE profile along x, written out beside the model so the game
# reads the same numbers the mesh was built from (ground_y in world3d.gd).
#
# The shore is a straight ramp between x=8 and x=30 on purpose: the water plane
# rises linearly with the tide, so it reaches the wet/dry line exactly as the
# phase flips to MID and the turf exactly as it flips to HIGH. The tide you see
# and the tide that closes the zones are the same line.
ROOM_W, ROOM_D = 48.0, 28.0
TIDE_RISE = 1.6
PROFILE = [(0.0, -0.6), (6.0, -0.3), (8.0, 0.08), (19.0, 0.80), (30.0, 1.52), (31.0, 1.70), (48.0, 1.80)]
ZONES = {"sea_edge": 8.0, "wet_dry": 19.0, "dry_turf": 30.0}


def ground_y(x):
    for (x0, y0), (x1, y1) in zip(PROFILE, PROFILE[1:]):
        if x <= x1:
            t = (x - x0) / (x1 - x0)
            return y0 + (y1 - y0) * max(0.0, t)
    return PROFILE[-1][1]


def feel_room():
    import bpy
    lk.reset(seed=11)
    # Blender y = -(Godot z): the room runs from the north wall (y=0) south to y=-28.
    def at(x, z, lift=0.0):
        return (x, -z, ground_y(x) + lift)

    # The ground is a faceted sheet: metre-ish cells, each vertex nudged a few
    # centimetres so every triangle catches the low sun differently. The nudge
    # is small enough that feet (which use the clean profile) never visibly
    # float or sink. Bands meet along a ragged line, not a ruled one.
    m = 3.0
    xs = sorted(set([p[0] for p in PROFILE] + [x * 1.0 for x in range(0, int(ROOM_W) + 1)]))
    zs = [-m + k * 1.0 for k in range(int(ROOM_D + 2 * m) + 1)]
    verts, index = [], {}
    for i, x in enumerate(xs):
        for j, z in enumerate(zs):
            jx = random.uniform(-0.3, 0.3) if x not in (0.0, ROOM_W) else 0.0
            jz = random.uniform(-0.3, 0.3)
            index[(i, j)] = len(verts)
            verts.append((x + jx, -(z + jz), ground_y(x + jx) + random.uniform(-0.035, 0.035)))
    edges = [8.0, 19.0, 30.0]
    bands = [ROCK2, ROCK3, SAND, GRASS1]
    by_band = {b: [] for b in bands}
    for j in range(len(zs) - 1):
        ragged = [e + 0.9 * math.sin(zs[j] * 0.7 + e) + random.uniform(-0.5, 0.5) for e in edges]
        for i in range(len(xs) - 1):
            cx = (xs[i] + xs[i + 1]) / 2
            band = bands[sum(1 for e in ragged if cx > e)]
            q = [index[(i, j)], index[(i, j + 1)], index[(i + 1, j + 1)], index[(i + 1, j)]]
            tris = [(q[0], q[1], q[2]), (q[0], q[2], q[3])] if random.random() < 0.5 else \
                   [(q[0], q[1], q[3]), (q[1], q[2], q[3])]
            by_band[band] += tris
    strips = []
    for band, faces in by_band.items():
        mesh = bpy.data.meshes.new("band")
        mesh.from_pydata(verts, [], faces)
        o = bpy.data.objects.new("band", mesh)
        bpy.context.scene.collection.objects.link(o)
        o.data.materials.append(mat(band))
        strips.append(o)
    lk.join("ground", strips)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode="OBJECT")

    decor = []
    # the wet band is darker where the last tide left it
    for k in range(14):
        x, z = random.uniform(9.5, 17.5), random.uniform(0.5, ROOM_D - 0.5)
        o = cyl(random.uniform(0.5, 1.1), 0.02, at(x, z, 0.04), mat(ROCK2), verts=7)
        o.scale = (1, random.uniform(0.5, 0.9), 1)
        decor.append(o)
    # pebbles and shells
    for k in range(70):
        x, z = random.uniform(8.5, 30), random.uniform(0.5, ROOM_D - 0.5)
        decor.append(rock(random.uniform(0.06, 0.16), at(x, z, 0.03), mat(random.choice([ROCK1, ROCK2, CREAM])), sub=1))
    # kelp left on the sand
    for k in range(9):
        x, z = random.uniform(9, 20), random.uniform(2, ROOM_D - 2)
        for j in range(4):
            decor.append(box((0.16, 0.9, 0.03), at(x + 0.12 * j, z + 0.06 * j, 0.03),
                             mat(GRASS2 if j % 2 else GRASS1), rot=(0, 0, 0.5 * j + x)))
    # tide pools
    for x, z, r in [(13.0, 6.0, 1.0), (15.5, 20.5, 0.8), (22.0, 12.5, 0.7)]:
        o = cyl(r, 0.03, at(x, z, 0.05), mat(SEA1, rough=0.2), verts=14)
        o.scale = (1, 0.75, 1)
        decor.append(o)
        for j in range(5):
            a = j * 1.3 + x
            decor.append(rock(0.22, at(x + math.cos(a) * r, z + math.sin(a) * r * 0.75), mat(ROCK2)))
    # grass on the turf
    for k in range(160):
        x, z = random.uniform(30.6, 47.5), random.uniform(0.5, ROOM_D - 0.5)
        decor.append(cone(0.09, 0.0, random.uniform(0.25, 0.5), at(x, z, 0.15), mat(GRASS2), verts=5))
    # stepping stones across the turf
    for k in range(10):
        x, z = 31.5 + k * 1.5, 14.0 + 1.2 * math.sin(k * 0.9)
        o = cyl(0.4, 0.1, at(x, z, 0.03), mat(ROCK3), verts=7)
        o.scale = (1, 0.8, 1)
        decor.append(o)
    # the room's edges are rock, not a wall drawn on the floor
    for k in range(34):
        x = k * (ROOM_W / 33) + random.uniform(-0.4, 0.4)
        for z in (-0.6, ROOM_D + 0.6):
            if x < 7.0 and random.random() < 0.6:
                continue
            decor.append(rock(random.uniform(0.8, 1.7), at(x, z, 0.1), mat(random.choice([ROCK1, ROCK2, ROCK3]))))
    for k in range(20):
        decor.append(rock(random.uniform(0.9, 1.8), at(ROOM_W + 0.6, k * (ROOM_D / 19), 0.1),
                          mat(random.choice([ROCK1, ROCK2, ROCK3]))))
    # rocks standing in the sea
    for x, z, r in [(3.0, 5.0, 1.1), (5.0, 17.0, 0.8), (1.5, 23.0, 1.4), (4.2, 11.0, 0.6)]:
        decor.append(rock(r, (x, -z, 0.0), mat(ROCK1)))
    lk.join("decor", decor)
    lk.export("feel_room")

    meta = {"room": [ROOM_W, ROOM_D], "tide_rise": TIDE_RISE, "profile": PROFILE, "zones": ZONES}
    path = os.path.join(lk.OUT_DIR, "feel_room.json")
    with open(path, "w") as f:
        json.dump(meta, f, indent=1)
    print("LK_EXPORTED %s" % path)


# ---- the island: buildings ---------------------------------------------------
def tower():
    """The lighthouse. Three objects, because two of them change with the story:
    `lamp` (the glass and its core) and `windows` are dark until the keepers
    have earned the light — the game swaps their material, the model does not
    decide."""
    lk.reset()
    root = lk.empty("tower")
    segs, th, r0, r1 = 5, 7.5, 1.7, 1.15
    z0 = 0.5
    parts = [cyl(1.95, 0.5, (0, 0, 0.25), mat(DARK2), verts=16)]
    for i in range(segs):
        a, b = i / segs, (i + 1) / segs
        parts.append(cone(r0 + (r1 - r0) * a, r0 + (r1 - r0) * b, th / segs, (0, 0, z0 + th * (a + b) / 2),
                          mat(RED if i % 2 else CREAM), verts=16))
    top = z0 + th
    parts.append(cyl(1.75, 0.18, (0, 0, top + 0.09), mat(DARK), verts=16))
    parts.append(torus(1.7, 0.035, (0, 0, top + 0.6), mat(DARK), seg=16))
    for k in range(8):
        a = k * math.tau / 8
        parts.append(cyl(0.03, 0.5, (math.cos(a) * 1.7, math.sin(a) * 1.7, top + 0.38), mat(DARK), verts=5))
    lamp_z = top + 0.9
    for k in range(8):
        a = k * math.tau / 8 + 0.39
        parts.append(cyl(0.04, 1.3, (math.cos(a) * 0.92, math.sin(a) * 0.92, lamp_z), mat(DARK), verts=5))
    parts.append(cone(1.15, 0.08, 1.0, (0, 0, lamp_z + 1.15), mat(RED), verts=10))
    parts.append(ball(0.12, (0, 0, lamp_z + 1.7), mat(DARK)))
    parts.append(box((0.75, 0.2, 1.3), (0, -r0 + 0.02, z0 + 0.65), mat(DARK)))        # the door
    parts.append(box((0.9, 0.5, 0.12), (0, -r0 - 0.2, 0.06), mat(ROCK3)))             # its step
    for zz, rr in [(z0 + 3.2, 1.47), (z0 + 5.6, 1.3)]:
        parts.append(box((0.56, 0.16, 0.08), (0, -rr, zz - 0.36), mat(DARK)))
    lk.join("shell", parts, (0, 0, 0), root)
    lamp = [cyl(0.88, 1.26, (0, 0, lamp_z), mat(SEA1, rough=0.15), verts=8),
            ball(0.36, (0, 0, lamp_z), mat(SEA4), sub=2)]
    lk.join("lamp", lamp, (0, 0, lamp_z), root)
    wins = [box((0.3, 0.2, 0.3), (0, -r0, z0 + 1.0), mat(SEA1))]
    for zz, rr in [(z0 + 3.2, 1.47), (z0 + 5.6, 1.3)]:
        wins.append(box((0.4, 0.2, 0.6), (0, -rr + 0.03, zz), mat(SEA1)))
    lk.join("windows", wins, (0, 0, 0), root)
    lk.export("tower")


def cottage():
    """Home. Its window is lit — somebody lives here — and is its own object so
    the game can put the light where the glass is."""
    lk.reset()
    root = lk.empty("cottage")
    parts = [box((2.9, 2.2, 1.6), (0, 0, 0.8), mat(CREAM)),
             box((3.0, 2.3, 0.18), (0, 0, 0.09), mat(ROCK3)),
             box((0.45, 0.45, 1.0), (0.85, 0.35, 2.55), mat(ROCK3)),
             box((0.55, 0.55, 0.1), (0.85, 0.35, 3.08), mat(DARK)),
             box((0.6, 0.12, 1.05), (-0.7, -1.1, 0.6), mat(DARK)),
             box((0.76, 0.1, 0.1), (-0.7, -1.12, 1.17), mat(DARK2)),
             box((0.9, 0.5, 0.1), (-0.7, -1.4, 0.05), mat(ROCK3)),
             box((0.06, 0.14, 0.56), (0.6, -1.12, 1.0), mat(DARK)),
             box((0.7, 0.14, 0.06), (0.6, -1.12, 1.0), mat(DARK)),
             box((0.8, 0.2, 0.07), (0.6, -1.16, 0.7), mat(DARK2))]
    roof = cyl(1.45, 3.3, (0, 0, 2.02), mat(DARK), verts=3)
    roof.rotation_euler = (R(90), R(30), R(90))
    roof.scale = (1, 0.72, 1)
    parts.append(roof)
    # a woodpile under the eave: this is a house that gets used
    for k in range(5):
        parts.append(cyl(0.09, 0.7, (1.75, -0.6 + 0.19 * (k % 3), 0.1 + 0.17 * (k // 3)), mat(ROCK3 if k % 2 else SAND),
                         verts=6, rot=(0, R(90), 0)))
    lk.join("house", parts, (0, 0, 0), root)
    win = [box((0.64, 0.1, 0.5), (0.6, -1.1, 1.0), mat(WARM, emit=5.0))]
    lk.join("window", win, (0.6, -1.1, 1.0), root)
    lk.export("cottage")


PIER_LEN = 28.0


def pier():
    """Runs south (-Y) from its origin, deck top at z=0."""
    lk.reset()
    parts = []
    n = int(PIER_LEN / 0.5)
    for k in range(n):
        y = -0.25 - k * 0.5
        parts.append(box((1.7 + 0.08 * math.sin(k * 2.3), 0.44, 0.08), (0.03 * math.sin(k * 2.1), y, -0.04),
                         mat(ROCK3 if k % 3 else SAND), rot=(0, 0, 0.03 * math.sin(k * 1.7))))
    for k in range(int(PIER_LEN / 3.5) + 1):
        y = -0.4 - k * 3.5
        for dx in (-0.75, 0.75):
            parts.append(cyl(0.1, 2.6, (dx, y, -1.2), mat(DARK2), verts=6))
            parts.append(cyl(0.12, 0.3, (dx, y, 0.15), mat(DARK2), verts=6))
        parts.append(box((1.6, 0.1, 0.1), (0, y, -0.14), mat(DARK2)))
    # the mooring lantern at the far end: unlit glass until somebody lights it
    parts.append(cyl(0.05, 1.3, (0.75, -PIER_LEN + 0.3, 0.75), mat(DARK), verts=6))
    parts.append(box((0.2, 0.2, 0.26), (0.75, -PIER_LEN + 0.3, 1.5), mat(SEA3, rough=0.2)))
    parts.append(box((0.26, 0.26, 0.04), (0.75, -PIER_LEN + 0.3, 1.65), mat(DARK)))
    lk.join("pier", parts)
    lk.export("pier")


# ---- the island: props and a neighbour -----------------------------------------
def driftwood():
    lk.reset()
    parts = []
    for k in range(3):
        # Bleached by a year of sun and salt: it has to read against sand that
        # is the same ramp it used to be painted from.
        parts.append(cyl(0.11 + 0.035 * k, 1.8 - 0.35 * k, (0.14 * k, 0.26 * k, 0.12 + 0.06 * k), mat(CREAM if k != 1 else SAND),
                         verts=6, rot=(R(90), 0, 0.25 * k)))
    parts.append(cyl(0.05, 0.6, (0.34, -0.34, 0.32), mat(CREAM), verts=5, rot=(R(50), 0, 0.9)))
    lk.join("driftwood", parts)
    lk.export("driftwood")


def kelp():
    lk.reset()
    parts = []
    for k in range(5):
        parts.append(box((0.16, 0.9 - 0.08 * k, 0.03), (0.12 * k, 0.06 * k, 0.03 + 0.01 * k), mat(GRASS2 if k % 2 else GRASS1),
                         rot=(0, 0, 0.5 * k)))
    lk.join("kelp", parts)
    lk.export("kelp")


def rocks():
    for i, (seed, sizes) in enumerate([(3, [1.0]), (5, [0.8, 0.5]), (8, [1.3, 0.7, 0.45])]):
        lk.reset(seed=seed)
        parts = []
        for k, r in enumerate(sizes):
            parts.append(rock(r, (k * 0.9 * (1 if k < 2 else -0.6), 0.5 * k, r * 0.25), mat([ROCK2, ROCK1, ROCK3][k])))
        lk.join("rock", parts)
        lk.export("rock_%s" % "abc"[i])


def wreck():
    """The old wreck past the shoal (CONTENT canon: where the light answers from).

    A coaster, long dead: heeled on the rocks with her bow up, planking gone
    amidships so the ribs show, one mast stump, a deckhouse aft. Built lying
    along +Y (bow) on an even keel; the heel and the lift of the bow are the
    object's own rotation, so the game can stand her in the sea as she is.
    Scenery — no ink (DESIGN section 6).
    """
    lk.reset(seed=11)
    hull, deck = [], []
    # the hull, in three runs: stern, the broken waist, the bow
    hull.append(box((3.0, 3.2, 1.9), (0, -3.6, 0.95), mat(DARK)))
    hull.append(box((2.7, 0.5, 1.6), (0, -5.3, 1.1), mat(DARK2)))                       # the counter
    hull.append(box((3.0, 2.6, 1.9), (0, 2.4, 0.95), mat(DARK)))
    bow = cone(1.5, 0.12, 3.0, (0, 5.2, 0.95), mat(DARK), verts=4, rot=(R(-90), 0, R(45)))
    bow.scale = (1.0, 1.0, 0.9)
    hull.append(bow)
    hull.append(box((3.0, 3.0, 0.5), (0, -0.5, 0.25), mat(DARK2)))                      # the keel run under the waist
    # ribs where the planking is gone
    for k in range(6):
        y = -1.8 + k * 0.52
        for side in (-1, 1):
            hull.append(box((0.14, 0.14, 1.5), (side * 1.38, y, 1.2), mat(ROCK2), rot=(0, R(side * 8), 0)))
        if k % 2 == 0:
            hull.append(box((2.76, 0.12, 0.12), (0, y, 1.84), mat(ROCK2)))              # a deck beam still across
    # a strake or two still hanging on
    hull.append(box((0.1, 1.9, 0.3), (1.46, -1.0, 1.55), mat(DARK2), rot=(0, 0, R(3))))
    hull.append(box((0.1, 1.2, 0.3), (-1.46, 0.3, 0.9), mat(DARK2), rot=(R(6), 0, 0)))
    # decks: grey, weathered, lighter than the hull so she reads from above
    deck.append(box((2.8, 3.1, 0.12), (0, -3.6, 1.93), mat(ROCK3)))
    deck.append(box((2.8, 2.5, 0.12), (0, 2.4, 1.93), mat(ROCK3)))
    fore = cone(1.36, 0.1, 2.7, (0, 5.05, 1.93), mat(ROCK3), verts=4, rot=(R(-90), 0, R(45)))
    fore.scale = (1.0, 1.0, 0.07)
    deck.append(fore)
    # bulwarks
    for side in (-1, 1):
        deck.append(box((0.1, 3.2, 0.35), (side * 1.45, -3.6, 2.1), mat(DARK2)))
        deck.append(box((0.1, 2.6, 0.35), (side * 1.45, 2.4, 2.1), mat(DARK2)))
    # the deckhouse aft, roof stove in on one corner; its door is the dark
    deck.append(box((1.9, 1.8, 1.3), (0, -3.9, 2.6), mat(ROCK2)))
    deck.append(box((2.1, 2.0, 0.12), (0, -3.9, 3.3), mat(DARK2), rot=(0, R(5), 0)))
    deck.append(box((0.6, 0.06, 0.9), (0, -2.98, 2.45), mat(DARK)))
    deck.append(box((0.4, 0.06, 0.3), (0.55, -2.98, 2.85), mat(DARK)))                  # the window the light shows from
    deck.append(box((0.16, 0.16, 0.3), (0.95, -2.9, 3.05), mat(DARK)))                  # the lantern bracket, empty
    # the mast: a stump, and what fell of it lying across the waist
    deck.append(cyl(0.16, 2.6, (0, 1.6, 3.2), mat(SAND), verts=6, rot=(R(7), R(-5), 0)))
    deck.append(cyl(0.13, 4.2, (0.5, -0.4, 2.0), mat(SAND), verts=6, rot=(R(84), 0, R(-16))))
    deck.append(cyl(0.09, 2.4, (0, 6.6, 2.25), mat(SAND), verts=5, rot=(R(-78), 0, 0)))  # the bowsprit
    # the windlass forward: the bell came up on this once and will again
    deck.append(cyl(0.2, 1.0, (0, 3.9, 2.2), mat(DARK2), verts=6, rot=(0, R(90), 0)))
    for side in (-1, 1):
        deck.append(box((0.14, 0.3, 0.5), (side * 0.6, 3.9, 2.2), mat(DARK)))
    o = lk.join("wreck", hull + deck)
    # heeled to starboard on the rocks, bow lifted
    o.rotation_euler = (R(7), R(21), 0)
    lk.export("wreck")


# ---- THE TEST SEA (PLAN M17) -------------------------------------------------
# Story-free, like the feel room: a beach on the east, a pier, open water west
# of it and rocks lying just under the surface. Where the boat is tuned.
SEA_W, SEA_D = 64.0, 32.0
SEA_PROFILE = [(0.0, -2.4), (36.0, -2.0), (46.0, -0.5), (50.0, 0.08), (56.0, 0.9), (64.0, 1.75)]
SEA_PIER = (42.0, 15.2, 62.0, 16.8, 1.95)          # x0, z0, x1, z1, deck height
SEA_ROCKS = [(28.0, 9.0, 1.6), (24.0, 22.0, 1.3), (17.0, 12.0, 1.8), (33.0, 23.5, 1.2),
             (11.0, 25.0, 1.5), (30.0, 3.5, 1.1), (8.0, 6.0, 1.4)]   # x, z, radius
SEA_ROCK_TOP = -0.18                                # just under low water


def sea_h(x):
    for (x0, y0), (x1, y1) in zip(SEA_PROFILE, SEA_PROFILE[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * max(0.0, (x - x0) / (x1 - x0))
    return SEA_PROFILE[-1][1]


def sea_room():
    import bpy
    lk.reset(seed=23)
    def at(x, z, lift=0.0):
        return (x, -z, sea_h(x) + lift)
    m = 4.0
    xs = [float(k) for k in range(-int(m), int(SEA_W + m) + 1, 2)]
    zs = [float(k) for k in range(-int(m), int(SEA_D + m) + 1, 2)]
    verts, index = [], {}
    for i, x in enumerate(xs):
        for j, z in enumerate(zs):
            index[(i, j)] = len(verts)
            jx, jz = random.uniform(-0.5, 0.5), random.uniform(-0.5, 0.5)
            verts.append((x + jx, -(z + jz), sea_h(x + jx) + random.uniform(-0.04, 0.04)))
    bands = [ROCK1, ROCK2, ROCK3, lk.SAND_DRY[1], GRASS1]
    edges = [40.0, 50.5, 54.0, 60.5]
    by_band = {b: [] for b in bands}
    for j in range(len(zs) - 1):
        ragged = [e + 0.8 * math.sin(zs[j] * 0.6 + e) + random.uniform(-0.5, 0.5) for e in edges]
        for i in range(len(xs) - 1):
            cx = (xs[i] + xs[i + 1]) / 2
            band = bands[sum(1 for e in ragged if cx > e)]
            q = [index[(i, j)], index[(i, j + 1)], index[(i + 1, j + 1)], index[(i + 1, j)]]
            by_band[band] += [(q[0], q[1], q[2]), (q[0], q[2], q[3])] if random.random() < 0.5 else \
                             [(q[0], q[1], q[3]), (q[1], q[2], q[3])]
    strips = []
    for band, faces in by_band.items():
        if not faces:
            continue
        mesh = bpy.data.meshes.new("band")
        mesh.from_pydata(verts, [], faces)
        o = bpy.data.objects.new("band", mesh)
        bpy.context.scene.collection.objects.link(o)
        o.data.materials.append(mat(band))
        strips.append(o)
    lk.join("ground", strips)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode="OBJECT")

    decor = []
    # the rocks a boat has to be steered round: flat-topped, just under low water
    for x, z, r in SEA_ROCKS:
        o = rock(r * 1.15, (x, -z, SEA_ROCK_TOP - r * 0.75), mat(ROCK1))
        o.scale = (1.0, random.uniform(0.8, 1.0), 0.8)
        decor.append(o)
        for k in range(3):
            a = k * 2.1 + x
            decor.append(rock(r * 0.45, (x + math.cos(a) * r * 0.8, -(z + math.sin(a) * r * 0.8), SEA_ROCK_TOP - r * 0.5),
                              mat(ROCK2)))
    # pebbles on the beach
    for k in range(60):
        x, z = random.uniform(50.5, 60.0), random.uniform(0.5, SEA_D - 0.5)
        decor.append(rock(random.uniform(0.06, 0.16), at(x, z, 0.03), mat(random.choice([ROCK1, ROCK2, CREAM])), sub=1))
    for k in range(90):
        x, z = random.uniform(60.8, 63.6), random.uniform(0.5, SEA_D - 0.5)
        decor.append(cone(0.09, 0.0, random.uniform(0.25, 0.5), at(x, z, 0.15), mat(GRASS2), verts=5))
    # the pier: planks on piles, out past the low-water line
    x0, z0, x1, z1, top = SEA_PIER
    n = int((x1 - x0) / 0.5)
    for k in range(n):
        x = x0 + (k + 0.5) * 0.5
        decor.append(box((0.44, z1 - z0, 0.1), (x, -(z0 + z1) / 2, top - 0.05), mat(ROCK3 if k % 3 else ROCK2),
                         rot=(0, 0, R(random.uniform(-1.5, 1.5)))))
    for k in range(6):
        x = x0 + 0.4 + k * ((x1 - x0 - 0.8) / 5)
        for z in (z0 + 0.12, z1 - 0.12):
            h = top - sea_h(x) + 0.6
            decor.append(cyl(0.13, h, (x, -z, sea_h(x) - 0.3 + h / 2), mat(DARK2), verts=6))
    decor.append(cyl(0.11, 0.7, (x0 + 0.25, -(z0 + 0.2), top + 0.3), mat(DARK), verts=6))   # a mooring post
    # the room's edges
    for k in range(16):
        for z in (-0.8, SEA_D + 0.8):
            decor.append(rock(random.uniform(0.9, 1.7), at(49.0 + k, z, 0.1), mat(random.choice([ROCK1, ROCK2, ROCK3]))))
    for k in range(22):
        decor.append(rock(random.uniform(0.9, 1.8), at(SEA_W + 0.6, k * (SEA_D / 21), 0.1),
                          mat(random.choice([ROCK1, ROCK2, ROCK3]))))
    lk.join("decor", decor)
    lk.export("sea_room")

    nx, nz = int(SEA_W) + 1, int(SEA_D) + 1
    meta = {"room": [SEA_W, SEA_D], "tide_rise": TIDE_RISE,
            "grid": {"step": 1.0, "nx": nx, "nz": nz,
                     "h": [round(sea_h(float(i)), 3) for j in range(nz) for i in range(nx)],
                     "u": [round(float(i) - 50.0, 2) for j in range(nz) for i in range(nx)]},
            "decks": [list(SEA_PIER)],
            "rocks": [list(r) for r in SEA_ROCKS], "rock_top": SEA_ROCK_TOP}
    path = os.path.join(lk.OUT_DIR, "sea_room.json")
    with open(path, "w") as f:
        json.dump(meta, f)
    print("LK_EXPORTED %s" % path)


def skiff():
    """The boat (PLAN M17). Clinker skiff, bow along +Y, origin on the waterline
    amidships. The oars are their own parts, hinged at the rowlocks, so they
    pull by code. Scenery register: no ink."""
    lk.reset(seed=5)
    root = lk.empty("skiff")
    hull = []
    hull.append(box((1.3, 2.2, 0.5), (0, -0.35, 0.02), mat(DARK2)))                       # the body
    bow = cone(0.65, 0.05, 1.3, (0, 1.4, 0.02), mat(DARK2), verts=4, rot=(R(-90), 0, R(45)))
    bow.scale = (1.0, 1.0, 0.55)
    hull.append(bow)
    hull.append(box((1.14, 2.1, 0.06), (0, -0.35, -0.12), mat(ROCK3)))                    # bottom boards
    for side in (-1, 1):
        hull.append(box((0.09, 2.25, 0.1), (side * 0.65, -0.35, 0.3), mat(SAND)))         # gunwale
        hull.append(box((0.09, 1.25, 0.1), (side * 0.36, 1.25, 0.3), mat(SAND), rot=(0, 0, R(side * 27))))
        hull.append(box((0.1, 0.1, 0.16), (side * 0.65, -0.1, 0.4), mat(DARK)))           # rowlock
    hull.append(box((1.2, 0.09, 0.1), (0, -1.46, 0.3), mat(SAND)))                        # transom rail
    hull.append(box((1.2, 0.28, 0.06), (0, -0.55, 0.12), mat(SAND)))                      # the rowing thwart
    hull.append(box((0.9, 0.26, 0.06), (0, 0.85, 0.12), mat(SAND)))                       # the bow thwart
    hull.append(box((1.2, 0.3, 0.06), (0, -1.25, 0.12), mat(SAND)))                       # stern sheets
    hull.append(cyl(0.045, 0.75, (0, 1.85, 0.6), mat(DARK), verts=5))                     # the lantern bracket
    hull.append(box((0.05, 0.3, 0.05), (0, 1.98, 0.95), mat(DARK)))
    lk.join("hull", hull, (0, 0, 0), root)
    for name, side in (("oar_l", -1), ("oar_r", 1)):
        parts = [cyl(0.035, 2.3, (side * 1.2, -0.1, 0.42), mat(SAND), verts=5, rot=(0, R(90), 0)),
                 box((0.55, 0.16, 0.035), (side * 2.4, -0.1, 0.42), mat(CREAM))]
        lk.join(name, parts, (side * 0.65, -0.1, 0.42), root)
    lk.export("skiff")


# ---- ELIO'S SLIP (DESIGN section 7 Act 2, PLAN M18) --------------------------
SLIP_X, SLIP_Z0, SLIP_Z1 = 60.5, 9.6, 29.4
SLIP_HULL_Z = 11.0


def slip():
    """The slip Elio launched from, and the boat on it as she is built.

    Made in the island's own coordinates (it lies on the island's ground), so
    the scene stands it at the origin. The hull is five parts, one per state
    of the build, shown one at a time by the world's flags. Scenery: no ink.
    """
    lk.reset(seed=31)
    def at(x, z, lift=0.0):
        return (x, -z, isle_h(x, z) + lift)
    ways = []
    # two rails down the slope, in short lengths so they follow the ground
    z = SLIP_Z0
    while z < SLIP_Z1:
        z2 = min(z + 1.6, SLIP_Z1)
        zm = (z + z2) / 2
        pitch = math.atan2(isle_h(SLIP_X, z2) - isle_h(SLIP_X, z), z2 - z)
        for side in (-0.55, 0.55):
            ways.append(box((0.14, z2 - z + 0.06, 0.12), at(SLIP_X + side, zm, 0.1), mat(DARK2), rot=(-pitch, 0, 0)))
        ways.append(box((1.7, 0.2, 0.1), at(SLIP_X, zm, 0.03), mat(ROCK2), rot=(-pitch, 0, R(random.uniform(-3, 3)))))
        z = z2
    # rollers lying by the top, and the marram that had it for nine years
    for k in range(3):
        ways.append(cyl(0.1, 1.5, at(SLIP_X + 1.7, SLIP_HULL_Z - 0.6 + k * 0.5, 0.12), mat(SAND), verts=6, rot=(0, R(90), R(8 * k))))
    for k in range(46):
        x = SLIP_X + random.choice((-1, 1)) * random.uniform(1.0, 2.3)
        zz = random.uniform(SLIP_Z0 - 0.8, SLIP_Z0 + 7.5)
        ways.append(cone(0.08, 0.0, random.uniform(0.4, 0.8), at(x, zz, 0.2), mat(random.choice([GRASS1, GRASS2])), verts=5,
                         rot=(R(random.uniform(-12, 12)), R(random.uniform(-12, 12)), 0)))
    # the post his plans are nailed to
    px, pz = SLIP_X - 1.9, SLIP_HULL_Z
    ways.append(cyl(0.07, 1.5, at(px, pz, 0.75), mat(DARK), verts=6))
    ways.append(box((0.7, 0.05, 0.5), at(px, pz + 0.06, 1.25), mat(CREAM), rot=(R(-8), 0, 0)))
    ways.append(box((0.8, 0.07, 0.6), at(px, pz, 1.25), mat(DARK2), rot=(R(-8), 0, 0)))
    lk.join("slip", ways)

    # The hull, bow down the slip (south). Built at the origin and moved up.
    hx, hy, hz = SLIP_X, -SLIP_HULL_Z, isle_h(SLIP_X, SLIP_HULL_Z) + 0.42
    def ribs(colour, n=6):
        out = [box((0.14, 3.3, 0.14), (0, 0.15, -0.2), mat(colour))]                       # the keel
        for k in range(n):
            y = 1.0 - k * 0.5
            w = 0.62 if k > 0 else 0.4
            for side in (-1, 1):
                out.append(box((0.07, 0.07, 0.56), (side * w, y, 0.05), mat(colour), rot=(0, R(side * -14), 0)))
            out.append(box((w * 2, 0.07, 0.07), (0, y, -0.2), mat(colour)))
        return out
    def shell(colour, trim):
        out = [box((1.3, 2.2, 0.5), (0, 0.35, 0.02), mat(colour))]
        bow = cone(0.65, 0.05, 1.3, (0, -1.4, 0.02), mat(colour), verts=4, rot=(R(90), 0, R(45)))
        bow.scale = (1.0, 1.0, 0.55)
        out.append(bow)
        out.append(box((1.14, 2.1, 0.06), (0, 0.35, -0.12), mat(ROCK3)))
        for side in (-1, 1):
            out.append(box((0.09, 2.25, 0.1), (side * 0.65, 0.35, 0.3), mat(trim)))
        out.append(box((1.2, 0.09, 0.1), (0, 1.46, 0.3), mat(trim)))
        return out
    def place(name, parts):
        o = lk.join(name, parts)
        o.location = (hx, hy, hz)
        return o
    old = ribs(ROCK2, n=4)
    old[0].rotation_euler = (0, R(4), 0)
    place("hull_old", old)                                   # what nine years left
    place("hull_keel", ribs(SAND))                           # new timber
    place("hull_planked", shell(SAND, CREAM))                # bare boards
    place("hull_pitched", shell(DARK2, SAND))                # black to the gunwale
    oared = shell(DARK2, SAND)
    for side in (-1, 1):
        oared.append(cyl(0.035, 2.3, (side * 0.22, 0.3, 0.18), mat(SAND), verts=5, rot=(R(90), 0, 0)))
        oared.append(box((0.16, 0.55, 0.035), (side * 0.22, -0.95, 0.18), mat(CREAM)))
    place("hull_oared", oared)
    lk.export("slip")


def crab():
    """The neighbour. A character, so it is inked; its legs are separate so it
    can scuttle by code."""
    lk.reset()
    root = lk.empty("crab")
    shell = [ball(0.3, (0, 0.1, 0.36), mat(CORAL1), sub=2, scale=(1, 1, 0.92)),
             cone(0.22, 0.0, 0.34, (0.05, 0.24, 0.6), mat(CORAL2), verts=7, rot=(R(-35), 0, 0)),
             torus(0.2, 0.05, (0, -0.1, 0.3), mat(CREAM), seg=8, rot=(R(75), 0, 0)),
             ball(0.17, (0, -0.2, 0.18), mat(CORAL2), sub=2, scale=(1.2, 1, 0.7))]
    for dx in (-0.08, 0.08):
        shell.append(cyl(0.02, 0.18, (dx, -0.3, 0.32), mat(CORAL2), verts=5))
        shell.append(ball(0.05, (dx, -0.3, 0.43), mat(DARK)))
    groups = [lk.join("body", shell, (0, 0, 0.15), root)]
    for name, dx in (("claw_l", -0.28), ("claw_r", 0.28)):
        parts = [ball(0.12, (dx, -0.36, 0.15), mat(CORAL1), sub=1, scale=(1, 1.3, 0.8)),
                 cone(0.07, 0.0, 0.16, (dx * 0.9, -0.5, 0.17), mat(CORAL2), verts=5, rot=(R(90), 0, 0))]
        groups.append(lk.join(name, parts, (dx * 0.6, -0.22, 0.15), root))
    for name, dx in (("legs_l", -1), ("legs_r", 1)):
        parts = []
        for k in range(3):
            parts.append(cyl(0.025, 0.26, (dx * (0.26 + 0.03 * k), -0.08 + 0.13 * k, 0.09), mat(CORAL2), verts=5,
                             rot=(0, R(55 * dx), 0)))
        groups.append(lk.join(name, parts, (dx * 0.16, 0.05, 0.15), root))
    for g in groups:
        lk.ink(g, 0.03)
    lk.export("crab")


# ---- the island: its ground --------------------------------------------------
# Height is a function of how far inland a point is (u, metres from the
# low-water line), so the same linear shore as the feel room wraps round an
# L-shaped beach: sea to the south and to the west. The tower stands on a rise.
ISLE_W, ISLE_D = 64.0, 40.0
ISLE_PROFILE = [(-8.0, -0.6), (-2.0, -0.3), (0.0, 0.08), (11.0, 0.80), (22.0, 1.52), (23.0, 1.70), (40.0, 1.85)]
TOWER_AT, COTTAGE_AT = (47.0, 5.0), (37.5, 6.5)
PIER_X, PIER_Z0, PIER_Y = 30.5, 11.2, 1.80


def isle_u(x, z):
    a = 36.0 - z + 2.0 * math.sin(x * 0.17)
    b = x - 6.0 + 1.5 * math.sin(z * 0.23)
    k = 3.0
    m = min(a, b)
    return m - k * math.log(math.exp(-(a - m) / k) + math.exp(-(b - m) / k))


def isle_h(x, z):
    u = isle_u(x, z)
    h = ISLE_PROFILE[-1][1]
    if u <= ISLE_PROFILE[0][0]:
        h = ISLE_PROFILE[0][1]
    else:
        for (u0, h0), (u1, h1) in zip(ISLE_PROFILE, ISLE_PROFILE[1:]):
            if u <= u1:
                h = h0 + (h1 - h0) * (u - u0) / (u1 - u0)
                break
    dx, dz = x - TOWER_AT[0], z - TOWER_AT[1]
    return h + 1.1 * math.exp(-(dx * dx + dz * dz) / (3.6 * 3.6))


def island():
    import bpy
    lk.reset(seed=23)

    def at(x, z, lift=0.0):
        return (x, -z, isle_h(x, z) + lift)

    # Half-metre facets: the beach is most of the screen, and at a metre each
    # it read as one flat sheet with a few creases in it.
    m = 8.0
    cell = 0.5
    xs = [-m + k * cell for k in range(int((ISLE_W + 2 * m) / cell) + 1)]
    zs = [-m + k * cell for k in range(int((ISLE_D + 2 * m) / cell) + 1)]
    verts, index = [], {}
    for i, x in enumerate(xs):
        for j, z in enumerate(zs):
            jx, jz = random.uniform(-0.16, 0.16), random.uniform(-0.16, 0.16)
            index[(i, j)] = len(verts)
            verts.append((x + jx, -(z + jz), isle_h(x + jx, z + jz) + random.uniform(-0.04, 0.04)))
    # Dry sand: its own two steps when the palette has them (lk.SAND_DRY), the
    # ground ramp's highlights when it does not. LK_SAND="#shade,#pale" tries a
    # pair without adding it to the palette — for look-dev only.
    dry_shade, dry_pale = getattr(lk, "SAND_DRY", (ROCK3, SAND))
    if os.environ.get("LK_SAND"):
        dry_shade, dry_pale = os.environ["LK_SAND"].split(",")
        lk.RAMP.update([dry_shade, dry_pale])
    # Damp sand between the wet and the dry: the ground ramp's own highlights,
    # so the beach steps dark -> mauve -> pale instead of jumping.
    DAMP = lk.SAND
    bands = [ROCK1, ROCK2, DAMP, dry_pale, GRASS1]
    by_band = {b: [] for b in bands + [ROCK3, GRASS2, dry_shade]}
    for j in range(len(zs) - 1):
        for i in range(len(xs) - 1):
            cx, cz = xs[i] + cell / 2, zs[j] + cell / 2
            true_u = isle_u(cx, cz)
            u = true_u + 0.8 * math.sin(cx * 0.9 + cz * 0.6) + random.uniform(-0.45, 0.45)
            band = bands[sum(1 for e in (-0.3, 7.0, 11.0, 22.3) if u > e)]
            # What the tide writes on a beach: ripple marks that follow the
            # shore's own contours, closer together low down where the water
            # works hardest, and a mottle of darker and paler facets so no
            # stretch of sand is one colour. All from the ground ramp.
            ripple = math.sin(true_u * (2.6 if band == ROCK2 else 1.7) + 0.9 * math.sin(cx * 0.31) + 0.7 * math.sin(cz * 0.27))
            if band == dry_pale:
                if ripple > 0.80 or random.random() < 0.04:
                    band = dry_shade
            elif band == DAMP:
                if ripple > 0.6 or random.random() < 0.06:
                    band = ROCK3
            elif band == ROCK2:
                if ripple > 0.55:
                    band = ROCK1
                elif random.random() < 0.08:
                    band = ROCK3
            elif band == GRASS1 and random.random() < 0.16:
                band = GRASS2
            dx, dz = cx - TOWER_AT[0], cz - TOWER_AT[1]
            if dx * dx + dz * dz < 3.3 * 3.3 + random.uniform(-2, 2):
                band = ROCK3            # the tower's rock shows through the turf
            q = [index[(i, j)], index[(i, j + 1)], index[(i + 1, j + 1)], index[(i + 1, j)]]
            by_band[band] += [(q[0], q[1], q[2]), (q[0], q[2], q[3])] if random.random() < 0.5 else \
                             [(q[0], q[1], q[3]), (q[1], q[2], q[3])]
    strips = []
    for band, faces in by_band.items():
        mesh = bpy.data.meshes.new("band")
        mesh.from_pydata(verts, [], faces)
        o = bpy.data.objects.new("band", mesh)
        bpy.context.scene.collection.objects.link(o)
        # Sand the tide has just left is dark and catches the sun; dry sand is
        # pale and does not. That sheen is how you read where the water reaches.
        o.data.materials.append(mat(band, rough=0.3) if band == ROCK2 else mat(band, rough=0.55) if band == DAMP else mat(band))
        strips.append(o)
    lk.join("ground", strips)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode="OBJECT")

    decor = []

    def scatter(n, lo, hi, fn):
        made = 0
        for _ in range(n * 30):
            if made >= n:
                break
            x, z = random.uniform(-2, ISLE_W + 4), random.uniform(-2, ISLE_D + 2)
            if lo <= isle_u(x, z) <= hi:
                fn(x, z)
                made += 1

    scatter(260, 0.5, 22.0, lambda x, z: decor.append(
        rock(random.uniform(0.05, 0.15), at(x, z, 0.03), mat(random.choice([ROCK1, ROCK2, CREAM])), sub=1)))
    # stones you step over, in loose groups, so the bar is not a bare sheet
    def stones(x, z):
        for k in range(random.randint(2, 5)):
            a, d = random.uniform(0, 6.28), random.uniform(0.0, 0.9)
            decor.append(rock(random.uniform(0.14, 0.3), at(x + math.cos(a) * d, z + math.sin(a) * d, 0.02),
                              mat(random.choice([ROCK1, ROCK1, ROCK2, ROCK3]))))
    scatter(34, 1.0, 21.0, stones)

    # the wrack lines: what each high water leaves at its edge — weed, shell,
    # bleached sticks. One at the top of the tide, a thinner one at mid water.
    def wrack(x, z):
        kind = random.random()
        if kind < 0.55:
            o = box((random.uniform(0.5, 1.1), 0.09, 0.03), at(x, z, 0.03), mat(random.choice([GRASS1, GRASS1, GRASS2])),
                    rot=(0, 0, random.uniform(0, 3.1)))
        elif kind < 0.8:
            o = rock(random.uniform(0.05, 0.1), at(x, z, 0.04), mat(random.choice([CREAM, "#d8ecdf"])), sub=1)
        else:
            o = cyl(0.035, random.uniform(0.4, 0.9), at(x, z, 0.05), mat(CREAM), verts=5,
                    rot=(R(90), 0, random.uniform(0, 3.1)))
        decor.append(o)
    scatter(230, 21.5, 22.7, wrack)
    scatter(110, 10.6, 11.5, wrack)

    # marram grass where the sand gives way to turf. Grass is not modelled blade
    # by blade into the island: the island carries ONE blade (`blade`, a unit
    # cone standing on its base) and a list of where blades stand, and the game
    # plants them and leans each one in the wind (weather_rig.gd). No custom
    # shader: an opaque one on the grass intermittently lost the GPU on the
    # author's Mac (5 runs in 40, against 0 in 30 without — 2026-12-12).
    blades = []   # [x, y, z, height, radius, colour index] in the game's axes

    def blade(x, z, lift, h, r, c):
        blades.append([round(x, 2), round(isle_h(x, z) + lift - h / 2, 3), round(z, 2), round(h, 2), r, c])

    def marram(x, z):
        for k in range(random.randint(3, 5)):
            blade(x + random.uniform(-0.2, 0.2), z + random.uniform(-0.2, 0.2), 0.3,
                  random.uniform(0.45, 0.85), 0.06, random.choice([0, 1]))
    scatter(120, 20.6, 24.0, marram)
    scatter(420, 23.3, 60.0, lambda x, z: blade(x, z, 0.16, random.uniform(0.25, 0.55), 0.09, 1))

    def pool(x, z):
        r = random.uniform(0.6, 1.1)
        o = cyl(r, 0.03, at(x, z, 0.06), mat(SEA1, rough=0.2), verts=12)
        o.scale = (1, 0.75, 1)
        decor.append(o)
        for j in range(5):
            a = j * 1.3 + x
            decor.append(rock(0.22, at(x + math.cos(a) * r, z + math.sin(a) * r * 0.75), mat(ROCK2)))
    scatter(11, 2.0, 9.5, pool)
    # the path home: stepping stones from the pier head to the cottage door and on to the tower
    path = [(PIER_X, PIER_Z0 - 0.6), (32.5, 9.6), (34.6, 8.9), (36.2, 8.6), (38.0, 8.9), (40.0, 9.0),
            (42.0, 8.4), (43.8, 7.6), (45.4, 7.4)]
    for x, z in path:
        o = cyl(0.42, 0.1, at(x, z, 0.03), mat(ROCK3), verts=7)
        o.scale = (1, 0.8, 1)
        o.rotation_euler = (0, 0, random.uniform(0, 3))
        decor.append(o)
    # a low fence along the bank by the cottage
    for k in range(9):
        x = 33.0 + k * 1.1
        z = 12.2 + 0.5 * math.sin(k * 0.8)
        decor.append(box((0.1, 0.1, 0.7), at(x, z, 0.3), mat(DARK2)))
        if k < 8:
            decor.append(box((1.1, 0.06, 0.08), at(x + 0.55, z + 0.1, 0.5), mat(ROCK3), rot=(0, 0, -0.2 * math.cos(k * 0.8))))
    # the far edges are rock: north and east the island goes on up, out of reach
    for k in range(48):
        x = -4 + k * 1.6 + random.uniform(-0.4, 0.4)
        if isle_u(x, -1.0) > 6:
            decor.append(rock(random.uniform(1.0, 2.0), at(x, -1.2, 0.2), mat(random.choice([ROCK1, ROCK2, ROCK3]))))
    for k in range(30):
        z = -2 + k * 1.5
        if isle_u(ISLE_W + 1, z) > 6:
            decor.append(rock(random.uniform(1.0, 2.1), at(ISLE_W + 1.2, z, 0.2), mat(random.choice([ROCK1, ROCK2, ROCK3]))))
    # skerries out in the water
    for x, z, r in [(2.0, 8.0, 1.3), (1.0, 22.0, 0.9), (12.0, 39.5, 1.1), (50.0, 40.5, 1.5), (58.0, 38.5, 0.8), (3.5, 33.0, 1.6)]:
        decor.append(rock(r, (x, -z, -0.1), mat(ROCK1)))
    lk.join("decor", decor)
    lk.join("blade", [cone(1.0, 0.0, 1.0, (0, 0, 0.5), mat(GRASS2), verts=5)], (0, 0, 0))
    lk.export("island")

    step = 0.5
    nx, nz = int(ISLE_W / step) + 1, int(ISLE_D / step) + 1
    grid = [round(isle_h(i * step, j * step), 3) for j in range(nz) for i in range(nx)]
    inland = [round(isle_u(i * step, j * step), 2) for j in range(nz) for i in range(nx)]
    meta = {"room": [ISLE_W, ISLE_D], "tide_rise": TIDE_RISE,
            "grid": {"step": step, "nx": nx, "nz": nz, "h": grid, "u": inland},
            "flood": {"MID": 11.0, "HIGH": 22.0},
            "decks": [[PIER_X - 0.8, PIER_Z0, PIER_X + 0.8, PIER_Z0 + PIER_LEN, PIER_Y]],
            "places": {"tower": list(TOWER_AT), "cottage": list(COTTAGE_AT), "pier": [PIER_X, PIER_Z0, PIER_Y]},
            "blades": blades, "blade_colors": [GRASS1, GRASS2]}
    path = os.path.join(lk.OUT_DIR, "island.json")
    with open(path, "w") as f:
        json.dump(meta, f)
    print("LK_EXPORTED %s" % path)



# ---- what the sea leaves, and what Elio sent -----------------------------------
def brass_scrap():
    lk.reset(seed=3)
    parts = [torus(0.2, 0.05, (0, 0, 0.07), mat(YEL, rough=0.4), seg=8, rot=(0.25, 0.1, 0)),
             cyl(0.06, 0.5, (0.22, 0.12, 0.08), mat(WARM1, rough=0.4), verts=6, rot=(R(90), 0, 0.9)),
             cyl(0.13, 0.05, (-0.2, -0.16, 0.05), mat(YEL, rough=0.4), verts=8, rot=(0.2, 0, 0)),
             box((0.2, 0.12, 0.05), (0.05, -0.28, 0.04), mat(WARM1, rough=0.4), rot=(0, 0.1, 0.5))]
    lk.join("brass_scrap", parts)
    lk.export("brass_scrap")


def glass_shard():
    lk.reset(seed=4)
    parts = []
    for k, (x, y, h, r) in enumerate([(0, 0, 0.42, 0.13), (0.2, 0.1, 0.28, 0.1), (-0.16, 0.14, 0.22, 0.09), (0.05, -0.2, 0.18, 0.08)]):
        parts.append(cone(r, 0.0, h, (x, y, h / 2 - 0.03), mat(SEA4 if k % 2 == 0 else "#d8ecdf", rough=0.15), verts=4,
                          rot=(0.25 * (k - 1.5), 0.2 * k, k * 0.9)))
    lk.join("glass_shard", parts)
    lk.export("glass_shard")


def tide_pool():
    """Where the fish are at low water (CONTENT.md canon). Fish are a separate
    object so the pool stays when they have been taken."""
    lk.reset(seed=5)
    parts = [cyl(0.62, 0.05, (0, 0, 0.02), mat(SEA2, rough=0.15), verts=9)]
    for k in range(9):
        a = k * 6.283 / 9
        parts.append(rock(0.2 + 0.05 * (k % 3), (0.66 * math.cos(a), 0.66 * math.sin(a), 0.05), mat(ROCK3 if k % 2 else ROCK2), sub=1))
    lk.join("pool", parts)
    fish = []
    for k, (x, y, r) in enumerate([(0.15, 0.1, 0.5), (-0.2, -0.12, 2.4), (0.02, -0.3, 4.0)]):
        f = ball(0.11, (x, y, 0.07), mat(CORAL2 if k != 1 else "#d8ecdf"), sub=1)
        f.scale = (1.7, 0.6, 0.45)
        f.rotation_euler = (0, 0, r)
        fish.append(f)
    lk.join("fish", fish)
    lk.export("tide_pool")


def smooth_stone():
    lk.reset(seed=6)
    st = ball(0.17, (0, 0, 0.08), mat("#d8ecdf", rough=0.35), sub=2)
    st.scale = (1.25, 1.0, 0.5)
    parts = [st]
    for k in range(4):
        a = k * 1.7
        parts.append(rock(0.07, (0.3 * math.cos(a), 0.3 * math.sin(a), 0.02), mat(ROCK3), sub=1))
    lk.join("smooth_stone", parts)
    lk.export("smooth_stone")


def bottle():
    """One of Elio's. A story object, so the letter inside is allowed to glow."""
    lk.reset()
    parts = [cyl(0.1, 0.34, (0, 0, 0.11), mat(SEA4, rough=0.1), verts=8, rot=(R(78), 0, 0.6)),
             cyl(0.045, 0.16, (0.135, -0.185, 0.16), mat(SEA4, rough=0.1), verts=6, rot=(R(78), 0, 0.6)),
             cyl(0.04, 0.06, (0.195, -0.27, 0.18), mat(SAND), verts=6, rot=(R(78), 0, 0.6))]
    lk.join("glass", parts)
    note = [cyl(0.055, 0.24, (0, 0, 0.11), mat(CORE, emit=3.0), verts=6, rot=(R(78), 0, 0.6))]
    lk.join("letter", note)
    lk.export("bottle")


# ---- the storm night (PLAN.md M16 slice 4) ---------------------------------------


def _can(loc, tilt=0.0):
    x, y, z = loc
    return [cyl(0.11, 0.26, (x, y, z + 0.13), mat(YEL, rough=0.4), verts=8, rot=(0, 0, tilt)),
            cone(0.07, 0.03, 0.1, (x, y, z + 0.31), mat(WARM1, rough=0.4), verts=6),
            cyl(0.02, 0.2, (x + 0.12, y, z + 0.3), mat(DARK), verts=5, rot=(0, R(55), 0))]


def oil_can():
    """What a keeper carries across the yard on a storm night."""
    lk.reset(seed=11)
    lk.join("oil_can", _can((0, 0, 0)))
    lk.export("oil_can")


def oil_store():
    """Elio's oil, kept under a lean-to by the cottage and well away from the
    lamp. The cans are brass: they are what the eye should find in the dark."""
    lk.reset(seed=12)
    parts = [box((1.5, 0.7, 0.1), (0, 0, 0.05), mat(DARK2)),
             box((0.1, 0.7, 1.3), (-0.7, 0, 0.65), mat(DARK)),
             box((0.1, 0.7, 1.3), (0.7, 0, 0.65), mat(DARK)),
             box((1.5, 0.08, 1.3), (0, 0.33, 0.65), mat(DARK2)),
             box((1.4, 0.62, 0.06), (0, 0, 0.68), mat(ROCK3)),
             box((1.8, 1.0, 0.08), (0, -0.05, 1.36), mat(ROCK2), rot=(R(-12), 0, 0))]
    for k, (x, z) in enumerate([(-0.42, 0.1), (-0.05, 0.1), (0.36, 0.1), (-0.25, 0.71), (0.2, 0.71)]):
        parts += _can((x, -0.08, z), tilt=0.4 * k)
    lk.join("oil_store", parts)
    lk.export("oil_store")


def oil_pump():
    """The lamp's oil pump, at the tower's foot. The grip is warm for the same
    reason the crank's is: it is the thing to put a hand on."""
    lk.reset(seed=13)
    root = lk.empty("oil_pump")
    body = [cyl(0.3, 0.12, (0, 0, 0.06), mat(DARK), verts=10),
            cyl(0.13, 1.0, (0, 0, 0.56), mat(DARK2), verts=8),
            box((0.24, 0.24, 0.2), (0, 0, 1.08), mat(ROCK3)),
            # the filler: a brass funnel on a side arm
            cyl(0.05, 0.4, (0.28, 0, 0.7), mat(DARK), verts=6, rot=(0, R(90), 0)),
            cone(0.07, 0.22, 0.26, (0.5, 0, 0.86), mat(YEL, rough=0.4), verts=8),
            # the pipe that goes up into the tower
            cyl(0.05, 1.5, (-0.12, 0.6, 0.9), mat(DARK), verts=6, rot=(R(-55), 0, 0))]
    lk.join("body", body, (0, 0, 0), root)
    handle = [box((0.07, 1.0, 0.07), (0, -0.4, 1.12), mat(DARK)),
              cyl(0.05, 0.3, (0, -0.9, 1.12), mat(YEL, emit=1.5), verts=7, rot=(0, R(90), 0))]
    lk.join("handle", handle, (0, 0, 1.12), root)
    lk.export("oil_pump")


def bell_rope():
    """Off the wreck's bell: what the sea leaves on the bar after a storm that
    was held. A story object, so its brass is allowed to glow."""
    lk.reset(seed=14)
    parts = [torus(0.3, 0.06, (0, 0, 0.06), mat(lk.SKY[7]), seg=10),
             torus(0.2, 0.06, (0.03, 0.02, 0.16), mat(lk.SKY[7]), seg=9),
             cyl(0.05, 0.7, (0.45, 0.2, 0.06), mat(lk.SKY[7]), verts=6, rot=(R(90), 0, 0.7)),
             torus(0.09, 0.03, (0.72, 0.43, 0.07), mat(YEL, emit=2.0, rough=0.4), seg=8, rot=(R(80), 0, 0.7)),
             ball(0.07, (0.03, 0.02, 0.27), mat(YEL, emit=2.0, rough=0.4), sub=1)]
    lk.join("bell_rope", parts)
    lk.export("bell_rope")


# ---- inside ---------------------------------------------------------------------
# Interiors are cutaways: the wall nearest the camera is a kerb, so two keepers
# and everything they can touch are never behind masonry. Coordinates are the
# room's own, in metres, x east and z south, exactly as the scene uses them.
TOWER_IN = {"room": [14.0, 12.0], "centre": [7.0, 6.0], "radius": 5.0,
            "hearth": [5.0, 1.75], "glass": [9.0, 1.75], "board": [3.3, 4.3], "bed": [10.2, 8.2],
            "lamp": [7.0, 5.2], "crank": [8.7, 5.2], "stairs": [11.0, 5.0], "door": [7.0, 10.9]}
COTTAGE_IN = {"room": [10.0, 8.0], "stove": [3.0, 1.5], "workbench": [7.0, 1.55], "door": [5.0, 7.7]}


def _p(x, z, h=0.0):
    return (x, -z, h)


def tower_interior():
    lk.reset(seed=11)
    T = TOWER_IN
    cx, cz, rad = T["centre"][0], T["centre"][1], T["radius"]
    root = lk.empty("tower_interior")
    shell = [cyl(rad + 0.35, 0.2, _p(cx, cz, -0.1), mat(ROCK2), verts=28),
             cyl(rad, 0.04, _p(cx, cz, 0.02), mat(DARK2), verts=28),
             cyl(2.2, 0.03, _p(cx, T["lamp"][1], 0.045), mat(ROCK3), verts=16)]
    # floorboards read as a few darker runs, not as a texture
    for k in range(-4, 5):
        w = 2 * math.sqrt(max(0.0, (rad - 0.15) ** 2 - (k * 1.05) ** 2))
        if w > 0.5:
            shell.append(box((w, 0.05, 0.02), _p(cx, cz + k * 1.05, 0.045), mat(DARK)))
    # the wall: full height round the back, falling to a kerb at the front
    n = 36
    for k in range(n):
        a = (k + 0.5) * 2 * math.pi / n
        ca, sa = math.cos(a), math.sin(a)          # sa > 0 is north (away from the camera)
        if sa < -0.93:
            continue                                # the doorway
        t = min(1.0, max(0.0, (sa + 0.35) / 0.5))
        h = 0.45 + (3.3 - 0.45) * t * t * (3 - 2 * t)
        seg = box((2 * math.pi * (rad + 0.2) / n + 0.04, 0.4, h), _p(cx + (rad + 0.2) * ca, cz - (rad + 0.2) * sa, h / 2),
                  mat(CREAM if h > 1.2 else ROCK3), rot=(0, 0, a + math.pi / 2))
        shell.append(seg)
        if h > 1.2:
            shell.append(box((2 * math.pi * (rad + 0.2) / n + 0.06, 0.46, 0.3), _p(cx + (rad + 0.2) * ca, cz - (rad + 0.2) * sa, 0.15),
                             mat(ROCK3), rot=(0, 0, a + math.pi / 2)))
            if 1.3 < h and k % 2 == 0:
                shell.append(box((2 * math.pi * (rad + 0.2) / n + 0.06, 0.46, 0.5), _p(cx + (rad + 0.2) * ca, cz - (rad + 0.2) * sa, 1.9),
                                 mat(RED2), rot=(0, 0, a + math.pi / 2))) if False else None
    shell = [o for o in shell if o is not None]
    # door: two posts and a worn step
    dx, dz = T["door"]
    for sx in (-0.75, 0.75):
        shell.append(box((0.22, 0.4, 1.5), _p(dx + sx, dz - 0.1, 0.75), mat(DARK)))
    shell.append(box((1.3, 0.7, 0.1), _p(dx, dz + 0.1, 0.03), mat(ROCK3)))
    # hearth surround (the stones are always there; what is in it changes)
    hx, hz = T["hearth"]
    shell += [box((2.0, 0.7, 0.25), _p(hx, hz + 0.25, 0.125), mat(ROCK3)),
              box((0.4, 0.7, 1.5), _p(hx - 0.8, hz, 0.75), mat(ROCK3)),
              box((0.4, 0.7, 1.5), _p(hx + 0.8, hz, 0.75), mat(ROCK3)),
              box((2.2, 0.8, 0.3), _p(hx, hz, 1.65), mat(ROCK2)),
              box((1.2, 0.5, 1.3), _p(hx, hz - 0.1, 0.9), mat(INK)),
              box((1.0, 0.7, 1.6), _p(hx, hz - 0.1, 2.6), mat(ROCK3))]
    # window frame, high on the back wall
    gx, gz = T["glass"]
    shell += [box((1.7, 0.3, 0.12), _p(gx, gz, 2.45), mat(DARK)), box((1.7, 0.3, 0.12), _p(gx, gz, 1.15), mat(DARK)),
              box((0.12, 0.3, 1.4), _p(gx - 0.8, gz, 1.8), mat(DARK)), box((0.12, 0.3, 1.4), _p(gx + 0.8, gz, 1.8), mat(DARK))]
    # the lamp works: a stone plinth, an iron housing, a shaft going up out of sight
    lx, lz = T["lamp"]
    shell += [cyl(0.85, 0.5, _p(lx, lz, 0.25), mat(ROCK2), verts=10),
              cyl(0.6, 0.12, _p(lx, lz, 0.56), mat(DARK), verts=10)]
    for k in range(4):
        a = k * math.pi / 2 + 0.78
        shell.append(cyl(0.035, 1.5, _p(lx + 0.5 * math.cos(a), lz + 0.5 * math.sin(a), 1.35), mat(DARK), verts=5))
    shell.append(torus(0.5, 0.04, _p(lx, lz, 2.1), mat(DARK), seg=10))
    # shelf, a stool, a rope coil: somebody worked here
    shell += [box((1.5, 0.3, 0.06), _p(2.45, 6.6, 1.3), mat(ROCK3), rot=(0, 0, R(78))),
              cyl(0.22, 0.36, _p(8.9, 7.1, 0.18), mat(ROCK3), verts=7),
              torus(0.28, 0.07, _p(4.2, 8.4, 0.07), mat(SAND), seg=9)]
    lk.join("shell", shell, (0, 0, 0), root)

    # --- the five restorations: a before and an after each (flags decide) ---
    lk.join("hearth_cold", [rock(0.3, _p(hx, hz + 0.15, 0.3), mat(ROCK2), sub=1),
                            box((0.9, 0.4, 0.06), _p(hx, hz + 0.2, 0.28), mat(SAND))], (0, 0, 0), root)
    lit = [cyl(0.09, 0.9, _p(hx, hz + 0.15, 0.34), mat(ROCK3), verts=6, rot=(0, R(90), 0.2)),
           cyl(0.08, 0.8, _p(hx, hz + 0.3, 0.33), mat(DARK2), verts=6, rot=(0, R(90), -0.3)),
           cone(0.3, 0.0, 0.7, _p(hx, hz + 0.2, 0.7), mat(YEL, emit=5.0), verts=5),
           cone(0.17, 0.0, 0.45, _p(hx + 0.18, hz + 0.25, 0.56), mat(WARM, emit=6.0), verts=5),
           cone(0.13, 0.0, 0.4, _p(hx - 0.12, hz + 0.28, 0.55), mat(CORE, emit=7.0), verts=5)]
    lk.join("hearth_lit", lit, (0, 0, 0), root)

    def tread(k):
        a = R(-38 + 15 * k)
        return box((1.25, 0.62, 0.14), _p(cx + 4.15 * math.cos(a), cz - 4.15 * math.sin(a), 0.2 + 0.3 * k),
                   mat(ROCK3 if k % 2 else SAND), rot=(0, 0, a))
    broken = [tread(0), tread(1), tread(5), tread(6)]
    broken.append(box((1.1, 0.18, 0.08), _p(cx + 3.3, cz + 0.4, 0.06), mat(ROCK3), rot=(0, 0.2, 0.7)))
    broken.append(box((0.9, 0.18, 0.08), _p(cx + 3.6, cz + 1.0, 0.06), mat(SAND), rot=(0, 0, 2.1)))
    lk.join("stairs_broken", broken, (0, 0, 0), root)
    fixed = [tread(k) for k in range(7)]
    for k in range(7):
        a = R(-38 + 15 * k)
        fixed.append(cyl(0.035, 0.9, _p(cx + 3.6 * math.cos(a), cz - 3.6 * math.sin(a), 0.7 + 0.3 * k), mat(DARK), verts=5))
    lk.join("stairs_fixed", fixed, (0, 0, 0), root)

    boarded = [box((1.5, 0.12, 1.2), _p(gx, gz + 0.05, 1.8), mat(INK))]
    for k in range(3):
        boarded.append(box((1.75, 0.08, 0.24), _p(gx, gz + 0.16, 1.4 + 0.4 * k), mat(ROCK3 if k % 2 else SAND), rot=(0, 0.12 * (k - 1), 0)))
    lk.join("glass_boarded", boarded, (0, 0, 0), root)
    glazed = []
    for i in (-1, 1):
        for j in (-1, 1):
            glazed.append(box((0.7, 0.06, 0.55), _p(gx + 0.38 * i, gz + 0.08, 1.8 + 0.31 * j), mat(SEA3 if i * j > 0 else SEA4, rough=0.1, emit=0.6)))
    glazed += [box((0.06, 0.12, 1.2), _p(gx, gz + 0.1, 1.8), mat(DARK)), box((1.5, 0.12, 0.06), _p(gx, gz + 0.1, 1.8), mat(DARK))]
    lk.join("glass_glazed", glazed, (0, 0, 0), root)

    lk.join("lens_bare", [cyl(0.2, 0.06, _p(lx, lz, 0.65), mat(ROCK3), verts=8)], (0, 0, 0), root)
    lens = [cyl(0.42, 0.1, _p(lx, lz, 0.9), mat(YEL, rough=0.35), verts=10), cyl(0.42, 0.1, _p(lx, lz, 1.9), mat(YEL, rough=0.35), verts=10)]
    for k in range(8):
        a = k * math.pi / 4
        lens.append(box((0.3, 0.05, 0.9), _p(lx + 0.36 * math.cos(a), lz + 0.36 * math.sin(a), 1.4), mat(SEA4 if k % 2 else "#d8ecdf", rough=0.08),
                        rot=(0, 0, -a + math.pi / 2)))
    lk.join("lens_restored", lens, (0, 0, 0), root)
    lk.join("lamp_dark", [cyl(0.07, 0.3, _p(lx, lz, 1.1), mat(DARK2), verts=6)], (0, 0, 0), root)
    lk.join("lamp_ready", [cyl(0.07, 0.3, _p(lx, lz, 1.1), mat(DARK2), verts=6),
                           cyl(0.2, 0.2, _p(lx, lz, 0.75), mat(WARM1, rough=0.4), verts=8)], (0, 0, 0), root)
    # Lit, the lens is not something you look through: it is the brightest thing
    # in the room. A glowing body round the prisms, and the flame's tip above.
    lk.join("lamp_flame", [cyl(0.43, 0.88, _p(lx, lz, 1.4), mat(WARM, emit=5.0), verts=8),
                           cone(0.2, 0.0, 0.5, _p(lx, lz, 2.3), mat(CORE, emit=9.0), verts=6)], (0, 0, 0), root)

    # --- things you walk up to ---
    bx, bz = T["board"]
    board = [box((1.5, 0.08, 1.0), _p(bx, bz, 1.25), mat(ROCK3)), box((1.6, 0.1, 0.08), _p(bx, bz, 1.78), mat(DARK)),
             box((0.08, 0.1, 1.8), _p(bx - 0.7, bz, 0.9), mat(DARK)), box((0.08, 0.1, 1.8), _p(bx + 0.7, bz, 0.9), mat(DARK))]
    for k in range(5):
        board.append(box((0.2, 0.03, 0.26), _p(bx - 0.5 + 0.25 * k, bz + 0.05, 1.3 + 0.08 * (k % 2)), mat(CREAM)))
    lk.join("board", board, (0, 0, 0), root)
    ex, ez = T["bed"]
    bed = [box((1.2, 2.1, 0.3), _p(ex, ez, 0.25), mat(DARK2)), box((1.1, 2.0, 0.16), _p(ex, ez, 0.46), mat(CREAM)),
           box((1.14, 1.25, 0.1), _p(ex, ez + 0.36, 0.56), mat(RED)), box((0.8, 0.4, 0.12), _p(ex, ez - 0.72, 0.58), mat(CREAM)),
           box((1.3, 0.1, 0.9), _p(ex, ez - 1.08, 0.45), mat(DARK))]
    lk.join("bed", bed, (0, 0, 0), root)
    with open(os.path.join(lk.OUT_DIR, "tower_interior.json"), "w") as f:
        json.dump(T, f)
    lk.export("tower_interior")


def cottage_interior():
    lk.reset(seed=12)
    C = COTTAGE_IN
    w, d = C["room"]
    root = lk.empty("cottage_interior")
    shell = [box((w - 1.0, d - 1.0, 0.2), _p(w / 2, d / 2, -0.1), mat(ROCK3))]
    for k in range(8):
        shell.append(box((1.02, d - 1.1, 0.03), _p(1.06 + k * 1.125, d / 2, 0.012), mat(SAND if k % 2 else ROCK3)))
    shell += [box((w - 0.6, 0.3, 2.7), _p(w / 2, 0.45, 1.35), mat(CREAM)),
              box((w - 0.6, 0.34, 0.3), _p(w / 2, 0.45, 0.15), mat(DARK2))]
    for sx in (0.45, w - 0.45):                    # side walls step down toward the camera
        for k in range(5):
            h = 2.7 - 0.5 * k
            shell.append(box((0.3, 1.35, h), _p(sx, 1.2 + k * 1.35, h / 2), mat(CREAM)))
            shell.append(box((0.34, 1.35, 0.3), _p(sx, 1.2 + k * 1.35, 0.15), mat(DARK2)))
    dx, dz = C["door"]
    for x0, x1 in ((0.6, dx - 0.8), (dx + 0.8, w - 0.6)):       # the front wall is a kerb, with a gap for the door
        shell.append(box((x1 - x0, 0.3, 0.4), _p((x0 + x1) / 2, d - 0.45, 0.2), mat(DARK2)))
    dx, dz = C["door"]
    for sx in (-0.7, 0.7):
        shell.append(box((0.2, 0.3, 1.4), _p(dx + sx, dz - 0.25, 0.7), mat(DARK)))
    shell.append(box((3.4, 2.0, 0.03), _p(w / 2, 4.6, 0.04), mat(RED2)))            # the rug
    shell.append(box((3.0, 1.6, 0.03), _p(w / 2, 4.6, 0.05), mat(CORAL3)))
    # the window: night outside, cool
    shell += [box((1.5, 0.1, 1.0), _p(5.0, 0.62, 1.9), mat(SEA2, emit=0.5, rough=0.1)),
              box((1.7, 0.14, 0.1), _p(5.0, 0.64, 2.45), mat(DARK)), box((1.7, 0.14, 0.1), _p(5.0, 0.64, 1.35), mat(DARK)),
              box((0.08, 0.14, 1.0), _p(5.0, 0.64, 1.9), mat(DARK))]
    # table and two chairs: always two
    shell += [box((1.5, 1.0, 0.08), _p(2.3, 5.5, 0.78), mat(ROCK3))]
    for (ox, oz) in ((-0.6, -0.4), (0.6, -0.4), (-0.6, 0.4), (0.6, 0.4)):
        shell.append(box((0.08, 0.08, 0.76), _p(2.3 + ox, 5.5 + oz, 0.38), mat(DARK2)))
    for ox in (-1.15, 1.15):
        shell.append(box((0.45, 0.45, 0.08), _p(2.3 + ox, 5.5, 0.45), mat(SAND)))
        shell.append(box((0.08, 0.45, 0.6), _p(2.3 + ox * 1.17, 5.5, 0.75), mat(DARK2)))
    for ox in (-0.25, 0.25):
        shell.append(cyl(0.07, 0.1, _p(2.3 + ox, 5.5, 0.87), mat(CREAM), verts=7))    # two cups
    lk.join("shell", shell, (0, 0, 0), root)

    sx, sz = C["stove"]
    stove = [box((1.3, 0.9, 0.85), _p(sx, sz, 0.5), mat(DARK)), box((1.4, 1.0, 0.08), _p(sx, sz, 0.96), mat(DARK2)),
             cyl(0.13, 2.2, _p(sx + 0.4, sz - 0.2, 2.0), mat(DARK2), verts=7),
             cyl(0.2, 0.22, _p(sx - 0.3, sz + 0.05, 1.1), mat(RED), verts=8), cone(0.07, 0.03, 0.16, _p(sx - 0.08, sz + 0.05, 1.14), mat(RED), verts=5, rot=(0, R(60), 0)),
             cyl(0.24, 0.14, _p(sx + 0.3, sz + 0.2, 1.06), mat(ROCK3), verts=8)]
    for lx_ in (-0.5, 0.5):
        stove.append(box((0.12, 0.12, 0.1), _p(sx + lx_, sz + 0.3, 0.05), mat(DARK2)))
    lk.join("stove", stove, (0, 0, 0), root)
    lk.join("stove_fire", [box((0.6, 0.06, 0.3), _p(sx - 0.1, sz + 0.46, 0.45), mat(WARM, emit=6.0))], (0, 0, 0), root)
    wx, wz = C["workbench"]
    bench = [box((2.2, 0.9, 0.12), _p(wx, wz, 0.9), mat(ROCK3)), box((2.0, 0.7, 0.06), _p(wx, wz, 0.3), mat(DARK2))]
    for (ox, oz) in ((-1.0, -0.35), (1.0, -0.35), (-1.0, 0.35), (1.0, 0.35)):
        bench.append(box((0.12, 0.12, 0.9), _p(wx + ox, wz + oz, 0.45), mat(DARK2)))
    bench += [box((0.3, 0.2, 0.22), _p(wx + 0.8, wz + 0.25, 1.07), mat(DARK)), cyl(0.03, 0.4, _p(wx + 0.8, wz + 0.42, 1.1), mat(CREAM), verts=5, rot=(0, R(90), 0)),
              box((0.5, 0.08, 0.04), _p(wx - 0.5, wz + 0.1, 0.98), mat(CREAM), rot=(0, 0, 0.4)),
              box((0.16, 0.1, 0.1), _p(wx - 0.72, wz + 0.01, 1.0), mat(DARK), rot=(0, 0, 0.4)),
              torus(0.12, 0.03, _p(wx, wz - 0.1, 0.99), mat(YEL, rough=0.4), seg=8),
              box((2.0, 0.06, 0.9), _p(wx, wz - 0.5, 1.9), mat(ROCK3))]
    for k in range(4):
        bench.append(box((0.07, 0.04, 0.5 - 0.06 * k), _p(wx - 0.7 + 0.45 * k, wz - 0.45, 1.9), mat(CREAM if k % 2 else DARK)))
    lk.join("workbench", bench, (0, 0, 0), root)
    with open(os.path.join(lk.OUT_DIR, "cottage_interior.json"), "w") as f:
        json.dump(C, f)
    lk.export("cottage_interior")


if __name__ == "__main__" and os.environ.get("LK_ONLY"):
    # One model, by name: `LK_ONLY=island tools/build_models.sh`.
    for name in os.environ["LK_ONLY"].split(","):
        globals()[name]()
    print("LK_BUILD_OK")
elif __name__ == "__main__":
    keeper("a")
    keeper("b")
    crate()
    crank()
    heavy_crate()
    sea_chest()
    carry_mark()
    feel_room()
    tower()
    cottage()
    pier()
    driftwood()
    kelp()
    rocks()
    crab()
    island()
    brass_scrap()
    glass_shard()
    tide_pool()
    smooth_stone()
    bottle()
    tower_interior()
    cottage_interior()
    oil_can()
    oil_store()
    oil_pump()
    bell_rope()
    wreck()
    sea_room()
    skiff()
    slip()
    print("LK_BUILD_OK")
