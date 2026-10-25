## Ashen Reaches: the four enterable buildings, the paths to them, the secret canyon cave, the hidden secrets (echo logs,
## caches, Kassius' verses), the easter eggs, a Discovery_<Name> empty at every named location, and Kessler Deepworks'
## traces (docs/HOLLOWFRONT_ASHEN_REACHES_STORY.md): faded grey-and-amber chevron logos on the old machinery, company
## posters in the Workers' Block and the Clinic, the drone-core stash in the pump's hidden room (Lore_KesslerStash) and the
## Relay Station's faintly lit screen (Lore_KesslerScreen: the handshake loop, Lore_KesslerHandshake: read it).
## Blender XY metres, station at the origin (where each building stands: zone_layout.py). Runs after zone_pois.py (tools/blender/README.md):
## the buildings stand on their own sand pads and floors, so the marker lift there doesn't touch these markers.
##   (1) Ashwright Workers' Block (far north-east, up the track from Waystation Four): two-story worker housing, a looter hideout -- common
##       room, two bunk rooms, a stairwell, stolen loot upstairs, Vex's office; a cracked wall hides a closet (cache),
##       a crate stack climbs to the roof (cache). POI_WorkersBlock, LooterSpawn_WB_n, BossSpawn_Vex
##   (2) Pump Station 3 (south-west of Breaker's Yard, on an embankment over a dry reservoir): pump hall with catwalks over a flooded pit
##       of dark still water, a ramp down to the basement, rusted machinery, a rusted maintenance door left ajar into a
##       hidden room. POI_PumpStation, LooterSpawn_PS_n, Secret_PumpRoom
##   (3) Old Relay Station (west, in the dunes): a dead comms bunker half buried in a dune (walk up the drift onto its
##       roof), consoles, cable runs, a dead lattice antenna mast outside. POI_RelayStation
##   (4) The Quarantine Clinic (far south-east, down the track from Waystation Four): a sealed medical post from the old mining disaster --
##       decontamination airlock, triage ward, sealed isolation doors, warning signs, a quarantine fence. POI_QuarantineClinic
## Every doorway is 2.2 m wide and 2.6 m tall, ceilings 3.4 m, stairs are 2.6 m wide ramps under 30 degrees, so the
## 1.8 m player and the navmesh (agent radius 0.75 m) get through. Walls are separate boxes that overlap a few mm,
## never share faces (outpost_import.gd: shared faces weld into fragments).
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_lib.py").read())
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_layout.py").read())
rng = np.random.default_rng(1717)
MK = "Zone_Markers"
RC = "Zone_Roads"
DOOR_W, DOOR_H = 2.2, 2.6


# ======================================================================= start clean (re-runnable: renamed or dropped pieces don't linger)
OWN_COLLS = ("POI_WorkersBlock", "POI_PumpStation", "POI_RelayStation", "POI_QuarantineClinic", "POI_CanyonCave", "Zone_Secrets",
             "Zone_Buildings_Lights", "Zone_Kessler", "Zone_AshjawLair")
OWN_MARKERS = ("POI_WorkersBlock", "POI_PumpStation", "POI_RelayStation", "POI_QuarantineClinic", "LooterSpawn_", "BossSpawn_",
               "Secret_", "RareSpawn_", "EchoLog_", "Cache_", "KassiusVerse_", "Discovery_", "Easter_", "Lore_")
for c in OWN_COLLS:
    if c in bpy.data.collections:
        for o in list(bpy.data.collections[c].objects):
            remove(o.name)
if MK in bpy.data.collections:
    for o in list(bpy.data.collections[MK].objects):
        if o.name.startswith(OWN_MARKERS):
            remove(o.name)
for nm in ("Hauler_PeeledDeckPlate", "Path_WorkersBlock_NoCol", "Path_PumpStation_NoCol", "Path_RelayStation_NoCol", "Path_QuarantineClinic_NoCol"):
    remove(nm)


# ======================================================================= helpers
def facing_yaw(x, y, tx, ty):
    """The yaw that turns a building's front (local -Y) towards (tx, ty)."""
    return math.atan2(ty - y, tx - x) + math.pi / 2


def wx(x0, x1, y, z0, z1, t=0.3, gaps=()):
    """Boxes of a wall along local x (x0..x1, centred on y, t thick) with openings [(a, b, bottom, top)] (doorways,
    windows; they may overlap in x, a window over a door): the wall is cut at every opening edge and each strip keeps
    what no opening covers. Neighbouring strips overlap by 1 cm and every other one is 2 mm thinner, so no two boxes
    share a face (outpost_import.gd welds shared faces into fragments) and their faces never z-fight."""
    edges = sorted({x0, x1} | {min(max(e, x0), x1) for g in gaps for e in g[:2]})
    strips = [(a_, b_) for a_, b_ in zip(edges[:-1], edges[1:]) if b_ - a_ > 1e-4]
    out = []
    for k, (a_, b_) in enumerate(strips):
        solid = [(z0, z1)]
        for ga, gb, zb, zt in gaps:
            if ga <= a_ + 1e-6 and gb >= b_ - 1e-6:
                solid = [piece for s0, s1 in solid for piece in ((s0, min(s1, zb)), (max(s0, zt), s1)) if piece[1] - piece[0] > 0.005]
        inset = 0.002 if k % 2 else 0.0
        ea = a_ - (0.01 if k > 0 else 0.0)
        eb = b_ + (0.01 if k < len(strips) - 1 else 0.0)
        for s0, s1 in solid:
            out.append(box(ea, eb, y - t / 2 + inset, y + t / 2 - inset, s0, s1))
    return out


def wy(y0, y1, x, z0, z1, t=0.3, gaps=()):
    """wx() along local y, centred on x."""
    return [xform(p, Matrix(((0, 1, 0, 0), (1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))) for p in wx(y0, y1, x, z0, z1, t, gaps)]


def wedge_y(x0, x1, y0, y1, zb, ztop0, ztop1):
    """A ramp along local y: flat bottom at zb, top rising from ztop0 (at y0) to ztop1 (at y1)."""
    v = [(x0, y0, zb), (x1, y0, zb), (x1, y1, zb), (x0, y1, zb), (x0, y0, ztop0), (x1, y0, ztop0), (x1, y1, ztop1), (x0, y1, ztop1)]
    f = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return v, f


def text_part(s, size, extrude=0.006):
    """A text mesh (Blender's built-in font) in the XY plane, centred, reading along +x, facing +z."""
    cu = bpy.data.curves.new("TmpText", "FONT")
    cu.body = s
    cu.size = size
    cu.extrude = extrude
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    tmp = bpy.data.objects.new("TmpText", cu)
    bpy.context.scene.collection.objects.link(tmp)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
    v = [tuple(x.co) for x in me.vertices]
    f = [tuple(p.vertices) for p in me.polygons]
    bpy.data.objects.remove(tmp)
    bpy.data.curves.remove(cu)
    bpy.data.meshes.remove(me)
    return v, f


def decal(s, size, at, facing, tilt=0.0):
    """Text standing on a wall: centred at `at` (local), its face towards `facing` (radians, local; -pi/2 = -Y)."""
    p = rotx(text_part(s, size), math.pi / 2)              # now facing -Y
    if tilt:
        p = roty(p, tilt)
    p = rotz(p, facing + math.pi / 2)
    return xform(p, Matrix.Translation(at))


def drop(x, y, z_from=400.0, skip=("NoCol", "Light")):
    """The first solid surface straight down from (x, y, z_from): roofs, floors, decks, terrain."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    org = Vector((x, y, z_from))
    for _ in range(40):
        ok, loc, _n, _i, hit, _m = bpy.context.scene.ray_cast(dg, org, Vector((0, 0, -1)))
        if not ok:
            return ground(x, y)
        if not any(k in hit.name for k in skip) and not hit.name.startswith("Zone_Boundary"):
            return loc.z
        org = loc + Vector((0, 0, -0.01))
    return ground(x, y)


def mark(name, frame, at, yaw=0.0, size=1.0, kind="ARROWS"):
    return empty(name, frame, at, yaw, MK, kind, size)


def wmark(name, x, y, z, yaw=0.0, size=1.0, kind="ARROWS"):
    return empty(name, WORLD, (x, y, z), yaw, MK, kind, size)


SECRETS = []          # (marker name, world position) of every secret, for the summary


def datapad(n, frame, at, yaw=0.0, coll="Zone_Secrets"):
    """EchoLog_<n>: a dropped datapad (a faint screen glow is the only tell) and its marker."""
    nm = f"EchoLog_{n}"
    obj(nm + "_Datapad_NoCol", [box(-0.13, 0.13, -0.09, 0.09, 0.0, 0.025)], "dark_metal", coll, frame, at, yaw, rusty=True)
    obj(nm + "_Datapad_Screen_NoCol", [box(-0.1, 0.1, -0.065, 0.065, 0.025, 0.03)], "screen", coll, frame, at, yaw)
    m = mark(nm, frame, at, yaw, 0.4, "SPHERE")
    SECRETS.append((nm, tuple(m.location)))


def cache(n, frame, at, yaw=0.0, coll="Zone_Secrets"):
    """Cache_<n>: a battered lockbox and its marker."""
    nm = f"Cache_{n}"
    obj(nm + "_Box", [box(-0.45, 0.45, -0.3, 0.3, 0.0, 0.45)], "olive", coll, frame, at, yaw, rusty=True)
    obj(nm + "_Lid_Trim", [box(-0.47, 0.47, -0.32, 0.32, 0.45, 0.52), box(-0.08, 0.08, -0.34, -0.3, 0.2, 0.4)], "dark_metal", coll, frame, at, yaw)
    m = mark(nm, frame, at, yaw, 0.6, "CUBE")
    SECRETS.append((nm, tuple(m.location)))


def verse(n, frame, at, yaw=0.0, coll="Zone_Secrets"):
    """KassiusVerse_<n>: a scratched tin plate wired to whatever is there, a few lines of his verse."""
    nm = f"KassiusVerse_{n}"
    obj(nm + "_Plate_NoCol", [box(-0.25, 0.25, -0.012, 0.012, 0.0, 0.32)], "rust", coll, frame, at, yaw)
    obj(nm + "_Scratches_NoCol", [xform(text_part("~ K ~", 0.09, 0.002), Matrix.Translation((0, 0, 0.22)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
                                  ] + [box(-0.18 + 0.02 * k, -0.18 + 0.02 * k + 0.32, -0.016, -0.012, 0.05 + 0.03 * k, 0.06 + 0.03 * k) for k in range(4)],
        "sand_light", coll, frame, at, yaw)
    m = mark(nm, frame, at, yaw, 0.5, "PLAIN_AXES")
    SECRETS.append((nm, tuple(m.location)))


KC = "Zone_Kessler"
KESSLER = []          # names of the Kessler logos / posters, for the summary


def _chevrons(size, depth):
    """The Kessler mark: two stacked chevrons in the XZ plane, facing -Y (y from -depth to 0), `size` m across."""
    out = []
    L, t = size * 0.62, size * 0.15
    for zc in (-0.16 * size, 0.12 * size):
        for sgn in (-1, 1):
            bar = roty(box(-L / 2, L / 2, -depth, 0.0, -t / 2, t / 2), sgn * math.radians(38))
            out.append(xform(bar, Matrix.Translation((sgn * L * 0.39, 0.0, zc))))
    return out


def kessler_logo(nm, frame, at, yaw, size=0.6):
    """A faded Kessler Deepworks logo: amber chevrons on a grey plate, centred at `at`, its face along local -Y turned
    by `yaw` (decals: never collide)."""
    obj(nm + "_Plate_NoCol", [box(-size / 2, size / 2, 0.0, 0.012, -size / 2, size / 2)], "ash_grey", KC, frame, at, yaw, rusty=True)
    obj(nm + "_Chevron_NoCol", _chevrons(size * 0.8, 0.008), "hazard", KC, frame, at, yaw)
    KESSLER.append(nm)


def kessler_poster(nm, frame, at, facing, lines):
    """A company poster on a wall: centred at `at` (local), its face towards `facing` (as decal()), the mark, the name
    and `lines` of company copy."""
    yaw = facing + math.pi / 2
    obj(nm + "_Paper_NoCol", [box(-0.38, 0.38, 0.0, 0.01, -0.52, 0.52)], "sand_light", KC, frame, at, yaw)
    obj(nm + "_Chevron_NoCol", [xform(c, Matrix.Translation((0.0, 0.0, 0.24))) for c in _chevrons(0.34, 0.006)], "hazard", KC, frame, at, yaw)
    words = [decal("KESSLER DEEPWORKS", 0.07, (0.0, -0.004, -0.06), -math.pi / 2)]
    words += [decal(line, 0.042, (0.0, -0.004, -0.19 - 0.075 * i), -math.pi / 2) for i, line in enumerate(lines)]
    obj(nm + "_Text_NoCol", words, "dark_metal", KC, frame, at, yaw)
    KESSLER.append(nm)


def kessler_stamp_on(nm, target, height=0.6, dist=12.0, size=0.9):
    """kessler_stamp() aimed at the middle of `target`'s bounding box, `height` of the way up it (for machinery that moves
    with its site: zone_layout.py)."""
    bpy.context.view_layer.update()
    ob = bpy.data.objects[target]
    pts = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    kessler_stamp(nm, target, ((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + (hi.z - lo.z) * height), dist, size)


def kessler_stamp(nm, target, centre, dist=12.0, size=0.9):
    """A logo stamped on old machinery: a horizontal ray towards `centre` (world) from each side in turn, the first one
    that hits `target` gets the logo on that face. Stops the build if none does."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    c = Vector(centre)
    for ang in (-math.pi / 2, 0.0, math.pi / 2, math.pi, -math.pi / 4, math.pi / 4, 3 * math.pi / 4, -3 * math.pi / 4):
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        ok, loc, n, _i, hit, _m = bpy.context.scene.ray_cast(dg, c - d * dist, d)
        if ok and hit.name == target and abs(n.z) < 0.6:
            n = Vector((n.x, n.y, 0.0)).normalized()
            kessler_logo(nm, WORLD, tuple(loc + n * 0.02), math.atan2(n.y, n.x) + math.pi / 2, size)
            return
    raise AssertionError("Kessler stamp %s: no side of %s reached from %s" % (nm, target, tuple(c)))


