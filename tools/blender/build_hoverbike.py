"""Builds the mounts (docs/MMO_SYSTEMS.md): a stand-up hoverbike in the low-poly Synty style -- flat-shaded faceted
panels, a few solid colours, glowing hover pads -- and a scruffier rental speeder from the same parts.

    blender -b --python tools/blender/build_hoverbike.py

Writes assets/models/mounts/hoverbike.glb and speeder.glb. Blender +Y is the bike's front (Godot -Z after the glTF
export); the origin sits on the ground under the deck; the deck's top is DECK_Z (the rider's feet: Mount raises the
rider's Visual by it). Under 1.5k triangles each.
"""
import bpy
import bmesh
import os
from math import radians

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "models", "mounts")
DECK_Z = 0.46

PALETTES = {
    "hoverbike": {"hull": (0.92, 0.42, 0.10), "trim": (0.16, 0.17, 0.19), "metal": (0.55, 0.57, 0.6),
                  "glow": (0.25, 0.85, 1.0), "seat": (0.1, 0.1, 0.11), "stripe": (0.95, 0.9, 0.8)},
    "speeder": {"hull": (0.2, 0.48, 0.45), "trim": (0.24, 0.2, 0.16), "metal": (0.45, 0.43, 0.4),
                "glow": (1.0, 0.6, 0.2), "seat": (0.18, 0.12, 0.08), "stripe": (0.75, 0.62, 0.3)},
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, rgb, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.55
    bsdf.inputs["Metallic"].default_value = 0.35 if "metal" in name.lower() else 0.05
    if emit > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit
    return m


def box(name, size, loc, material, taper=None, bevel=0.0, rot=None):
    """A box (size x, y, z) at loc; taper = (scale of the top face x, y) for the faceted wedge look."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
        if taper and v.co.z > 0:
            v.co.x *= taper[0]
            v.co.y *= taper[1]
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=[e for e in bm.edges], offset=bevel, segments=1, affect="EDGES")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.location = loc
    if rot:
        ob.rotation_euler = [radians(a) for a in rot]
    me.materials.append(material)
    for p in me.polygons:
        p.use_smooth = False
    return ob


def cyl(name, r, depth, loc, material, verts=8, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc,
                                        rotation=[radians(a) for a in rot])
    ob = bpy.context.active_object
    ob.name = name
    ob.data.materials.append(material)
    for p in ob.data.polygons:
        p.use_smooth = False
    return ob


def build(kind):
    reset()
    pal = PALETTES[kind]
    hull = mat("Hull", pal["hull"])
    trim = mat("Trim", pal["trim"])
    metal = mat("Metal", pal["metal"])
    glow = mat("Glow", pal["glow"], emit=4.0)
    seat = mat("Seat", pal["seat"])
    stripe = mat("Stripe", pal["stripe"])
    parts = []
    z = DECK_Z
    # deck and hull: a long faceted wedge, narrow nose
    parts.append(box("Deck", (0.62, 1.5, 0.08), (0, -0.05, z - 0.04), trim))
    parts.append(box("Hull", (0.7, 1.6, 0.2), (0, -0.05, z - 0.18), hull, taper=(0.88, 0.95), bevel=0.03))
    parts.append(box("Nose", (0.5, 0.55, 0.32), (0, 0.95, z - 0.08), hull, taper=(0.55, 0.6), bevel=0.03, rot=(-18, 0, 0)))
    parts.append(box("Fairing", (0.44, 0.22, 0.42), (0, 0.66, z + 0.2), hull, taper=(0.75, 0.6), bevel=0.02, rot=(-24, 0, 0)))
    parts.append(box("Stripe", (0.12, 1.2, 0.02), (0, 0.0, z + 0.005), stripe))
    parts.append(box("Windshield", (0.4, 0.04, 0.22), (0, 0.6, z + 0.5), glow if kind == "hoverbike" else metal, taper=(0.7, 1.0), rot=(-30, 0, 0)))
    # steering column and bars (chest height for a stood rider)
    parts.append(box("Column", (0.08, 0.08, 0.86), (0, 0.5, z + 0.42), metal, rot=(-12, 0, 0)))
    parts.append(box("Bars", (0.72, 0.06, 0.06), (0, 0.42, z + 0.86), metal))
    for sx in (-1, 1):
        parts.append(box("Grip", (0.12, 0.08, 0.08), (sx * 0.4, 0.42, z + 0.86), seat))
        # side hover pods with glowing pads
        parts.append(box("Pod", (0.24, 0.62, 0.18), (sx * 0.47, 0.35, z - 0.28), trim, taper=(0.8, 0.85), bevel=0.02))
        parts.append(box("Pod", (0.24, 0.62, 0.18), (sx * 0.47, -0.6, z - 0.28), trim, taper=(0.8, 0.85), bevel=0.02))
        parts.append(box("Pad", (0.18, 0.5, 0.02), (sx * 0.47, 0.35, z - 0.38), glow))
        parts.append(box("Pad", (0.18, 0.5, 0.02), (sx * 0.47, -0.6, z - 0.38), glow))
        parts.append(box("Fin", (0.04, 0.4, 0.22), (sx * 0.3, -0.85, z + 0.08), hull, taper=(1.0, 0.5), rot=(0, sx * 8, 0)))
    # the rear thruster
    parts.append(cyl("Thruster", 0.17, 0.4, (0, -0.95, z - 0.12), metal, verts=8, rot=(90, 0, 0)))
    parts.append(cyl("ThrusterGlow", 0.13, 0.04, (0, -1.16, z - 0.12), glow, verts=8, rot=(90, 0, 0)))
    if kind == "speeder":
        parts.append(box("Crate", (0.36, 0.28, 0.2), (0, -0.62, z + 0.1), seat, bevel=0.01))
        parts.append(box("Patch", (0.2, 0.3, 0.02), (0.22, 0.2, z + 0.006), metal))
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = kind.capitalize()
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, kind + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=False, export_apply=True)
    print("[hoverbike] %s: %d triangles -> %s" % (kind, tris, path))


for k in ("hoverbike", "speeder"):
    build(k)
