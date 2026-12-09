"""Ashfall Station, world-integrity fixes (tools/verify_world_integrity.gd ashfall). Safe to re-run
(scene["integrity_fix"]).

  - Walkway stairs: each of the three walkway flights (East, North, West) ran up beside the wall walk and ended at its
    top step with nothing ahead. A landing at the top (deck height, 1.9 m long, railed on its open sides, posts under its
    outer corners) and the wall walk's inner rail opened along it, so you step off the flight onto the landing and the
    walk.
  - The North guard booth moved 2 m south, off the foot of the North flight (0.7 m from its first step).
  - Props set onto their floors (Godot-measured, see the numbers): the landing pad's light masts and battery pack were
    0.26-0.28 m into the pad, a junk pile 0.26 m into the ground; Debris_04 lay under the ground (0.5 m of sand over
    it), three rocks hung over theirs, and the plaza shrub left behind when its planter moved floated 0.6 m up.

    blender -b assets/models/hollowfront_outpost.blend --python tools/blender/station_integrity_fix.py
    then: outpost_export.py; Godot --import, tools/bake_navmesh.gd, tools/build_outpost_test.gd
"""
import bpy, bmesh
from mathutils import Vector

SC = bpy.context.scene
DECK_LO, DECK_HI = 3.0, 3.2          # the wall walk's deck (Walkway_Deck z)
RAIL_H = 1.0

# name -> metres up (+) or down (-); its *_InvisibleCol / *_NoCol twins go along
MOVES = {
    "LandingPad_LightMast_1": 0.26, "LandingPad_LightMast_2": 0.26, "LandingPad_LightMast_3": 0.26,
    "LandingPad_LightMast_4": 0.26,
    "SFW_LandingPad_Prop_BatteryPack_03_1_NoCol": 0.28, "SFW_LandingPad_Prop_BatteryPack_03_1_InvisibleCol": 0.28,
    "Station_Junk_01_rust_NoCol": 0.26,
    "Debris_04": 0.51, "Debris_06": -0.57, "Debris_11": -0.33, "Debris_13": -0.53,
    "Plaza_Planter_03_Scrub_NoCol": -0.58,
}

# landing: (x0, x1, y0, y1), the rail object to shorten and how (axis, keep side, new end), the new rails' sides
LANDINGS = {
    "East": {"box": (27.1, 29.0, -19.4, -17.5), "rail": ("Walkway_Rail", "y", "max", -19.4),
             "sides": [("x", 27.1, -19.4, -17.5), ("y", -19.4, 27.1, 29.0)], "posts": [(27.2, -19.3)]},
    "North": {"box": (14.9, 16.8, 24.1, 26.0), "rail": ("Walkway_Rail_N", "x", "min", 16.8),
              "sides": [("y", 24.1, 14.9, 16.8), ("x", 16.8, 24.1, 26.0)], "posts": [(16.7, 24.2)]},
    "West": {"box": (-37.9, -36.1, -2.4, -0.5), "rail": ("Walkway_Rail_W2", "y", "max", -2.4),
             "sides": [("x", -36.1, -2.4, -0.5), ("y", -2.4, -37.9, -36.1)], "posts": [(-36.2, -2.3)]},
}


def box_obj(name, lo, hi, mat, coll):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((lo[i] if v.co[i] < 0 else hi[i] for i in range(3)))
    bm.to_mesh(me)
    bm.free()
    if mat:
        me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    coll.objects.link(o)
    return o


# second pass: the West gate's pillars stand on the gate's pad, not the sand (0.43 m into it)
MOVES_2 = {"Gate_West_Pillars": 0.43}


# third pass: the North guard booth stood 0.7 m from the foot of the North walkway flight, walling it off; 2 m south
# (into the station) it clears the flight's whole width. Its light and its guard's post go with it.
BOOTH_SHIFT = -2.0                              # Blender y
BOOTH = ["GuardBooth_North_", "Light_GuardBooth_North_Interior", "GuardPost_North_Booth"]


def main():
    if not SC.get("integrity_fix_3"):
        for o in bpy.data.objects:
            if any(o.name == b or (b.endswith("_") and o.name.startswith(b)) for b in BOOTH) and o.parent is None:
                m = o.matrix_world.copy()
                m.translation.y += BOOTH_SHIFT
                o.matrix_world = m
                print("[integrity_fix] %s y %+.1f m" % (o.name, BOOTH_SHIFT))
        SC["integrity_fix_3"] = True
        bpy.ops.wm.save_mainfile()
    if not SC.get("integrity_fix_2"):
        for n, dz in MOVES_2.items():
            o = bpy.data.objects[n]
            m = o.matrix_world.copy()
            m.translation.z += dz
            o.matrix_world = m
            print("[integrity_fix] %s %+.2f m" % (n, dz))
        SC["integrity_fix_2"] = True
        bpy.ops.wm.save_mainfile()
    if SC.get("integrity_fix"):
        print("[integrity_fix] already done")
        return
    for n, dz in MOVES.items():
        o = bpy.data.objects.get(n)
        if o is None:
            raise SystemExit("missing " + n)
        m = o.matrix_world.copy()
        m.translation.z += dz
        o.matrix_world = m
        print("[integrity_fix] %s %+.2f m" % (n, dz))
    deck = bpy.data.objects["Walkway_Deck"]
    coll = deck.users_collection[0]
    deck_mat = deck.data.materials[0] if deck.data.materials else None
    rail_src = bpy.data.objects["Walkway_Rail"]
    rail_mat = rail_src.data.materials[0] if rail_src.data.materials else None
    posts = bpy.data.objects.get("Walkway_Posts")
    post_mat = posts.data.materials[0] if posts and posts.data.materials else deck_mat
    for side, L in LANDINGS.items():
        x0, x1, y0, y1 = L["box"]
        box_obj("Walkway_Landing_%s" % side, (x0, y0, DECK_LO), (x1, y1, DECK_HI), deck_mat, coll)
        # the walk's inner rail, opened along the landing
        rn, axis, keep, end = L["rail"]
        r = bpy.data.objects[rn]
        ai = 0 if axis == "x" else 1
        inv = r.matrix_world.inverted()
        for v in r.data.vertices:
            w = r.matrix_world @ v.co
            if (keep == "max" and w[ai] > end) or (keep == "min" and w[ai] < end):
                w[ai] = end
                v.co = inv @ w
        r.data.update()
        for i, (ax, at, a0, a1) in enumerate(L["sides"]):
            t = 0.03
            if ax == "x":
                lo, hi = (at - t, a0, DECK_HI), (at + t, a1, DECK_HI + RAIL_H)
            else:
                lo, hi = (a0, at - t, DECK_HI), (a1, at + t, DECK_HI + RAIL_H)
            box_obj("Walkway_Landing_%s_Rail_%d" % (side, i), lo, hi, rail_mat, coll)
        for i, (px, py) in enumerate(L["posts"]):
            box_obj("Walkway_Landing_%s_Post_%d" % (side, i), (px - 0.08, py - 0.08, -0.2), (px + 0.08, py + 0.08, DECK_LO),
                    post_mat, coll)
        print("[integrity_fix] landing %s %s" % (side, L["box"]))
    SC["integrity_fix"] = True
    bpy.ops.wm.save_mainfile()
    print("[integrity_fix] saved")


main()
