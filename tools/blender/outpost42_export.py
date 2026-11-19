## Exports Outpost-42 (assets/models/zones/outpost42.blend, the hand-edited city: docs/OUTPOST42.md) for the game, as
## streamable chunks (scripts/world/outpost42_city.gd loads and unloads them round the player):
##   assets/models/zones/outpost42/city/
##     <chunk>.glb      one per district (Arch + Dress + Lights), the ring and the boulevards' dressing split into four
##                      sectors (N / E / S / W) with their shells (the *_Arch chunks) always loaded; O42_Views as "Views"
##     lib.glb          every mesh placed many times (benches, sofas, planters, columns, the pack floor tiles, railings,
##                      gallery lamps -- the geometry-node instancers' sources), once each, at the origin: LIB__<mesh>
##     instances.json   {chunk: {LIB__<mesh>: {"col": [xform...], "nocol": [xform...]}}}: Godot builds a MultiMesh per
##                      mesh per chunk (and the "col" ones' collision); xform = 12 floats, Godot basis columns + origin
##     markers.json     every empty (NPC_, Sit_, Tram_Station_, ShipPath_, FogVolume_, Discovery_ ...): name, parent,
##                      xform (Godot), size, its custom properties
##     tram.glb         the maglev cars (Tram_Car_*), at the origin: the game drives them round the track
##     city.json        the chunk list: name, glb, district, AABB (Godot, city-local), always, tri count
## Godot imports the GLBs with scenes/outpost42/o42_import.gd (our materials by name, collision, lights).
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_export.py [-- <out dir>]
import bpy, os, sys, json, math
from mathutils import Matrix, Vector

REPO = r"C:\Dev\hollowfront3d"
OUT = os.path.join(REPO, "assets", "models", "zones", "outpost42", "city")
DISTRICTS = ["ArrivalDocks", "GrandConcourse", "CommerceRing", "AcademyWing", "LeisureDeck", "KesslerSpire", "Underdecks",
             "ResidentialRing", "CivicQuarter", "RingPromenade", "Boulevards"]
## Districts whose Dress / Lights span the whole city: split into sectors by angle round the Concourse.
SPLIT = {"RingPromenade", "Boulevards"}
SECTORS = {"N": 90.0, "E": 0.0, "S": 270.0, "W": 180.0}
## Always loaded: the hub, the ring's and the spokes' shells, the views.
ALWAYS = {"GrandConcourse", "RingPromenade_Arch", "Boulevards_Arch", "Views"}
## A mesh placed at least this often (and no bigger than INSTANCE_MAX_TRIS) goes to lib.glb + a MultiMesh.
INSTANCE_MIN = 3
INSTANCE_MAX_TRIS = 20000
## Blender (Z up, +Y north) -> Godot (Y up, -Z north).
C = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
CI = C.inverted()


def gx(mw):
    """A Blender world matrix -> Godot Transform3D as 12 floats (basis x, y, z columns, origin)."""
    M = C @ mw @ CI
    return [round(v, 5) for v in (M[0][0], M[1][0], M[2][0], M[0][1], M[1][1], M[2][1], M[0][2], M[1][2], M[2][2],
                                  M[0][3], M[1][3], M[2][3])]


def gp(v):
    return (v.x, v.z, -v.y)


def props(o):
    out = {}
    for k in o.keys():
        if k.startswith("_") or k in ("cycles", "glTF2ExportSettings"):
            continue
        v = o[k]
        if hasattr(v, "to_list"):
            v = v.to_list()
        elif hasattr(v, "to_dict"):
            v = v.to_dict()
        if isinstance(v, (int, float, str, bool, list, dict)):
            out[k] = v
    return out


