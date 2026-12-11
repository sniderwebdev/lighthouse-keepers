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
from lk import (CORAL1, CORE, CREAM, DARK, DARK2, GRASS1, GRASS2, RED, ROCK1, ROCK2, ROCK3, SAND,  # noqa: E402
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
        ball(0.032, (-0.09, -0.225, 1.05), mat(DARK)),
        ball(0.032, (0.09, -0.225, 1.05), mat(DARK)),
    ]
    if kind == "a":
        body.append(cone(0.46, 0.3, 0.07, (0, 0.1, 1.17), mat(YEL), verts=12, rot=(R(-22), 0, 0)))
        body.append(ball(0.265, (0, 0.06, 1.18), mat(YEL), sub=2, scale=(1, 1, 0.78)))
    else:
        body.append(ball(0.265, (0, 0.045, 1.07), mat(DARK), sub=2))
        body.append(ball(0.13, (0, 0.2, 1.27), mat(DARK), sub=2))
        body.append(torus(0.2, 0.075, (0, 0, 0.84), mat(CREAM)))
        body.append(box((0.13, 0.42, 0.05), (0.2, 0.26, 0.82), mat(CREAM), rot=(R(-12), 0, R(-25))))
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
                ball(0.07, (0.31, -0.31, 0.56), mat(RED)),
                box((0.13, 0.13, 0.17), (0.31, -0.33, 0.36), mat(CORE, emit=6.0)),
                box((0.16, 0.16, 0.03), (0.31, -0.33, 0.46), mat(DARK)),
                box((0.16, 0.16, 0.03), (0.31, -0.33, 0.26), mat(DARK)),
            ]
        else:
            lean = 18 if dx < 0 else -18
            parts = [cyl(0.065, 0.36, (dx, 0, 0.6), mat(coat), verts=7, rot=(0, R(lean), 0)),
                     ball(0.07, (dx * 1.17, 0, 0.44), mat(RED if kind == "a" else CREAM))]
        groups.append(lk.join(name, parts, (dx * 0.87, 0, SHOULDER_Z), root))

    for g in groups:
        lk.ink(g)
    lk.export("keeper_" + kind)


# ---- props -------------------------------------------------------------------
def crate():
    lk.reset()
    s = 0.7
    parts = [box((s, s, s), (0, 0, s / 2), mat(DARK2)),
             box((s * 1.05, s * 1.05, s * 0.12), (0, 0, s * 0.25), mat(ROCK3)),
             box((s * 1.05, s * 1.05, s * 0.12), (0, 0, s * 0.75), mat(ROCK3))]
    lk.join("crate", parts)
    lk.export("crate")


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


if __name__ == "__main__":
    keeper("a")
    keeper("b")
    crate()
    crank()
    feel_room()
    print("LK_BUILD_OK")
