## Ashen Reaches: the two field quest hubs (docs/LEVELING.md). Runs after zone_buildings.py (zone_build.py step 5);
## re-runnable (it removes what it made before).
##   Worker Camp (levels 3-6): the tent camp south-east of the gate (zone_pois.py builds it) gets its people -- the camp
##       boss, the quartermaster (a vendor), a still-runner, two off-duty workers -- NPC_* empties round the fire pit,
##       and RestSpot_WorkerCamp on the fire (Godot: scripts/world/rest_spot.gd).
##   Waystation Four (levels 9-13): an old Kessler Deepworks roadside waystation on the main road between the Foundry
##       and Perimeter's Edge, held now by a handful of Watch scouts and a scrapper: a prefab cabin with the company
##       mark, a trader's awning and counter, fuel drums, a comms mast, sandbag barricades, a fire pit with log benches,
##       a lantern, the roadside sign; POI_Waystation, Discovery_Waystation, its NPC_* empties and RestSpot_Waystation.
## NPC empties: +Y (Blender) is the way the NPC faces (data/npc_roster.cfg, scripts/npc/npc_spawner.gd).
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_lib.py").read())
MK = "Zone_Markers"
CW = "POI_Waystation"
CH = "Zone_FieldHubs"

# ======================================================================= start clean
for c in (CW, CH):
    if c in bpy.data.collections:
        for o in list(bpy.data.collections[c].objects):
            remove(o.name)
for o in list(bpy.data.collections[MK].objects):
    if o.name in ("POI_Waystation", "Discovery_Waystation", "RestSpot_WorkerCamp", "RestSpot_Waystation"):
        remove(o.name)
remove("Terrain_Pad_Waystation")


def face(x, y, tx, ty):
    """The empty yaw that turns its +Y towards (tx, ty)."""
    return math.atan2(-(tx - x), ty - y)


def npc(name, coll, x, y, z, tx, ty, kind):
    e = empty(name, WORLD, (x, y, z), face(x, y, tx, ty), coll)
    e["spawn_kind"] = "npc"
    e["role"] = kind
    return e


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


# ======================================================================= Worker Camp people (zone_pois.py builds the camp at (78, -72))
WX, WY = 78.0, -72.0
for name, dx, dy, kind in [("NPC_CampBoss", 3.2, -3.6, "questgiver"), ("NPC_CampQuartermaster", -6.4, -1.4, "vendor"),
                           ("NPC_StillRunner", 6.9, -1.0, "questgiver"), ("NPC_OffDutyRosa", 1.8, 2.3, "questgiver"),
                           ("NPC_WorkerAnsel", -2.3, 2.5, "questgiver")]:
    x, y = WX + dx, WY + dy
    npc(name, CH, x, y, ground(x, y), WX, WY, kind)
empty("RestSpot_WorkerCamp", WORLD, (WX, WY, ground(WX, WY)), 0.0, MK, "CIRCLE", 6.0)

# ======================================================================= Waystation Four
SX, SY = 198.0, 12.0
top = sand_pad("Waystation", SX, SY, 13.0, 8.0, 0.0, CW)
F = Frame((SX, SY, top), 0.0)
# the prefab cabin (closed: the company locked it when they left), its roof, door, windows and the mark over the door
obj("Waystation_Cabin", [box(-7.0, -1.0, 2.0, 6.0, -0.4, 2.8)], "concrete", CW, F, rusty=True)
obj("Waystation_Cabin_Roof", [box(-7.25, -0.75, 1.75, 6.25, 2.8, 3.0)], "dark_metal", CW, F, rusty=True)
obj("Waystation_Cabin_Door_NoCol", [box(-4.6, -3.4, 1.97, 2.0, 0.0, 2.1)], "dark_metal", CW, F, rusty=True)
obj("Waystation_Cabin_Windows_NoCol", [box(-6.5, -5.3, 1.97, 2.0, 1.1, 1.9), box(-2.7, -1.5, 1.97, 2.0, 1.1, 1.9)], "glass_dark", CW, F)
obj("Waystation_Cabin_Mark_NoCol", [xform(c, Matrix.Translation((-4.0, 1.96, 2.45))) for c in chevrons(0.5, 0.01)], "hazard", CW, F)
obj("Waystation_Cabin_Sign_NoCol", [box(-6.6, -1.4, 1.95, 1.97, 2.2, 2.7)], "ash_grey", CW, F, rusty=True)
obj("Waystation_Cabin_SignText_NoCol", [text_face("KESSLER WAYSTATION 4", 0.28, (-4.0, 1.94, 2.45))], "dark_metal", CW, F)
# the trader's awning: four poles, a canvas roof, a counter and crates behind it
obj("Waystation_Awning_Poles", [cylz(x, y, 0.0, 2.55, 0.06, 6) for x in (0.5, 5.5) for y in (0.9, 5.1)], "wood_dark", CW, F)
obj("Waystation_Awning_Canvas_NoCol", [box(0.2, 5.8, 0.6, 5.4, 2.55, 2.6)], "sand_light", CW, F)
obj("Waystation_Counter", [box(1.0, 4.4, 1.5, 2.1, 0.0, 1.0)], "wood", CW, F, rusty=True)
obj("Waystation_Crates", [cbox(1.6, 4.4, 0.4, 0.8, 0.8, 0.8), cbox(2.5, 4.5, 0.35, 0.7, 0.7, 0.7), cbox(1.7, 4.5, 1.15, 0.6, 0.6, 0.6),
                          cbox(4.6, 4.3, 0.4, 0.8, 0.8, 0.8)], "olive", CW, F, rusty=True)
