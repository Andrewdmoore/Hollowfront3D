## Outpost-42 opened up (docs/OUTPOST42.md "Open city"): the QOL pass left 89 shop fronts shuttered, CLOSED, and the city
## felt dead. Here all but a few of them become real walk-in shops: the shutter and its CLOSED neon cleared, the
## building's ground floor carved into a small shop (the venues' way: the shell lifted to the first floor, a room
## under it) -- an open door, a counter, lit shelves of goods, a sign over the door (the neon word, or lit lettering),
## and a shopkeeper's marker behind the counter (NPC_Shopkeeper_<n>: tools/o42_people.py gives each a vendor table by
## the shop's kind, or a greeting and a line for the flavour shops). The Commerce Ring's own shops get branches
## round the city (outfitter, arms, provisions, supplies, general store); the rest are new businesses fit for a station
## city: noodle and street-food bars, cybernetics, a tailor, a pawn shop, hydroponic flowers, datachips, holo-ink
## tattoos, repairs, a pharmacy, a transit office ... Only KEEP_CLOSED stay shut, each with a reason on its door
## (BACK SOON, under renovation). No new lights: the shelves and strips glow.
## The Door_<n> markers are re-tagged (role storefront, display, shop, vendor); fronts.json is re-written.
## Runs once (scene["o42_open"]), after outpost42_lid.py; then re-export, rebake the nav (bake_o42_nav.gd), run
## tools/o42_people.py and the integrity / outpost42 / stairs verifies.
##   blender -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_open.py [-- --dry]
import bpy, bmesh, json, math, os, sys
from mathutils import Vector, Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
_q = open(os.path.join(HERE, "outpost42_qol.py"), encoding="utf-8").read()
exec(_q[:_q.index("\ndef main():")])                  # (the QOL pass's helpers: building_box, clear_ground_floor, ...)
DRY = "--dry" in sys.argv
KEEP_CLOSED = 0
MIN_W, MIN_D = 4.2, 3.6
WHY = {}

## business kind: (names, neon words (None: lit lettering), stock kind for tools/o42_people.py, shelf colours)
BUSINESS = {
    "noodles":  (["Noodle Bar", "Ramen 24/7", "Dumpling House"], ["noodles", "ramen", "dumplings"], "food", ("Strip_Amber", "Cloth_Red")),
    "street":   (["Skewer Stand", "Slurp Station"], ["noodlebar", "noodlebar"], "food", ("Strip_Amber", "Wood")),
    "bar":      (["Corner Bar", "Synth-Sake", "Void Lounge"], ["bar", "synthsake", "void"], "drink", ("Strip_Magenta", "Wood")),
    "cyber":    (["Chrome & Implants", "Cyberware Clinic"], ["implants", "cyberware"], "cyber", ("Strip_Cyan", "HullDark")),
    "pharmacy": (["Station Pharmacy", "Night Clinic"], ["clinic", "clinic"], "pharmacy", ("Strip_Cyan", "MedWhite")),
    "tailor":   (["Needle & Thread", "Orbit Outfitters"], [None, None], "tailor", ("Strip_Magenta", "Cloth_Blue")),
    "pawn":     (["Pawn & Loan", "Second Orbit Pawn"], ["pawn", "pawn"], "pawn", ("Strip_Amber", "HullMid")),
    "flowers":  (["Hydroponic Blooms", "Green Room"], [None, None], "flowers", ("Glow_Bio", "Grass")),
    "books":    (["Datachips & Books", "The Paper Archive"], ["pixel", None], "books", ("Strip_Cyan", "Wood")),
    "tattoo":   (["Holo-Ink Tattoo", "Ink & Chrome"], ["tattoo", "tattoo"], "tattoo", ("Strip_Magenta", "HullDark")),
    "repair":   (["Fix-It Repairs", "Patch & Weld"], ["repairs", "repairs"], "repair", ("Strip_Amber", "HullMid")),
    "tickets":  (["Transit & Tickets"], [None], "tickets", ("Strip_Cyan", "HullDark")),
    "credits":  (["Credit Exchange"], ["credits"], "flavor", ("Strip_Amber", "Gold")),
    "lucky":    (["Lucky Star Games"], ["lucky"], "flavor", ("Strip_Magenta", "Cloth_Red")),
    # the Commerce Ring's shops, branched out
    "armor":    (["Aegis Outfitters (branch)"], [None], "armor", ("Strip_Amber", "HullMid")),
    "weapons":  (["Kessler Arms Exchange (branch)"], ["kessler"], "weapons", ("Strip_Amber", "HullDark")),
    "provisions": (["Starlight Provisions (branch)"], [None], "consumables", ("Strip_Cyan", "Wood")),
    "supplies": (["Profession Supplies"], [None], "supplies", ("Strip_Amber", "HullMid")),
    "general":  (["General Store"], ["open"], "general", ("Strip_Amber", "Wood")),
}
## per district, the businesses its fronts take in turn
MIX = {
    "Commerce": ["cyber", "pawn", "noodles", "tattoo", "repair", "flowers", "books", "street", "lucky", "credits"],
    "Residential": ["noodles", "flowers", "pharmacy", "repair", "tailor", "provisions", "street", "general", "bar", "books"],
    "Civic": ["pharmacy", "books", "tickets", "tailor", "credits", "armor", "noodles", "provisions"],
    "Leisure": ["bar", "tattoo", "noodles", "lucky", "street", "cyber", "flowers"],
    "Boulevards": ["street", "bar", "tickets", "pawn", "repair", "weapons", "noodles", "supplies", "tattoo", "general"],
    "Ring": ["flowers", "noodles", "bar", "books", "tickets", "street", "pharmacy", "general"],
    "Academy": ["books", "repair", "cyber", "pharmacy", "supplies", "noodles", "tailor"],
}
SHUT_REASONS = [
    ("BACK SOON", "A handwritten card on the shutter: BACK SOON -- gone to the docks for stock."),
    ("RENOVATION", "Plastic sheeting behind the glass and a Kessler permit taped to the door: UNDER RENOVATION."),
    ("BACK SOON", "The shutter's down. A note says: closed for the cycle, family business, sorry."),
    ("RENOVATION", "Scaffolding inside, the counter half torn out. A sign: REOPENING SOON -- UNDER NEW MANAGEMENT."),
]


