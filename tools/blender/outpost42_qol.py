## Outpost-42's QOL pass (docs/OUTPOST42.md "QOL pass"): every street front gets exactly one honest role.
##   interior    the named venues, small furnished rooms you walk into: The Event Horizon and The Gambit Lounge (the
##               Leisure Deck's, already rooms: the Gambit is the city's arcade), and two built here in a shop
##               building's ground floor -- The Retro Diner (Commerce: counter, stools, booths, a cook who sells food)
##               and The Starlight Karaoke (Residential: a stage, booths facing it, a host who sells drinks). The host
##               building's box is lifted to its first floor and the ground floor rebuilt as the room.
##   storefront  every walk-in shop (an open ground floor with a counter: Block.building "open"): its back wall (the
##               glowing shelves) pushed back so a shopkeeper stands between it and the counter, the bay's sides walled
##               (O42QOL_ShopBay_*); NPC_Shopkeeper_<n> there (the five named shops' vendors moved there)
##   closed      every other front: a shop's glass and door, a boulevard shop, a lobby's or hall's door, a landmark's
##               door. Shop fronts get a rolled shutter (O42_Shutter) and a CLOSED neon, doors a lock plate and a
##               PRIVATE / STAFF ONLY neon; the game makes each a locked door ("It's locked.": O42Doors)
## Signs: every street-level neon is tied to its front (props on the front's Door_ marker). An OPEN sign over a
## closed front reads CLOSED; the venues' own words (KARAOKE, RETRO DINER, ARCADE, EVENT HORIZON, GAMBIT) are kept only at
## their venues and become other shop words elsewhere.
## Markers: Door_<n> (a front: role, label, signs, venue, vendor, name; facing out to the street), Venue_<Key> (the room's
## middle: display, kind, door), Kiosk_<n> (a directory kiosk beside each tram station's lift), the venues' Sit_ seats,
## NPC_Cook_Diner, NPC_KaraokeHost, Stage_Karaoke.
## The rooms' fronts list: assets/models/zones/outpost42/city/fronts.json (the verify reads it: tools/verify_outpost42.gd).
## Also: street clutter moved out of every venue's and shop's doorway and from in front of / under the shutters, to the
## first spot clear of the buildings (or taken away if there is none); the quadrants' spoke gates cleared and their floor
## gaps bridged (O42QOL_GateFloor_*: the Residential sector was cut off from the arrival); a directory kiosk per tram stop.
## Runs once (scene["o42_qol"]), after the edges pass; then run the edges pass again (it backs the gaps the newly
## reachable streets show: dump the void rays first). To re-run, start from the .blend before it (commit 78b63e22).
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_qol.py [-- --dry]
import bpy, bmesh, json, math, os, sys
from collections import Counter, defaultdict
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
exec(open(os.path.join(HERE, "o42_lib.py")).read())
__file__ = os.path.join(HERE, "o42_fronts.py")
exec(open(os.path.join(HERE, "o42_fronts.py")).read().split('if __name__ == "__main__"')[0])
SC = bpy.context.scene
DRY = "--dry" in sys.argv
OUT_FRONTS = os.path.join(HERE, "..", "..", "assets", "models", "zones", "outpost42", "city", "fronts.json")
GF = 4.6
SCREENS = json.load(open(os.path.join(TEXDIR, "screens.json")))
DCOLL = {"Commerce": "CommerceRing", "Residential": "ResidentialRing", "Civic": "CivicQuarter", "Academy": "AcademyWing",
         "Boulevards": "Boulevards", "Leisure": "LeisureDeck", "Concourse": "GrandConcourse", "Ring": "RingPromenade",
         "Docks": "ArrivalDocks", "Spire": "KesslerSpire", "Underdecks": "Underdecks"}
VENUE_WORDS = {"karaoke": "Karaoke", "diner": "RetroDiner", "arcade": "GambitLounge", "eventhorizon": "EventHorizon",
               "gambit": "GambitLounge"}
# words a venue's sign elsewhere becomes (per district)
SWAP = {"Commerce": ["noodles", "ramen", "cyberware", "repairs", "pawn", "lucky", "dumplings", "tattoo"],
        "Residential": ["rooms", "ramen", "noodles", "clinic", "dumplings", "lucky", "hotel"]}
SHOP_WORDS = {"noodles": "food", "ramen": "food", "dumplings": "food", "noodlebar": "food", "synthsake": "drink", "drinks": "drink",
              "bar": "drink", "cyberware": "tech", "implants": "tech", "repairs": "tech", "pawn": "goods", "credits": "goods",
              "tattoo": "goods", "clinic": "medic", "lucky": "goods", "hotel": "goods", "rooms": "goods", "pixel": "tech",
              "zerog": "drink", "void": "drink"}
BRAND = {"noodles": "Noodle Bar", "ramen": "Ramen 24/7", "dumplings": "Dumpling House", "noodlebar": "Slurp Station",
         "synthsake": "Synth-Sake", "drinks": "Drinks", "bar": "Corner Bar", "cyberware": "Cyberware", "implants": "Implants",
         "repairs": "Repairs", "pawn": "Pawn & Loan", "credits": "Credit Exchange", "tattoo": "Ink & Chrome", "clinic": "Clinic",
         "lucky": "Lucky Star", "hotel": "Hotel", "rooms": "Rooms", "pixel": "Pixel Den", "zerog": "Zero-G Club",
         "void": "Void Lounge"}
KIND_NAME = {"shop_armor": ("Outfitter", "armor"), "shop_goods": ("Corner Store", "goods"), "shop_food": ("Food Mart", "food"),
             "shop_tech": ("Tech Shop", "tech")}
NAMED = {"Commerce_Armorer": ("Aegis Outfitters", "NPC_Vendor_Armor"), "Commerce_Weapons": ("Kessler Arms Exchange", "NPC_Vendor_Weapons"),
         "Commerce_Provisions": ("Starlight Provisions", "NPC_Vendor_Consumables"),
         "Commerce_Supplies": ("Guildsmith Supply Co.", "NPC_Vendor_ProfessionSupplies"),
         "Commerce_Sundries": ("Orbital Sundries", "NPC_Vendor_General")}
LANDMARK = {"Academy_Medical_Door_NoCol": ("Corpsman Medical Institute", "STAFF ONLY", "The institute's doors are keyed to staff. Chief Medic Lindqvist teaches out front."),
            "Civic_MedBay_Door_NoCol": ("Med Bay", "STAFF ONLY", "The ward is through here, keyed to staff. Doctor Annan sees people out front."),
            "Civic_Embassy_Door_NoCol": ("Embassy Hall", "CLOSED", "The embassies haven't opened yet. A brass plate: BY APPOINTMENT."),
            "Civic_Council_Door_NoCol": ("Council Hall", "PRIVATE", "The council chamber is in session -- and it's locked.")}


def coll(district, part):
    return bpy.data.collections["%s_%s" % (DCOLL[district], part)]


def frame(out):
    o = Vector((out[0], out[1], 0)).normalized()
    return o, Vector((o.y, -o.x, 0))           # (out, along: the right hand facing the front)


def yaw_of(v):
    """A marker's yaw (degrees) so its +Y faces v."""
    return math.degrees(math.atan2(-v.x, v.y))


# ------------------------------------------------------------------ inventory

def shop_glows():
    out = []
    for ob in bpy.data.objects:
        if ob.type != "MESH" or not ob.data.materials or "O42_ShopGlow" not in [m.name for m in ob.data.materials if m]:
            continue
        me = ob.data
        names = [m.name if m else "" for m in me.materials]
        uvl = me.uv_layers.active
        mw = ob.matrix_world
        for p in me.polygons:
            if names[p.material_index] != "O42_ShopGlow":
                continue
            c = mw @ p.center
            n = (mw.to_3x3() @ p.normal).normalized()
            vs = [mw @ me.vertices[i].co for i in p.vertices]
            zs = [v.z for v in vs]
            along = Vector((n.y, -n.x, 0)).normalized()
            ws = [(v - c).dot(along) for v in vs]
            us = [uvl.data[li].uv for li in p.loop_indices]
            u = sum(x.x for x in us) / len(us)
            v = sum(x.y for x in us) / len(us)
            idx = int((1.0 - v) * SCREENS["rows"]) * SCREENS["cols"] + int(u * SCREENS["cols"])
            cell = next((k for k, i in SCREENS["cells"].items() if i == idx), "shop_goods")
            out.append({"pos": c, "n": Vector((n.x, n.y, 0)).normalized(), "width": max(ws) - min(ws), "z0": min(zs), "z1": max(zs),
                        "cell": cell, "face": p.index, "district": DISTRICT_OF.get(_district(ob), _district(ob)), "obj": ob.name})
    return out


