## Outpost-42 audit (read-only): how much of the city is the POLYGON Sci-Fi Worlds pack vs our own geometry.
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_audit.py [-- <out.json>]
## Per district: pack vs custom placements and triangles, instances (instanced floor tiles, railings) counted one by
## one; pack models used and how often. A "pack" mesh is one o42_lib.pack() made (its "sfw_source"); our own ships
## (the title screen's courier / hauler / shuttle) are counted apart.
import bpy, collections, json, sys

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
dg = bpy.context.evaluated_depsgraph_get()
dist_of = {}
for top in bpy.data.collections["Outpost42_City"].children:
    for o in top.all_objects:
        dist_of[o.name] = top.name.removeprefix("O42_")
rec = collections.defaultdict(lambda: collections.Counter())
use = collections.Counter()
tris_of = {}
for inst in dg.object_instances:
    holder = (inst.parent if inst.is_instance else inst.object).original
    o = inst.object                               # (evaluated: for a geometry-nodes instance, its .data is the instanced mesh)
    if o.type != "MESH" or holder.name not in dist_of:
        continue
    d = dist_of[holder.name]
    if o.data.name not in tris_of:
        tris_of[o.data.name] = sum(len(p.vertices) - 2 for p in o.data.polygons)
    t = tris_of[o.data.name]
    src = o.data.get("sfw_source")
    kind = "pack" if src else "ship" if any(m and m.name.startswith("Ship_") for m in o.data.materials) else "custom"
    rec[d][kind + "_n"] += 1
    rec[d][kind + "_t"] += t
    if src:
        use[src] += 1
out = {"districts": {d: dict(c) for d, c in rec.items()}, "pack_use": dict(use)}
T = collections.Counter()
print("[audit] %-16s %6s %6s %5s | %8s %8s %6s | pack%% placements / triangles" % ("district", "pack", "custom", "ship", "pack_t", "cust_t", "ship_t"))
for d, c in rec.items():
    T.update(c)
    n = c["pack_n"] + c["custom_n"] + c["ship_n"]
    t = c["pack_t"] + c["custom_t"] + c["ship_t"]
    print("[audit] %-16s %6d %6d %5d | %8d %8d %6d | %5.0f%% %5.0f%%" % (d, c["pack_n"], c["custom_n"], c["ship_n"], c["pack_t"], c["custom_t"], c["ship_t"],
                                                                          100.0 * c["pack_n"] / max(1, n), 100.0 * c["pack_t"] / max(1, t)))
n = T["pack_n"] + T["custom_n"] + T["ship_n"]
t = T["pack_t"] + T["custom_t"] + T["ship_t"]
print("[audit] %-16s %6d %6d %5d | %8d %8d %6d | %5.0f%% %5.0f%%   total %d triangles" % ("TOTAL", T["pack_n"], T["custom_n"], T["ship_n"], T["pack_t"], T["custom_t"], T["ship_t"],
                                                                                        100.0 * T["pack_n"] / n, 100.0 * T["pack_t"] / t, t))
print("[audit] pack models used: %d, placements %d" % (len(use), sum(use.values())))
if ARGS:
    with open(ARGS[0], "w") as f:
        json.dump(out, f, indent=1)
