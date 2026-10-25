## Ashen Reaches: the two field quest hubs (docs/LEVELING.md; where they stand: zone_layout.py). Runs after
## zone_buildings.py (zone_build.py step 5); re-runnable (it removes what it made before).
##   Breaker's Yard (levels 4-8, west, ~235 m out on the west road): a fortified camp of scrappers and ship-breakers --
##       a patchwork wall of hull plates round a yard (gates east to the station road, west up to the Sensor Array,
##       south down the track to the dry reservoir), a gantry over a hull section, the scrap heap, a repair shack with
##       its bench, Quartermaster Nell's stall, Vosk's still, bunk tents, the Watch's radio table, a watchtower, the
##       Wanted Board, the fire (RestSpot_BreakersYard). The Worker Camp's crews moved out here when the drones turned:
##       their NPC_* empties stand in the yard now, with the Watch sergeant, and three gate guards (GuardPost_Yard*_Gate).
##   Waystation Four (levels 8-13, east, ~325 m out beyond the crevasse): an old Kessler Deepworks roadside post the
##       Watch and a handful of Ashfall people took back and walled in -- the prefab cabin with the company mark, the
##       scrapper's awning and counter, fuel drums, the comms mast, the generator, a concrete T-wall round it all (gates
##       west to the Foundry road, north to the Workers' Block track, south to the Clinic track), a watchtower, the
##       infirmary prefab, the Wanted Board, floodlights, the fire (RestSpot_Waystation), the company sign over the west
##       gate; POI_Waystation, Discovery_Waystation, its NPC_* empties and three gate guards (GuardPost_Waystation*_Gate).
## NPC empties: +Y (Blender) is the way the NPC faces (data/npc_roster.cfg, scripts/npc/npc_spawner.gd). Guard posts
## named GuardPost_<Gate>_Gate are gates the guards defend (scripts/npc/guard_3d.gd GATE_ZONE).
## The Worker Camp (zone_pois.py builds its tents) is a plain location again: nobody lives there now.
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_lib.py").read())
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_layout.py").read())
rng = np.random.default_rng(4242)
MK = "Zone_Markers"
CW = "POI_Waystation"
CY = "POI_BreakersYard"
CH = "Zone_FieldHubs"

# ======================================================================= start clean
for c in (CW, CY, CH):
    if c in bpy.data.collections:
        for o in list(bpy.data.collections[c].objects):
            remove(o.name)
for o in list(bpy.data.collections[MK].objects):
    if o.name in ("POI_Waystation", "Discovery_Waystation", "RestSpot_WorkerCamp", "RestSpot_Waystation", "POI_BreakersYard",
                  "Discovery_BreakersYard", "RestSpot_BreakersYard") or o.name.startswith("GuardPost_"):
        remove(o.name)
for nm in ("Terrain_Pad_Waystation", "Terrain_Pad_BreakersYard"):
    remove(nm)


def face(x, y, tx, ty):
    """The empty yaw that turns its +Y towards (tx, ty)."""
    return math.atan2(-(tx - x), ty - y)


def npc(name, coll, F, lx, ly, tlx, tly, kind, z):
    """An NPC_* empty at frame-local (lx, ly), facing frame-local (tlx, tly)."""
    p, t = F.at(lx, ly, 0.0), F.at(tlx, tly, 0.0)
    e = empty(name, WORLD, (p.x, p.y, z), face(p.x, p.y, t.x, t.y), coll)
    e["spawn_kind"] = "npc"
    e["role"] = kind
    return e


def guard_post(name, F, lx, ly, tlx, tly, z):
    """A GuardPost_* empty (as in the station's Guard_Markers: +Y the way the guard looks)."""
    p, t = F.at(lx, ly, 0.0), F.at(tlx, tly, 0.0)
    return empty(name, WORLD, (p.x, p.y, z), face(p.x, p.y, t.x, t.y), MK, "SINGLE_ARROW", 1.0)


def chevrons(size, depth):
    """The Kessler mark (zone_buildings.py _chevrons): two stacked chevrons in the XZ plane facing -Y."""
    out = []
    L, t = size * 0.62, size * 0.15
    for zc in (-0.16 * size, 0.12 * size):
        for sgn in (-1, 1):
            bar = roty(box(-L / 2, L / 2, -depth, 0.0, -t / 2, t / 2), sgn * math.radians(38))
            out.append(xform(bar, Matrix.Translation((sgn * L * 0.39, 0.0, zc))))
    return out