def tris(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


## Ships the game flies itself (scripts/world/outpost42_city.gd: the Ashfall shuttle, the couriers and haulers on the
## ShipPaths): their meshes stay out of the chunks; their empties stay in markers.json.
MOVING_SHIPS = ("Traffic_", "Docks_Inbound_", "Docks_Outbound_", "Docks_AshfallShuttle")


def moving_ship(o):
    p = o.parent
    while p:
        if p.name.startswith(MOVING_SHIPS):
            return True
        p = p.parent
    return False


def instancer_of(o):
    return o.type == "MESH" and any(m.type == "NODES" for m in o.modifiers)


def sector(o):
    p = o.matrix_world.translation
    a = math.degrees(math.atan2(p.y, p.x)) % 360.0
    return min(SECTORS, key=lambda s: min(abs(a - SECTORS[s]), 360.0 - abs(a - SECTORS[s])))


def world_aabb(objs):
    lo, hi = Vector((1e9, 1e9, 1e9)), Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type == "LIGHT":
            pts = [o.matrix_world.translation]
        else:
            pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
        for p in pts:
            g = Vector(gp(p))
            lo = Vector((min(lo.x, g.x), min(lo.y, g.y), min(lo.z, g.z)))
            hi = Vector((max(hi.x, g.x), max(hi.y, g.y), max(hi.z, g.z)))
    return lo, hi


## Streaming cells (m): a chunk is "near" by its nearest occupied cell, not its box (the quadrants' boxes all reach the
## Concourse's middle).
CELL = 20.0


def cells_of(objs):
    """The CELL x CELL squares (Godot x, z) the chunk's geometry occupies: small things by their bounds, big meshes by
    their vertices (a quadrant's floor is a ring sector, not its box)."""
    out = set()

    def add(v):
        g = gp(v)
        out.add((int(math.floor(g[0] / CELL)), int(math.floor(g[2] / CELL))))

    for o in objs:
        mw = o.matrix_world
        if o.type == "LIGHT":
            add(mw.translation)
            continue
        if max(o.dimensions) <= CELL or o.type != "MESH":
            for c in o.bound_box:
                add(mw @ Vector(c))
            continue
        me = o.data
        step = max(1, len(me.vertices) // 20000)
        for i in range(0, len(me.vertices), step):
            add(mw @ me.vertices[i].co)
        for p in me.polygons:                      # (big faces: their centres too, so a long wall's middle counts)
            if p.area > CELL * CELL * 0.5:
                add(mw @ p.center)
    return sorted(out)


def export_objects(objs, path, name):
    """Copies of `objs` (parent dropped, world transform kept, mesh data shared) in a scratch scene -> one GLB."""
    sc = bpy.data.scenes.new("EXPORT_" + name)
    copies = []
    renamed = []
    for o in objs:
        keep = o.name
        o.name = "__src__" + keep                   # (the copy takes the real name, not "<name>.001")
        renamed.append((o, keep))
        c = o.copy()
        c.name = keep
        c.parent = None
        c.matrix_world = o.matrix_world.copy()
        if c.type == "MESH":
            for m in list(c.modifiers):
                if m.type == "NODES":
                    c.modifiers.remove(m)
        sc.collection.objects.link(c)
        copies.append(c)
    kw = dict(filepath=path, export_format="GLB", use_active_scene=True, export_yup=True, export_apply=True,
              export_extras=True, export_lights=True, export_cameras=False, export_animations=False)
    with bpy.context.temp_override(scene=sc, view_layer=sc.view_layers[0]):
        try:
            bpy.ops.export_scene.gltf(**kw, export_vertex_color="MATERIAL", export_image_format="NONE")
        except TypeError:
            bpy.ops.export_scene.gltf(**kw)
    for c in copies:
        bpy.data.objects.remove(c)
    for o, keep in renamed:
        o.name = keep
    bpy.data.scenes.remove(sc)


def main():
    out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else OUT
    os.makedirs(out, exist_ok=True)
    # the pack pieces' per-face colours ("Col") must be the active / render colour attribute, or glTF leaves them out
    for me in bpy.data.meshes:
        ca = me.color_attributes
        if "Col" in ca:
            ca.active_color = ca["Col"]
            ca.render_color_index = list(ca).index(ca["Col"])
    scene = bpy.context.scene
    # ---- what goes where
    chunks = {}                                     # chunk -> [objects]
    district_of = {}
    tram = []
    for d in DISTRICTS:
        top = bpy.data.collections["O42_" + d]
        for sub in top.children:
            part = sub.name.split("_")[-1]          # Arch / Dress / Lights / Markers
            if part == "Markers":
                continue
            for o in sub.all_objects:
                if o.type not in {"MESH", "LIGHT"}:
                    continue
                if o.name.startswith("Tram_Car_"):
                    tram.append(o)
                    continue
                if moving_ship(o):
                    continue
                if d in SPLIT:
                    # (a mesh whose origin is the city's middle spans it all: it stays with the always-loaded shell)
                    central = o.matrix_world.translation.xy.length < 40.0
                    ch = d + "_Arch" if part == "Arch" or central else "%s_%s" % (d, sector(o))
                else:
                    ch = d
                chunks.setdefault(ch, []).append(o)
                district_of[ch] = d
    views = [o for o in bpy.data.collections["O42_Views"].all_objects if o.type in {"MESH", "LIGHT"} and not moving_ship(o)]
    chunks["Views"] = views
    district_of["Views"] = "Views"
    # ---- instancing: meshes placed often
    users = {}
    for ch, objs in chunks.items():
        if ch == "Views":
            continue
        for o in objs:
            if o.type == "MESH" and not instancer_of(o) and not o.modifiers and o.matrix_world.determinant() > 0:
                users[o.data.name] = users.get(o.data.name, 0) + 1
    inst_meshes = {n for n, k in users.items() if k >= INSTANCE_MIN and tris(bpy.data.meshes[n]) <= INSTANCE_MAX_TRIS}
    instances = {}
    lib_meshes = set()
    deps = bpy.context.evaluated_depsgraph_get()
    gn = {}                                        # instancer object name -> [(mesh name, matrix)]
    for inst in deps.object_instances:
        if inst.is_instance and inst.parent and inst.object.type == "MESH" and len(inst.object.data.polygons) > 0:
            name = inst.object.data.name
            if name not in bpy.data.meshes:             # (an evaluated copy: its source's name)
                name = inst.object.original.data.name
            gn.setdefault(inst.parent.original.name, []).append((name, inst.matrix_world.copy()))
    manifest = []
    total_inst = 0
    for ch, objs in sorted(chunks.items()):
        glb_objs = []
        ci = instances.setdefault(ch, {})
        for o in objs:
            if instancer_of(o):
                for mesh_name, mw in gn.get(o.name, []):
                    key = "LIB__" + mesh_name.replace(".", "_")
                    lib_meshes.add(mesh_name)
                    # floor tiles lie on the decks' own floors (no collision); railings and lamps block
                    kind = "nocol" if "Platform" in mesh_name or "NoCol" in o.name else "col"
                    ci.setdefault(key, {"col": [], "nocol": []})[kind].append(gx(mw))
                    total_inst += 1
            elif o.type == "MESH" and o.data.name in inst_meshes and not o.modifiers and o.matrix_world.determinant() > 0 \
                    and not o.get("o42_anim") and not o.children:
                key = "LIB__" + o.data.name.replace(".", "_")
                lib_meshes.add(o.data.name)
                # (doors are the pack's closed models: walked through, not into)
                nocol = "NoCol" in o.name or "Door" in o.data.name
                ci.setdefault(key, {"col": [], "nocol": []})["nocol" if nocol else "col"].append(gx(o.matrix_world))
                total_inst += 1
            else:
                glb_objs.append(o)
        lo, hi = world_aabb(objs)
        n_tris = sum(tris(o.data) for o in glb_objs if o.type == "MESH")
        path = os.path.join(out, ch + ".glb")
        export_objects(glb_objs, path, ch)
        manifest.append({"name": ch, "glb": "res://assets/models/zones/outpost42/city/%s.glb" % ch, "district": district_of[ch],
                         "aabb": [round(lo.x, 2), round(lo.y, 2), round(lo.z, 2), round(hi.x - lo.x, 2), round(hi.y - lo.y, 2), round(hi.z - lo.z, 2)],
                         "always": ch in ALWAYS, "tris": n_tris, "objects": len(glb_objs),
                         "cells": [list(c) for c in cells_of(objs)],
                         "lights": sum(1 for o in glb_objs if o.type == "LIGHT")})
        print("[o42_export] %-22s %4d objects %7d tris  %s" % (ch, len(glb_objs), n_tris, "always" if ch in ALWAYS else ""))
    # ---- the library: each instanced mesh once, at the origin
    sc_objs = []
    for mesh_name in sorted(lib_meshes):
        ob = bpy.data.objects.new("LIB__" + mesh_name.replace(".", "_"), bpy.data.meshes[mesh_name])
        sc_objs.append(ob)
    export_objects(sc_objs, os.path.join(out, "lib.glb"), "lib")
    for ob in sc_objs:
        bpy.data.objects.remove(ob)
    # ---- the tram cars, each at the origin (the game puts them on the track)
    cars = []
    for o in tram:
        ob = bpy.data.objects.new(o.name, o.data)
        cars.append(ob)
    export_objects(cars, os.path.join(out, "tram.glb"), "tram")
    for ob in cars:
        bpy.data.objects.remove(ob)
    # ---- markers
    markers = []
    for o in scene.objects:
        if o.type != "EMPTY" or "O42_RenderOnly" in [c.name for c in o.users_collection]:
            continue
        m = {"name": o.name, "parent": o.parent.name if o.parent else "", "xform": gx(o.matrix_world),
             "size": round(o.empty_display_size * max(o.scale), 3), "props": props(o)}
        if o.instance_type == "COLLECTION" and o.instance_collection:
            m["instance"] = o.instance_collection.name     # a docked / passing ship: the game places its own model
        markers.append(m)
    markers.sort(key=lambda m: m["name"])
    with open(os.path.join(out, "markers.json"), "w", newline="\n") as f:
        f.write("[\n" + ",\n".join(json.dumps(m, separators=(",", ":")) for m in markers) + "\n]\n")
    with open(os.path.join(out, "instances.json"), "w", newline="\n") as f:
        json.dump(instances, f, separators=(",", ":"))
    with open(os.path.join(out, "city.json"), "w", newline="\n") as f:
        json.dump({"cell": CELL, "chunks": manifest, "lib":"res://assets/models/zones/outpost42/city/lib.glb",
                   "tram": "res://assets/models/zones/outpost42/city/tram.glb",
                   "tram_cars": [{"name": o.name, "xform": gx(o.matrix_world)} for o in tram]}, f, indent="\t")
    print("[o42_export] %d chunks, %d lib meshes, %d instances, %d markers, %d tram cars -> %s" %
          (len(manifest), len(lib_meshes), total_inst, len(markers), len(tram), out))


main()