def sand_mesh(nm, coll, verts, faces):
    """A sand surface like zone_lib.sand_pad's (desert sand material, vertex colour, ripple UVs); trimesh collision in
    game (Terrain_ prefix)."""
    remove(nm)
    me = bpy.data.meshes.new(nm)
    me.from_pydata(verts, [], faces)
    me.validate()
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    me.materials.append(local_mat("M_Desert_Sand"))
    F = len(me.polygons)
    rng_ = np.random.default_rng(len(nm))
    SAND = np.array((0.76, 0.69, 0.57))
    lin = np.where(SAND <= 0.04045, SAND / 12.92, ((SAND + 0.055) / 1.055) ** 2.4)
    nor = np.zeros(F * 3); me.polygons.foreach_get("normal", nor); nor = nor.reshape(-1, 3)
    shade = (0.93 + 0.1 * nor[:, 2:3]) * (0.97 + 0.06 * rng_.random((F, 1)))
    lt = np.zeros(F, dtype=int); me.polygons.foreach_get("loop_total", lt)
    lc = np.repeat(np.tile(lin, (F, 1)) * shade, lt, axis=0)
    attr = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    attr.data.foreach_set("color", np.concatenate([lc, np.ones((len(lc), 1))], -1).astype(np.float32).ravel())
    me.attributes.default_color_name = "Col"
    uvl = me.uv_layers.new(name="UVMap")
    li = np.zeros(len(me.loops), dtype=int); me.loops.foreach_get("vertex_index", li)
    V = np.array([v.co[:] for v in me.vertices])
    wd = np.array((math.cos(math.radians(20)), math.sin(math.radians(20))))
    wp = np.array((-wd[1], wd[0]))
    uv = np.stack([V[li, :2] @ wd / 6.0, V[li, :2] @ wp / 6.0], -1)
    uvl.data.foreach_set("uv", uv.astype(np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.zeros(F, dtype=bool))
    ob = bpy.data.objects.new(nm, me)
    collection(coll).objects.link(ob)
    return ob


def cut_pad(name, frame, hw, hh):
    """Removes a sand pad's faces over a building footprint (local half-sizes): the building's own floors and walls
    stand there, so the pad's top can't show inside (or float over a basement)."""
    ob = bpy.data.objects.get("Terrain_Pad_" + name)
    if ob is None:
        return
    bm = bmesh.new(); bm.from_mesh(ob.data)
    c, s = math.cos(frame.yaw), math.sin(frame.yaw)
    dead = []
    for f in bm.faces:
        p = f.calc_center_median()
        u = c * (p.x - frame.o.x) + s * (p.y - frame.o.y)
        v = -s * (p.x - frame.o.x) + c * (p.y - frame.o.y)
        if abs(u) < hw and abs(v) < hh:
            dead.append(f)
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    bm.to_mesh(ob.data); bm.free()


def base_depth(frame, hw, hh):
    """Local z (below the floor) that walls must reach so the void between the building's floor and the terrain under
    its pad is sealed (no navmesh pockets under the floor): the lowest terrain under the footprint, 0.4 m deeper."""
    lo = min(ground(*frame.at(u, v)[:2]) for u in np.linspace(-hw, hw, 9) for v in np.linspace(-hh, hh, 7))
    return min(-0.6, lo - frame.o.z - 0.4)


def plinth(name, frame, coll, hw, hh, depth, out=0.9, top=-0.1):
    """A concrete curb round a building's base (outer half-sizes hw, hh): it covers the strip between the walls and the
    sand pad's cut edge, so there is no slot to fall into beside the walls or in front of a door."""
    depth = max(depth, -1.2)                  # (a curb, not a foundation: the walls seal the void below; the Pump Station's
                                              # hidden room runs under its west curb)
    parts = [box(-hw - out, hw + out, -hh - out, -hh + 0.05, depth, top), box(-hw - out, hw + out, hh - 0.05, hh + out, depth, top),
             box(-hw - out, -hw + 0.05, -hh + 0.04, hh - 0.04, depth, top), box(hw - 0.05, hw + out, -hh + 0.04, hh - 0.04, depth, top)]
    obj(name, parts, "concrete", coll, frame, rusty=True, dark_variant=True)


def bunk(x, y, yaw=0.0):
    """A two-tier bunk (frame + mattresses) at local (x, y)."""
    parts = []
    for z in (0.35, 1.45):
        parts.append(box(-0.95, 0.95, -0.42, 0.42, z, z + 0.08))
    for px in (-0.95, 0.9):
        for py in (-0.42, 0.37):
            parts.append(box(px, px + 0.05, py, py + 0.05, 0.0, 1.9))
    return [xform(rotz(p, yaw), Matrix.Translation((x, y, 0))) for p in parts]


def mattress(x, y, yaw=0.0):
    return [xform(rotz(box(-0.9, 0.9, -0.38, 0.38, z + 0.08, z + 0.22), yaw), Matrix.Translation((x, y, 0))) for z in (0.35, 1.45)]


def loot_pile(cx, cy, n, spread, seed):
    """Stolen loot: crates, sacks and barrels in a heap (parts per tone)."""
    r = np.random.default_rng(seed)
    crates, sacks, barrels = [], [], []
    for k in range(n):
        x, y = cx + r.uniform(-spread, spread), cy + r.uniform(-spread, spread)
        kind = r.integers(0, 3)
        if kind == 0:
            s = r.uniform(0.5, 0.9)
            z = 0.0 if r.random() < 0.6 else s
            crates.append(rotz(cbox(x, y, z + s / 2, s, s * r.uniform(0.7, 1.0), s), r.uniform(-0.4, 0.4), (x, y, 0)))
        elif kind == 1:
            sacks.append(lathe([(0.0, 0.0), (0.3, 0.05), (0.32, 0.35), (0.15, 0.55), (0.0, 0.58)], 7))
            sacks[-1] = xform(sacks[-1], Matrix.Translation((x, y, 0)))
        else:
            barrels.append(cylz(x, y, 0.0, 0.9, 0.3, 10))
    return crates, sacks, barrels


def lamp(name, frame, at, energy, color=(1.0, 0.7, 0.45)):
    """A dim interior lamp: Light_<Place>_Interior_<What> (the import tags "Interior" lights as interior, so the
    day / night controller leaves them on around the clock -- no daylight gets in)."""
    t = name.split("_")
    if "Interior" not in t:
        t.insert(2, "Interior")
    light("_".join(t), frame, at, energy, color, coll="Zone_Buildings_Lights", radius=0.15)


# ======================================================================= (1) Ashwright Workers' Block
CB = "POI_WorkersBlock"
BX, BY = WORKERS_BLOCK
B_YAW = facing_yaw(BX, BY, *WORKERS_BLOCK_FACING)
btop = sand_pad("WorkersBlock", BX, BY, 13.5, 10.5, B_YAW, CB)
BF = Frame((BX, BY, btop + 0.15), B_YAW)
cut_pad("WorkersBlock", BF, 9.2, 6.2)
H1, H2, ROOF = 3.35, 3.6, 7.25            # upper slab underside / top, roof top
XW, YW = 9.0, 6.0                         # wall centre lines
IN, YIN = 8.86, 5.86                      # inner extents along x / y (0.14 inside the 0.3 walls + 1 cm overlap)
win_lo = [1.0, 2.2]
win_hi = [4.6, 5.8]
BD = base_depth(BF, 9.2, 6.2)
plinth("WorkersBlock_Plinth", BF, CB, 9.15, 6.15, BD)
walls = []
walls += wx(-XW - 0.15, XW + 0.15, -YW, BD, 8.0, gaps=[(-6.1, -3.9, 0.0, DOOR_H), (1.0, 3.0, *win_lo), (5.0, 7.0, *win_lo),
                                                         (-7.0, -5.0, *win_hi), (-1.5, 0.5, *win_hi), (3.0, 5.0, *win_hi), (6.2, 8.0, *win_hi)])
walls += wx(-XW - 0.15, XW + 0.15, YW, BD, 8.0, gaps=[(2.5, 4.5, *win_lo), (6.0, 8.0, *win_lo), (-4.0, -2.0, *win_hi),
                                                      (3.0, 5.0, *win_hi), (-1.0, 2.0, ROOF, 8.0)])       # parapet gap: the climb arrives here
walls += wy(-YW + 0.14, YW - 0.14, -XW, BD, 8.0, gaps=[(-4.0, -2.0, *win_hi)])
walls += wy(-YW + 0.14, YW - 0.14, XW, BD, 8.0, gaps=[(-4.5, -2.5, *win_lo), (2.0, 4.0, *win_lo), (-1.0, 1.0, *win_hi)])
obj("WorkersBlock_Walls", walls, "concrete", CB, BF, rusty=True)
# interior walls: common room | bunk rooms (x = 0), bunk room A | B (y = 0), the closet in B's corner, upstairs office (x = 2.2)
inner = wy(-YIN, YIN, 0.0, -0.02, H1 + 0.02, 0.2, gaps=[(-4.8, -2.6, 0.0, DOOR_H)])
inner += wx(0.09, IN, 0.0, -0.02, H1 + 0.02, 0.2, gaps=[(1.0, 3.2, 0.0, DOOR_H)])
inner += wy(3.4, YIN, 6.5, -0.02, H1 + 0.02, 0.2)
inner += wx(6.6, IN, 3.4, -0.02, H1 + 0.02, 0.2, gaps=[(6.85, 8.6, 0.0, H1 + 0.02)])
inner += wy(-YIN, YIN, 2.2, H2 - 0.02, ROOF - 0.24, 0.2, gaps=[(-1.1, 1.1, H2, H2 + DOOR_H)])
obj("WorkersBlock_InnerWalls", inner, "ash_grey", CB, BF, rusty=True)
# the cracked wall panel in front of the closet: breakable in game (scripts/world/breakable_wall.gd)
obj("WorkersBlock_CrackedWall_Breakable", [box(6.84, 8.61, 3.31, 3.49, -0.01, H1)], "ash_grey_dark", CB, BF, rusty=True)
obj("WorkersBlock_CrackedWall_Cracks_NoCol", [seg((7.2, 3.29, 0.3), (7.6, 3.29, 1.4), 0.025, 4), seg((7.6, 3.29, 1.4), (7.4, 3.29, 2.4), 0.025, 4),
                                               seg((7.6, 3.29, 1.4), (8.2, 3.29, 1.9), 0.02, 4), seg((7.4, 3.29, 2.4), (7.9, 3.29, 3.1), 0.02, 4)],
    "ash_grey_dark", CB, BF, dark_variant=True)
# floors: the ground slab, the upper floor round the stairwell, the roof; the stair ramp
floors = [box(-XW - 0.3, XW + 0.3, -YW - 0.3, YW + 0.3, -0.55, 0.0)]
SW = -5.6                                  # the stairwell's east edge (a 3.26 m wide ramp along the west wall)
floors += [box(SW - 0.01, IN, -5.86, 5.86, H1, H2)]
floors += [box(-IN, SW + 0.01, -5.86, -3.0, H1, H2), box(-IN, SW + 0.01, 3.59, 5.86, H1, H2)]     # (open over the ramp)
floors += [box(-IN, IN, -YIN, YIN, ROOF - 0.25, ROOF)]
obj("WorkersBlock_Floors", floors, "floor_metal", CB, BF, rusty=True)
obj("WorkersBlock_StairRamp", [wedge_y(-IN, SW, -3.6, 3.61, -0.01, 0.0, H2)], "dark_metal", CB, BF, rusty=True)
obj("WorkersBlock_StairRail", [box(SW + 0.02, SW + 0.1, -3.0, 3.0, H2, H2 + 1.0)], "dark_metal", CB, BF)
# common room: tables, benches, a battered couch, an oil-drum fire; graffiti
cr = [box(-5.0, -2.6, -1.0, 0.2, 0.72, 0.8), box(-4.9, -4.8, -0.9, 0.1, 0.0, 0.72), box(-2.8, -2.7, -0.9, 0.1, 0.0, 0.72),
      box(-5.0, -2.6, -2.0, -1.6, 0.0, 0.45), box(-5.0, -2.6, 0.6, 1.0, 0.0, 0.45), box(-4.0, -1.4, 3.6, 4.4, 0.72, 0.8),
      box(-3.9, -3.8, 3.7, 4.3, 0.0, 0.72), box(-1.6, -1.5, 3.7, 4.3, 0.0, 0.72)]
obj("WorkersBlock_CommonRoom_Tables", cr, "wood", CB, BF, rusty=True)
obj("WorkersBlock_CommonRoom_Couch", [box(-1.9, -0.25, -5.6, -4.8, 0.0, 0.5), box(-1.9, -0.25, -5.85, -5.5, 0.0, 1.0)], "olive", CB, BF, rusty=True)
obj("WorkersBlock_CommonRoom_FireDrum", [cylz(-3.8, -3.0, 0.0, 0.9, 0.32, 10)], "rust", CB, BF)
obj("WorkersBlock_CommonRoom_FireDrum_Embers_NoCol", [cylz(-3.8, -3.0, 0.88, 0.92, 0.27, 10)], "amber", CB, BF)
lamp("Light_WorkersBlock_FireDrum", BF, (-3.8, -3.0, 1.4), 30, (1.0, 0.55, 0.25))
g = [decal("VEX'S CREW", 0.55, (-4.5, YW - 0.16, 2.0), -math.pi / 2), decal("KEEP OUT", 0.5, (-0.11, 2.0, 1.8), math.pi),
     decal("NO DRONES NO BOSSES", 0.28, (-8.84, 0.5, 2.6), 0.0)]
obj("WorkersBlock_Graffiti_Red_NoCol", g, "rust", CB, BF)
g = [decal("PAY UP", 0.6, (5.0, YW - 0.16, 1.5), -math.pi / 2), decal("ASHWRIGHT HOUSING BLOCK C", 0.3, (-4.5, -YW - 0.16, 3.0), -math.pi / 2)]
obj("WorkersBlock_Graffiti_Yellow_NoCol", g, "hazard", CB, BF)
# bunk rooms
obj("WorkersBlock_Bunks", bunk(2.0, -4.9) + bunk(5.5, -4.9) + bunk(8.0, -2.0, math.pi / 2) + bunk(2.0, 4.9) + bunk(4.6, 4.9),
    "dark_metal", CB, BF, rusty=True)
obj("WorkersBlock_Mattresses", mattress(2.0, -4.9) + mattress(5.5, -4.9) + mattress(8.0, -2.0, math.pi / 2) + mattress(2.0, 4.9)
    + mattress(4.6, 4.9), "sand_ash", CB, BF, dark_variant=True)
obj("WorkersBlock_Lockers", [box(0.2, 0.7, -2.0 + 0.55 * k, -1.5 + 0.55 * k, 0.0, 1.9) for k in range(3)], "olive", CB, BF, rusty=True)
lamp("Light_WorkersBlock_BunkA", BF, (4.5, -3.0, 3.0), 12)
lamp("Light_WorkersBlock_BunkB", BF, (3.5, 2.5, 3.0), 10, (0.8, 0.85, 1.0))
# upstairs: the loot hoard and Vex's office
cr_, sk_, br_ = loot_pile(-2.0, -4.6, 16, 1.2, 31)          # (heaped along the front and back walls: the hall
c2, s2, b2 = loot_pile(-1.8, 4.7, 12, 1.0, 32)              # between them stays open to the office door)
lift = Matrix.Translation((0, 0, H2))
obj("WorkersBlock_Loot_Crates", [xform(p, lift) for p in cr_ + c2], "olive", CB, BF, rusty=True)
obj("WorkersBlock_Loot_Sacks", [xform(p, lift) for p in sk_ + s2], "sand_ash", CB, BF)
obj("WorkersBlock_Loot_Barrels", [xform(p, lift) for p in br_ + b2], "hazard", CB, BF, rusty=True)
office = [box(5.0, 7.2, -1.0, 0.2, H2 + 0.72, H2 + 0.8), box(5.1, 5.2, -0.9, 0.1, H2, H2 + 0.72), box(7.0, 7.1, -0.9, 0.1, H2, H2 + 0.72),
          box(6.3, 6.8, 0.6, 1.1, H2, H2 + 0.45), box(6.3, 6.8, 1.0, 1.1, H2, H2 + 1.1)]
obj("WorkersBlock_Office_Desk", office, "wood_dark", CB, BF, rusty=True)
obj("WorkersBlock_Office_Safe", [box(8.0, 8.8, 4.6, 5.8, H2, H2 + 1.2)], "dark_metal", CB, BF, rusty=True)
obj("WorkersBlock_Office_MapBoard", [box(8.78, 8.84, -3.0, -0.5, H2 + 1.0, H2 + 2.4)], "sand_light", CB, BF)
obj("WorkersBlock_Office_Graffiti_NoCol", [decal("VEX", 0.7, (8.76, -1.75, H2 + 2.75), math.pi)], "rust", CB, BF)
lamp("Light_WorkersBlock_Office", BF, (6.0, -0.4, H2 + 1.6), 14, (1.0, 0.6, 0.35))
lamp("Light_WorkersBlock_Hoard", BF, (-2.0, 0.5, H2 + 2.8), 10)
# roof: a water tank on legs (the silhouette), vents, a dish; the crate stack up the back wall
roof = [box(-6.0, -3.0, 1.0, 4.0, ROOF, ROOF + 0.25)] + [cylz(x, y, ROOF, ROOF + 2.4, 0.12, 6) for x in (-5.6, -3.4) for y in (1.4, 3.6)]
obj("WorkersBlock_Roof_TankStand", roof, "dark_metal", CB, BF, rusty=True)
obj("WorkersBlock_Roof_Tank", [cylz(-4.5, 2.5, ROOF + 2.4, ROOF + 4.8, 1.6, 12)], "rust", CB, BF)
obj("WorkersBlock_Roof_Vents", [box(3.0, 4.2, -3.0, -2.0, ROOF, ROOF + 0.9), box(5.5, 6.3, 2.5, 3.3, ROOF, ROOF + 1.2)], "ash_grey", CB, BF, rusty=True)
steps = {"olive": [], "rust": [], "wood": []}
NSTEP = 19                                 # 0.38 m each: a jump per crate for the player, inside the navmesh's climb
for k in range(NSTEP):
    x1_ = 9.9 - 0.45 * k
    steps[("olive", "rust", "wood")[k % 3]].append(box(x1_ - 0.46, x1_, YW + 0.16, YW + 2.4, -0.2, ROOF * (k + 1) / NSTEP))
steps["olive"].append(box(-1.0, 1.8, YW + 0.16, YW + 2.4, -0.2, ROOF))     # the top: a stacked pallet as wide as the parapet gap
for tone, parts in steps.items():
    obj(f"WorkersBlock_ClimbCrates_{tone}", parts, tone, CB, BF, rusty=True)
mark("POI_WorkersBlock", BF, (-4.5, -2.0, 0.0), size=2.0)
for i, (x, y, z) in enumerate([(-3.0, 1.5, 0.0), (-6.0, -4.5, 0.0), (5.0, -2.5, 0.0), (-4.0, 1.0, H2), (0.5, -1.5, H2)], 1):
    mark(f"LooterSpawn_WB_{i}", BF, (x, y, z))
mark("BossSpawn_Vex", BF, (6.0, -2.5, H2), math.pi / 2, 1.5)
datapad(1, BF, (5.4, -4.9, 0.0), 0.4)                         # under a bunk
cache(1, BF, (7.7, 4.7, 0.0))                                # behind the cracked wall
cache(2, BF, (-7.5, 4.5, ROOF), 0.3)                        # on the roof (the crate climb)
datapad(2, BF, (3.6, -1.7, ROOF), 1.1)                       # roof, tucked behind the vent
# the path: off the mining road, west
road_strip("Path_WorkersBlock_NoCol", [ROADS["Track_WorkersBlock"][-1], (*BF.at(-5.0, -14.0)[:2],)], RC, width=3.2)

# ======================================================================= (2) Pump Station 3 (on an embankment over a dry reservoir)
CP = "POI_PumpStation"
PX, PY = PUMP_STATION
P_YAW = facing_yaw(PX, PY, *PUMP_FACING)
pfoot = max(ground(*Frame((PX, PY, 0), P_YAW).at(u, v)[:2]) for u in np.linspace(-13, 13, 9) for v in np.linspace(-10, 10, 7))
ptop = sand_pad("PumpStation", PX, PY, 15.0, 12.0, P_YAW, CP, top=pfoot + 5.0)
# the dry reservoir (below): at the embankment's foot, where its slope (0.25 from the top's edge, 12 m out) has come down
# to the ground, and 7 m on -- inside the slope it lay under 6 m of sand, reachable only in under the pad's edge
RV = -12.0
while ptop - 0.25 * (abs(RV) - 12.0) > ground(*Frame((PX, PY, 0), P_YAW).at(-6.0, RV)[:2]) + 0.1 and RV > -60.0:
    RV -= 0.5
RX, RY = Frame((PX, PY, 0), P_YAW).at(-6.0, RV - 7.0)[:2]
PF = Frame((PX, PY, ptop + 0.15), P_YAW)
cut_pad("PumpStation", PF, 11.2, 8.2)
PB, PW = -4.4, 7.5                     # basement floor top, wall top
PD = min(PB - 0.05, base_depth(PF, 11.2, 8.2))
plinth("PumpStation_Plinth", PF, CP, 11.15, 8.15, PD)
pw = []
pw += wx(-11.15, 11.15, -8.0, PD, PW, gaps=[(-2.1, 0.1, 0.0, DOOR_H), (4.0, 7.0, 4.2, 6.0), (-8.0, -5.0, 4.2, 6.0)])
pw += wx(-11.15, 11.15, 8.0, PD, PW, gaps=[(-6.0, -3.0, 4.2, 6.0), (3.0, 6.0, 4.2, 6.0)])
pw += wy(-7.86, 7.86, -11.0, PD, PW, gaps=[(1.8, 4.2, PB, PB + 2.4)])                       # the maintenance door (basement)
pw += wy(-7.86, 7.86, 11.0, PD, PW, gaps=[(-2.0, 1.0, 4.2, 6.0)])
obj("PumpStation_Walls", pw, "ash_grey_dark", CP, PF, rusty=True)
obj("PumpStation_Roof", [box(-11.3, 11.3, -8.3, 8.3, PW - 0.05, PW + 0.25)], "dark_metal", CP, PF, rusty=True)
# ground floor: the entry strip (y < -3) and the pump platform (x > 7); the rest is the pit
gf = [box(-10.86, 10.86, -7.86, -3.0, -0.4, 0.0), box(7.0, 10.86, -3.01, 7.86, -0.4, 0.0)]
obj("PumpStation_Floor", gf, "floor_metal", CP, PF, rusty=True)
# the pit: retaining walls, the basement floor round the basin, the basin of dark still water
pit = [box(-10.86, 7.0, -3.3, -3.0, PB - 0.02, -0.39), box(7.0, 7.3, -3.01, 7.86, PB - 0.02, -0.39)]
obj("PumpStation_PitWalls", pit, "concrete", CP, PF, rusty=True)
BX0, BX1, BY0, BY1 = -7.5, 3.0, 0.5, 4.5                     # the basin (walkways round it ~3.4 m: room for the navmesh)
bf = [box(-10.86, 7.01, -3.31, BY0, PB - 0.4, PB), box(-10.86, 7.01, BY1, 7.86, PB - 0.4, PB),
      box(-10.86, BX0, BY0 - 0.01, BY1 + 0.01, PB - 0.4, PB), box(BX1, 7.01, BY0 - 0.01, BY1 + 0.01, PB - 0.4, PB)]
obj("PumpStation_BasementFloor", bf, "concrete", CP, PF, rusty=True, dark_variant=True)
obj("PumpStation_Basin", [box(BX0 - 0.01, BX1 + 0.01, BY0 - 0.01, BY1 + 0.01, PB - 1.4, PB - 1.0)], "concrete", CP, PF, dark_variant=True)
obj("PumpStation_Basin_Steps", [box(BX0 + 0.01, BX0 + 1.4, BY1 - 1.0, BY1 - 0.01, PB - 1.0, PB - 0.5)], "concrete", CP, PF)   # a step out
obj("PumpStation_Water_NoCol", [box(BX0, BX1, BY0, BY1, PB - 1.0, PB - 0.35)], "glass_dark", CP, PF, dark_variant=True)
# catwalks over the pit at floor level: north from the entry strip, and east-west to the platform
cw = [box(-3.2, -0.8, -3.02, 7.86, -0.12, 0.0), box(-10.86, 7.02, 3.0, 5.4, -0.12, 0.0)]
obj("PumpStation_Catwalks", cw, "floor_metal", CP, PF, rusty=True)
rails = []
for x in (-3.25, -0.75):
    for y0, y1 in ((-2.95, 2.95), (5.45, 7.8)):
        rails.append(box(x - 0.03, x + 0.03, y0, y1, 0.0, 1.0))
for y in (2.95, 5.45):
    for x0, x1 in ((-10.8, -3.3), (-0.7, 6.95)):
        rails.append(box(x0, x1, y - 0.03, y + 0.03, 0.0, 1.0))
obj("PumpStation_CatwalkRails", rails, "hazard", CP, PF, rusty=True)
# the ramp down to the basement (east side of the pit)
obj("PumpStation_BasementRamp", [wedge_y(4.4, 7.0, -3.0, 5.81, PB - 0.02, 0.0, PB)], "dark_metal", CP, PF, rusty=True)
# machinery: pump motors on the platform, pipes, the big pump casing in the basement
mach = [cylx(7.6, 10.4, -1.5, 1.2, 1.0, 12), cylx(7.6, 10.4, 2.5, 1.2, 1.0, 12), box(7.4, 10.6, -2.6, -0.4, 0.0, 0.3), box(7.4, 10.6, 1.4, 3.6, 0.0, 0.3),
        cylz(-10.1, 7.15, PB, PB + 3.2, 0.65, 12), cylz(-1.0, -2.5, PB, PB + 2.4, 0.7, 10)]
obj("PumpStation_Machinery", mach, "olive", CP, PF, rusty=True)
pipes = [cylx(-10.5, 7.5, 7.4, 2.4, 0.3, 8), cylz(-10.1, 7.15, PB + 3.2, 6.0, 0.3, 8), cylx(-10.1, 7.5, 7.15, 6.0, 0.3, 8),
         cylz(6.5, 7.4, PB - 0.5, 2.4, 0.3, 8), cylx(-2.0, 9.0, -1.5, 2.4, 0.22, 8)]
obj("PumpStation_Pipes", pipes, "rust", CP, PF)
obj("PumpStation_Valves", [cylz(x, 7.4, 2.7, 2.9, 0.35, 10) for x in (-6.0, -1.0, 4.0)] + [cylz(-10.1, 7.15, 4.0, 4.2, 0.45, 10)], "dark_metal", CP, PF)
obj("PumpStation_SightGlass_NoCol", [box(9.0, 9.4, -0.5, -0.47, 1.0, 1.4)], "coolant", CP, PF)
lamp("Light_PumpStation_Entry", PF, (-1.0, -5.5, 3.2), 12, (0.75, 0.9, 1.0))
lamp("Light_PumpStation_Platform", PF, (9.0, 0.5, 3.0), 10, (1.0, 0.75, 0.5))
lamp("Light_PumpStation_Basement", PF, (5.5, 6.8, PB + 2.6), 8, (0.6, 0.85, 0.75))
# the hidden room: behind the rusted maintenance door in the basement's west wall, under the embankment
HRX0 = -16.2
hr = wx(HRX0, -11.0, 0.0, PD, -1.9) + wx(HRX0, -11.0, 6.0, PD, -1.9) + wy(0.14, 5.86, HRX0 + 0.15, PD, -1.9)
obj("PumpStation_HiddenRoom_Walls", hr, "concrete", CP, PF, rusty=True, dark_variant=True)
obj("PumpStation_HiddenRoom_Floor", [box(HRX0, -10.85, -0.15, 6.15, PB - 0.4, PB)], "concrete", CP, PF, dark_variant=True)
obj("PumpStation_HiddenRoom_Ceiling", [box(HRX0, -10.85, -0.15, 6.15, -1.92, -1.6)], "concrete", CP, PF, dark_variant=True)
door = xform(rotz(box(0.0, 2.3, -0.04, 0.04, 0.0, 2.35), math.radians(175)), Matrix.Translation((-11.2, 1.75, PB)))   # swung into the hidden room
obj("PumpStation_MaintenanceDoor", [door], "rust", CP, PF)
obj("PumpStation_MaintenanceDoor_Sign_NoCol", [decal("MAINTENANCE", 0.18, (-10.84, 4.6, PB + 2.0), 0.0)], "hazard", CP, PF)
obj("PumpStation_HiddenRoom_Cot", [box(-15.6, -13.8, 4.6, 5.6, PB, PB + 0.45)], "olive", CP, PF, rusty=True)
lamp("Light_PumpStation_HiddenRoom", PF, (-13.6, 3.0, PB + 1.9), 5, (1.0, 0.6, 0.3))
mark("Secret_PumpRoom", PF, (-13.6, 3.0, PB), size=1.2, kind="CUBE")
cache(4, PF, (-15.4, 1.0, PB), 0.2)
datapad(3, PF, (-1.0, -3.15, PB), 0.8)                      # basement, behind the pump casing
# outside: a smokestack and a water tower (the silhouette), pipes down the embankment to the dry reservoir
obj("PumpStation_Smokestack", [cylz(9.0, 6.0, PW, PW + 12.0, 1.0, 10, 0.8)], "rust", CP, PF)
obj("PumpStation_Smokestack_Band", [cylz(9.0, 6.0, PW + 10.0, PW + 10.5, 0.9, 10)], "hazard", CP, PF)
tw = [cylz(-14.5 + dx, -4.0 + dy, -5.0, 9.0, 0.18, 6) for dx in (-2.0, 2.0) for dy in (-2.0, 2.0)]
obj("PumpStation_WaterTower_Legs", tw + [box(-16.7, -12.3, -6.2, -1.8, 8.9, 9.2)], "dark_metal", CP, PF, rusty=True)
obj("PumpStation_WaterTower_Tank", [cylz(-14.5, -4.0, 9.2, 13.2, 2.6, 14), cylz(-14.5, -4.0, 13.2, 14.4, 2.6, 14, 0.4)], "ash_grey", CP, PF, rusty=True)
obj("PumpStation_Graffiti_NoCol", [decal("TANK WRAITH IS REAL", 0.42, (-14.5, -6.545, 11.2), -math.pi / 2)], "rust", CP, PF)
mark("POI_PumpStation", PF, (-1.0, -5.5, 0.0), size=2.0)
for i, (x, y, z) in enumerate([(-6.0, -5.5, 0.0), (7.1, 4.7, 0.0), (-2.0, 4.2, 0.0), (5.5, 6.8, PB)], 1):
    mark(f"LooterSpawn_PS_{i}", PF, (x, y, z))
# the dry reservoir below the embankment (south-west), the skeleton fisher on its rim
rz = ground_avg(RX, RY, 6) - 0.2
RF = Frame((RX, RY, rz), P_YAW)
res = wx(-9.0, 9.0, -6.0, -0.3, 1.4, 0.5) + wx(-9.0, 9.0, 6.0, -0.3, 1.4, 0.5) + wy(-5.74, 5.74, -9.0, -0.3, 1.4, 0.5) \
    + wy(-5.74, 5.74, 9.0, -0.3, 1.4, 0.5, gaps=[(-1.2, 1.2, -0.3, 1.4)])
obj("DryReservoir_Walls", res, "concrete", CP, RF, rusty=True)
obj("DryReservoir_Floor", [box(-8.76, 8.76, -5.76, 5.76, -0.3, 0.05)], "concrete", CP, RF, dark_variant=True)
cracks = [seg((-6 + 2.2 * k, -4.0, 0.06), (-5 + 2.2 * k, 3.5 * (-1) ** k, 0.06), 0.03, 3) for k in range(6)]
obj("DryReservoir_Cracks_NoCol", cracks, "ash_grey_dark", CP, RF, dark_variant=True)
obj("DryReservoir_Drift", [prism([(-8.7, 2.0), (-2.0, 5.7), (-8.7, 5.7)], 0.0, 0.35)], "sand_ash", CP, RF)
# the skeleton: sitting on the north rim, legs over the edge, a fishing rod out over the dry basin
SK = Frame(RF.at(1.0, 6.0, 1.4), P_YAW + math.pi)
skel = [lathe([(0.0, 0.0), (0.09, 0.03), (0.1, 0.12), (0.07, 0.2), (0.0, 0.21)], 8)]
skel = [xform(skel[0], Matrix.Translation((0.0, 0.05, 0.62)))]                            # skull
skel += [seg((0, 0, 0.05), (0, 0.02, 0.6), 0.025, 4)]                                     # spine
skel += [seg((-0.13, 0.03, 0.42 - 0.07 * k), (0.13, 0.03, 0.42 - 0.07 * k), 0.015, 4) for k in range(4)]   # ribs
skel += [box(-0.14, 0.14, -0.06, 0.06, 0.0, 0.08)]                                       # pelvis
for s in (-1, 1):
    skel += [seg((s * 0.1, 0, 0.03), (s * 0.12, -0.42, 0.0), 0.025, 4), seg((s * 0.12, -0.42, 0.0), (s * 0.13, -0.45, -0.42), 0.022, 4),
             seg((s * 0.17, 0.02, 0.5), (s * 0.22, -0.18, 0.28), 0.02, 4), seg((s * 0.22, -0.18, 0.28), (s * 0.06, -0.38, 0.32), 0.018, 4)]
obj("Easter_SkeletonFisher", skel, "sand_light", CP, SK)
obj("Easter_SkeletonFisher_FishingRod", [seg((0.04, -0.38, 0.3), (0.2, -2.6, 1.6), 0.016, 5), cylx(-0.04, 0.06, -0.55, 0.38, 0.05, 8)],
    "wood_dark", CP, SK)
obj("Easter_SkeletonFisher_FishingRod_Line_NoCol", [seg((0.2, -2.6, 1.6), (0.25, -2.75, -1.35), 0.004, 3)], "ash_grey", CP, SK)
obj("Easter_SkeletonFisher_Bucket", [cylz(0.55, 0.15, 0.0, 0.32, 0.17, 8, 0.2)], "rust", CP, SK)
# the path: off the south road, east, up the embankment
road_strip("Path_PumpStation_NoCol", [ROADS["Track_Reservoir"][-1], (*PF.at(-1.0, -22.0)[:2],)], RC, width=3.2)

# ======================================================================= (3) Old Relay Station (half buried in a dune)
CRL = "POI_RelayStation"
LX, LY = -140.0, 70.0
L_YAW = facing_yaw(LX, LY, -125.0, 40.0)
ltop = sand_pad("RelayStation", LX, LY, 10.0, 8.0, L_YAW, CRL)
LF = Frame((LX, LY, ltop + 0.15), L_YAW)
cut_pad("RelayStation", LF, 6.3, 4.3)
LH = 3.4                                      # ceiling; walls 0.4 thick, the roof slab on top
LD = base_depth(LF, 6.3, 4.3)
plinth("RelayStation_Plinth", LF, CRL, 6.2, 4.2, LD)
lw = wx(-6.2, 6.2, -4.0, LD, LH + 0.4, 0.4, gaps=[(-1.3, 1.3, 0.0, DOOR_H)]) + wx(-6.2, 6.2, 4.0, LD, LH + 0.4, 0.4) \
    + wy(-3.81, 3.81, -6.0, LD, LH + 0.4, 0.4) + wy(-3.81, 3.81, 6.0, LD, LH + 0.4, 0.4)
obj("RelayStation_Walls", lw, "concrete", CRL, LF, rusty=True)
obj("RelayStation_Floor", [box(-6.3, 6.3, -4.3, 4.3, -0.5, 0.0)], "floor_metal", CRL, LF, rusty=True)
obj("RelayStation_Roof", [box(-6.4, 6.4, -4.4, 4.4, LH, LH + 0.5)], "concrete", CRL, LF, rusty=True)
obj("RelayStation_DoorFrame", [box(-1.65, -1.3, -4.5, -3.75, 0.0, 2.95), box(1.3, 1.65, -4.5, -3.75, 0.0, 2.95), box(-1.65, 1.65, -4.5, -3.75, 2.6, 2.95)],
    "hazard", CRL, LF, rusty=True)
obj("RelayStation_BlastDoor", [box(1.7, 4.3, -4.62, -4.46, 0.0, 2.55)],                         # swung flat against the wall, outside
    "dark_metal", CRL, LF, rusty=True)
# consoles along the back and sides, server racks, cable trays, the dead screens (one still faintly lit)
cons = [box(-5.0, 5.0, 2.9, 3.75, 0.0, 0.85), box(-5.0, 5.0, 3.3, 3.75, 0.85, 1.6), box(-5.75, -4.9, -2.5, 2.0, 0.0, 0.9)]
obj("RelayStation_Consoles", cons, "ash_grey", CRL, LF, rusty=True)
obj("RelayStation_Racks", [box(4.2 + 0.0, 5.75, -3.7 + 1.0 * k, -2.9 + 1.0 * k, 0.0, 2.2) for k in range(3)], "dark_metal", CRL, LF, rusty=True)
obj("RelayStation_Screens_Dead_NoCol", [box(-4.6 + 1.8 * k, -3.2 + 1.8 * k, 3.28, 3.3, 1.0, 1.5) for k in range(5)], "glass_dark", CRL, LF)
obj("RelayStation_Screen_Faint", [box(0.8, 2.0, 3.26, 3.28, 1.0, 1.5)], "screen", CRL, LF)
cables = [seg((-5.5, 3.6, 0.04), (5.5, 3.6, 0.04), 0.05, 4), seg((-5.6, 3.5, 0.04), (-5.6, -3.5, 0.04), 0.05, 4),
          seg((5.0, -3.0, 2.2), (5.0, 3.6, 3.2), 0.04, 4), seg((-5.8, -3.6, 3.25), (5.8, -3.6, 3.25), 0.06, 4),
          seg((0.0, -3.6, 3.25), (0.0, 3.6, 3.25), 0.06, 4)]
obj("RelayStation_CableRuns_NoCol", cables, "dark_metal", CRL, LF)
obj("RelayStation_CableTray", [box(-5.9, 5.9, -3.75, -3.45, 3.1, 3.15), box(-0.15, 0.15, -3.45, 3.75, 3.1, 3.15)], "dark_metal", CRL, LF)
obj("RelayStation_Chair", [box(-1.4, -0.9, 1.9, 2.4, 0.0, 0.45), box(-1.4, -0.9, 2.3, 2.4, 0.45, 1.0)], "olive", CRL, LF, rusty=True)
lamp("Light_RelayStation_Console", LF, (1.4, 2.6, 1.8), 6, (0.5, 0.85, 1.0))
lamp("Light_RelayStation_Door", LF, (0.0, -3.0, 3.0), 6, (1.0, 0.7, 0.45))
mark("POI_RelayStation", LF, (0.0, 0.0, 0.0), size=2.0)
datapad(4, LF, (3.75, -1.9, 0.0), 1.2)                      # tucked against the server racks
verse(4, LF, (-2.6, 2.86, 0.86), 0.0)                       # scratched into the console's front
# the drift: sand over the roof and heaped against the back and sides; open in front of the door
step = 0.5
us = np.arange(-30.0, 30.0 + 1e-6, step)            # (wide enough for the slopes to reach the ground all round:
vs = np.arange(-9.0, 32.0 + 1e-6, step)             # a drift ending in a ledge would be an island for the navmesh)
EXT_U, EXT_V0, EXT_V1 = 6.4 + step, -4.4, 4.4 + step        # the footprint the sand keeps above the roof
rtop = LH + 0.5
U, V = np.meshgrid(us, vs)
t = np.clip((V - EXT_V0) / (EXT_V1 - EXT_V0), 0, 1)
crest = LF.o.z + rtop + 0.08 + 1.3 * t * t                             # over the roof: thin at the front, deep at the back
out = np.hypot(np.maximum(np.abs(U) - EXT_U, 0), np.maximum(V - EXT_V1, 0) * 0.8)
front_out = np.maximum(EXT_V0 - V, 0)                                  # in front of the bunker's front wall line
H = crest - 0.32 * out - 1.2 * front_out
G = np.array([[ground(*LF.at(u, v)[:2]) + 0.05 for u in us] for v in vs])
H = np.maximum(H, G)
# every open edge lies on the ground (an edge standing off it is a tent you walk in under): the sand's height over the
# ground tapers to nothing over EDGE_TAPER m towards the grid's border (where the ground falls away faster than the
# slopes) and, beside the bunker (off its roof), towards the cut in front of the door
EDGE_TAPER = 3.5
CUT_U = EXT_U + 1.5
d_out = np.minimum.reduce([us[-1] - np.abs(U), V - vs[0], vs[-1] - V])
d_cut = np.where(np.abs(U) > 6.4, np.hypot(np.maximum(np.abs(U) - CUT_U, 0), np.maximum(V - EXT_V0, 0)), 1e9)
H = G + (H - G) * np.clip(np.minimum(d_out, d_cut) / EDGE_TAPER, 0, 1)
verts = [(LF.at(u, v)[0], LF.at(u, v)[1], H[j, i]) for j, v in enumerate(vs) for i, u in enumerate(us)]
nu = len(us)
faces = []
for j in range(len(vs) - 1):
    for i in range(nu - 1):
        cu_, cv_ = (us[i] + us[i + 1]) / 2, (vs[j] + vs[j + 1]) / 2
        if cv_ < EXT_V0 + 0.01 and abs(cu_) < CUT_U:                  # the door side: no sand in front of the wall
            continue
        q = (j * nu + i, j * nu + i + 1, (j + 1) * nu + i + 1, (j + 1) * nu + i)
        if max(H[j, i], H[j, i + 1], H[j + 1, i + 1], H[j + 1, i]) > min(G[j, i], G[j, i + 1], G[j + 1, i + 1], G[j + 1, i]) + 0.02:
            faces.append(q)
sand_mesh("Terrain_Drift_RelayStation", CRL, verts, faces)
datapad(11, LF, (-3.5, 2.2, rtop + 0.08 + 1.3 * ((2.2 - EXT_V0) / (EXT_V1 - EXT_V0)) ** 2), 0.5)   # on the buried roof, in the sand
# the dead antenna mast: a lattice tower beside the bunker, guy wires, a dead dish, leaning a little
MF = Frame(LF.at(-9.5, -3.0, 0.0), L_YAW)
mz = drop(*MF.o[:2]) - MF.o.z
mast = truss(24.0, 1.2, 1.2, 12)
mast = [xform(xform(p, Matrix.Rotation(-math.pi / 2, 4, "Y")), Matrix.Translation((0, 0, mz)) @ Matrix.Rotation(math.radians(4), 4, "X")) for p in mast]
obj("RelayStation_Mast", mast, "dark_metal", CRL, MF, rusty=True)
obj("RelayStation_Mast_Dish", [xform(rotx(lathe([(0.0, 0.0), (1.4, 0.5), (1.5, 0.6), (0.0, 0.12)], 12), math.radians(-70)),
                                     Matrix.Translation((0.0, -1.2, mz + 18.0)))], "ash_grey", CRL, MF, rusty=True)
guys = [seg((0.0, 0.0, mz + 20.0), (gx, gy, mz + 0.05), 0.02, 3) for gx, gy in ((8, 6), (-7, 7), (6, -8))]
obj("RelayStation_Mast_GuyLines_NoCol", guys, "dark_metal", CRL, MF)
obj("RelayStation_Mast_Antenna_NoCol", [cylz(0.0, 0.0, mz + 24.0, mz + 27.0, 0.05, 4)], "dark_metal", CRL, MF)
road_strip("Path_RelayStation_NoCol", [(-106.0, 11.5), (-117.0, 26.0), (-125.0, 40.0), (*LF.at(0.0, -12.0)[:2],)], RC, width=3.2)

# ======================================================================= (4) The Quarantine Clinic
CQ = "POI_QuarantineClinic"
QX, QY = CLINIC
Q_YAW = facing_yaw(QX, QY, *CLINIC_FACING)
qtop = sand_pad("QuarantineClinic", QX, QY, 17.0, 10.0, Q_YAW, CQ)
QF = Frame((QX, QY, qtop + 0.15), Q_YAW)
cut_pad("QuarantineClinic", QF, 9.2, 6.2)
QH = 3.4
# rooms: the airlock vestibule (front, x -2..2), decontamination (x -2..2, y -3..0.2), the triage ward (west + north),
# the sealed isolation wing (east: never opened)
QD = base_depth(QF, 9.2, 6.2)
plinth("QuarantineClinic_Plinth", QF, CQ, 9.15, 6.15, QD)
qw = wx(-9.15, 9.15, -6.0, QD, QH + 0.3, gaps=[(-1.1, 1.1, 0.0, DOOR_H), (-7.5, -5.5, 1.2, 2.2), (5.5, 7.5, 1.2, 2.2)])
qw += wx(-9.15, 9.15, 6.0, QD, QH + 0.3, gaps=[(-6.0, -4.0, 1.2, 2.2), (-1.0, 1.0, 1.2, 2.2)])
qw += wy(-5.86, 5.86, -9.0, QD, QH + 0.3, gaps=[(-1.0, 1.0, 1.2, 2.2)])
qw += wy(-5.86, 5.86, 9.0, QD, QH + 0.3)
obj("QuarantineClinic_Walls", qw, "ash_grey", CQ, QF, rusty=True)
qi = wx(-2.2, 2.2, -3.0, -0.02, QH + 0.02, 0.2, gaps=[(-1.1, 1.1, 0.0, DOOR_H)])                       # airlock | decon
qi += wy(-5.86, 0.2, -2.1, -0.02, QH + 0.02, 0.2) + wy(-5.86, 0.2, 2.1, -0.02, QH + 0.02, 0.2)
qi += wx(-2.2, 2.2, 0.2, -0.02, QH + 0.02, 0.2, gaps=[(-1.1, 1.1, 0.0, DOOR_H)])                      # decon | ward
qi += wy(-5.86, 5.86, 4.6, -0.02, QH + 0.02, 0.25, gaps=[(1.5, 3.7, 0.0, DOOR_H)])                    # ward | isolation (sealed door)
obj("QuarantineClinic_InnerWalls", qi, "concrete", CQ, QF)
obj("QuarantineClinic_Floor", [box(-9.3, 9.3, -6.3, 6.3, -0.5, 0.0)], "floor_metal", CQ, QF)
obj("QuarantineClinic_Roof", [box(-9.35, 9.35, -6.35, 6.35, QH + 0.25, QH + 0.55)], "ash_grey", CQ, QF, rusty=True)
obj("QuarantineClinic_Ceiling", [box(-8.86, 8.86, -5.86, 5.86, QH, QH + 0.26)], "concrete", CQ, QF)
# the sealed doors: the isolation door (welded shut) and the inner airlock door half open; warning signs, lights
obj("QuarantineClinic_SealedDoor", [box(4.47, 4.73, 1.48, 3.72, 0.0, DOOR_H + 0.02)], "hazard", CQ, QF, rusty=True)
obj("QuarantineClinic_SealedDoor_Welds_NoCol", [seg((4.45, 1.5, 0.2 + 0.25 * k), (4.45, 3.7, 0.3 + 0.25 * k), 0.02, 3) for k in range(9)],
    "dark_metal", CQ, QF)
obj("QuarantineClinic_AirlockDoor", [xform(rotz(box(0.0, 1.1, -0.05, 0.05, 0.0, 2.55), math.radians(80)), Matrix.Translation((1.1, -3.0, 0.0)))],
    "white_panel", CQ, QF)
signs = [decal("QUARANTINE", 0.42, (0.0, -6.18, 3.0), -math.pi / 2), decal("DO NOT ENTER", 0.3, (4.44, 2.6, 2.95), math.pi),
         decal("SEALED BY ORDER OF ASHWRIGHT MINING", 0.13, (4.44, 2.6, 0.75), math.pi), decal("DECONTAMINATION", 0.22, (0.0, -3.12, 2.85), -math.pi / 2),
         decal("SECTOR 7 DISASTER - TRIAGE", 0.2, (-8.84, 3.5, 2.6), 0.0)]
obj("QuarantineClinic_Sign_Text", signs, "hazard", CQ, QF)
obj("QuarantineClinic_Cross", [box(4.6, 5.2, -6.21, -6.15, 2.7, 3.0), box(4.75, 5.05, -6.21, -6.15, 2.55, 3.15)], "rust", CQ, QF)
obj("QuarantineClinic_WarningLight", [box(3.9, 4.4, 2.0, 2.4, QH - 0.18, QH), box(-0.25, 0.25, -6.25, -6.1, QH - 0.3, QH)], "amber", CQ, QF)
lamp("Light_QuarantineClinic_Warning", QF, (4.15, 2.2, QH - 0.4), 10, (1.0, 0.25, 0.15))
# decontamination: shower heads, drain grates, hazard stripes on the floor
decon = [cylz(-1.2 + 1.2 * k, -1.5, QH - 0.4, QH, 0.04, 5) for k in range(3)] + [cylz(-1.2 + 1.2 * k, -1.5, QH - 0.45, QH - 0.4, 0.15, 8) for k in range(3)]
obj("QuarantineClinic_Decon_Showers", decon, "dark_metal", CQ, QF)
obj("QuarantineClinic_Decon_Stripes_NoCol", [box(-1.98, 1.98, y, y + 0.15, 0.0, 0.01) for y in (-2.8, -0.2)] + [box(-0.4, 0.4, -1.9, -1.1, 0.0, 0.012)],
    "hazard", CQ, QF)
cache(6, QF, (1.45, -0.6, 0.0), math.pi)                      # in the decon room's drain alcove, behind the shower rack
obj("QuarantineClinic_Decon_Rack", [box(0.9, 2.0, -1.0, -0.9, 0.0, 1.8), box(0.9, 2.0, -1.0, -0.4, 1.2, 1.25)], "ash_grey", CQ, QF, rusty=True)
lamp("Light_QuarantineClinic_Decon", QF, (0.0, -1.5, QH - 0.6), 6, (0.6, 1.0, 0.7))
# the triage ward: rows of beds, curtains on rails, IV stands, a supply cart
beds = []
for k in range(4):
    for x, y in ((-7.6, -4.6 + 2.4 * k), (-4.2, -4.6 + 2.4 * k)):
        if y > 0.6 and x > -5:
            continue
        beds += [box(x - 0.45, x + 0.45, y - 0.95, y + 0.95, 0.55, 0.65)] + [box(x + sx * 0.42 - 0.03, x + sx * 0.42 + 0.03, y + sy * 0.9 - 0.03,
                                                                               y + sy * 0.9 + 0.03, 0.0, 0.55) for sx in (-1, 1) for sy in (-1, 1)]
beds += [box(-1.0 + 1.9 * k, -0.1 + 1.9 * k, 2.4, 4.3, 0.55, 0.65) for k in range(3)]
obj("QuarantineClinic_Beds", beds, "ash_grey", CQ, QF, rusty=True)
obj("QuarantineClinic_Mattresses", [box(-8.0, -7.2, -5.5 + 2.4 * k, -3.7 + 2.4 * k, 0.65, 0.78) for k in range(4)] +
    [box(-4.6, -3.8, -5.5 + 2.4 * k, -3.7 + 2.4 * k, 0.65, 0.78) for k in range(2)] + [box(-0.9 + 1.9 * k, -0.2 + 1.9 * k, 2.5, 4.2, 0.65, 0.78) for k in range(3)],
    "sand_light", CQ, QF, dark_variant=True)
obj("QuarantineClinic_Curtains_NoCol", [box(-6.0, -5.98, -5.6 + 2.4 * k, -4.0 + 2.4 * k, 0.3, 2.2) for k in range(4)] + [box(-8.8, -3.6, -5.85 + 0.0, -5.83, 0.3, 2.2)],
    "olive", CQ, QF)
obj("QuarantineClinic_IVStands", [cylz(-6.6, -4.6 + 2.4 * k, 0.0, 1.9, 0.025, 5) for k in range(4)], "dark_metal", CQ, QF)
obj("QuarantineClinic_SupplyCart", [box(-3.0, -2.4, 4.6, 5.6, 0.0, 0.9)], "ash_grey_dark", CQ, QF)
lamp("Light_QuarantineClinic_Ward", QF, (-5.5, 0.0, QH - 0.5), 9, (0.85, 0.95, 1.0))
lamp("Light_QuarantineClinic_Ward_2", QF, (0.5, 3.4, QH - 0.5), 6, (0.85, 0.95, 1.0))
datapad(5, QF, (-2.87, -0.48, 0.02), 0.3)                      # by the foot of a triage bed
# outside: the quarantine fence round the pad (a gap at the front), warning boards, the filtration stack, a tent annex
fence = []
for side in range(4):
    a0, a1 = [(-12.0, 12.0), (-9.0, 9.0), (-12.0, 12.0), (-9.0, 9.0)][side]
    for k in np.arange(a0, a1 + 0.01, 3.0):
        if side == 0 and abs(k) < 3.0:
            continue
        x, y = [(k, -9.0), (12.0, k), (k, 9.0), (-12.0, k)][side]
        fence.append(cylz(x, y, -0.5, 2.4, 0.06, 5))
obj("QuarantineClinic_FencePosts", fence, "dark_metal", CQ, QF, rusty=True)
# rails (they stop you: the way in is the gap at the front) and chain-link wires (no collision: you see through)
runs = [((-12.0, -9.0), (-3.0, -9.0)), ((3.0, -9.0), (12.0, -9.0)), ((12.0, -9.0), (12.0, 9.0)), ((12.0, 9.0), (-12.0, 9.0)), ((-12.0, 9.0), (-12.0, -9.0))]
rails_, wires_ = [], []
for (ax, ay), (bx, by) in runs:
    for z in (1.05, 2.3):
        rails_.append(seg((ax, ay, z), (bx, by, z), 0.04, 4))
    L = math.hypot(bx - ax, by - ay)
    for k in range(int(L / 0.35) + 1):
        t_ = k * 0.35 / L
        x_, y_ = ax + (bx - ax) * t_, ay + (by - ay) * t_
        wires_.append(seg((x_, y_, 0.15), (x_, y_, 2.3), 0.008, 3))
    wires_ += [seg((ax, ay, z), (bx, by, z), 0.008, 3) for z in (0.6, 1.6)]
obj("QuarantineClinic_FenceRails", rails_, "dark_metal", CQ, QF, rusty=True)
obj("QuarantineClinic_FenceMesh_NoCol", wires_, "ash_grey_dark", CQ, QF)
obj("QuarantineClinic_WarningBoards", [box(-5.0, -3.4, -9.1, -9.04, 1.0, 2.0), box(3.4, 5.0, -9.1, -9.04, 1.0, 2.0)], "hazard", CQ, QF)
obj("QuarantineClinic_WarningBoards_Text_NoCol", [decal("BIOHAZARD", 0.22, (-4.2, -9.12, 1.5), -math.pi / 2), decal("KEEP OUT", 0.24, (4.2, -9.12, 1.5), -math.pi / 2)],
    "rust", CQ, QF)
obj("QuarantineClinic_FilterStack", [cylz(7.0, 4.0, QH + 0.5, QH + 8.5, 0.6, 10), cylz(7.0, 4.0, QH + 8.5, QH + 9.2, 0.9, 10)], "ash_grey", CQ, QF, rusty=True)
obj("QuarantineClinic_FlagPole", [cylz(-10.5, -7.5, -0.5, 9.0, 0.07, 6)], "dark_metal", CQ, QF)
obj("QuarantineClinic_Flag_NoCol", [box(-10.45, -10.43, -7.5, -6.0, 7.6, 8.6)], "hazard", CQ, QF)
tent = [prism([(-1.6, 0.0), (1.6, 0.0), (0.0, 2.2)], 0.0, 1.0)]
tent = [(tuple((p[0] + 7.5, p[2] * 4.0 - 3.0, p[1]) for p in tent[0][0]), tent[0][1])]           # stood up, 4 m long
obj("QuarantineClinic_TriageTent", [xform(t_, Matrix.Translation((7.0, 1.0, 0.0))) for t_ in tent], "olive", CQ, QF)   # outside the fence, east
mark("POI_QuarantineClinic", QF, (0.0, -4.5, 0.0), size=2.0)
road_strip("Path_QuarantineClinic_NoCol", [ROADS["Track_Clinic"][-1], (*QF.at(0.0, -13.0)[:2],)], RC, width=3.2)

# ======================================================================= the secret canyon cave (SW canyon, just down-canyon of Kassius' rig)
CS = "POI_CanyonCave"
cc = Vector((-228.5, -146.5))                             # (zone_terrain.py FLOORS["CanyonCave"]: a flat pocket off the rig's floor)
cdir = Vector((-22.0, -32.0)).normalized()                # down-canyon
cperp = Vector((-cdir.y, cdir.x))                         # the NW wall
if cperp.x > 0:
    cperp = -cperp
dome_c = cc + cperp * 1.0                                 # (on the canyon floor itself, so the cave's floor is the flat canyon bottom)
dz = ground(*dome_c)
DF = Frame((dome_c.x, dome_c.y, dz), math.atan2(cdir.y, cdir.x))
# an inward- and outward-facing rock shell (a dome sitting against the canyon wall), open towards the canyon floor
R, HT, TH = 5.5, 4.2, 0.7
n_az, n_el = 22, 6
open0, open1 = math.radians(30), math.radians(150)       # (local angles: +90 = towards the canyon floor, 0 = down-canyon)
def dome_pt(a, e, inset):
    r = R - inset
    return (math.cos(a) * math.cos(e) * r, math.sin(a) * math.cos(e) * r, math.sin(e) * (HT - inset) - 0.4)
dv, df = [], []
azs = [open1 + (2 * math.pi - (open1 - open0)) * k / n_az for k in range(n_az + 1)]
els = [math.radians(90.0 * j / n_el) for j in range(n_el + 1)]
idx = {}
for i, a in enumerate(azs):
    for j, e in enumerate(els):
        for s, inset in ((0, 0.0), (1, TH)):
            idx[(i, j, s)] = len(dv)
            dv.append(dome_pt(a, e, inset))
for i in range(n_az):
    for j in range(n_el):
        df.append((idx[(i, j, 0)], idx[(i + 1, j, 0)], idx[(i + 1, j + 1, 0)], idx[(i, j + 1, 0)]))
        df.append((idx[(i, j + 1, 1)], idx[(i + 1, j + 1, 1)], idx[(i + 1, j, 1)], idx[(i, j, 1)]))
for j in range(n_el):
    for i in (0, n_az):
        df.append((idx[(i, j, 0)], idx[(i, j + 1, 0)], idx[(i, j + 1, 1)], idx[(i, j, 1)]))
for i in range(n_az):
    df.append((idx[(i, 0, 1)], idx[(i + 1, 0, 1)], idx[(i + 1, 0, 0)], idx[(i, 0, 0)]))
obj("Terrain_SecretCave_Dome", [(dv, df)], "rock", CS, DF, dark_variant=True)
# the collapsed rock over the opening: boulders, leaving a squeeze at the down-canyon end (hidden from the rig's side)
rub = []
r2 = np.random.default_rng(77)
for k in range(7):                                       # from the up-canyon end (150) down to 82: the gap 30..82 stays open
    a = open1 - math.radians(4.0 + 64.0 * k / 6)
    x, y = math.cos(a) * (R + 0.6), math.sin(a) * (R + 0.6)
    s = r2.uniform(0.9, 1.3)
    bm_ = bmesh.new(); bmesh.ops.create_icosphere(bm_, subdivisions=1, radius=1.0)
    for vv in bm_.verts:
        vv.co += Vector(r2.uniform(-0.2, 0.2, 3))
    bmesh.ops.scale(bm_, vec=(s * 1.3, s, s * 1.1), verts=bm_.verts)
    bmesh.ops.translate(bm_, vec=Vector((x, y, s * 0.7 - 0.3)), verts=bm_.verts)
    rub.append(([tuple(v.co) for v in bm_.verts], [tuple(v.index for v in f.verts) for f in bm_.faces]))
    bm_.free()
obj("SecretCave_CollapsedRock", rub, "rock", CS, DF)
obj("SecretCave_Biolum_Glow_NoCol", [cylz(-2.0 + 1.1 * k, -2.6 + 0.6 * k, -0.35, -0.1, 0.12, 6) for k in range(4)], "coolant", CS, DF)
lamp("Light_SecretCave_Glow", DF, (-1.0, -2.0, 1.0), 6, (0.4, 1.0, 0.8))
floor_at = lambda u, v: drop(*DF.at(u, v)[:2], z_from=dz + 1.0) - dz          # (from under the dome's ceiling)
mark("Secret_CanyonCave", DF, (0.0, 0.5, floor_at(0.0, 0.5)), size=1.5, kind="CUBE")
cache(5, DF, (-2.6, -3.0, floor_at(-2.6, -3.0)), 0.4)
datapad(10, DF, (2.8, -2.6, floor_at(2.8, -2.6)), -0.6)
verse(5, DF, (0.0, -3.4, floor_at(0.0, -3.4) + 0.35), 0.0)                     # propped on the cave floor at the back

# ======================================================================= Ashjaw's lair: the far west end of the NW canyon
# The rare elite (RareSpawn_1: Ashjaw the Hollow, an old Brood ravager) lairs where nobody goes: at the dead end of the
# NW canyon, ~150 m in from the one way down (zone_terrain.py LAIR_RAMP), under the boundary cliffs. Not a named
# place (no POI_ marker, nothing on the map): what's left of its kills -- a great ribcage, a skull, bones and a
# shredded supply crate strewn round the floor -- and a seep of Brood resin glowing at the back. All of it NoCol (the
# Brood and the player walk through the bone litter; the navmesh stays whole).
CA = "Zone_AshjawLair"
AC = Vector((-229.0, 255.0))
AF = Frame((AC.x, AC.y, ground(*AC)), math.atan2(262.0 - 240.0, -240.0 - -205.0))      # local +x: on up the canyon to its end
def az(u, v):
    return ground(*AF.at(u, v)[:2]) - AF.o.z
ra = np.random.default_rng(1913)
cage = [seg((-2.6, 0.0, az(-2.6, 0.0) + 0.35), (2.4, 0.2, az(2.4, 0.2) + 0.5), 0.09, 6)]                   # the spine
for k in range(7):
    u = -2.0 + 0.7 * k
    h = 1.9 - 0.1 * abs(k - 3)
    for side in (-1, 1):
        if (k, side) in ((5, 1), (2, -1)):
            continue                                                       # (two snapped off: below)
        pts = [(u, side * 0.15, az(u, 0.0) + 0.45), (u + 0.1, side * 1.15, az(u, 0.0) + h * 0.8), (u + 0.2, side * 1.45, az(u, side * 1.45) + h * 0.35),
               (u + 0.25, side * 1.25, az(u, side * 1.25) + 0.05)]
        cage += [seg(a_, b_, 0.055, 5) for a_, b_ in zip(pts[:-1], pts[1:])]
skull = xform(roty(lathe([(0.0, 0.0), (0.32, 0.08), (0.42, 0.35), (0.34, 0.75), (0.18, 1.05), (0.0, 1.12)], 8), math.radians(-80)),
              Matrix.Translation((3.6, -0.8, az(3.6, -0.8) + 0.3)))
litter = []
for k in range(16):
    a_, r_ = ra.uniform(0, 2 * math.pi), ra.uniform(2.2, 7.0)
    u, v = math.cos(a_) * r_, math.sin(a_) * r_ * 0.7
    L, t_ = ra.uniform(0.4, 1.1), ra.uniform(0, math.pi)
    p0, p1 = (u - math.cos(t_) * L / 2, v - math.sin(t_) * L / 2), (u + math.cos(t_) * L / 2, v + math.sin(t_) * L / 2)
    litter.append(seg((*p0, az(*p0) + 0.04), (*p1, az(*p1) + 0.04), ra.uniform(0.03, 0.06), 4))
litter += [seg((-1.6, 1.9, az(-1.6, 1.9) + 0.05), (-0.9, 2.6, az(-0.9, 2.6) + 0.05), 0.05, 4),               # the snapped ribs
           seg((1.5, -2.2, az(1.5, -2.2) + 0.05), (2.3, -2.0, az(2.3, -2.0) + 0.05), 0.05, 4)]
obj("AshjawLair_Ribcage_NoCol", cage, "sand_light", CA, AF)
obj("AshjawLair_Skull_NoCol", [skull], "sand_light", CA, AF)
obj("AshjawLair_Bones_NoCol", litter, "sand_light", CA, AF)
crate = []
for k, (u, v, yw, tilt) in enumerate(((-4.6, 2.4, 0.4, 0.5), (-5.4, 1.2, 1.3, -0.3), (-3.9, 3.3, 2.2, 0.9))):
    plank = rotx(box(-0.55, 0.55, -0.06, 0.06, -0.02, 0.02), tilt)
    crate.append(xform(rotz(plank, yw), Matrix.Translation((u, v, az(u, v) + 0.06))))
crate.append(xform(rotz(box(-0.4, 0.4, -0.3, 0.3, 0.0, 0.45), 0.7), Matrix.Translation((-4.9, 2.0, az(-4.9, 2.0) - 0.1))))   # the crate's crushed base
obj("AshjawLair_ShreddedCrate_NoCol", crate, "olive", CA, AF, rusty=True)
resin = [cylz(5.6 + 0.5 * k, -1.6 + 0.9 * k - 0.2 * k * k, az(5.6 + 0.5 * k, -1.6 + 0.9 * k - 0.2 * k * k) - 0.1,
              az(5.6 + 0.5 * k, -1.6 + 0.9 * k - 0.2 * k * k) + 0.12 + 0.04 * k, 0.16 + 0.05 * (k % 2), 6) for k in range(5)]
obj("AshjawLair_Resin_Glow_NoCol", resin, "coolant", CA, AF)
light("Light_AshjawLair_Resin", AF, (6.4, -0.6, az(6.4, -0.6) + 1.0), 8, (0.4, 1.0, 0.8), coll=CA, radius=0.15)
mark("RareSpawn_1", AF, (0.8, -0.6, az(0.8, -0.6)), size=1.5)

# ======================================================================= secrets out in the zone (on the existing points of interest)
def at_obj(name, du, dv_, yaw_off=0.0):
    o = bpy.data.objects[name]
    f = Frame((o.location.x, o.location.y, 0.0), o.rotation_euler.z)
    x, y = f.at(du, dv_)[:2]
    return x, y, f.yaw + yaw_off
def place(fn, n, x, y, yaw=0.0, z=None, z_from=400.0):
    zz = drop(x, y, z_from) if z is None else z
    fn(n, Frame((x, y, zz), yaw), (0.0, 0.0, 0.0))
SZ = "Zone_Secrets"
# echo logs
x, y, yw = at_obj("Hauler_Hull", -12.5, 1.8)                            # in the hauler's caved-in aft hold, under the ribs
place(datapad, 6, x, y, yw, z_from=bpy.data.objects["POI_Hauler"].location.z + 1.2)
place(datapad, 7, SUPPLY_CAMP[0] + 3.4, SUPPLY_CAMP[1] + 14.9, 0.3,
      z_from=ground(SUPPLY_CAMP[0] + 3.4, SUPPLY_CAMP[1] + 14.9) + 2.4)  # under the overturned crawler's cab
place(datapad, 8, 74.2, -75.0, 0.9)                                     # behind the worker camp's crates
place(datapad, 9, 240.4, -66.2, 1.4, z_from=-6.0)                       # the Underdeep cavern, behind a pillar
place(datapad, 12, MINING_RIG[0] + 8.6, MINING_RIG[1] + 10.6, 2.0)      # by the mining rig excavator's tracks
# caches
x, y, yw = at_obj("Hauler_Hull", -7.0, 2.4)                             # under the Wrecked Hauler: beneath a peeled-up deck plate
hzz = drop(x, y, 12.0)
place(cache, 3, x, y, yw, z=hzz)
obj("Hauler_PeeledDeckPlate", [xform(roty(box(-1.0, 1.0, -0.8, 0.8, 0.0, 0.08), math.radians(28)), Matrix.Translation((0.0, 0.0, 0.6)))],
    "floor_metal", SZ, Frame((x, y, hzz), yw), rusty=True)
# Kassius' verses
place(verse, 1, *Frame((*KASSIUS_RIG, 0), math.radians(-48)).at(-4.6, 0.6)[:2], math.radians(-48) + math.pi / 2)   # on his instrument rack
place(verse, 2, SENSOR_ARRAY[0] + 3.3, SENSOR_ARRAY[1] - 2.4, 0.18)     # sensor array, by the control hut
place(verse, 3, 258.1, -2.6, 1.9)                                       # Perimeter's Edge, propped against a gouged plate
# easter egg: a lone deactivated friendly drone, resting on a rock in the empty south-west dunes
EX, EY = -95.0, -125.0
ez = ground(EX, EY)
EF = Frame((EX, EY, ez), math.radians(35))
bm_ = bmesh.new(); bmesh.ops.create_icosphere(bm_, subdivisions=1, radius=1.0)
for vv in bm_.verts:
    vv.co += Vector(np.random.default_rng(5).uniform(-0.15, 0.15, 3))
bmesh.ops.scale(bm_, vec=(1.6, 1.3, 0.8), verts=bm_.verts)
obj("Easter_LoneDrone_Rock", [([tuple(v.co) for v in bm_.verts], [tuple(v.index for v in f.verts) for f in bm_.faces])], "rock", SZ, EF)
bm_.free()
drone = Frame(EF.at(0.0, 0.0, 0.62), math.radians(35 + 160))
body = xform(roty(lathe([(0.0, -0.22), (0.24, -0.16), (0.3, 0.0), (0.24, 0.16), (0.0, 0.22)], 10), math.radians(18)), Matrix.Translation((0, 0, 0.22)))
obj("Easter_LoneDrone_Body", [body, cylx(-0.42, 0.42, 0.0, 0.2, 0.05, 6)], "ash_grey", SZ, drone, rusty=True)
obj("Easter_LoneDrone_Fins", [box(-0.5, -0.38, -0.12, 0.12, 0.15, 0.2), box(0.38, 0.5, -0.12, 0.12, 0.15, 0.2)], "hazard", SZ, drone)
obj("Easter_LoneDrone_Optic", [xform(roty(cylx(0.24, 0.31, 0.0, 0.0, 0.09, 8), 0.0), Matrix.Rotation(math.radians(-90), 4, "Z") @ Matrix.Translation((0, 0, 0.26)))],
    "glass_dark", SZ, drone)
obj("Easter_LoneDrone_Antenna_NoCol", [seg((0.0, 0.0, 0.42), (0.05, 0.1, 0.72), 0.01, 3)], "dark_metal", SZ, drone)
obj("Easter_LoneDrone_Tag_NoCol", [xform(decal("BIP", 0.07, (0.0, 0.0, 0.0), 0.0), Matrix.Translation((0.0, -0.3, 0.24)))], "sign_paint", SZ, drone)
wmark("Easter_LoneDrone", EX, EY, ez + 0.6, size=0.8, kind="SPHERE")

# ======================================================================= Kessler Deepworks: the company that owned all of it
# the drone-core stash Vex hadn't delivered: two stamped crates of pulled memory cores in the pump's hidden room
stash = [box(-13.5, -12.65, 4.95, 5.8, PB, PB + 0.62), box(-12.55, -11.7, 4.95, 5.8, PB, PB + 0.62)]   # north-east corner, by the cot
obj("PumpStation_KesslerStash_Crates", stash, "dark_metal", CP, PF, rusty=True)
core_xy = [(x0 + 0.22 + 0.21 * i, y) for x0 in (-13.5, -12.55) for i in range(3) for y in (5.17, 5.58)]
obj("PumpStation_KesslerStash_Cores", [cylz(x, y, PB + 0.62, PB + 0.8, 0.09, 8) for x, y in core_xy], "ash_grey", CP, PF, rusty=True)
obj("PumpStation_KesslerStash_CoreLenses_NoCol", [cylz(x, y, PB + 0.8, PB + 0.81, 0.04, 6) for x, y in core_xy], "glass_dark", CP, PF)
for k, x in enumerate((-13.075, -12.125)):
    kessler_logo(f"Kessler_Stash_{k + 1}", PF, (x, 4.94, PB + 0.32), 0.0, 0.42)               # on the crate fronts, facing the room
mark("Lore_KesslerStash", PF, (-12.6, 4.45, PB), size=0.5, kind="CUBE")
# the Relay Station's one live screen: the handshake loop (Godot: scripts/world/screen_loop.gd) and where you read it
mark("Lore_KesslerScreen", LF, (1.4, 3.25, 1.25), 0.0, 0.4, "PLAIN_AXES")
mark("Lore_KesslerHandshake", LF, (1.4, 3.05, 0.86), 0.0, 0.4, "CUBE")
# the Workers' Block: company housing posters (common room, upstairs) and the mark on Vex's Kessler-issue safe
kessler_poster("Kessler_Poster_WB_Common", BF, (-2.0, -5.84, 1.7), math.pi / 2, ["DIG DEEP. BUILD TOGETHER.", "A KESSLER COMPANY TOWN"])
kessler_poster("Kessler_Poster_WB_Upstairs", BF, (0.6, 5.84, H2 + 1.45), -math.pi / 2, ["SAFETY IS PRODUCTIVITY", "SHAFT NINE: 212 DAYS WITHOUT INCIDENT"])
kessler_logo("Kessler_WB_Safe", BF, (7.985, 5.2, H2 + 0.8), math.pi / 2 + math.pi, 0.4)
# the Clinic: Kessler Medical's notice in the ward, the mark by the welded isolation door and over the front door
kessler_poster("Kessler_Poster_Clinic_Ward", QF, (-8.84, -3.2, 1.7), 0.0, ["KESSLER MEDICAL", "REPORT ALL SYMPTOMS", "DO NOT DISCUSS WITH FAMILY"])
kessler_logo("Kessler_Clinic_Isolation", QF, (4.44, 0.7, 2.0), math.pi + math.pi / 2, 0.5)
kessler_logo("Kessler_Clinic_Front", QF, (-2.6, -6.17, 2.6), 0.0, 0.7)
# the old machinery: half the rusted iron in the Reaches still carries the mark
kessler_stamp_on("Kessler_MiningRig_Excavator", "MiningRig_Excavator_Body", 0.55)
kessler_stamp_on("Kessler_MiningRig_Winch", "MiningRig_Winch", 0.7, 8.0, 0.7)
kessler_stamp("Kessler_Foundry_Furnace_1", "Foundry_Furnace_1", (147.15, 69.85, 9.5), 10.0, 1.2)
kessler_stamp("Kessler_Foundry_Furnace_2", "Foundry_Furnace_2", (160.3, 63.75, 9.5), 10.0, 1.2)
kessler_stamp_on("Kessler_Hauler_Hull", "Hauler_Hull", 0.6, 30.0, 1.6)
kessler_stamp_on("Kessler_SupplyCamp_Crawler", "SupplyCamp_Crawler_Hull", 0.5, 10.0, 0.8)
kessler_stamp("Kessler_PumpStation_Casing", "PumpStation_Machinery", tuple(PF.at(-1.0, -2.5, PB + 1.6)), 2.5, 0.5)

# ======================================================================= Discovery_<Name> trigger empties at every named location
DISCOVERIES = ["SupplyCamp", "WorkerCamp", "Foundry", "MiningRig", "Hauler", "SensorArray", "PerimeterEdge", "KassiusRig",
               "Cavern", "UnderdeepEntrance", "WorkersBlock", "PumpStation", "RelayStation", "QuarantineClinic"]
for nm in DISCOVERIES:
    p = bpy.data.objects["POI_" + nm].location
    wmark("Discovery_" + nm, p.x, p.y, p.z, size=3.0, kind="CIRCLE")
wmark("Discovery_CanyonCave", *bpy.data.objects["Secret_CanyonCave"].location, size=3.0, kind="CIRCLE")
wmark("Discovery_DryReservoir", RX, RY, rz + 0.05, size=3.0, kind="CIRCLE")

fix_normals([n for n in NEW if not n.startswith("Terrain_")])
finish()
print("[zone_buildings] secrets:", len(SECRETS), sorted(n for n, _ in SECRETS))
print("[zone_buildings] Kessler traces:", len(KESSLER), KESSLER)
print("[zone_buildings] markers:", sorted(o.name for o in bpy.data.collections[MK].objects
                                          if o.name.startswith(("LooterSpawn", "BossSpawn", "Secret_", "RareSpawn", "Discovery_", "POI_"))))