def flat(v):
    return Vector((v[0], v[1], 0.0))


def units():
    fr = fronts()
    glows = shop_glows()
    neon = neon_signs()
    opens = [f for f in fr if f["kind"] == "open"]
    spokes = [f for f in fr if f["kind"] == "spoke"]
    doors = [f for f in fr if f["kind"].startswith("door_")]
    glasses = [f for f in fr if f["kind"] == "glass"]
    U = []
    used_doors = set()
    # the walk-in shops: their back walls' glow says what they sell
    for o in opens:
        g = min(glows, key=lambda g: (flat(g["pos"]) - flat(o["pos"])).length)
        back = flat(o["facing"]) * -1.0 if "facing" in o else None
        u = {"kind": "open", "district": o["district"], "register": o["obj"], "building": o["building"], "cell": g["cell"],
             "back_glow": g, "pos": flat(o["pos"]), "out": flat(g["n"]) if (flat(g["pos"]) - flat(o["pos"])).length < 2.5 else back}
        vm = [m for m in bpy.data.objects if m.type == "EMPTY" and m.name.startswith("NPC_Vendor_") and not m.name.startswith("NPC_Vendor_Stall")
              and (flat(m.matrix_world.translation) - flat(o["pos"])).length < 6.0]
        if vm:
            u["named_vendor"] = vm[0].name
        g["used"] = True
        U.append(u)
    for g in glows:
        if g.get("used"):
            continue
        sp = [s for s in spokes if (flat(s["pos"]) - flat(g["pos"])).length < 2.0]
        if sp:
            U.append({"kind": "spoke", "district": "Boulevards", "glow": g, "door_obj": sp[0]["obj"], "pos": flat(g["pos"]) + g["n"] * 0.6,
                      "out": g["n"], "width": 11.0, "z1": 4.2, "cell": g["cell"]})
            sp[0]["used"] = True
            continue
        o, a = frame(g["n"])
        d = None
        for dd in doors:
            rel = flat(dd["pos"]) - flat(g["pos"])
            if abs(rel.dot(a)) < g["width"] / 2 + 3.2 and abs(rel.dot(o)) < 1.2 and dd["kind"] == "door_shop":
                d = dd
        if d:
            used_doors.add(id(d))
        lat = [rel.dot(a) for rel in ([flat(d["pos"]) - flat(g["pos"])] if d else [])]
        lo = min([-g["width"] / 2 - 1.1] + [x - 1.4 for x in lat])
        hi = max([g["width"] / 2 + 1.1] + [x + 1.4 for x in lat])
        c = flat(g["pos"]) + a * ((lo + hi) / 2)
        U.append({"kind": "shop", "district": g["district"], "glow": g, "door": d, "pos": c + o * 0.6, "front": c, "out": o,
                  "width": hi - lo, "z1": 3.9, "cell": g["cell"]})
    for d in doors:
        if id(d) in used_doors:
            continue
        U.append({"kind": "lobby" if d["kind"] != "door_shop" else "door", "district": d["district"], "door": d,
                  "pos": flat(d["pos"]) + flat(d["out"]) * 0.5, "out": flat(d["out"]), "width": d["width"], "z1": d["z1"]})
    for f in fr:
        if f["kind"] == "pack":
            U.append({"kind": "pack", "district": f["district"], "obj": f["obj"], "pos": flat(f["pos"]) + flat(f["out"]) * 1.2,
                      "out": flat(f["out"]), "width": 3.0, "z1": 3.6})
    # the Leisure Deck's two rooms: their entrances under their name signs
    for key, sname, disp, kind in (("EventHorizon", "Leisure_EventHorizon_Sign_Plate", "The Event Horizon", "bar"),
                                   ("GambitLounge", "Leisure_GameRoom_Sign_Plate", "The Gambit Lounge", "arcade")):
        ob = bpy.data.objects.get(sname) or bpy.data.objects.get(sname + "_NoCol")
        if ob is None:
            print("[o42_qol] no", sname)
            continue
        o = (ob.matrix_world.to_3x3() @ Vector((0, -1, 0)))
        o = flat(o).normalized()
        p = flat(ob.matrix_world.translation)
        U.append({"kind": "venue", "venue": key, "display": disp, "vkind": kind, "district": "Leisure", "pos": p + o * 2.0,
                  "out": o, "inside": p - o * 9.0, "width": 10.0, "z1": 4.5})
    for u in U:
        if u["kind"] == "open":
            u["front"] = flat(u["pos"]) + u["out"] * 3.0
    # signs to their fronts: the nearest within reach, on its side. Only the one-sided signs over the fronts (4-9.5 m
    # up): the two-sided ones hang across the streets or off corners, the low ones are the stalls', the Underdecks'
    # the Backwash market's
    for s in neon:
        s["twin"] = any(t is not s and t["word"] == s["word"] and (t["pos"] - s["pos"]).length < 0.2 for t in neon)
    for s in neon:
        if s["twin"] or not (4.0 <= s["pos"].z <= 9.5):
            continue
        best = None
        for u in U:
            rel = flat(s["pos"]) - flat(u.get("front", u["pos"]))
            d = rel.length
            facing = flat(s["normal"]).dot(u["out"]) if not s["vertical"] else 1.0
            reach = 9.0 if s["vertical"] else (u.get("width", 4.0) / 2 + 6.0)
            if d < reach and facing > 0.3 and (best is None or d < best[0]):
                best = (d, u)
        if best:
            best[1].setdefault("signs", []).append(s)
            s["unit"] = best[1]
    # a sign over a front the shapes didn't find (the pack's pod buildings: their doors are in the pod's mesh): a
    # front of its own on the wall under it
    for s in neon:
        if "unit" in s or s["twin"] or s["vertical"] or not (4.0 <= s["pos"].z <= 9.5) or                 s["district"] not in ("Commerce", "Residential", "Civic", "Academy"):
            continue
        n = flat(s["normal"]).normalized()
        q = flat(s["pos"]) + n * 1.2 + Vector((0, 0, 1.4))
        hit = ray(q, -n, 4.0)
        if hit is None or abs(hit[1].z) > 0.3:
            continue
        fc = flat(hit[0])
        if any((flat(u.get("front", u["pos"])) - fc).length < 2.5 for u in U):
            continue
        u = {"kind": "sign", "district": s["district"], "pos": fc + n * 0.6, "front": fc, "out": n,
             "width": max(2.4, min(4.5, s["w"] * 0.8)), "z1": 3.2, "signs": [s]}
        s["unit"] = u
        U.append(u)
    return U, neon, glows


# ------------------------------------------------------------------ geometry helpers