def district_of(ob):
    for c in ob.users_collection:
        for k in DCOLL:
            if c.name.startswith(DCOLL[k]) or c.name.startswith(k):
                return k
    return None


def shop_room(n, door, district, kind):
    """The shop behind Door marker `door`: (keeper marker name, name) or None if no building box fits."""
    xf = door.matrix_world
    pos = xf.translation.copy()
    out = xf.to_3x3() @ Vector((0, 1, 0))             # (a marker's +Y faces the street: Godot's -Z)
    out.z = 0.0
    out.normalize()
    o, a = frame(out)
    front_c = flat(pos)
    inside = Vector((front_c.x, front_c.y, 2.0)) - o * 1.5
    bb = building_box(district, inside)
    if bb is None:
        WHY[door.name] = "no box"
        return None
    ob, part, vs = bb
    x0, x1, y0, y1, h = footprint(vs, o, a, front_c)
    W, Dp = x1 - x0, y1 - y0
    if W < MIN_W or Dp < MIN_D or h < GF + 2.5:
        WHY[door.name] = "too small %.1f x %.1f h %.1f" % (W, Dp, h)
        return None
    names, words, stock, (strip, shelf_m) = BUSINESS[kind]
    k = n % len(names)
    name, word = names[k], words[k]
    if DRY:
        return ("NPC_Shopkeeper_O%d" % n, name, W, Dp)
    fc = front_c + a * ((x0 + x1) / 2) - o * y0
    clear_ground_floor(district, fc, o, a, (-W / 2, W / 2, 0.0, Dp, h), keep_ob=ob, keep=part)
    lift_box(ob, part, h)
    rot = Matrix(((a.x, -o.x, 0), (a.y, -o.y, 0), (0, 0, 1)))
    F = Matrix.Translation(Vector((fc.x, fc.y, 0.0))) @ rot.to_4x4()
    P = lambda x, y, z=0.0: F @ Vector((x, y, z))
    key = "Shop%d" % n
    shell = Part("O42Open_%s_Shell" % key)
    lit = Part("O42Open_%s_Lit_NoCol" % key)
    glass = Part("O42Open_%s_Glass" % key)
    room_walls(shell, glass, F, W, Dp, 2.2, 0.0, "HullWarm" if district in ("Residential", "Commerce", "Leisure") else "HullMid")

    def bx(part, x, y, z, sx, sy, sz, m):
        part.box(P(x, y, z).to_tuple(), (sx, sy, sz), m, yaw=math.atan2(a.y, a.x))
    bx(shell, 0.0, Dp / 2, 0.02, W - 0.1, Dp - 0.1, 0.04, "FloorDark")
    # the counter (with a gap at one end to get behind it), the shelves along the back wall, goods on them
    cy = min(Dp - 1.4, max(1.8, Dp * 0.55))
    cw = min(W - 1.6, 4.5)
    bx(shell, -0.4, cy, 0.5, cw, 0.6, 1.0, "Wood" if shelf_m != "MedWhite" else "MedWhite")
    bx(shell, -0.4, cy, 1.03, cw + 0.08, 0.68, 0.06, "HullDark")
    bx(lit, -0.4, cy - 0.31, 0.9, cw, 0.03, 0.06, strip)
    sw = W - 0.8
    for lv in range(3):
        z = 0.6 + lv * 0.7
        bx(shell, 0.0, Dp - 0.45, z, sw, 0.45, 0.05, shelf_m)
        bx(lit, 0.0, Dp - 0.24, z + 0.03, sw, 0.02, 0.03, strip)
        nb = max(3, int(sw / 0.55))
        for i in range(nb):
            gx = -sw / 2 + 0.3 + i * (sw - 0.6) / max(nb - 1, 1)
            gh = 0.18 + ((i * 7 + lv * 3 + n) % 4) * 0.06
            m = ["Cloth_Red", "Cloth_Blue", "Gold", "Bronze", "MedGreen", "White"][(i + lv + n) % 6]
            bx(shell, gx, Dp - 0.45, z + 0.03 + gh / 2, 0.32, 0.3, gh, m)
    # a display table by the door, a stool for the keeper
    bx(shell, W / 2 - 1.0, 1.4, 0.4, 1.0, 0.7, 0.8, shelf_m)
    for i in range(3):
        bx(shell, W / 2 - 1.3 + i * 0.3, 1.4, 0.88, 0.22, 0.22, 0.16, ["Gold", "Cloth_Red", "MedGreen"][(i + n) % 3])
    bx(lit, 0.0, Dp / 2, GF - 0.25, W - 1.0, 0.25, 0.05, "Lamp")              # a light panel on the ceiling (no lamp)
    # the sign over the door: the neon word (the name itself floats over the front in the game: O42Doors)
    if word:
        neon_quad(lit, fc + o * 0.3, o, min(4.0, W * 0.55), word, 3.8, flicker=n % 7 == 0)
    keeper = "NPC_Shopkeeper_O%d" % n
    q = P(-0.4, cy + 0.75)
    marker(coll(district, "Markers"), keeper, (q.x, q.y, 0.0), yaw_of(o), shop=stock, shop_name=name, business=kind)
    shell.finish(coll(district, "Arch"))
    lit.finish(coll(district, "Arch"), nocol=True)
    glass.finish(coll(district, "Arch"), glass=True)
    return keeper, name, W, Dp