# fuel drums, the comms mast with its dish, the generator
obj("Waystation_Drums", [cylz(x, y, 0.0, 0.9, 0.3, 10) for x, y in ((8.0, 4.0), (8.7, 4.7), (8.1, 5.4), (8.9, 3.6))], "rust", CW, F, rusty=True)
obj("Waystation_Mast", [cylz(-9.5, 5.5, 0.0, 7.5, 0.09, 6), box(-10.0, -9.0, 5.0, 6.0, 0.0, 0.2)], "dark_metal", CW, F, rusty=True)
obj("Waystation_Mast_Dish_NoCol", [cylz(-9.5, 5.2, 6.6, 6.7, 0.6, 12, 0.2)], "ash_grey", CW, F, rusty=True)
obj("Waystation_Generator", [box(-10.6, -8.6, 1.0, 2.6, 0.0, 1.1)], "olive", CW, F, rusty=True)
# sandbag barricades either side of the way in from the road (the middle stays open)
for k, (cx, cy, yaw) in enumerate(((-9.0, -5.0, 20.0), (9.0, -5.0, -20.0)), 1):
    BF = Frame(F.at(cx, cy, 0.0), D(yaw))
    bags = [cbox(-2.4 + 0.8 * (j % 7), 0.0, 0.22 + 0.4 * (j // 7), 0.82, 0.55, 0.42) for j in range(14)]
    obj(f"Waystation_Sandbags_{k}", bags, "sand_light", CW, BF)
# the fire pit and its log benches (the rest spot)
FX, FY = 0.0, -2.5
stones = [cylz(FX + 0.7 * math.cos(a), FY + 0.7 * math.sin(a), -0.05, 0.18, 0.16, 6, 0.1) for a in np.linspace(0, 6.28, 9)[:-1]]
obj("Waystation_FirePit", stones, "rock", CW, F)
obj("Waystation_FirePit_Ash_NoCol", [cylz(FX, FY, -0.02, 0.03, 0.55, 10)], "ash_grey_dark", CW, F, dark_variant=True)
obj("Waystation_Benches", [xform(box(-1.0, 1.0, -0.2, 0.2, 0.0, 0.4), Matrix.Translation((FX + 2.4 * math.cos(a), FY + 2.4 * math.sin(a), 0.0)) @ Matrix.Rotation(a + math.pi / 2, 4, "Z"))
     for a in (D(200), D(270), D(340))], "wood_dark", CW, F)
obj("Waystation_Lantern", [cylz(-1.2, 0.9, 0.0, 2.2, 0.05, 6), cylz(-1.2, 0.9, 2.2, 2.45, 0.1, 6)], "bulb", CW, F)
light("Light_Waystation_Lantern", F, (-1.2, 0.9, 2.6), 40, (1.0, 0.72, 0.42), coll=CW, radius=0.1)
light("Light_Waystation_Fire", F, (FX, FY, 0.7), 25, (1.0, 0.55, 0.25), coll=CW, radius=0.2)
# the roadside sign by the main road (y = -7)
RF = Frame((SX - 7.0, -2.0, ground(SX - 7.0, -2.0)), 0.0)
obj("Waystation_RoadSign_Posts", [cylz(-1.1, 0.0, 0.0, 2.6, 0.06, 6), cylz(1.1, 0.0, 0.0, 2.6, 0.06, 6)], "dark_metal", CW, RF, rusty=True)
obj("Waystation_RoadSign_Panel_NoCol", [box(-1.4, 1.4, -0.03, 0.03, 1.7, 2.5)], "ash_grey", CW, RF, rusty=True)
obj("Waystation_RoadSign_Text_NoCol", [text_face("WAYSTATION 4", 0.3, (0.0, -0.04, 2.25)), text_face("KESSLER DEEPWORKS", 0.14, (0.0, -0.04, 1.9))],
    "dark_metal", CW, RF)
# the people: the Watch lieutenant at the cabin, the scrapper behind his counter, a scout by the mast
for name, lx, ly, tlx, tly, kind in [("NPC_WaystationLieutenant", -4.0, 0.6, 0.0, -2.5, "questgiver"),
                                     ("NPC_WaystationTrader", 2.7, 2.9, 2.7, -2.0, "vendor"),
                                     ("NPC_WaystationScout", -8.0, 3.0, 0.0, -2.5, "questgiver")]:
    p = F.at(lx, ly, 0.0)
    t = F.at(tlx, tly, 0.0)
    npc(name, CW, p.x, p.y, top, t.x, t.y, kind)
pf = F.at(FX, FY, 0.0)
empty("RestSpot_Waystation", WORLD, (pf.x, pf.y, top), 0.0, MK, "CIRCLE", 5.0)
marker("POI_Waystation", SX, SY - 2.0, MK, z=top)
empty("Discovery_Waystation", WORLD, (SX, SY - 2.0, top), 0.0, MK, "CIRCLE", 3.0)

fix_normals([n for n in NEW if not n.startswith("Terrain_")])
finish()
print("[zone_field_hubs] waystation top %.2f, objects %d" % (top, len(NEW)))