def text_face(s, size, at):
    """Text standing up in the XZ plane (reading along +x, facing -Y) centred at `at`."""
    cu = bpy.data.curves.new("TmpText", "FONT")
    cu.body = s
    cu.size = size
    cu.extrude = 0.004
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
    m = Matrix.Translation(Vector(at)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    return xform((v, f), m)


def run_pieces(x0, y0, x1, y1, gaps, piece, make):
    """Lay pieces along the straight run (x0, y0) -> (x1, y1) (frame-local), about `piece` m each, leaving out the
    stretches in `gaps` [(a, b)] (metres along the run). make(k, centre, direction, length) returns piece k's parts."""
    a, b = Vector((x0, y0)), Vector((x1, y1))
    L = (b - a).length
    d = (b - a) / L
    parts = []
    n = max(1, int(round(L / piece)))
    for k in range(n):
        s0, s1 = L * k / n, L * (k + 1) / n
        segs = [(s0, s1)]
        for g0, g1 in gaps:
            segs = [q for s_, e_ in segs for q in ((s_, min(e_, g0)), (max(s_, g1), e_)) if q[1] - q[0] > 0.6]
        for s_, e_ in segs:
            parts += make(k, a + d * (s_ + e_) / 2, d, e_ - s_)
    return parts


def plate(k, c, d, length, h, t):
    """A wall plate (box) centred at c along d, `length` long, h tall, t thick; every other one sits 2 cm proud and
    1 cm longer, so neighbours overlap without sharing faces (outpost_import.gd welds shared faces into fragments)."""
    off = 0.02 if k % 2 else 0.0
    L = length / 2 + (0.01 if k % 2 else 0.0)
    p = box(-L, L, -t / 2 + off, t / 2 + off, 0.0, h)
    return [xform(p, Matrix.Translation((c.x, c.y, 0.0)) @ Matrix.Rotation(math.atan2(d.y, d.x), 4, "Z"))]


def fire_pit(prefix, coll, F, fx, fy, benches=(200, 270, 340)):
    """Stones, ash, a few logs, log benches round it and the fire's light."""
    stones = [cylz(fx + 0.7 * math.cos(a), fy + 0.7 * math.sin(a), -0.05, 0.18, 0.16, 6, 0.1) for a in np.linspace(0, 6.28, 9)[:-1]]
    obj(prefix + "_FirePit", stones, "rock", coll, F)
    obj(prefix + "_FirePit_Ash_NoCol", [cylz(fx, fy, -0.02, 0.03, 0.55, 10)], "ash_grey_dark", coll, F, dark_variant=True)
    obj(prefix + "_FirePit_Logs_NoCol", [xform(cylx(-0.45, 0.45, 0.0, 0.0, 0.07, 6), Matrix.Translation((fx, fy, 0.1)) @ Matrix.Rotation(a, 4, "Z"))
                                         for a in (0.3, 1.4, 2.5)], "wood_dark", coll, F)
    obj(prefix + "_Benches", [xform(box(-1.0, 1.0, -0.2, 0.2, 0.0, 0.4),
                                    Matrix.Translation((fx + 2.4 * math.cos(D(a)), fy + 2.4 * math.sin(D(a)), 0.0)) @ Matrix.Rotation(D(a) + math.pi / 2, 4, "Z"))
                              for a in benches], "wood_dark", coll, F)
    light("Light_%s_Fire" % prefix, F, (fx, fy, 0.7), 25, (1.0, 0.55, 0.25), coll=coll, radius=0.2)


def lamp_pole(name, coll, F, x, y, h=5.2, energy=60):
    obj(name, [cylz(x, y, 0.0, h, 0.07, 6), box(x - 0.45, x + 0.45, y - 0.12, y + 0.12, h - 0.1, h + 0.05)], "dark_metal", coll, F, rusty=True)
    obj(name + "_Lamp_NoCol", [box(x - 0.35, x + 0.35, y - 0.1, y + 0.1, h - 0.18, h - 0.1)], "bulb", coll, F)
    light("Light_" + name, F, (x, y, h - 0.4), energy, (1.0, 0.78, 0.55), coll=coll, radius=0.15)


def watchtower(name, coll, F, x, y, h=4.2, w=1.6, tone="dark_metal"):
    """Four splayed legs, a deck at h with rails, a roof, a ladder up the -y side (decoration: not climbable) and a lamp."""
    legs = [seg((x + sx * (w + 0.35), y + sy * (w + 0.35), 0.0), (x + sx * w, y + sy * w, h + 1.3), 0.09, 6) for sx in (-1, 1) for sy in (-1, 1)]
    braces = [seg((x - w - 0.2, y + sy * (w + 0.2), 1.6), (x + w + 0.2, y + sy * (w + 0.2), 3.2), 0.05, 4) for sy in (-1, 1)]
    obj(name + "_Frame", legs + braces, tone, coll, F, rusty=True)
    obj(name + "_Deck", [box(x - w - 0.2, x + w + 0.2, y - w - 0.2, y + w + 0.2, h, h + 0.15)], "floor_metal", coll, F, rusty=True)
    obj(name + "_Rail_NoCol", [box(x - w - 0.2, x + w + 0.2, y + sy * (w + 0.15) - 0.04, y + sy * (w + 0.15) + 0.04, h + 0.15, h + 1.15) for sy in (-1, 1)]
        + [box(x + sx * (w + 0.15) - 0.04, x + sx * (w + 0.15) + 0.04, y - w - 0.2, y + w + 0.2, h + 0.15, h + 1.15) for sx in (-1, 1)],
        "rust", coll, F)
    obj(name + "_Roof_NoCol", [box(x - w - 0.5, x + w + 0.5, y - w - 0.5, y + w + 0.5, h + 2.3, h + 2.42)], "olive", coll, F, rusty=True)
    obj(name + "_Ladder_NoCol", [box(x - 0.35, x - 0.3, y - w - 0.25, y - w - 0.2, 0.0, h + 0.2), box(x + 0.3, x + 0.35, y - w - 0.25, y - w - 0.2, 0.0, h + 0.2)]
        + [box(x - 0.35, x + 0.35, y - w - 0.25, y - w - 0.2, z, z + 0.04) for z in np.arange(0.3, h, 0.35)], "dark_metal", coll, F)
    light("Light_%s_Lamp" % name, F, (x, y, h + 2.1), 45, (1.0, 0.8, 0.6), coll=coll, radius=0.12)


def wanted_board(name, coll, F, x, y, facing):
    """Two posts and a plank board with the bills pinned to it; its front faces -Y turned by `facing` (frame-local)."""
    BF = Frame(F.at(x, y, 0.0), F.yaw + facing)
    obj(name + "_Posts", [cylz(-0.9, 0.0, 0.0, 2.4, 0.06, 6), cylz(0.9, 0.0, 0.0, 2.4, 0.06, 6)], "wood_dark", coll, BF)
    obj(name + "_Board", [box(-1.05, 1.05, -0.04, 0.04, 0.9, 2.2)], "wood", coll, BF, rusty=True)
    bills = [box(bx - 0.2, bx + 0.2, -0.07, -0.045, bz - 0.25, bz + 0.25) for bx, bz in ((-0.6, 1.75), (0.0, 1.8), (0.55, 1.65), (-0.35, 1.2), (0.4, 1.15))]
    obj(name + "_Bills_NoCol", bills, "sign_paint", coll, BF)
    obj(name + "_Title_NoCol", [text_face("WANTED", 0.16, (0.0, -0.075, 2.08))], "dark_metal", coll, BF)
    return BF


# ======================================================================= Breaker's Yard
YX, YY = YARD
ytop = sand_pad("BreakersYard", YX, YY, 21.0, 18.0, 0.0, CY)
YF = Frame((YX, YY, ytop), 0.0)
HX_, HY_ = 19.0, 16.0                                   # the wall's half extents (local x east, y north)
# the wall: a patchwork of hull plates and sheet steel on steel posts, gates east (the station road), west (up to the
# Sensor Array) and south (the track to the dry reservoir)
TONES = ["rust", "ash_grey", "olive", "dark_metal", "rust", "ash_grey_dark"]
wall_runs = {
    "N": ((-HX_, HY_), (HX_, HY_), []),
    "S": ((-HX_, -HY_), (HX_, -HY_), [(HX_ - 6.5, HX_ + 0.5)]),               # gap x -6.5 .. 0.5
    "E": ((HX_, -HY_), (HX_, HY_), [(HY_ - 2.5, HY_ + 4.5)]),                 # gap y -2.5 .. 4.5
    "W": ((-HX_, -HY_), (-HX_, HY_), [(HY_ - 1.5, HY_ + 5.5)]),               # gap y -1.5 .. 5.5
}
for side, ((x0, y0), (x1, y1), gaps) in wall_runs.items():
    by_tone = {}

    def mk(k, c, d, length):
        part = plate(k, c, d, length + 0.05, 2.6 + 0.6 * rng.random(), 0.22)
        by_tone.setdefault(TONES[(k * 7 + len(side)) % len(TONES)], []).extend(part)
        return part
    run_pieces(x0, y0, x1, y1, gaps, 2.4, mk)
    for tone, parts in by_tone.items():
        obj(f"BreakersYard_Wall_{side}_{tone}", parts, tone, CY, YF, rusty=True)
    posts = run_pieces(x0, y0, x1, y1, [(g0 - 0.3, g1 + 0.3) for g0, g1 in gaps], 4.8,
                       lambda k, c, d, length: [cylz(c.x + d.x * length / 2, c.y + d.y * length / 2, 0.0, 3.4, 0.11, 6)])
    obj(f"BreakersYard_WallPosts_{side}_NoCol", posts, "dark_metal", CY, YF, rusty=True)
    stripes = run_pieces(x0, y0, x1, y1, gaps, 7.2, lambda k, c, d, length: [
        xform(box(-0.6, 0.6, -0.13, -0.12, 1.0, 1.4), Matrix.Translation((c.x, c.y, 0.0)) @ Matrix.Rotation(math.atan2(d.y, d.x), 4, "Z"))] if k % 2 == 0 else [])
    obj(f"BreakersYard_WallStripes_{side}_NoCol", stripes, "hazard", CY, YF)
# gate frames: two tall posts and a beam over each way in; the yard's name over the east gate
for gname, (ax, ay), (bx_, by_) in (("East", (HX_, -2.7), (HX_, 4.7)), ("West", (-HX_, -1.7), (-HX_, 5.7)), ("South", (-6.7, -HY_), (0.7, -HY_))):
    obj(f"BreakersYard_Gate_{gname}", [cylz(ax, ay, 0.0, 4.6, 0.16, 8), cylz(bx_, by_, 0.0, 4.6, 0.16, 8)], "dark_metal", CY, YF, rusty=True)
    obj(f"BreakersYard_Gate_{gname}_Beam_NoCol", [seg((ax, ay, 4.3), (bx_, by_, 4.3), 0.14, 6)], "rust", CY, YF)
SF = Frame(YF.at(HX_ + 0.25, 1.0, 0.0), D(90))
obj("BreakersYard_Sign_NoCol", [box(-2.6, 2.6, -0.04, 0.04, 3.55, 4.15)], "ash_grey", CY, SF, rusty=True)
obj("BreakersYard_SignText_NoCol", [text_face("BREAKER'S YARD", 0.34, (0.0, -0.06, 3.85))], "dark_metal", CY, SF)
# the gantry over a hull section: two A-frames and a beam, the hook on its chain, the hull half sunk in the sand
GX0, GX1, GY = -16.0, -7.5, 5.0
legs = [seg((gx, GY + sy * 2.2, 0.0), (gx, GY, 6.6), 0.15, 6) for gx in (GX0, GX1) for sy in (-1, 1)]
obj("BreakersYard_Gantry_Legs", legs, "hazard", CY, YF, rusty=True)
obj("BreakersYard_Gantry_Beam", [box(GX0 - 0.4, GX1 + 0.4, GY - 0.25, GY + 0.25, 6.5, 7.0)], "hazard", CY, YF, rusty=True)
obj("BreakersYard_Gantry_Trolley_NoCol", [box(-12.6, -11.4, GY - 0.4, GY + 0.4, 6.1, 6.5)], "dark_metal", CY, YF)
obj("BreakersYard_Gantry_Chain_NoCol", [seg((-12.0, GY, 6.1), (-12.0, GY, 3.4), 0.03, 4),
                                        xform(ring(0, 0, -0.06, 0.06, 0.18, 0.3, 8), Matrix.Translation((-12.0, GY, 3.2)) @ Matrix.Rotation(math.pi / 2, 4, "X"))],
    "dark_metal", CY, YF)
obj("BreakersYard_HullSection", [cylx(-15.2, -8.4, GY, 0.1, 1.7, 12)], "ash_grey", CY, YF, rusty=True)
obj("BreakersYard_HullSection_Ribs_NoCol", [xform(ring(0, 0, -0.12, 0.12, 1.66, 1.82, 14), Matrix.Translation((x, GY, 0.1)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
                                            for x in (-14.4, -12.6, -10.8, -9.0)], "rust", CY, YF)
# the scrap heap (north-west corner): plates, drums, a girder and a drone shell thrown together; one invisible box
# blocks it (the pieces themselves are decoration)
heap = []
for k in range(26):
    x, y = rng.uniform(-17.2, -11.0), rng.uniform(9.6, 14.8)
    hz = 2.4 * (1.0 - abs(x + 14.1) / 3.6) * (1.0 - abs(y - 12.2) / 3.0)
    s = rng.uniform(0.5, 1.4)
    heap.append(xform(cbox(0, 0, 0, s * 1.6, s * 1.0, s * 0.25), Matrix.Translation((x, y, max(0.1, hz * rng.uniform(0.3, 1.0))))
                      @ Matrix.Rotation(rng.uniform(0, 6.28), 4, "Z") @ Matrix.Rotation(rng.uniform(-0.6, 0.6), 4, "X")))
obj("BreakersYard_ScrapHeap_Plates_NoCol", heap, "rust", CY, YF)
obj("BreakersYard_ScrapHeap_Drums_NoCol", [xform(cylz(0, 0, -0.45, 0.45, 0.3, 10), Matrix.Translation((x, y, 0.3)) @ Matrix.Rotation(r, 4, "X"))
                                           for x, y, r in ((-11.0, 9.4, 1.57), (-12.0, 10.0, 0.2), (-16.4, 9.2, 1.3))], "olive", CY, YF, rusty=True)
obj("BreakersYard_ScrapHeap_Girder_NoCol", [xform(p, Matrix.Translation((-17.0, 10.5, 0.5)) @ Matrix.Rotation(D(25), 4, "Z") @ Matrix.Rotation(D(14), 4, "Y"))
                                            for p in truss(7.0, 0.6, 0.6, 4, 0.05)], "dark_metal", CY, YF)
obj("BreakersYard_ScrapHeap_DroneShell_NoCol", [xform(lathe([(0.0, 0.0), (0.5, 0.05), (0.62, 0.32), (0.0, 0.36)], 8), Matrix.Translation((-13.4, 11.6, 1.6)) @ Matrix.Rotation(1.1, 4, "X"))],
    "ash_grey_dark", CY, YF, rusty=True)
obj("BreakersYard_ScrapHeap_InvisibleCol", [box(-17.4, -10.6, 9.2, 15.2, 0.0, 2.2)], "ash_grey", CY, YF)
# the repair shack (north side, open to the yard): three walls and a roof, the bench and the tool board inside
RX0, RX1, RY0, RY1 = 1.0, 9.0, 9.4, 14.6
obj("BreakersYard_Shack_Walls", [box(RX0, RX1, RY1 - 0.2, RY1, 0.0, 2.9), box(RX0 - 0.01, RX0 + 0.2, RY0, RY1 + 0.01, 0.0, 2.9),
                                 box(RX1 - 0.2, RX1 + 0.01, RY0, RY1 + 0.01, 0.0, 2.88)], "ash_grey", CY, YF, rusty=True)
obj("BreakersYard_Shack_Roof", [box(RX0 - 0.3, RX1 + 0.3, RY0 - 0.6, RY1 + 0.3, 2.9, 3.05)], "rust", CY, YF, rusty=True)
obj("BreakersYard_Shack_Bench", [box(2.0, 6.4, RY1 - 1.0, RY1 - 0.2, 0.85, 0.95), box(2.1, 2.3, RY1 - 0.9, RY1 - 0.3, 0.0, 0.85),
                                 box(6.1, 6.3, RY1 - 0.9, RY1 - 0.3, 0.0, 0.85)], "wood", CY, YF, rusty=True)
obj("BreakersYard_Shack_Vise_NoCol", [box(5.4, 5.8, RY1 - 0.9, RY1 - 0.6, 0.95, 1.2), box(2.6, 3.4, RY1 - 0.9, RY1 - 0.4, 0.95, 1.05)], "dark_metal", CY, YF)
obj("BreakersYard_Shack_ToolBoard_NoCol", [box(2.2, 6.2, RY1 - 0.22, RY1 - 0.2, 1.3, 2.3)], "wood_dark", CY, YF)
obj("BreakersYard_Shack_Tools_NoCol", [box(x, x + 0.06, RY1 - 0.25, RY1 - 0.22, 1.5, 2.1) for x in np.arange(2.5, 6.0, 0.4)], "dark_metal", CY, YF)
obj("BreakersYard_Shack_Welder", [box(7.2, 8.4, RY1 - 1.2, RY1 - 0.3, 0.0, 1.0), cylz(7.8, RY1 - 0.75, 1.0, 1.6, 0.18, 8)], "olive", CY, YF, rusty=True)
obj("BreakersYard_Shack_Sign_NoCol", [box(3.0, 7.0, RY0 - 0.62, RY0 - 0.6, 2.35, 2.85)], "ash_grey_dark", CY, YF, rusty=True)
obj("BreakersYard_Shack_SignText_NoCol", [text_face("REPAIRS", 0.3, (5.0, RY0 - 0.64, 2.6))], "amber", CY, YF)
light("Light_BreakersYard_Shack_Interior_1", YF, (5.0, 12.0, 2.6), 30, (0.85, 0.9, 1.0), coll=CY, radius=0.1)
# the Watch's radio table by the east gate
obj("BreakersYard_RadioTable", [box(11.6, 14.4, 6.2, 7.2, 0.78, 0.86), box(11.7, 11.85, 6.3, 7.1, 0.0, 0.78), box(14.15, 14.3, 6.3, 7.1, 0.0, 0.78)],
    "olive", CY, YF, rusty=True)
obj("BreakersYard_Radio_NoCol", [box(12.0, 12.7, 6.4, 6.9, 0.86, 1.2), cylz(12.6, 6.5, 1.2, 2.0, 0.015, 4)], "dark_metal", CY, YF)
obj("BreakersYard_Radio_Screen_NoCol", [box(12.1, 12.6, 6.39, 6.4, 0.95, 1.12)], "screen", CY, YF)
obj("BreakersYard_RadioTable_Map_NoCol", [box(13.0, 14.2, 6.35, 7.05, 0.86, 0.87)], "sand_light", CY, YF)
# Nell's stall (east side, south of the gate): awning, counter, crates behind her
obj("BreakersYard_Stall_Poles", [cylz(x, y, 0.0, 2.6, 0.06, 6) for x in (11.0, 15.6) for y in (-8.8, -3.2)], "wood_dark", CY, YF)
obj("BreakersYard_Stall_Canvas_NoCol", [box(10.7, 15.9, -9.1, -2.9, 2.6, 2.66)], "sand_light", CY, YF)
obj("BreakersYard_Stall_Counter", [box(11.4, 12.2, -8.0, -4.0, 0.0, 1.0)], "wood", CY, YF, rusty=True)
obj("BreakersYard_Stall_Crates", [cbox(15.0, -8.0, 0.4, 0.8, 0.8, 0.8), cbox(15.1, -7.1, 0.35, 0.7, 0.7, 0.7), cbox(15.0, -7.9, 1.15, 0.6, 0.6, 0.6),
                                  cbox(15.0, -4.2, 0.4, 0.8, 0.8, 0.8)], "olive", CY, YF, rusty=True)
obj("BreakersYard_Stall_Goods_NoCol", [cbox(11.8, y, 1.08, 0.3, 0.3, 0.16) for y in (-7.4, -6.6, -5.0)], "dark_metal", CY, YF)
# Vosk's still (south-east): a drum on a fire box, the copper coil, jugs
obj("BreakersYard_Still", [cylz(8.0, -12.4, 0.5, 1.6, 0.42, 10), box(7.4, 8.6, -13.0, -11.8, 0.0, 0.5)], "rust", CY, YF, rusty=True)
obj("BreakersYard_Still_Coil_NoCol", [seg((8.0, -12.4, 1.6), (8.0, -12.4, 2.0), 0.04, 4), seg((8.0, -12.4, 2.0), (9.2, -12.6, 1.6), 0.04, 4)]
    + [xform(ring(0, 0, -0.025, 0.025, 0.18, 0.23, 8), Matrix.Translation((9.4, -12.6, z))) for z in (0.6, 0.8, 1.0, 1.2, 1.4)], "amber", CY, YF)
obj("BreakersYard_Still_Jugs_NoCol", [cylz(x, -13.4, 0.0, 0.4, 0.13, 8) for x in (7.0, 7.4, 9.0)], "glass_dark", CY, YF)
# bunk tents along the south wall
for k, (tx, ty, tone) in enumerate(((-15.0, -12.2, "olive"), (-10.4, -12.2, "sand_light")), 1):
    TF = Frame(YF.at(tx, ty, 0.0), D(90))
    tent = prism([(-1.4, 0), (1.4, 0), (0, 1.7)], 0, 1)
    tent = (tuple((p[0], p[2] * 3.2 - 1.6, p[1]) for p in tent[0]), tent[1])      # stand the triangle up, 3.2 m long
    obj(f"BreakersYard_Tent_{k}", [tent], tone, CY, TF)
    obj(f"BreakersYard_Tent_{k}_Poles", [cylz(0, y_, 0, 1.75, 0.04, 5) for y_ in (-1.6, 1.6)], "wood_dark", CY, TF)
# generator, lamp poles, a watchtower in the north-east corner
obj("BreakersYard_Generator", [box(-4.2, -2.0, 13.0, 14.6, 0.0, 1.2), cylz(-2.5, 14.2, 1.2, 2.0, 0.12, 6)], "olive", CY, YF, rusty=True)
for k, (lx, ly) in enumerate(((-17.6, -15.0), (17.0, -14.0), (-6.0, 14.2), (17.0, 9.0)), 1):
    lamp_pole(f"BreakersYard_LampPole_{k}", CY, YF, lx, ly)
watchtower("BreakersYard_Watchtower", CY, YF, 15.6, 12.6)
# the fire and its benches (the rest spot), a lantern, the Wanted Board by the east gate (facing into the yard)
FX, FY = -1.0, -3.0
fire_pit("BreakersYard", CY, YF, FX, FY)
obj("BreakersYard_Lantern", [cylz(2.2, -0.8, 0.0, 2.2, 0.05, 6), cylz(2.2, -0.8, 2.2, 2.45, 0.1, 6)], "bulb", CY, YF)
light("Light_BreakersYard_Lantern", YF, (2.2, -0.8, 2.6), 40, (1.0, 0.72, 0.42), coll=CY, radius=0.1)
wanted_board("BreakersYard_WantedBoard", CY, YF, 12.6, -0.6, D(-90))
# the people: the camp boss by the fire, Nell behind her counter, Vosk at his still, Rosa on the fire's bench, Ansel
# by the gantry, the Watch sergeant at the radio table; the board's terminal in front of it
for name, lx, ly, tlx, tly, kind in [("NPC_CampBoss", 3.4, 0.6, FX, FY, "questgiver"),
                                     ("NPC_CampQuartermaster", 13.6, -6.0, 9.0, -6.0, "vendor"),
                                     ("NPC_StillRunner", 8.0, -10.0, 4.0, -6.0, "questgiver"),
                                     ("NPC_OffDutyRosa", -4.2, -4.8, FX, FY, "questgiver"),
                                     ("NPC_WorkerAnsel", -6.4, 1.0, FX, FY, "questgiver"),
                                     ("NPC_YardSergeant", 13.0, 8.6, 6.0, 2.0, "questgiver"),
                                     ("NPC_WantedBoard_Yard", 11.9, -0.6, 6.0, -0.6, "interactable")]:
    npc(name, CY, YF, lx, ly, tlx, tly, kind, ytop)
for name, lx, ly, tlx, tly in [("GuardPost_YardEast_Gate", 20.6, 6.4, 40.0, 6.4), ("GuardPost_YardWest_Gate", -20.6, -3.4, -40.0, -3.4),
                               ("GuardPost_YardSouth_Gate", 2.6, -17.4, 2.6, -40.0)]:
    guard_post(name, YF, lx, ly, tlx, tly, ytop)                       # (just outside each gate, on the pad's flat top)
pf = YF.at(FX, FY, 0.0)
empty("RestSpot_BreakersYard", WORLD, (pf.x, pf.y, ytop), 0.0, MK, "CIRCLE", 6.0)
marker("POI_BreakersYard", YX, YY - 1.0, MK, z=ytop)
empty("Discovery_BreakersYard", WORLD, (YX, YY - 1.0, ytop), 0.0, MK, "CIRCLE", 3.0)

# ======================================================================= Waystation Four
SX, SY = WAYSTATION
top = sand_pad("Waystation", SX, SY, 22.0, 18.0, 0.0, CW)
F = Frame((SX, SY, top), 0.0)
WX_, WY_ = 20.0, 16.0
# the T-wall: Kessler prefab concrete segments (a wide foot, a tall stem), gates west (the Foundry road), north (the
# Workers' Block track) and south (the Clinic track)
tw_runs = {
    "N": ((-WX_, WY_), (WX_, WY_), [(WX_ - 2.5, WX_ + 4.5)]),
    "S": ((-WX_, -WY_), (WX_, -WY_), [(WX_ - 2.5, WX_ + 4.5)]),
    "E": ((WX_, -WY_), (WX_, WY_), []),
    "W": ((-WX_, -WY_), (-WX_, WY_), [(WY_ - 3.0, WY_ + 4.0)]),
}
for side, ((x0, y0), (x1, y1), gaps) in tw_runs.items():
    obj(f"Waystation_TWall_{side}", run_pieces(x0, y0, x1, y1, gaps, 2.0, lambda k, c, d, length:
        plate(k, c, d, length - 0.06, 3.5, 0.32) + plate(k + 1, c, d, length - 0.1, 0.45, 1.3)), "concrete", CW, F, rusty=True)
    obj(f"Waystation_TWall_{side}_Stripe_NoCol", run_pieces(x0, y0, x1, y1, gaps, 6.0, lambda k, c, d, length: [
        xform(box(-0.9, 0.9, -0.18, -0.165, 2.5, 2.75), Matrix.Translation((c.x, c.y, 0.0)) @ Matrix.Rotation(math.atan2(d.y, d.x), 4, "Z"))]),
        "hazard", CW, F)
for gname, (ax, ay), (bx_, by_) in (("West", (-WX_, -3.2), (-WX_, 4.2)), ("North", (-2.7, WY_), (4.7, WY_)), ("South", (-2.7, -WY_), (4.7, -WY_))):
    obj(f"Waystation_Gate_{gname}", [box(ax - 0.3, ax + 0.3, ay - 0.3, ay + 0.3, 0.0, 4.4), box(bx_ - 0.3, bx_ + 0.3, by_ - 0.3, by_ + 0.3, 0.0, 4.4)],
        "concrete", CW, F, rusty=True)
    obj(f"Waystation_Gate_{gname}_Beam_NoCol", [seg((ax, ay, 4.2), (bx_, by_, 4.2), 0.16, 6)], "dark_metal", CW, F, rusty=True)
GS = Frame(F.at(-WX_ - 0.35, 0.5, 0.0), D(-90))
obj("Waystation_GateSign_NoCol", [box(-2.4, 2.4, -0.04, 0.04, 3.45, 4.05)], "ash_grey", CW, GS, rusty=True)
obj("Waystation_GateSign_Text_NoCol", [text_face("WAYSTATION 4", 0.32, (0.0, -0.06, 3.84))], "dark_metal", CW, GS)
obj("Waystation_GateSign_Mark_NoCol", [xform(c, Matrix.Translation((-2.0, -0.06, 3.75))) for c in chevrons(0.4, 0.01)], "hazard", CW, GS)
# the prefab cabin (closed: the company locked it when they left; the Watch uses its porch), roof, door, windows, mark
CY0 = 4.0
obj("Waystation_Cabin", [box(-7.0, -1.0, CY0 + 2.0, CY0 + 6.0, -0.4, 2.8)], "concrete", CW, F, rusty=True)
obj("Waystation_Cabin_Roof", [box(-7.25, -0.75, CY0 + 1.75, CY0 + 6.25, 2.8, 3.0)], "dark_metal", CW, F, rusty=True)
obj("Waystation_Cabin_Door_NoCol", [box(-4.6, -3.4, CY0 + 1.97, CY0 + 2.0, 0.0, 2.1)], "dark_metal", CW, F, rusty=True)
obj("Waystation_Cabin_Windows_NoCol", [box(-6.5, -5.3, CY0 + 1.97, CY0 + 2.0, 1.1, 1.9), box(-2.7, -1.5, CY0 + 1.97, CY0 + 2.0, 1.1, 1.9)], "glass_dark", CW, F)
obj("Waystation_Cabin_Mark_NoCol", [xform(c, Matrix.Translation((-4.0, CY0 + 1.96, 2.45))) for c in chevrons(0.5, 0.01)], "hazard", CW, F)
obj("Waystation_Cabin_Sign_NoCol", [box(-6.6, -1.4, CY0 + 1.95, CY0 + 1.97, 2.2, 2.7)], "ash_grey", CW, F, rusty=True)
obj("Waystation_Cabin_SignText_NoCol", [text_face("KESSLER WAYSTATION 4", 0.28, (-4.0, CY0 + 1.94, 2.45))], "dark_metal", CW, F)
# the scrapper's awning: four poles, a canvas roof, a counter and crates behind it
obj("Waystation_Awning_Poles", [cylz(x, y, 0.0, 2.55, 0.06, 6) for x in (0.5, 5.5) for y in (CY0 + 0.9, CY0 + 5.1)], "wood_dark", CW, F)
obj("Waystation_Awning_Canvas_NoCol", [box(0.2, 5.8, CY0 + 0.6, CY0 + 5.4, 2.55, 2.6)], "sand_light", CW, F)
obj("Waystation_Counter", [box(1.0, 4.4, CY0 + 1.5, CY0 + 2.1, 0.0, 1.0)], "wood", CW, F, rusty=True)
obj("Waystation_Crates", [cbox(1.6, CY0 + 4.4, 0.4, 0.8, 0.8, 0.8), cbox(2.5, CY0 + 4.5, 0.35, 0.7, 0.7, 0.7), cbox(1.7, CY0 + 4.5, 1.15, 0.6, 0.6, 0.6),
                          cbox(4.6, CY0 + 4.3, 0.4, 0.8, 0.8, 0.8)], "olive", CW, F, rusty=True)
# fuel drums, the comms mast with its dish, the generator
obj("Waystation_Drums", [cylz(x, y, 0.0, 0.9, 0.3, 10) for x, y in ((8.0, CY0 + 4.0), (8.7, CY0 + 4.7), (8.1, CY0 + 5.4), (8.9, CY0 + 3.6))], "rust", CW, F, rusty=True)
obj("Waystation_Mast", [cylz(-9.5, CY0 + 5.5, 0.0, 7.5, 0.09, 6), box(-10.0, -9.0, CY0 + 5.0, CY0 + 6.0, 0.0, 0.2)], "dark_metal", CW, F, rusty=True)
obj("Waystation_Mast_Dish_NoCol", [cylz(-9.5, CY0 + 5.2, 6.6, 6.7, 0.6, 12, 0.2)], "ash_grey", CW, F, rusty=True)
obj("Waystation_Generator", [box(-10.6, -8.6, CY0 + 1.0, CY0 + 2.6, 0.0, 1.1)], "olive", CW, F, rusty=True)
# the infirmary: a second prefab, its door towards the fire, a red cross, cots inside
IX0, IX1, IY0, IY1 = 6.0, 13.0, -13.0, -8.0
obj("Waystation_Infirmary_Walls", [box(IX0, IX1, IY0, IY0 + 0.25, 0.0, 2.8), box(IX0 - 0.01, IX0 + 0.25, IY0, IY1 + 0.01, 0.0, 2.8),
                                   box(IX1 - 0.25, IX1 + 0.01, IY0, IY1 + 0.01, 0.0, 2.78),
                                   box(IX0, 8.4, IY1 - 0.25, IY1, 0.0, 2.8), box(10.6, IX1, IY1 - 0.25, IY1, 0.0, 2.8), box(8.39, 10.61, IY1 - 0.25, IY1, 2.3, 2.8)],
    "concrete", CW, F, rusty=True)
obj("Waystation_Infirmary_Roof", [box(IX0 - 0.25, IX1 + 0.25, IY0 - 0.25, IY1 + 0.25, 2.8, 3.0)], "dark_metal", CW, F, rusty=True)
obj("Waystation_Infirmary_Cross_NoCol", [box(11.2, 12.4, IY1 + 0.01, IY1 + 0.03, 1.75, 2.05), box(11.65, 11.95, IY1 + 0.01, IY1 + 0.03, 1.3, 2.5)], "sign_paint", CW, F)
obj("Waystation_Infirmary_Cots", [box(6.6, 7.4, -12.6, -10.6, 0.0, 0.45), box(11.6, 12.4, -12.6, -10.6, 0.0, 0.45)], "ash_grey", CW, F)
light("Light_Waystation_Infirmary_Interior_1", F, (9.5, -10.5, 2.5), 25, (0.9, 0.95, 1.0), coll=CW, radius=0.1)
# watchtower (north-east corner), floodlights in the other corners
watchtower("Waystation_Watchtower", CW, F, 16.8, 12.8, tone="concrete")
for k, (lx, ly) in enumerate(((-18.0, -14.0), (18.0, -14.0), (-18.0, 14.0)), 1):
    lamp_pole(f"Waystation_Flood_{k}", CW, F, lx, ly, 6.0, 70)
# the fire pit and its log benches (the rest spot), the lantern, the Wanted Board by the west gate (facing in)
FX, FY = 0.0, -1.5
fire_pit("Waystation", CW, F, FX, FY)
obj("Waystation_Lantern", [cylz(-1.2, CY0 - 0.6, 0.0, 2.2, 0.05, 6), cylz(-1.2, CY0 - 0.6, 2.2, 2.45, 0.1, 6)], "bulb", CW, F)
light("Light_Waystation_Lantern", F, (-1.2, CY0 - 0.6, 2.6), 40, (1.0, 0.72, 0.42), coll=CW, radius=0.1)
wanted_board("Waystation_WantedBoard", CW, F, -13.0, -8.0, D(135))
# the road sign out on the Foundry road, by the west gate
RF = Frame((SX - WX_ - 9.0, SY - 6.0, ground(SX - WX_ - 9.0, SY - 6.0)), D(-90))
obj("Waystation_RoadSign_Posts", [cylz(-1.1, 0.0, 0.0, 2.6, 0.06, 6), cylz(1.1, 0.0, 0.0, 2.6, 0.06, 6)], "dark_metal", CW, RF, rusty=True)
obj("Waystation_RoadSign_Panel_NoCol", [box(-1.4, 1.4, -0.03, 0.03, 1.7, 2.5)], "ash_grey", CW, RF, rusty=True)
obj("Waystation_RoadSign_Text_NoCol", [text_face("WAYSTATION 4", 0.3, (0.0, -0.04, 2.25)), text_face("KESSLER DEEPWORKS", 0.14, (0.0, -0.04, 1.9))],
    "dark_metal", CW, RF)
# the people: the Watch lieutenant on the cabin's porch, the scrapper behind his counter, the scout by the mast, the
# medic at the infirmary door; the board's terminal in front of it
for name, lx, ly, tlx, tly, kind in [("NPC_WaystationLieutenant", -4.0, CY0 + 0.6, FX, FY, "questgiver"),
                                     ("NPC_WaystationTrader", 2.7, CY0 + 2.9, 2.7, -2.0, "vendor"),
                                     ("NPC_WaystationScout", -8.4, CY0 + 3.0, FX, FY, "questgiver"),
                                     ("NPC_WaystationMedic", 9.5, -6.6, FX, FY, "questgiver"),
                                     ("NPC_WantedBoard_Waystation", -12.5, -7.5, -6.0, -1.0, "interactable")]:
    npc(name, CW, F, lx, ly, tlx, tly, kind, top)
for name, lx, ly, tlx, tly in [("GuardPost_WaystationWest_Gate", -21.4, 5.6, -40.0, 5.6), ("GuardPost_WaystationNorth_Gate", 6.2, 17.4, 6.2, 40.0),
                               ("GuardPost_WaystationSouth_Gate", 6.2, -17.4, 6.2, -40.0)]:
    guard_post(name, F, lx, ly, tlx, tly, top)
pf = F.at(FX, FY, 0.0)
empty("RestSpot_Waystation", WORLD, (pf.x, pf.y, top), 0.0, MK, "CIRCLE", 5.0)
marker("POI_Waystation", SX, SY - 2.0, MK, z=top)
empty("Discovery_Waystation", WORLD, (SX, SY - 2.0, top), 0.0, MK, "CIRCLE", 3.0)

fix_normals([n for n in NEW if not n.startswith("Terrain_")])
finish()
print("[zone_field_hubs] yard top %.2f, waystation top %.2f, objects %d" % (ytop, top, len(NEW)))