## a spoke front's old neon word -> the business it becomes
SIGN_KIND = {"credits": "credits", "pawn": "pawn", "noodles": "noodles", "ramen": "noodles", "dumplings": "noodles", "noodlebar": "street",
             "tattoo": "tattoo", "cyberware": "cyber", "implants": "cyber", "repairs": "repair", "clinic": "pharmacy", "lucky": "lucky",
             "bar": "bar", "synthsake": "bar", "void": "bar", "drinks": "bar", "zerog": "bar", "pixel": "books"}


MIN_BAY = 0.42                                    # (a spoke bay shallower than this stays shut)


def String_first(signs):
    """A front's first neon word ("credits,cyberware" -> "credits")."""
    return str(signs).split(",")[0].strip()


def bay_depth(door, out, side, w):
    """How far the spoke bay's back wall is behind the door marker (three rays across it), or None if it isn't a clean
    bay (a stair ramp, something else in the way)."""
    dg = bpy.context.evaluated_depsgraph_get()
    base = door.matrix_world.translation + Vector((0, 0, 1.6)) + out * 0.6
    ds = []
    for f in (0.0, 0.35, -0.35):
        org = base + side * w * f
        for k in range(8):
            h = bpy.context.scene.ray_cast(dg, org, -out, distance=12.0)
            if not h[0]:
                return None
            if "NoCol" in h[4].name or "Glass" in h[4].name:
                org = h[1] - out * 0.02
                continue
            if "Stair" in h[4].name:
                return None
            ds.append((h[1] - (base + side * w * f)).length - 0.6)
            break
    return min(ds) if len(ds) == 3 else None