def components_of(ob):
    """[(material index set, [vert index])] loose parts of a mesh object (world positions via ob.matrix_world)."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    seen = set()
    out = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack = [v]
        seen.add(v.index)
        part = []
        while stack:
            w = stack.pop()
            part.append(w.index)
            for e in w.link_edges:
                x = e.other_vert(w)
                if x.index not in seen:
                    seen.add(x.index)
                    stack.append(x)
        out.append(part)
    bm.free()
    return out


def delete_verts(ob, idx):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in idx], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def set_neon(ob_name, face, word, vertical):
    ob = bpy.data.objects[ob_name]
    me = ob.data
    p = me.polygons[face]
    uvl = me.uv_layers.active
    t = json.load(open(os.path.join(TEXDIR, "neon.json")))["v" if vertical else "h"]
    us = [uvl.data[li].uv.copy() for li in p.loop_indices]
    u_lo, u_hi = min(x.x for x in us), max(x.x for x in us)
    v_lo, v_hi = min(x.y for x in us), max(x.y for x in us)
    i = t["cells"][word]
    c, r = i % t["cols"], i // t["cols"]
    nu0, nv0 = c / t["cols"], 1.0 - (r + 1) / t["rows"]
    cw, ch = 1.0 / t["cols"], 1.0 / t["rows"]
    for li, uv in zip(p.loop_indices, us):
        fu = (uv.x - u_lo) / max(u_hi - u_lo, 1e-6)
        fv = (uv.y - v_lo) / max(v_hi - v_lo, 1e-6)
        uvl.data[li].uv = (nu0 + fu * cw, nv0 + fv * ch)


def ray(o, d, dist=50.0):
    hit, loc, n, i, ob, m = SC.ray_cast(bpy.context.evaluated_depsgraph_get(), o, d, distance=dist)
    return (loc, n, ob) if hit else None


# ------------------------------------------------------------------ closed fronts

def shutter(p, c, o, a, w, z0, z1, label="closed"):
    """A rolled shutter w wide over the front at c (on the street side, facing o): slats, guide rails, the roll's
    housing over it, and a small neon over the housing? no -- a neon sign on the shutter itself."""
    yaw = math.atan2(a.y, a.x)
    q = c + o * 0.04
    KEEP_OUT.append((flat(q), flat(o).normalized(), flat(a).normalized(), w + 0.35, -0.12, 0.33, z1 + 0.36))
    p.box((q.x, q.y, (z0 + z1) / 2), (w, 0.05, z1 - z0), "Shutter", yaw=yaw)
    for s in (-1, 1):
        g = q + a * s * (w / 2 + 0.05)
        p.box((g.x, g.y, (z0 + z1) / 2), (0.1, 0.12, z1 - z0), "Rail", yaw=yaw)
    h = q + o * 0.12
    p.box((h.x, h.y, z1 + 0.18), (w + 0.3, 0.36, 0.36), "HullDark", yaw=yaw)
    p.box((q.x, q.y, z0 + 0.06), (w, 0.08, 0.12), "HullMid", yaw=yaw)


def neon_quad(p, c, o, w, word, z, flicker=False):
    p.neon((c.x + o.x * 0.09, c.y + o.y * 0.09, z), (o.x, o.y, 0.0), w, word, m="NeonFlicker" if flicker else "Neon")


def lock_plate(p, c, o, a, door_w):
    """A keypad / lock plate beside a door, its light red."""
    q = c + a * (door_w / 2 + 0.45) + o * 0.06
    yaw = math.atan2(a.y, a.x)
    p.box((q.x, q.y, 1.35), (0.28, 0.06, 0.42), "HullDark", yaw=yaw)
    r = q + o * 0.035
    p.box((r.x, r.y, 1.47), (0.08, 0.02, 0.08), "Light_Red", yaw=yaw)


# ------------------------------------------------------------------ the venues built into a shop building

def building_box(district, inside):
    """The shell component of a district's buildings mesh that contains `inside` (z 2): (object, vert indices)."""
    for ob in coll(district, "Arch").objects:
        if ob.type != "MESH" or not ob.name.endswith("_Buildings"):
            continue
        mw = ob.matrix_world
        for part in components_of(ob):
            vs = [mw @ ob.data.vertices[i].co for i in part]
            if len(vs) > 60:
                continue
            zs = [v.z for v in vs]
            if min(zs) > 0.3 or max(zs) < 6.0:
                continue
            # inside the part's hull: every face plane has `inside` behind it -- an 8-corner box: test in its own frame
            c = sum(vs, Vector()) / len(vs)
            bot = [v for v in vs if v.z < min(zs) + 0.1]
            if len(bot) < 4:
                continue
            ok = True
            for i in range(len(bot)):
                pass
            # 2D point in convex hull of the bottom corners
            pts = sorted([flat(v) for v in bot], key=lambda q: math.atan2(q.y - c.y, q.x - c.x))
            P = flat(inside)
            sgn = 0
            for i in range(len(pts)):
                e = pts[(i + 1) % len(pts)] - pts[i]
                cr = e.x * (P.y - pts[i].y) - e.y * (P.x - pts[i].x)
                if abs(cr) < 1e-6:
                    continue
                s = 1 if cr > 0 else -1
                if sgn == 0:
                    sgn = s
                elif s != sgn:
                    ok = False
                    break
            if ok and min(zs) <= inside.z <= max(zs):
                return ob, part, vs
    return None


def footprint(vs, o, a, front_c):
    """The box's extent in the front's frame (origin front_c, x along a, y inward = -o): (x0, x1, y0, y1, height)."""
    xs = [(flat(v) - front_c).dot(a) for v in vs]
    ys = [(flat(v) - front_c).dot(-o) for v in vs]
    return min(xs), max(xs), min(ys), max(ys), max(v.z for v in vs)


def clear_ground_floor(district, front_c, o, a, ext, keep_ob=None, keep=()):
    """Delete every loose part of the district's meshes (and every placed prop) on this building's ground floor: inside
    its footprint (and up to 1.6 m out in front: the door, glass, glow and the lit strip over the door), under GF."""
    x0, x1, y0, y1, _ = ext
    n = 0
    for cn in ("Arch", "Dress"):
        for ob in list(coll(district, cn).objects):
            if ob.type != "MESH":
                continue
            loc = (ob.matrix_world.translation)
            if ob.data.users > 1 or ob.instance_type != "NONE" or (ob.modifiers and len(ob.modifiers)):
                # a placed pack prop: by its origin
                lp = flat(loc) - front_c
                if x0 + 0.1 < lp.dot(a) < x1 - 0.1 and -1.6 < lp.dot(-o) < y1 - 0.1 and loc.z < GF - 0.5:
                    bpy.data.objects.remove(ob, do_unlink=True)
                    n += 1
                continue
            mw = ob.matrix_world
            drop = []
            for part in components_of(ob):
                if ob == keep_ob and set(part) == set(keep):
                    continue
                vs = [mw @ ob.data.vertices[i].co for i in part]
                if len(vs) > 400:
                    continue
                if max(v.z for v in vs) > GF - 0.05 and not ("Neon" in ob.name and max(v.z for v in vs) < GF + 0.2):
                    continue
                inside = True
                for v in vs:
                    lp = flat(v) - front_c
                    if not (x0 + 0.05 < lp.dot(a) < x1 - 0.05 and -1.6 < lp.dot(-o) < y1 - 0.05):
                        inside = False
                        break
                if inside:
                    drop.extend(part)
            if drop:
                delete_verts(ob, drop)
                n += 1
    return n


def lift_box(ob, part, h):
    """The building's shell box from 0..h to GF..h: its ground floor is open for the room."""
    me = ob.data
    inv = ob.matrix_world.inverted()
    mw = ob.matrix_world
    for i in part:
        w = mw @ me.vertices[i].co
        z = GF + (w.z - 0.0) * (h - GF) / max(h, 1e-3)
        me.vertices[i].co = inv @ Vector((w.x, w.y, z))


def room_walls(p, glass, F, W, Dp, door_w, door_x, wall_m, window=True):
    """The room's shell in local frame F (origin the front's middle on the street, x along, y inward): front wall with a
    door (door_x, door_w wide, 3 m tall) and windows, side and back walls, all GF tall."""
    t = 0.25

    def bx(x, y, z, sx, sy, sz, m):
        q = F @ Vector((x, y, z))
        yaw = math.atan2((F.to_3x3() @ Vector((1, 0, 0))).y, (F.to_3x3() @ Vector((1, 0, 0))).x)
        (glass if m == "Glass" else p).box(q.to_tuple(), (sx, sy, sz), m, yaw=yaw)
    xl, xr = -W / 2 + t / 2, W / 2 - t / 2
    # front: pillars at the ends, the door's frame, windows between (sill 0.9, head 3.0), a lintel over everything
    dl, dr = door_x - door_w / 2, door_x + door_w / 2
    for (a0, a1) in ((-W / 2, dl), (dr, W / 2)):
        if a1 - a0 < 0.05:
            continue
        if window and a1 - a0 > 1.6:
            bx((a0 + a1) / 2, t / 2, 0.45, a1 - a0, t, 0.9, wall_m)
            bx((a0 + a1) / 2, t / 2, 2.0, a1 - a0 - 0.1, 0.06, 2.2, "Glass")
            for e in (a0 + 0.2, a1 - 0.2):
                bx(e, t / 2, 2.0, 0.4, t, 2.2, wall_m)
        else:
            bx((a0 + a1) / 2, t / 2, 1.55, a1 - a0, t, 3.1, wall_m)
    bx(0.0, t / 2, (3.1 + GF) / 2, W, t, GF - 3.1, wall_m)
    bx(door_x, -0.05, 3.2, door_w + 0.3, 0.2, 0.18, "Strip_Amber")
    for s in (-1, 1):
        bx(door_x + s * (door_w / 2 + 0.08), 0.0, 1.55, 0.16, t + 0.1, 3.1, "Bronze")
    # sides and back
    for x in (xl, xr):
        bx(x, Dp / 2, GF / 2, t, Dp, GF, wall_m)
    bx(0.0, Dp - t / 2, GF / 2, W, t, GF, wall_m)


