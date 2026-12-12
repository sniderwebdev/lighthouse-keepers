"""lk — the shared kit every model script in art/blender/ builds with.

CLAUDE.md, Rendering & art law: models come from scripts, materials come from the
locked ramps, and only characters carry an ink outline. This file is where those
three rules are implemented once, so a model script cannot get them wrong by
accident.

Blender is Z-up and a model faces -Y (toward the gameplay camera). The glTF
exporter turns that into Godot's Y-up with the model facing +Z, which is "south"
on screen — facing index 6, the keeper's resting direction.
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT_DIR = os.path.join(REPO, "godot", "assets", "models")

# ---- the locked ramps (DESIGN.md section 6) --------------------------------
SKY = ["#191536", "#241d47", "#33265a", "#47336d", "#61437e", "#82558a", "#ab6a85", "#d98d78", "#f2ae80"]
SEA1, SEA2, SEA3, SEA4 = "#244b58", "#2c5d6b", "#35707c", "#3f818b"
WARM1, YEL, WARM, CORE = "#f6c752", "#f2c14e", "#ffd97a", "#fff3c4"
RED, RED2 = "#c0473b", "#c14a3d"
CREAM, DARK, DARK2 = "#ece2d0", "#3a3340", "#453c4a"
INK, ROCK1, ROCK2, ROCK3, SAND = "#1f1b29", "#322c3d", "#3a3347", "#4d4560", "#565070"
GRASS1, GRASS2 = "#2f4a38", "#3d5f4c"
#: Dry sand, shade then pale. The author's choice, 2026-12-11: the one
#: warm-leaning ground colour, for sand above the tide line and nothing else.
SAND_DRY = ("#857a7c", "#ad9f97")
CORAL1, CORAL3, CORAL2 = "#d2603f", "#cf6f57", "#e88a6a"
SKIN = SKY[8]

RAMP = set(SKY + [SEA1, SEA2, SEA3, SEA4, WARM1, YEL, WARM, CORE, RED, RED2, CREAM, DARK, DARK2,
                  INK, ROCK1, ROCK2, ROCK3, SAND, SAND_DRY[0], SAND_DRY[1], GRASS1, GRASS2, CORAL1, CORAL3, CORAL2,
                  "#f2b285", "#d8ecdf"])

#: How far the ink hull stands off a character, in metres.
INK_WIDTH = 0.045


def reset(seed=7):
    """Empty scene, fixed seed: the same script always writes the same model."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(seed)
    _mats.clear()


def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hexc(h, a=1.0):
    h = h.lstrip("#")
    return (_lin(int(h[0:2], 16) / 255), _lin(int(h[2:4], 16) / 255), _lin(int(h[4:6], 16) / 255), a)


_mats = {}


def mat(hexcol, emit=0.0, rough=0.9):
    """A flat material. Off-ramp colours are refused, not quietly accepted."""
    if hexcol not in RAMP:
        raise ValueError("%s is not on the locked ramps (DESIGN.md section 6)" % hexcol)
    key = (hexcol, emit, rough)
    if key in _mats:
        return _mats[key]
    name = "lk_%s%s" % (hexcol.lstrip("#"), "_lit" if emit > 0 else "")
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = hexc(hexcol)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Metallic"].default_value = 0.0
    if emit > 0:
        p.inputs["Emission Color"].default_value = hexc(hexcol)
        p.inputs["Emission Strength"].default_value = emit
    m.use_backface_culling = True
    _mats[key] = m
    return m


def ink_mat():
    key = ("ink",)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new("lk_ink")
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0, 0, 0, 1)
    p.inputs["Roughness"].default_value = 1.0
    p.inputs["Emission Color"].default_value = hexc(INK)
    p.inputs["Emission Strength"].default_value = 1.0
    m.use_backface_culling = True
    _mats[key] = m
    return m


# ---- primitives --------------------------------------------------------------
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


def cone(r1, r2, depth, loc, m, verts=12, **kw):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc)
    return _fin(m, **kw)


def cyl(r, depth, loc, m, verts=12, **kw):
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


def torus(R, r, loc, m, seg=10, **kw):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc,
                                     major_segments=seg, minor_segments=6)
    return _fin(m, **kw)


def rock(r, loc, m, squash=0.7, sub=2):
    o = ball(r, loc, m, sub=sub)
    for v in o.data.vertices:
        v.co *= 1 + random.uniform(-0.22, 0.22)
    o.scale = (1, random.uniform(0.7, 1.0), squash)
    o.rotation_euler = (0, 0, random.uniform(0, 6.28))
    return o


# ---- assembling --------------------------------------------------------------
def join(name, parts, pivot=(0, 0, 0), parent=None):
    """Fuse parts into one mesh called `name`, with its origin at `pivot`.

    The pivot is what a limb swings about, so it is part of the model and not
    something the game should have to guess.
    """
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    o.data.transform(Matrix.Translation(-Vector(pivot)))
    o.location = pivot
    o.name = name
    o.data.name = name
    if parent is not None:
        o.parent = parent
        o.matrix_parent_inverse = parent.matrix_world.inverted()
    return o


def ink(o, width=INK_WIDTH):
    """Give a character part its outline: an inside-out hull standing just off it.

    Only characters get one (DESIGN.md section 6) — the line means "someone".
    Named `<part>_ink` so the game can stop it casting shadows.
    """
    hull = o.copy()
    hull.data = o.data.copy()
    hull.name = o.name + "_ink"
    hull.data.name = hull.name
    bpy.context.scene.collection.objects.link(hull)
    bm = bmesh.new()
    bm.from_mesh(hull.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * width
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(hull.data)
    bm.free()
    hull.data.materials.clear()
    hull.data.materials.append(ink_mat())
    hull.parent = o
    hull.matrix_parent_inverse = Matrix.Identity(4)
    hull.location = (0, 0, 0)
    hull.rotation_euler = (0, 0, 0)
    hull.scale = (1, 1, 1)
    return hull


def empty(name, loc=(0, 0, 0)):
    bpy.ops.object.empty_add(location=loc)
    e = bpy.context.object
    e.name = name
    return e


def export(name):
    """Write everything in the scene to godot/assets/models/<name>.glb."""
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name + ".glb")
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_animations=False)
    print("LK_EXPORTED %s %d bytes" % (path, os.path.getsize(path)))
    return path