def clear_front(district, c, o, a, w):
    """The shutter, its rails and housing and the CLOSED neon in front of a spoke bay (the QOL pass's parts)."""
    n = 0
    for ob in list(bpy.data.objects):
        if ob.type != "MESH" or not ob.name.startswith("O42QOL_%s_" % DCOLL[district]) or not any(k in ob.name for k in ("Shutters", "Neon")):
            continue
        mw = ob.matrix_world
        drop = []
        for part in components_of(ob):
            vs = [mw @ ob.data.vertices[i].co for i in part]
            if all(abs((flat(v) - c).dot(a)) < w / 2 + 0.6 and -2.5 < (flat(v) - c).dot(o) < 2.5 for v in vs):
                drop.extend(part)
        if drop:
            delete_verts(ob, drop)
            n += 1
    return n


def stall_front(n, door, district, kind):
    """A spoke bay opened as a counter-service shop: the shutter gone, lit shelves of goods along the bay's back wall,
    the keeper in the bay, a lit counter across its mouth you walk up to, the neon word over it."""
    xf = door.matrix_world
    out = xf.to_3x3() @ Vector((0, 1, 0))
    out.z = 0.0
    out.normalize()
    o, a = frame(out)
    w = float(door.get("width", 11.0))
    d = bay_depth(door, out, a, w)
    if d is None or d < MIN_BAY:
        WHY[door.name] = "no clean bay (%s)" % (None if d is None else round(d, 2))
        return None
    names, words, stock, (strip, shelf_m) = BUSINESS[kind]
    name = names[n % len(names)]
    word = String_first(door.get("signs", "")) or words[n % len(words)]
    if DRY:
        return ("NPC_Shopkeeper_O%d" % n, name, w, d)
    c = flat(xf.translation)
    clear_front(district, c, o, a, w)
    rot = Matrix(((a.x, -o.x, 0), (a.y, -o.y, 0), (0, 0, 1)))
    F = Matrix.Translation(Vector((c.x, c.y, xf.translation.z))) @ rot.to_4x4()       # (y inward, from the marker)
    P = lambda x, y, z=0.0: F @ Vector((x, y, z))
    key = "Stall%d" % n
    shell = Part("O42Open_%s_Shell" % key)
    lit = Part("O42Open_%s_Lit_NoCol" % key)

    def bx(part, x, y, z, sx, sy, sz, m):
        part.box(P(x, y, z).to_tuple(), (sx, sy, sz), m, yaw=math.atan2(a.y, a.x))
    sw = min(w - 1.5, 7.0)
    wall = d                                      # (the back wall, this far in)
    for lv in range(3):                           # shelves against the back wall, goods on them
        z = 0.6 + lv * 0.65
        bx(shell, 0.0, wall - 0.18, z, sw, 0.32, 0.05, shelf_m)
        bx(lit, 0.0, wall - 0.34, z + 0.03, sw, 0.02, 0.03, strip)
        nb = max(4, int(sw / 0.5))
        for i in range(nb):
            gx = -sw / 2 + 0.25 + i * (sw - 0.5) / max(nb - 1, 1)
            gh = 0.16 + ((i * 5 + lv * 3 + n) % 4) * 0.05
            m = ["Cloth_Red", "Cloth_Blue", "Gold", "Bronze", "MedGreen", "White"][(i + lv + n) % 6]
            bx(shell, gx, wall - 0.18, z + 0.03 + gh / 2, 0.28, 0.26, gh, m)
    cy = wall - 1.25                              # the counter: across the bay's mouth (on the boulevard's edge if shallow)
    cw = min(w - 3.0, 4.6)
    bx(shell, 0.0, cy, 0.5, cw, 0.55, 1.0, "Wood" if shelf_m != "MedWhite" else "MedWhite")
    bx(shell, 0.0, cy, 1.03, cw + 0.08, 0.63, 0.06, "HullDark")
    bx(lit, 0.0, cy - 0.29, 0.9, cw, 0.03, 0.06, strip)
    for s_ in (-1, 1):                            # display crates at its ends
        bx(shell, s_ * (cw / 2 + 0.55), cy + 0.1, 0.35, 0.7, 0.6, 0.7, shelf_m)
        bx(shell, s_ * (cw / 2 + 0.55), cy + 0.1, 0.78, 0.5, 0.4, 0.16, ["Gold", "Cloth_Red", "MedGreen"][(n + s_) % 3])
    bx(lit, 0.0, wall - 0.5, 3.6, sw, 0.6, 0.05, "Lamp")      # a light panel over the bay (no lamp)
    if word:
        neon_quad(lit, c - o * (wall - 0.05), o, 2.6, word, 3.4, flicker=n % 7 == 0)
    keeper = "NPC_Shopkeeper_O%d" % n
    q = P(0.0, (cy + 0.3 + wall - 0.36) / 2)
    marker(coll(district, "Markers"), keeper, (q.x, q.y, xf.translation.z), yaw_of(o), shop=stock, shop_name=name, business=kind)
    shell.finish(coll(district, "Arch"))
    lit.finish(coll(district, "Arch"), nocol=True)
    return keeper, name, w, d