def build_venue(u, key, display, vkind):
    """Rebuild unit u's building's ground floor as venue `key`."""
    district = u["district"]
    o, a = frame(u["out"])
    g = u["glow"]
    front_c = flat(g["pos"])
    inside = Vector((front_c.x, front_c.y, 2.0)) - o * 1.5
    bb = building_box(district, inside)
    if bb is None:
        print("[o42_qol] %s: no building box behind %s" % (key, front_c))
        return None
    ob, part, vs = bb
    x0, x1, y0, y1, h = footprint(vs, o, a, front_c)
    # the room's frame: its front face on the box's front, centred on the box
    fc = front_c + a * ((x0 + x1) / 2) - o * y0
    W, Dp = x1 - x0, y1 - y0
    print("[o42_qol] %s in %s: %.1f x %.1f m, %.1f m tall (%s)" % (key, ob.name, W, Dp, h, fc))
    if DRY:
        return {"fc": fc, "W": W, "Dp": Dp}
    clear_ground_floor(district, fc, o, a, (-W / 2, W / 2, 0.0, Dp, h), keep_ob=ob, keep=part)
    lift_box(ob, part, h)
    rot = Matrix(((a.x, -o.x, 0), (a.y, -o.y, 0), (0, 0, 1)))
    F = Matrix.Translation(Vector((fc.x, fc.y, 0.0))) @ rot.to_4x4()
    yaw_in = yaw_of(-o)
    yaw_out = yaw_of(o)
    P = lambda x, y, z=0.0: F @ Vector((x, y, z))
    shell = Part("O42QOL_%s_Shell" % key)
    lit = Part("O42QOL_%s_Lit" % key)
    glass = Part("O42QOL_%s_Glass" % key)
    floor_m = {"RetroDiner": "ChessLight", "Karaoke": "CarpetBlue"}[key]
    wall_m = {"RetroDiner": "HullWarm", "Karaoke": "Velvet"}[key]
    M = coll(district, "Markers")
    L = coll(district, "Lights")
    door_w = 2.2
    room_walls(shell, glass, F, W, Dp, door_w, 0.0, wall_m)

    def bx(part, x, y, z, sx, sy, sz, m):
        q = P(x, y, z)
        part.box(q.to_tuple(), (sx, sy, sz), m, yaw=math.atan2(a.y, a.x))
    # floor: a slab, the diner's in black and white checks
    bx(shell, 0.0, Dp / 2, 0.02, W - 0.1, Dp - 0.1, 0.04, floor_m)
    if key == "RetroDiner":
        k = 0
        n = int((W - 0.4) / 0.6)
        m = int((Dp - 0.4) / 0.6)
        for i in range(n):
            for j in range(m):
                if (i + j) % 2:
                    q = P(-n * 0.3 + 0.3 + i * 0.6, 0.2 + 0.3 + j * 0.6, 0.045)
                    shell.poly([(q + a * 0.3 - o * 0.3).to_tuple(), (q + a * 0.3 + o * 0.3).to_tuple(),
                                (q - a * 0.3 + o * 0.3).to_tuple(), (q - a * 0.3 - o * 0.3).to_tuple()], "ChessDark")
    seats = []
    if key == "RetroDiner":
        # the counter across the back, the kitchen behind it, stools in front; booths by the windows
        cy = Dp - 2.0
        cw = W - 2.6
        bx(shell, 0.0, cy, 0.55, cw, 0.7, 1.1, "Wood")
        bx(shell, 0.0, cy, 1.12, cw + 0.1, 0.8, 0.06, "White")
        bx(lit, 0.0, cy - 0.37, 0.95, cw, 0.04, 0.08, "Strip_Magenta")
        bx(shell, 0.0, Dp - 0.55, 0.5, cw, 0.6, 1.0, "HullMid")                       # the grill / prep line
        bx(lit, -cw / 4, Dp - 0.55, 1.03, 1.2, 0.5, 0.04, "Strip_Amber")
        lit.screen(P(0.0, Dp - 0.27, 2.6).to_tuple(), tuple(o), min(3.2, cw), min(3.2, cw) * 0.5625, "diner_menu")
        for i in range(3):                                                          # pendant lamps over the counter
            x = -cw / 3 + i * cw / 3
            shell.cyl(P(x, cy, 3.1).to_tuple(), 0.015, 0.015, GF - 3.1, "Rail", seg=4)
            shell.cyl(P(x, cy, 2.85).to_tuple(), 0.08, 0.28, 0.25, "Cloth_Red", seg=10)
            lit.cyl(P(x, cy, 2.83).to_tuple(), 0.2, 0.2, 0.03, "Lamp", seg=10)
        # a jukebox in the front corner, chrome and glowing
        jb = P(W / 2 - 0.55, 0.75)
        bx(shell, W / 2 - 0.55, 0.75, 0.7, 0.7, 0.55, 1.4, "Cloth_Red")
        bx(lit, W / 2 - 0.55, 0.75 - 0.28, 0.85, 0.5, 0.02, 0.7, "Strip_Amber")
        bx(lit, W / 2 - 0.55, 0.75 - 0.28, 1.35, 0.6, 0.02, 0.1, "Strip_Magenta")
        bx(lit, -W / 2 + 0.14, Dp / 2, 3.4, 0.02, Dp - 0.6, 0.12, "Strip_Magenta")
        bx(lit, W / 2 - 0.14, Dp / 2, 3.4, 0.02, Dp - 0.6, 0.12, "Strip_Magenta")
        lit.neon(P(0.0, Dp - 0.28, 3.9).to_tuple(), tuple(o), min(3.0, W * 0.4), "diner", m="Neon")
        ns = max(3, int(cw / 1.0))
        for i in range(ns):
            x = -cw / 2 + 0.5 + i * (cw - 1.0) / max(ns - 1, 1)
            q = P(x, cy - 0.85)
            shell.cyl(q.to_tuple(), 0.05, 0.05, 0.62, "Rail", seg=6)
            shell.cyl((q + Vector((0, 0, 0.62))).to_tuple(), 0.2, 0.2, 0.1, "Cloth_Red", seg=10)
            seats.append(("Sit_Diner_Stool_%d" % i, P(x, cy - 0.85, 0.72), yaw_of(-o) if True else 0.0, "stool"))
        marker(M, "NPC_Cook_Diner", P(0.0, Dp - 1.25).to_tuple(), yaw_out)
        # booths down the side walls: a table against the wall, a red bench either side of it
        ty = max(2.6, (cy - 0.85 - 0.7) / 2 + 0.9)
        for s in (-1, 1):
            tx = s * (W / 2 - 0.75)
            bx(shell, tx, ty, 0.72, 1.1, 0.75, 0.06, "White")
            shell.cyl(P(tx, ty).to_tuple(), 0.06, 0.06, 0.7, "Rail", seg=6)
            for e in (-1, 1):
                by = ty + e * 0.9
                bx(shell, tx, by, 0.22, 1.2, 0.5, 0.44, "Cloth_Red")
                bx(shell, tx, by + e * 0.25, 0.75, 1.2, 0.12, 1.1, "Cloth_Red")
                fy = o if e > 0 else -o                            # (facing the table: +y is inward = -o)
                seats.append(("Sit_Diner_Booth_%d_%d" % ((s + 1) // 2, (e + 1) // 2), P(tx, by - e * 0.05, 0.45), yaw_of(fy), "booth"))
                bx(lit, tx, ty, 2.4, 0.3, 0.3, 0.05, "Lamp") if e > 0 else None
        for i, x in enumerate((-W / 4, W / 4)):
            lamp(L, "Light_O42_Diner_%d" % i, P(x, Dp / 2, GF - 0.5).to_tuple(), 900, (1.0, 0.78, 0.6), radius=0.4)
        lamp(L, "Light_O42_Diner_Kitchen", P(0.0, Dp - 1.0, GF - 0.6).to_tuple(), 500, (1.0, 0.9, 0.8), radius=0.3)
    else:
        # the stage across the back (0.3 m: you step up onto it), a screen and the KARAOKE neon over it, a mic stand;
        # booths down both sides facing the stage, the host's bar by the door
        sd = min(2.6, Dp * 0.32)
        bx(shell, 0.0, Dp - sd / 2, 0.15, W - 0.5, sd, 0.3, "HullDark")
        bx(lit, 0.0, Dp - sd - 0.01, 0.26, W - 0.5, 0.03, 0.05, "Strip_Magenta")
        lit.screen(P(0.0, Dp - 0.27, 2.3).to_tuple(), tuple(o), min(3.6, W * 0.45), min(3.6, W * 0.45) * 0.5625, "karaoke_lyrics")
        for s in (-1, 1):                                                           # the walls' light strips, the mirror ball
            bx(lit, s * (W / 2 - 0.14), Dp / 2, 3.5, 0.02, Dp - 0.6, 0.1, "Strip_Magenta" if s < 0 else "Strip_Cyan")
            bx(lit, s * (W / 2 - 0.14), Dp / 2, 0.35, 0.02, Dp - 0.6, 0.05, "Strip_Cyan" if s < 0 else "Strip_Magenta")
        shell.cyl(P(0.0, Dp * 0.45, 3.9).to_tuple(), 0.01, 0.01, GF - 3.9, "Rail", seg=4)
        shell.ball(P(0.0, Dp * 0.45, 3.75).to_tuple(), 0.28, "Gold", subd=1)
        lit.neon(P(0.0, Dp - 0.28, 3.85).to_tuple(), tuple(o), min(3.2, W * 0.45), "karaoke", m="NeonFlicker")
        mic = P(0.0, Dp - sd * 0.55, 0.3)
        shell.cyl(mic.to_tuple(), 0.03, 0.03, 1.45, "Rail", seg=6)
        shell.cyl((mic + Vector((0, 0, 1.45))).to_tuple(), 0.05, 0.035, 0.18, "HullDark", seg=8)
        marker(M, "Stage_Karaoke", (mic + o * 0.55 + Vector((0, 0, 0.0))).to_tuple(), yaw_out)
        nb = max(1, int((Dp - sd - 2.4) / 2.3))
        for s in (-1, 1):
            for i in range(nb):
                y = 2.2 + i * 2.3
                x = s * (W / 2 - 0.9)
                bx(shell, x, y, 0.72, 0.9, 0.7, 0.06, "Wood")
                shell.cyl(P(x, y).to_tuple(), 0.06, 0.06, 0.7, "Rail", seg=6)
                bx(shell, x, y - 0.75, 0.22, 1.2, 0.5, 0.44, "Leather")       # a bench facing the stage (inward +y)
                bx(shell, x, y - 1.02, 0.75, 1.2, 0.12, 1.1, "Leather")
                seats.append(("Sit_Karaoke_Booth_%d_%d" % ((s + 1) // 2, i), P(x, y - 0.72, 0.45), yaw_of(-o), "booth"))
        # the host's little bar, front corner
        bx(shell, -(W / 2 - 1.0), 0.9, 0.55, 1.3, 0.6, 1.1, "Wood")
        bx(lit, -(W / 2 - 1.0), 0.6, 0.95, 1.3, 0.04, 0.08, "Strip_Cyan")
        marker(M, "NPC_KaraokeHost", P(-(W / 2 - 1.0), 1.55).to_tuple(), yaw_of(o) if False else yaw_of(-a) + 0.0)
        lamp(L, "Light_O42_Karaoke_Stage", P(0.0, Dp - sd / 2, GF - 0.4).to_tuple(), 2600, (1.0, 0.45, 0.9), radius=0.4)
        lamp(L, "Light_O42_Karaoke_Room", P(0.0, Dp * 0.35, GF - 0.5).to_tuple(), 1500, (0.55, 0.65, 1.0), radius=0.4)
        lamp(L, "Light_O42_Karaoke_Booths", P(0.0, 2.0, GF - 0.6).to_tuple(), 900, (1.0, 0.6, 0.85), radius=0.4)
    for nm, q, yw, kind in seats:
        marker(M, nm, q.to_tuple(), yw, seat=kind)
    # the sign over the door outside
    neon_quad(lit, fc + o * 0.3, o, min(5.0, W * 0.6), "diner" if key == "RetroDiner" else "karaoke", 5.4, flicker=key == "Karaoke")
    shell.finish(coll(district, "Arch"))
    lit.finish(coll(district, "Arch"), nocol=True)
    glass.finish(coll(district, "Arch"), glass=True)
    marker(M, "Venue_%s" % key, P(0.0, Dp / 2).to_tuple(), yaw_out, display=display, venue_kind=vkind, door="Door_%s" % key, width=W, depth=Dp)
    return {"fc": fc, "W": W, "Dp": Dp, "inside": P(0.0, Dp / 2)}


# ------------------------------------------------------------------ the walk-in shops: room behind the counter

def storefront(u, n):
    """Room behind the counter: the shop's back wall (its glowing shelves) pushed back so the shopkeeper stands
    between it and the counter, the gap at the sides walled; the shopkeeper's marker (the named shops keep their own,
    moved there). Returns (keeper marker, metres pushed)."""
    named = next((v for v in NAMED.values() if v[1] == u.get("named_vendor")), None)
    reg = bpy.data.objects[u["register"]]
    rp = reg.matrix_world.translation.copy()
    g = u["back_glow"]
    nrm = flat(g["n"]).normalized()                     # (the back wall faces the street)
    back = -nrm
    side = Vector((back.y, -back.x, 0))
    gap = (flat(g["pos"]) - flat(rp)).dot(back)
    need = 1.3 - (gap - 0.45)
    pushed = 0.0
    if need > 0.05 and not DRY:
        P = Vector((g["pos"].x, g["pos"].y, 2.0)) - nrm * 0.4
        found = None
        for ob in coll(u["district"], "Arch").objects:
            if ob.type != "MESH" or not ob.name.endswith("_Buildings"):
                continue
            mw = ob.matrix_world
            for part in components_of(ob):
                if len(part) > 60:
                    continue
                vs = [mw @ ob.data.vertices[i].co for i in part]
                if min(v.z for v in vs) > 0.3 or max(v.z for v in vs) > GF + 0.3:
                    continue
                ds = [(flat(v) - flat(P)).dot(back) for v in vs]
                ls = [(flat(v) - flat(P)).dot(side) for v in vs]
                if min(ds) <= 0.0 <= max(ds) and min(ls) <= 0.0 <= max(ls):
                    found = (ob, part, vs)
                    break
            if found:
                break
        if found is None:
            print("[o42_qol] %s: no back wall behind the glow" % u["register"])
        else:
            ob, part, vs = found
            depth = max((flat(v) - flat(g["pos"])).dot(back) for v in vs)
            pushed = min(need, depth - 0.6)
            mw = ob.matrix_world
            inv = mw.inverted()
            for i in part:
                w = mw @ ob.data.vertices[i].co
                if (flat(w) - flat(g["pos"])).dot(back) < 0.3:
                    ob.data.vertices[i].co = inv @ (w + back * pushed)
            so = bpy.data.objects[g["obj"]]
            smw = so.matrix_world
            sinv = smw.inverted()
            for vi in so.data.polygons[g["face"]].vertices:
                w = smw @ so.data.vertices[vi].co
                so.data.vertices[vi].co = inv_ if False else sinv @ (w + back * pushed)
            # the sides of the new bay: walls from the old face back to the new
            ls = [(flat(v) - flat(g["pos"])).dot(side) for v in vs]
            fill = Part("O42QOL_ShopBay_%s" % u["register"].replace("_Register_NoCol", ""))
            for lat in (min(ls) + 0.15, max(ls) - 0.15):
                q = flat(g["pos"]) + side * lat + back * (pushed / 2)
                fill.box((q.x, q.y, GF / 2), (0.3, pushed + 0.1, GF), "HullMid", yaw=math.atan2(side.y, side.x))
            fill.finish(coll(u["district"], "Arch"))
    keeper = named[1] if named else "NPC_Shopkeeper_%d" % n
    q = flat(rp) + back * 0.9
    if not named and not DRY:
        marker(coll(u["district"], "Markers"), keeper, (q.x, q.y, 0.0), yaw_of(-back), shop=u["shop"], shop_name=u["name"])
    elif named and not DRY:                       # (the named shops' own vendors: behind the counter too)
        e = bpy.data.objects[keeper]
        e.location = (q.x, q.y, e.location.z)
        e.rotation_euler = (0, 0, math.radians(yaw_of(-back)))
    return keeper, pushed


def spoke_gates():
    """The gaps in the spokes' side walls at walking height (rays sideways from the spoke's centre line that run on
    past the wall): {spoke, district, r, w, c (the gap's middle at the wall), o (into the quadrant), a (along)}."""
    vis = [o for o in bpy.data.objects if ("NoCol" in o.name or o.name.startswith("RO_")) and not o.hide_viewport]
    for o in vis:
        o.hide_viewport = True
    dg = bpy.context.evaluated_depsgraph_get()
    sc = bpy.context.scene
    out = []
    for spoke, ang in (("N", 90), ("E", 0), ("S", 270), ("W", 180)):
        f = Vector((math.cos(math.radians(ang)), math.sin(math.radians(ang)), 0))
        for side in (1, -1):
            o = Vector((-f.y, f.x, 0)) * side
            run = []
            r = 60.0
            while r < 108.0:
                p = f * r + Vector((0, 0, 1.0))
                hit, loc, *_ = sc.ray_cast(dg, p, o, distance=25.0)
                wall = hit and (loc - p).length < 9.5
                if not wall:
                    run.append(r)
                if (wall or r >= 107.5) and run:
                    if run[-1] - run[0] >= 1.0:
                        rm = (run[0] + run[-1]) / 2
                        hit, loc, *_ = sc.ray_cast(dg, f * (rm - 3.0) + Vector((0, 0, 1.0)), o, distance=25.0)
                        wx = (loc - f * (rm - 3.0)).dot(o) if hit and (loc - f * (rm - 3.0)).length < 13 else 8.3
                        c = f * rm + o * wx
                        dist = _district_at(c + o * 6.0)
                        out.append({"spoke": spoke, "district": dist, "r": rm, "w": run[-1] - run[0] + 0.5, "c": flat(c), "o": o, "a": f})
                    run = []
                r += 0.5
    for o in vis:
        o.hide_viewport = False
    return [g for g in out if g["district"]]


def gate_floor(gate):
    """A gap in the floor through a spoke gate (the spoke's floor stopping short of the district's, a drop to the
    Underdecks between): bridged with a deck slab, the gate's width, flush with the street. Returns the gap (m)."""
    dg = bpy.context.evaluated_depsgraph_get()
    sc = bpy.context.scene
    o, a, c = gate["o"], gate["a"], gate["c"]
    gaps = []
    for k in range(-8, 41):
        t = k * 0.1
        ok = True
        for l in (-gate["w"] / 2 + 0.2, 0.0, gate["w"] / 2 - 0.2):
            p = c + o * t + a * l
            hit, loc, *_ = sc.ray_cast(dg, Vector((p.x, p.y, 2.0)), Vector((0, 0, -1)), distance=2.6)
            if not hit or loc.z < -0.15:
                ok = False
        if not ok:
            gaps.append(t)
    if not gaps:
        return 0.0
    t0, t1 = min(gaps) - 0.4, max(gaps) + 0.4
    # never over a stairwell (the Underdecks' public flights run down beside the spokes' walls)
    for ob in bpy.data.objects:
        if ob.type == "MESH" and ob.name.startswith(("O42Fix_Stair", "Stair")):
            bb = [ob.matrix_world @ Vector(v) for v in ob.bound_box]
            for t in (t0, (t0 + t1) / 2, t1):
                for l in (-gate["w"] / 2, 0.0, gate["w"] / 2):
                    p = c + o * t + a * l
                    if min(v.x for v in bb) - 0.2 < p.x < max(v.x for v in bb) + 0.2 and min(v.y for v in bb) - 0.2 < p.y < max(v.y for v in bb) + 0.2                             and min(v.z for v in bb) < -0.5:
                        print("[o42_qol]   (gate %s r %.1f: the floor gap is %s's stairwell -- left)" % (gate["spoke"], gate["r"], ob.name))
                        return 0.0
    print("[o42_qol]   gate %s r %.1f at %s: floor gap %.1f..%.1f m in" % (gate["spoke"], gate["r"], tuple(round(v, 1) for v in c), min(gaps), max(gaps)))
    if DRY:
        return max(gaps) - min(gaps) + 0.1
    q = c + o * ((t0 + t1) / 2)
    pt = Part("O42QOL_GateFloor_%s_%d" % (gate["spoke"], int(gate["r"])))
    pt.box((q.x, q.y, -0.15), (t1 - t0, gate["w"] + 1.0, 0.3), "HullMid", yaw=math.atan2(o.y, o.x))
    pt.finish(coll(gate["district"], "Arch"))
    return max(gaps) - min(gaps) + 0.1


def _district_at(p):
    """The district whose Dress collection's props stand nearest p (within 25 m), or None."""
    best, bd = None, 25.0
    for d in DCOLL:
        try:
            obs = coll(d, "Dress").objects
        except Exception:
            continue
        for ob in obs:
            dd = (flat(ob.matrix_world.translation) - flat(p)).length
            if dd < bd:
                best, bd = d, dd
    return best


_BVH = {}
KEEP_OUT = []                 # (c, o, a, w, f0, f1, z1): bands props may not stand in (the shutters, their housings)


def arch_bvh(district):
    """The district's (and the boulevards') architecture as one world-space BVH, cached until arch_changed()."""
    if district not in _BVH:
        vs, fs = [], []
        for d in {district, "Boulevards"}:
            for ob in coll(d, "Arch").objects:
                if ob.type != "MESH" or ob.name.endswith("_NoCol"):
                    continue
                mw = ob.matrix_world
                base = len(vs)
                vs += [mw @ v.co for v in ob.data.vertices]
                fs += [[base + i for i in pg.vertices] for pg in ob.data.polygons]
        _BVH[district] = BVHTree.FromPolygons(vs, fs) if fs else None
    return _BVH[district]


def arch_changed():
    _BVH.clear()


def prop_box(ob, shift=Vector((0, 0, 0))):
    """The prop's bounding box corners (world, moved by shift), pulled in a little and lifted off its floor."""
    cs = [ob.matrix_world @ Vector(v) + shift for v in ob.bound_box]
    lo = Vector([min(v[i] for v in cs) for i in range(3)])
    hi = Vector([max(v[i] for v in cs) for i in range(3)])
    lo += Vector((0.06, 0.06, 0.1))
    hi -= Vector((0.06, 0.06, 0.02))
    return lo, hi


def blocked(district, ob, shift):
    """Would the prop, moved by shift, cut into a wall, a building or a keep-out band (a shutter)?"""
    lo, hi = prop_box(ob, shift)
    if hi.x <= lo.x or hi.y <= lo.y or hi.z <= lo.z:
        return False
    for c, o, a, w, f0, f1, z1 in KEEP_OUT:
        if lo.z > z1:
            continue
        cs = [Vector((x, y, 0.0)) for x in (lo.x, hi.x) for y in (lo.y, hi.y)]
        lats = [(q - c).dot(a) for q in cs]
        fws = [(q - c).dot(o) for q in cs]
        if max(lats) > -w / 2 and min(lats) < w / 2 and max(fws) > f0 and min(fws) < f1:
            return True
    t = arch_bvh(district)
    if t is None:
        return False
    vs = [Vector((x, y, z)) for x in (lo.x, hi.x) for y in (lo.y, hi.y) for z in (lo.z, hi.z)]
    box = BVHTree.FromPolygons(vs, [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]])
    return bool(t.overlap(box))


def move_prop(district, ob, tries):
    """The first of the shifts that leaves the prop clear (or the last, if none does); its seats come with it."""
    p = flat(ob.matrix_world.translation)
    pick = next((s for s in tries if not blocked(district, ob, Vector((s.x, s.y, 0.0)))), None)
    if pick is None:                 # (nowhere near that is clear of the buildings: street clutter, taken away)
        print("[o42_qol]   %s: no clear spot among %d tries, removed" % (ob.name, len(tries)))
        for m in [m for m in coll(district, "Markers").objects if m.name.startswith("Sit_") and (flat(m.location) - p).length < 0.9]:
            bpy.data.objects.remove(m, do_unlink=True)
        bpy.data.objects.remove(ob, do_unlink=True)
        return None
    ob.location += Vector((pick.x, pick.y, 0.0))
    for m in coll(district, "Markers").objects:
        if m.name.startswith("Sit_") and (flat(m.location) - p).length < 0.9:
            m.location += Vector((pick.x, pick.y, 0.0))
    return pick


def dress_props(district):
    obs = [ob for ob in coll(district, "Dress").objects]
    obs += [ob for ob in coll("Boulevards", "Dress").objects] if district != "Boulevards" else []
    return [ob for ob in obs if ob.type == "MESH" and not ob.name.startswith("O42QOL_")
            and (ob.data.users >= 2 or ob.name.endswith("_NoCol"))]


def clear_doorway(district, c, o, a, w, depth=3.0):
    """Props (and their seats) standing within w/2 + 0.6 either side of c and up to `depth` out in front: moved aside,
    to whichever side (and how far) leaves them clear of the buildings."""
    out = []
    for ob in dress_props(district):
        p = flat(ob.matrix_world.translation)
        if ob.matrix_world.translation.z > 1.0 or ob.matrix_world.translation.z < -0.5:
            continue
        rel = p - c
        lat, fwd = rel.dot(a), rel.dot(o)
        if abs(lat) < w / 2 + 0.6 and -0.2 < fwd < depth:
            if any(k in ob.name for k in ("Lamp", "Light", "Neon", "Sign", "Tree", "Palm")):
                continue
            sgn = 1.0 if lat >= 0 else -1.0
            tries = []
            for extra in (0.0, 0.8, 1.6):
                for sg in (sgn, -sgn):
                    tries.append(a * sg * (w / 2 + 1.4 + extra - sg * lat))
            tries += [o * (depth + 1.0 - fwd) + a * sgn * k for k in (0.0, 1.5, -1.5)]
            nm = ob.name
            move_prop(district, ob, tries)
            out.append(nm)
    return out


def clear_shutters():
    """Props a shutter (or its housing) now cuts into, or that stand in its band: out in front of it, or aside."""
    arch_changed()
    out = []
    props = {}
    for d in DCOLL:
        try:
            for ob in dress_props(d):            # (free-standing street clutter; not trees, pods, signs, pipes)
                if any(k in ob.name for k in ("Clutter", "Crate", "Vending", "Bench", "Lamp", "Planter", "Bin")) \
                        and not any(k in ob.name for k in ("Tree", "Palm", "Pod_", "Sign", "Steam", "Passage")):
                    props.setdefault(ob.name, (d, ob))
        except Exception:
            continue
    gone = set()
    for c, o, a, w, f0, f1, z1 in KEEP_OUT:
        for nm0, (dist, ob) in props.items():
            if nm0 in gone:
                continue
            if (flat(ob.matrix_world.translation) - c).length > w / 2 + 4.0:
                continue
            lo, hi = prop_box(ob)
            if lo.z > z1:
                continue
            cs = [Vector((x, y, 0.0)) for x in (lo.x, hi.x) for y in (lo.y, hi.y)]
            lats = [(q - c).dot(a) for q in cs]
            fws = [(q - c).dot(o) for q in cs]
            if not (max(lats) > -w / 2 and min(lats) < w / 2 and max(fws) > f0 and min(fws) < f1):
                continue
            ahead = f1 + 0.15 - min(fws)
            tries = [o * ahead, o * (ahead + 0.6)]
            tries += [o * ahead + a * (w / 2 + 0.8 - lat) for lat in (min(lats),)]
            tries += [o * ahead - a * (w / 2 + 0.8 + lat) for lat in (max(lats),)]
            nm = ob.name
            if move_prop(dist, ob, tries) is None:
                gone.add(nm)
            out.append(nm)
    return out


# ------------------------------------------------------------------ main

def main():
    if SC.get("o42_qol") and not DRY:
        print("[o42_qol] already applied to this .blend (scene['o42_qol']): start from the .blend before it")
        return
    hidden = [o for o in bpy.data.objects if o.name.startswith(("RO_", "Tram_Car_")) and not o.hide_viewport]
    for o in hidden:
        o.hide_viewport = True
    U, neon, glows = units()
    print("[o42_qol] units:", Counter(u["kind"] for u in U), "| signs tied %d of %d" % (sum(1 for s in neon if "unit" in s), len(neon)))
    loose = [s for s in neon if "unit" not in s and not s["twin"] and 4.0 <= s["pos"].z <= 9.5]
    print("[o42_qol] signs with no front:", Counter((s["district"], s["word"]) for s in loose).most_common(40))
    for s in loose[:400]:
        best = min(U, key=lambda u: (flat(s["pos"]) - flat(u.get("front", u["pos"]))).length)
        print("  LOOSE %-12s %-12s %s z%.1f v%d n(%.2f,%.2f) near %s %.1f m facing %.2f" % (s["district"], s["word"], [round(x, 1) for x in s["pos"][:2]], s["pos"].z, s["vertical"],
              s["normal"].x, s["normal"].y, best["kind"], (flat(s["pos"]) - flat(best.get("front", best["pos"]))).length, flat(s["normal"]).dot(best["out"])))
    # pick the venues' buildings: the widest shop fronts, Commerce (the diner) and Residential (the karaoke)
    picks = {}
    for key, dist in (("RetroDiner", "Commerce"), ("Karaoke", "Residential")):
        cands = [u for u in U if u["kind"] == "shop" and u["district"] == dist and u["glow"]["width"] > 3.0]
        best = None
        for u in sorted(cands, key=lambda u: -u["width"]):
            o, a = frame(u["out"])
            bb = building_box(dist, Vector((u["glow"]["pos"].x, u["glow"]["pos"].y, 2.0)) - o * 1.5)
            if bb is None:
                continue
            x0, x1, y0, y1, h = footprint(bb[2], o, a, flat(u["glow"]["pos"]))
            if x1 - x0 < 7.5 or y1 - y0 < 7.0 or h < GF + 3.0:
                continue
            score = (x1 - x0) * min(y1 - y0, 12.0)
            if best is None or score > best[0]:
                best = (score, u, x1 - x0, y1 - y0)
        print("[o42_qol] %s host: %s" % (key, (round(best[2], 1), round(best[3], 1), best[1]["glow"]["pos"]) if best else None))
        if best:
            picks[key] = best[1]
    for key, u in picks.items():
        u["kind"] = "venue_new"
        u["venue"] = key
        u["display"] = {"RetroDiner": "The Retro Diner", "Karaoke": "Starlight Karaoke"}[key]
        u["vkind"] = {"RetroDiner": "diner", "Karaoke": "karaoke"}[key]
    venue_pos = {u["venue"]: flat(u["pos"]) for u in U if u.get("venue")}
    # roles, names, labels
    n_shop = 0
    for u in U:
        words = [s["word"] for s in u.get("signs", [])]
        u["words"] = words
        if u["kind"] in ("venue", "venue_new"):
            u["role"] = "interior"
            u["label"] = u["display"]
            u["name"] = u["display"]
        elif u["kind"] == "open":
            u["role"] = "storefront"
            named = next((v for v in NAMED.values() if v[1] == u.get("named_vendor")), None)
            brand = next((w for w in words if w in BRAND), None)
            if named:
                u["name"] = named[0]
            elif brand:
                u["name"] = BRAND[brand]
            else:
                u["name"] = KIND_NAME.get(u["cell"], ("Corner Store", "goods"))[0]
            u["shop"] = SHOP_WORDS.get(brand, KIND_NAME.get(u["cell"], ("", "goods"))[1]) if brand else KIND_NAME.get(u["cell"], ("", "goods"))[1]
            u["label"] = "OPEN"
        elif u["kind"] == "pack":
            lm = LANDMARK.get(u["obj"])
            u["role"] = "closed"
            u["name"] = lm[0] if lm else "Cargo bay"
            u["label"] = lm[1] if lm else "AUTHORIZED PERSONNEL"
            u["locked_text"] = lm[2] if lm else "A cargo bay door. The panel wants a dock controller's key."
        elif u["kind"] in ("shop", "spoke", "door", "sign"):
            u["role"] = "closed"
            u["label"] = "CLOSED"
            brand = next((w for w in words if w in BRAND), None)
            u["name"] = BRAND[brand] if brand else KIND_NAME.get(u.get("cell", ""), ("Shop", ""))[0]
            u["locked_text"] = "It's locked. The shutter's down and the lights are off -- closed for the cycle."
        else:                                                   # lobbies, halls
            u["role"] = "closed"
            hall = u["door"]["kind"] == "door_hall" if u.get("door") else False
            u["label"] = "MEMBERS ONLY" if hall else "PRIVATE"
            u["name"] = "Guild hall" if hall else ("Residences" if u["district"] == "Residential" else "Offices")
            u["locked_text"] = "It's locked. %s" % ("Guild members only: the trainer is out front." if hall else
                                                   "The keypad blinks red: residents only." if u["district"] == "Residential" else
                                                   "The keypad blinks red: staff only.")
    # the venues' words kept at their venues only; OPEN over a closed front reads CLOSED
    nswap = Counter()
    for s in neon:
        u = s.get("unit")
        w = s["word"]
        if w in VENUE_WORDS:
            v = VENUE_WORDS[w]
            near = v in venue_pos and (flat(s["pos"]) - venue_pos[v]).length < 30.0
            if not near and not (u and u.get("venue") == v):
                pool = SWAP.get(s["district"], SWAP["Commerce"])
                nw = pool[hash(s["obj"] + str(s["face"])) % len(pool)]
                if not DRY:
                    set_neon(s["obj"], s["face"], nw, False)
                s["word"] = nw
                nswap[w] += 1
        if w in ("open", "v_open") and (u is None or u["role"] == "closed"):
            # (over a closed front: CLOSED; hanging in the street or over a stall: another word, never a fake OPEN)
            nw = "closed" if (w == "open" and u is not None) else ("lucky" if w == "open" else "v_club")
            if not DRY:
                set_neon(s["obj"], s["face"], nw, w == "v_open")
            s["word"] = nw
            nswap[w] += 1
    print("[o42_qol] signs changed:", dict(nswap))
    # the venues
    built = {}
    for key, u in picks.items():
        built[key] = build_venue(u, key, u["display"], u["vkind"])
        if built[key]:
            u["pos"] = flat(built[key]["fc"]) + flat(u["out"]) * 1.2
            u["inside"] = built[key].get("inside")
    # the venues' and the shops' doorways clear: street clutter (crates, planters, vending machines, benches) standing
    # in front of an entrance moves aside
    for u in U:
        if u["role"] == "closed":
            continue
        o, a = frame(u["out"])
        c = flat(u["pos"]) - o * (1.2 if u["kind"] != "open" else -0.5)
        w = 2.4 if u["kind"] != "venue" else 8.0
        moved = clear_doorway(u["district"], c, o, a, w)
        if moved:
            print("[o42_qol] %s: moved %s out of the doorway" % (u.get("venue") or u.get("register"), moved))
    # the quadrants' spoke gates (squeezed to ~3 m by the shrink): street clutter just inside one closes the lane for
    # anyone (the Residential gate off Horizon Walk had a crate in it: the whole sector, its park, shops and the
    # karaoke, cut off from the arrival)
    for gate in spoke_gates():
        moved = clear_doorway(gate["district"], gate["c"], gate["o"], gate["a"], gate["w"] + 3.0, depth=9.0)
        holes = gate_floor(gate)
        print("[o42_qol] spoke gate %s r %.1f (%.1f m): %s%s" % (gate["spoke"], gate["r"], gate["w"], moved or "clear",
              ", floor bridged %.1f m" % holes if holes else ""))
    # closed fronts: shutters, lock plates, neon; storefronts: the counter and the keeper
    parts = {}

    def part(dist, nm):
        if (dist, nm) not in parts:
            parts[(dist, nm)] = Part("O42QOL_%s_%s" % (DCOLL[dist], nm))
        return parts[(dist, nm)]
    k = 0
    for u in U:
        o, a = frame(u["out"])
        if u["role"] == "closed" and u["kind"] in ("shop", "spoke"):
            g = u["glow"]
            if u["kind"] == "spoke":
                c = flat(g["pos"]) + o * 0.62
                shutter(part(u["district"], "Shutters"), c, o, a, 11.6, 0.02, 4.3)
                if not DRY and u["door_obj"] in bpy.data.objects:
                    bpy.data.objects.remove(bpy.data.objects[u["door_obj"]], do_unlink=True)
                if "closed" not in u["words"]:
                    neon_quad(part(u["district"], "Neon"), c + o * 0.04, o, 1.5, "closed", 2.3, flicker=k % 3 == 0)
            else:
                c = u["front"] + o * 0.33
                shutter(part(u["district"], "Shutters"), c, o, a, u["width"], 0.02, 3.95)
                if "closed" not in u["words"]:
                    neon_quad(part(u["district"], "Neon"), c + o * 0.04, o, 1.3, "closed", 2.2, flicker=k % 3 == 0)
            k += 1
        elif u["role"] == "closed" and u["kind"] == "sign":
            c = u["front"] + o * 0.05
            shutter(part(u["district"], "Shutters"), c, o, a, u["width"], 0.02, 3.2)
            neon_quad(part(u["district"], "Neon"), c + o * 0.04, o, 1.2, "closed", 1.9)
        elif u["role"] == "closed" and u["kind"] in ("door", "lobby"):
            d = u["door"]
            c = flat(d["pos"]) - o * 0.2 + o * 0.25
            if u["kind"] == "door":
                shutter(part(u["district"], "Shutters"), c + o * 0.06, o, a, d["width"] + 0.7, 0.02, d["z1"] + 0.1)
                neon_quad(part(u["district"], "Neon"), c + o * 0.1, o, 1.1, "closed", 2.0)
            else:
                lock_plate(part(u["district"], "Lit"), c, o, a, d["width"])
                neon_quad(part(u["district"], "Neon"), c + o * 0.02, o, min(1.8, d["width"] * 0.7), "private", d["z1"] + 0.75)
        elif u["role"] == "closed" and u["kind"] == "pack":
            c = flat(u["pos"]) - o * 1.2
            lock_plate(part(u["district"], "Lit"), c, o, a, 2.6)
        elif u["role"] == "storefront":
            n_shop += 1
            u["vendor"], u["moved"] = storefront(u, n_shop)
    if not DRY:
        moved = clear_shutters()
        print("[o42_qol] out from in front of / under the shutters: %d props %s" % (len(moved), moved))
        for (dist, nm), p in parts.items():
            if nm == "Neon":
                p.finish(coll(dist, "Dress"), nocol=True)
            elif nm == "Lit":
                p.finish(coll(dist, "Arch"), nocol=True)
            else:
                p.finish(coll(dist, "Dress"), nocol=True)
    # markers: a Door_ per front, facing the street
    rows = []
    cnt = Counter()
    for u in U:
        dist = u["district"]
        if u.get("venue"):
            nm = "Door_%s" % u["venue"]
        else:
            cnt[dist] += 1
            nm = "Door_%s_%02d" % (DCOLL[dist], cnt[dist])
        u["marker"] = nm
        props = {"role": u["role"], "label": u["label"], "display": u["name"], "front": u["kind"], "signs": ",".join(s["word"] for s in u.get("signs", [])),
                 "width": round(float(u.get("width", 3.0)), 2)}
        if u.get("venue"):
            props["venue"] = u["venue"]
        if u.get("vendor"):
            props["vendor"] = u["vendor"]
        if u.get("shop"):
            props["shop"] = u["shop"]
        if u.get("locked_text"):
            props["locked_text"] = u["locked_text"]
        p = flat(u["pos"])
        if not DRY:
            marker(coll(dist, "Markers"), nm, (p.x, p.y, 0.0), yaw_of(u["out"]), **props)
            if u["kind"] == "venue":
                ins = u["inside"]
                marker(coll(dist, "Markers"), "Venue_%s" % u["venue"], (ins.x, ins.y, 0.0), yaw_of(u["out"]), display=u["display"],
                       venue_kind=u["vkind"], door=nm, width=10.0, depth=18.0)
        rows.append({"marker": nm, "district": dist, "pos": [round(p.x, 2), round(p.y, 2)], "out": [round(u["out"].x, 3), round(u["out"].y, 3)],
                     "role": u["role"], "kind": u["kind"], "name": u["name"], "label": u["label"],
                     "signs": [{"word": s["word"], "pos": [round(s["pos"].x, 2), round(s["pos"].y, 2), round(s["pos"].z, 2)]} for s in u.get("signs", [])],
                     "venue": u.get("venue", ""), "vendor": u.get("vendor", "")})
    print("[o42_qol] roles:", Counter(r["role"] for r in rows), Counter(r["kind"] for r in rows))
    print("[o42_qol] storefronts:", [(u["name"], u.get("vendor"), round(u.get("moved", 0), 2)) for u in U if u["role"] == "storefront"])
    kiosks()
    for o in hidden:
        o.hide_viewport = False
    if DRY:
        return
    json.dump({"fronts": rows, "loose_signs": [{"word": s["word"], "district": s["district"], "pos": [round(x, 2) for x in s["pos"]]} for s in neon if "unit" not in s]},
              open(OUT_FRONTS, "w"), indent=1)
    SC["o42_qol"] = 1
    bpy.ops.wm.save_mainfile()


def kiosks():
    """A directory kiosk spot by each tram station's street lift: floor under it, clear round it, off the stairs."""
    n = 0
    for st in sorted((o for o in bpy.data.objects if o.name.startswith("Elevator_Tram_")), key=lambda o: o.name):
        base = st.matrix_world.translation
        f = flat(st.matrix_world.to_3x3() @ Vector((0, 1, 0))).normalized()
        best = None
        for r in (2.5, 3.0, 3.5, 4.5):
            for k in range(16):
                ang = k * math.tau / 16
                d = Vector((math.cos(ang), math.sin(ang), 0))
                q = Vector((base.x, base.y, 0.0)) + d * r
                hit = ray(q + Vector((0, 0, 2.0)), Vector((0, 0, -1)), 3.0)
                if not hit or hit[1].z < 0.9 or abs(hit[0].z) > 0.3 or "Stair" in hit[2].name:
                    continue
                clear = True
                for j in range(8):
                    e = Vector((math.cos(j * math.tau / 8), math.sin(j * math.tau / 8), 0))
                    for z in (0.4, 1.4):
                        h2 = ray(q + Vector((0, 0, z)), e, 1.3)
                        if h2:
                            clear = False
                if not clear:
                    continue
                up = ray(q + Vector((0, 0, 0.3)), Vector((0, 0, 1)), 3.2)
                if up:
                    continue
                score = r - 0.3 * d.dot(f)
                if best is None or score < best[0]:
                    best = (score, q, d)
        if best is None:
            print("[o42_qol] no kiosk spot by", st.name)
            continue
        n += 1
        tail = st.name.replace("Elevator_Tram_", "")
        if not DRY:
            marker(st.users_collection[0], "Kiosk_%s" % tail, best[1].to_tuple(), yaw_of(-best[2]), station=tail)
    print("[o42_qol] %d kiosks" % n)


if SC.get("o42_qol") and not DRY:
    raise SystemExit("[o42_qol] already applied: git checkout the .blend first")
main()
