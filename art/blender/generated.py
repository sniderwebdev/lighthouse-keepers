"""generated — models that were made by a service, brought into the game.

DESIGN.md section 6b (author, 2026-12-12): a model may come from a recorded
recipe instead of a modelling script. The recipe lives in art/generated/<name>/
— the concept image, the prompts and settings that made it (recipe.json) and
the file the service returned, unedited (source.glb). This script is the only
thing that touches that file on its way into the game: it stands the model on
the ground at its game size, turns it to face the way the game expects, gives a
character its ink outline, and exports godot/assets/models/<name>.glb.

    blender -b --factory-startup --python art/blender/generated.py [-- name ...]
"""
import math
import os
import shutil
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lk

SRC = os.path.join(lk.REPO, "art", "generated")

#: name -> how it enters the game.
#:   fit: (axis, metres) — the source is scaled so its extent on that Blender
#:        axis is this long. turn: degrees about the vertical, applied after.
#:   sink: metres the model is lowered into the ground. ink: characters only.
MODELS = {
    "crab": {"fit": ("z", 0.72), "turn": 0.0, "sink": 0.0, "ink": True, "part": "body"},
    "wreck": {"fit": ("x", 12.0), "turn": 90.0, "sink": 0.0, "ink": False, "part": "wreck"},
    # Rigged characters: the service returns the mesh, its skeleton and every
    # animation clip in one file, already at game height (the rig was asked for
    # at 1.5 m) and facing the way the game expects. It goes in untouched — a
    # round trip through Blender would only be a chance to break the skinning.
    # The ink outline is put on by the game (keeper3d.gd), on the skinned mesh.
    "keeper_a": {"rigged": True},
    "keeper_b": {"rigged": True},
}


def build(name):
    cfg = MODELS[name]
    if cfg.get("rigged"):
        os.makedirs(lk.OUT_DIR, exist_ok=True)
        out = os.path.join(lk.OUT_DIR, name + ".glb")
        shutil.copyfile(os.path.join(SRC, name, "source.glb"), out)
        print("LK_GENERATED %s rigged, as delivered" % name)
        print("LK_EXPORTED %s %d bytes" % (out, os.path.getsize(out)))
        return
    lk.reset()
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name, "source.glb"))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for other in [x for x in bpy.context.scene.objects if x != o]:
        bpy.data.objects.remove(other, do_unlink=True)

    axis = "xyz".index(cfg["fit"][0])
    co = [v.co.copy() for v in o.data.vertices]
    lo = Vector([min(c[i] for c in co) for i in range(3)])
    hi = Vector([max(c[i] for c in co) for i in range(3)])
    s = cfg["fit"][1] / (hi[axis] - lo[axis])
    centre = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    turn = Matrix.Rotation(math.radians(cfg["turn"]), 4, "Z")
    for v in o.data.vertices:
        v.co = turn @ ((v.co - centre) * s) - Vector((0, 0, cfg["sink"]))
    o.data.update()

    # As delivered, except that nothing in this world is shiny.
    for m in o.data.materials:
        if m and m.use_nodes:
            for n in m.node_tree.nodes:
                if n.type == "BSDF_PRINCIPLED":
                    for key, val in (("Roughness", 1.0), ("Metallic", 0.0)):
                        sock = n.inputs[key]
                        for link in list(sock.links):
                            m.node_tree.links.remove(link)
                        sock.default_value = val
    o.name = cfg["part"]
    o.data.name = cfg["part"]
    if cfg["ink"]:
        lk.ink(o)
    root = lk.empty(name)
    for x in [x for x in bpy.context.scene.objects if x != root and x.parent is None]:
        x.parent = root
    print("LK_GENERATED %s faces=%d size=%s" % (name, len(o.data.polygons),
          tuple(round(d, 2) for d in o.dimensions)))
    lk.export(name)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for n in (args or sorted(MODELS)):
        build(n)
    print("LK_GENERATED_OK")