def main():
    if SC.get("o42_open") and not DRY:
        print("[o42_open] already applied (scene['o42_open'])")
        return
    doors = sorted([o for o in bpy.data.objects if o.type == "EMPTY" and o.name.startswith("Door_")
                    and o.get("role") == "closed" and o.get("label") == "CLOSED"], key=lambda o: o.name)
    print("[o42_open] %d closed shop fronts" % len(doors))
    turn = {}
    opened, failed = [], []
    # every KEEP_CLOSED-th... spread the shut ones evenly over the list
    step = max(1, len(doors) // max(KEEP_CLOSED, 1))
    keep = set(d.name for i, d in enumerate(doors) if KEEP_CLOSED and i % step == step // 2 and i // step < KEEP_CLOSED)
    for i, d in enumerate(doors):
        district = district_of(d)
        if d.name in keep or district not in MIX:
            continue
        mix = MIX[district]
        kind = mix[turn.get(district, 0) % len(mix)]
        if d.get("front") == "spoke":
            kind = SIGN_KIND.get(String_first(d.get("signs", "")), kind)
            res = stall_front(i, d, district, kind)
        else:
            res = shop_room(i, d, district, kind)
        if res is None:
            failed.append(d.name)
            continue
        turn[district] = turn.get(district, 0) + 1
        keeper, name, W, Dp = res
        opened.append((d.name, district, kind, name, round(W, 1), round(Dp, 1)))
        if not DRY:
            d["role"] = "storefront"
            d["label"] = "OPEN"
            d["display"] = name
            d["shop"] = BUSINESS[kind][2]
            d["vendor"] = keeper
            if "locked_text" in d:
                del d["locked_text"]
    # the ones left shut: a reason on the door
    shut = [d for d in doors if d.name not in [o[0] for o in opened]]
    for j, d in enumerate(shut):
        lab, why = SHUT_REASONS[j % len(SHUT_REASONS)]
        if not DRY:
            d["label"] = lab
            d["locked_text"] = why
    print("[o42_open] opened %d, still shut %d (%d had no building to carve)" % (len(opened), len(shut), len(failed)))
    for d in doors:
        if d.name in WHY or district_of(d) not in MIX:
            print("[o42_open]   shut %-28s %-12s %s %s" % (d.name, district_of(d), WHY.get(d.name, "no MIX"), [c.name for c in d.users_collection]))
    for o in opened:
        print("[o42_open]   %-28s %-12s %-10s %-30s %s x %s m" % o)
    if not DRY:
        SC["o42_open"] = True
        bpy.ops.wm.save_mainfile()
        print("[o42_open] saved")


main()
