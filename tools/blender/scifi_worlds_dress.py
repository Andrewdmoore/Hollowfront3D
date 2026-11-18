## POLYGON Sci-Fi Worlds pieces dressed into the world, fitted to Ashfall (docs/SCIFI_WORLDS_ASSETS.md). A ONE-TIME pass
## over each hand-edited .blend (the .blend stays the source of truth; re-running stops at the first check), kept as the
## record of how it was done, like station_weathering.py:
##   blender -b assets/models/hollowfront_outpost.blend --python tools/blender/scifi_worlds_dress.py --python-expr "import bpy; bpy.ops.wm.save_mainfile()"
##   blender -b assets/models/zones/ashen_reaches.blend --python tools/blender/scifi_worlds_dress.py --python-expr "import bpy; bpy.ops.wm.save_mainfile()"
## Then the exports and the import chain (tools/blender/README.md; docs/SCIFI_WORLDS_ASSETS.md "Rebuild").
## What it does:
##  - every piece is the pack's model converted by scifi_worlds_lib.py (our atlas, our palette, its wear), one mesh per
##    model shared by all its placements; objects are named SFW_<site>_<piece>_<n> -- _NoCol (the mesh never collides:
##    big ones stand in an _InvisibleCol box, as the station's junk piles do), and Godot gives SFW_ surfaces the
##    weathering material in the zone too (scenes/test/outpost_import.gd);
##  - each placement asks for an anchor; the piece goes to the nearest free spot within its search radius: on walkable
##    ground (a ray down meets terrain, a road, a floor -- not a roof or a prop), level enough, clear of every walk
##    route / road, every marker (NPCs, guards, quest and spawn markers, gathering nodes, doors, seats, terminals) and
##    every existing mesh -- or it is left out and reported;
##  - lamps: Light_SFW_<site>_<n>, amber, the station's exterior lamp settings, over the pack's lamp posts (they join the
##    dusk / dawn switch: outpost_lamps.gd groups every non-"Interior" light);
##  - station only: the old six-faced placeholder crates are swapped for the pack's crates, same place and footprint.
import bpy, bmesh, math, re, json, os
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

exec(open(r"C:\Dev\hollowfront3d\tools\blender\scifi_worlds_lib.py").read())
exec(open(r"C:\Dev\hollowfront3d\tools\blender\zone_layout.py").read())
sc = bpy.context.scene
assert not sc.get("scifi_worlds_dressed"), "already dressed: the .blend is the source of truth (edit it by hand)"
STATION = "Hollowfront_Outpost" in bpy.data.collections and bpy.data.collections["Hollowfront_Outpost"].library is None
ZONE = "Zone_Terrain" in bpy.data.collections
assert STATION != ZONE, "run on hollowfront_outpost.blend or zones/ashen_reaches.blend"

# ------------------------------------------------------------------------------------------------ what goes where
# (site, pack model, anchor (Blender x, y), yaw (deg; None: facing the site's centre), scale, search radius (m), flags)
# flags: "col" an _InvisibleCol box round it; "lamp" a lamp light over it
S = []
def put(site, model, x, y, yaw=None, scale=1.0, search=4.0, flags=""):
    S.append((site, model, (x, y), yaw, scale, search, flags))

CENTRES = {}
if STATION:
    CENTRES.update({"Market": (-17.0, -2.0), "Plaza": (-2.0, 4.0), "GateEast": (31.4, -7.0), "GateNorth": (2.0, 28.4),
                    "GateWest": (-40.4, 8.0), "LandingPad": (17.5, -19.2), "Workshop": (22.0, 21.0), "Trainers": (-25.3, 16.5)})
    # the market shelter: crates and barrels at its edges, a lamp
    put("Market", "SM_Prop_Crate_04", -12.4, -6.6, 90, search=2.5)
    put("Market", "SM_Prop_Scav_Barrel_01", -11.4, -6.4, 0, 0.9, 2.5)
    put("Market", "SM_Prop_Cardboard_Box_02", -12.6, -7.6, 15, search=2.5)
    put("Market", "SM_Prop_Vendor_TV_01", -18.6, -6.3, 0, search=2.0)
    put("Market", "SM_Bld_Light_06", -10.8, 3.4, 0, search=2.0, flags="lamp")
    # the plaza: a kiosk, a bin, a sign, lamp posts
    put("Plaza", "SM_Prop_Monitor_03", -9.5, 2.6, None, search=3.0, flags="col")
    put("Plaza", "SM_Prop_TrashBin_01", -5.5, 2.4, 0, 0.75, 3.0, "col")
    put("Plaza", "SM_Prop_Sign_01", 10.2, -3.2, 90, search=3.0, flags="col")
    put("Plaza", "SM_Bld_Light_07", 11.5, 11.0, 0, search=3.0, flags="lamp")
    put("Plaza", "SM_Bld_Light_07", -18.0, 3.6, 0, search=3.0, flags="lamp")
    # the gates (outside): lamp posts either side of the road, barrels, crates, a parked bike, a container
    put("GateEast", "SM_Bld_Light_01", 34.0, -11.2, 0, search=2.0, flags="lamp")
    put("GateEast", "SM_Bld_Light_01", 34.0, -2.8, 0, search=2.0, flags="lamp")
    put("GateEast", "SM_Prop_Scav_Barrel_01", 35.5, -12.4, 0, search=2.5)
    put("GateEast", "SM_Prop_Scav_Barrel_01", 36.4, -12.0, 40, 0.95, 2.5)
    put("GateEast", "SM_Prop_Crate_13", 35.6, -1.6, 20, search=2.5, flags="col")
    put("GateNorth", "SM_Bld_Light_01", 5.6, 30.6, 0, search=2.0, flags="lamp")
    put("GateNorth", "SM_Bld_Light_01", -1.6, 30.6, 0, search=2.0, flags="lamp")
    put("GateNorth", "SM_Prop_Container_01", -8.0, 34.0, 90, search=4.0, flags="col")
    put("GateNorth", "SM_Prop_Crate_05", 7.4, 31.8, 10, search=3.0, flags="col")
    put("GateWest", "SM_Bld_Light_01", -43.2, 4.6, 0, search=2.0, flags="lamp")
    put("GateWest", "SM_Bld_Light_01", -43.2, 11.6, 0, search=2.0, flags="lamp")
    put("GateWest", "SM_Prop_Fuel_Cell_01", -44.8, 3.2, 0, search=2.5)
    put("GateWest", "SM_Prop_Crate_02", -45.8, 2.8, 25, search=2.5, flags="col")
    put("GateWest", "SM_Veh_Hover_Bike_01", -47.0, 14.0, 70, search=4.0, flags="col")
    # the landing pad's edges: charger, fuel cells, battery packs, crates, a tether pole (Tess Varga's spot)
    put("LandingPad", "SM_Prop_PowerCellCharger_01", 25.4, -15.4, 45, search=3.0, flags="col")
    put("LandingPad", "SM_Prop_Fuel_Cell_01", 25.3, -17.2, 0, search=3.0)
    put("LandingPad", "SM_Prop_Fuel_Cell_01", 25.9, -17.7, 30, search=3.0)
    put("LandingPad", "SM_Prop_BatteryPack_03", 20.5, -27.0, 0, search=3.0, flags="col")
    put("LandingPad", "SM_Prop_Crate_14", 25.2, -12.2, 15, search=3.0, flags="col")
    put("LandingPad", "SM_Prop_Tether_Pole_01", 9.6, -26.6, 0, search=2.5)
    # the workshop corner by the mine shaft and the foreman's office
    put("Workshop", "SM_Prop_PowerGenerator_03", 28.6, 17.8, 0, search=3.0, flags="col")
    put("Workshop", "SM_Prop_Locker_01", 17.6, 20.6, 180, search=2.0, flags="col")
    put("Workshop", "SM_Prop_Wall_Unit_01", 22.6, 19.8, 180, search=2.5, flags="col")
    # the profession trainers: Sage Okafor's hydroponics, Grit Malloy's workbench corner on the trade deck
    put("Trainers", "SM_Prop_Hydroponic_Planter_01", -24.4, 12.8, 90, search=3.0, flags="col")
    put("Trainers", "SM_Prop_Hydroponic_Plant_03", -27.2, 12.6, 0, search=2.5)
    put("Trainers", "SM_Prop_Wall_Unit_01", -28.6, -6.8, 0, search=2.5, flags="col")
else:
    CENTRES.update({"SupplyCamp": SUPPLY_CAMP, "FoundryDrones": (156.0, 57.0), "MiningRig": MINING_RIG,
                    "SensorArray": SENSOR_ARRAY, "WorkersBlock": WORKERS_BLOCK, "PumpStation": PUMP_STATION,
                    "RelayStation": RELAY_STATION, "Breach": (244.0, -66.0), "BreakersYard": YARD,
                    "Waystation": WAYSTATION, "Roadside": (0.0, 0.0)})
    # drone camps: the Supply Camp (the perf route's camp), the Foundry's and the Mining Rig's drones, the Sensor Array
    put("SupplyCamp", "SM_Prop_Container_01", -174.0, 30.0, 80, search=6.0, flags="col")
    put("SupplyCamp", "SM_Prop_Crate_04", -171.0, 25.5, 30, search=5.0, flags="col")
    put("SupplyCamp", "SM_Prop_Scav_Barrel_01", -172.0, 21.5, 0, search=5.0)
    put("SupplyCamp", "SM_Prop_PowerGenerator_03", -158.0, 30.0, 10, search=5.0, flags="col")
    put("SupplyCamp", "SM_Prop_Antenna_07", -166.0, 29.0, 0, search=5.0, flags="col")
    put("SupplyCamp", "SM_Prop_Cable_02", -161.0, 28.0, 30, search=4.0)
    put("SupplyCamp", "SM_Prop_Drone_03", -147.0, 24.0, 140, search=5.0)
    put("SupplyCamp", "SM_Bld_Light_13", -165.0, 22.0, 0, search=5.0, flags="col lamp")
    put("FoundryDrones", "SM_Prop_Drone_01", 164.0, 69.0, 60, search=6.0)
    put("FoundryDrones", "SM_Prop_Crate_13", 170.0, 58.0, 0, search=6.0, flags="col")
    put("FoundryDrones", "SM_Prop_PowerCellCharger_01", 173.0, 64.0, 0, search=6.0, flags="col")
    put("FoundryDrones", "SM_Bld_Light_13", 151.0, 70.0, 0, search=6.0, flags="col lamp")
    put("MiningRig", "SM_Prop_Drill_02", -250.0, 150.0, 30, search=8.0, flags="col")
    put("MiningRig", "SM_Prop_Crate_05", -278.0, 146.0, 0, search=6.0, flags="col")
    put("MiningRig", "SM_Prop_Fuel_Cell_01", -258.0, 128.0, 0, search=6.0)
    put("SensorArray", "SM_Prop_Satellite_07", -352.0, 40.0, 200, search=8.0, flags="col")
    put("SensorArray", "SM_Prop_Monitor_02", -330.0, 40.0, None, search=6.0, flags="col")
    put("SensorArray", "SM_Prop_PowerGenerator_03", -352.0, 20.0, 90, search=6.0, flags="col")
    # the Workers' Block: water tank, generator, container, crates, a parked buggy, a lamp
    put("WorkersBlock", "SM_Bld_Watertank_01", 362.0, 150.0, 0, search=8.0, flags="col")
    put("WorkersBlock", "SM_Prop_PowerGenerator_02", 324.0, 160.0, 75, search=8.0, flags="col")
    put("WorkersBlock", "SM_Prop_Container_01", 364.0, 182.0, 10, search=8.0, flags="col")
    put("WorkersBlock", "SM_Prop_Crate_12", 330.0, 150.0, 20, search=6.0, flags="col")
    put("WorkersBlock", "SM_Prop_Crate_03", 331.6, 151.4, 50, search=6.0, flags="col")
    put("WorkersBlock", "SM_Prop_TrashBin_01", 350.0, 146.0, 0, 0.8, 6.0, "col")
    put("WorkersBlock", "SM_Veh_Buggy_01", 346.0, 136.0, 160, search=8.0, flags="col")
    put("WorkersBlock", "SM_Bld_Light_13", 338.0, 150.0, 0, search=6.0, flags="col lamp")
    # Pump Station 3: the pack's pump and a run of pipe by the hall, a water tank, crates
    put("PumpStation", "SM_Bld_Scav_Refinery_Pump_01", -310.0, -95.0, 225, search=10.0, flags="col")
    put("PumpStation", "SM_Bld_Scav_Refinery_Pipe_02_Half_01", -317.0, -88.0, 45, search=8.0, flags="col")
    put("PumpStation", "SM_Bld_Watertank_01", -346.0, -90.0, 0, search=8.0, flags="col")
    put("PumpStation", "SM_Prop_Crate_04", -305.0, -110.0, 10, search=6.0, flags="col")
    # the Old Relay Station: dishes, a solar array, an antenna mast, a power-line pole
    put("RelayStation", "SM_Prop_Satellite_05", -130.0, 85.0, 30, search=8.0, flags="col")
    put("RelayStation", "SM_Prop_SolarPanel_03", -156.0, 90.0, 0, search=8.0, flags="col")
    put("RelayStation", "SM_Prop_Antenna_05", -134.0, 58.0, 0, search=8.0, flags="col")
    put("RelayStation", "SM_Prop_Powerline_01", -120.0, 70.0, 0, search=8.0, flags="col")
    # the Breach entrance: work lamps, a generator, a container, a cordon of tether poles, a drill rig
    put("Breach", "SM_Bld_Light_13", 236.0, -61.0, 0, search=6.0, flags="col lamp")
    put("Breach", "SM_Bld_Light_13", 255.0, -76.0, 0, search=6.0, flags="col lamp")
    put("Breach", "SM_Prop_PowerGenerator_03", 231.0, -70.0, 90, search=6.0, flags="col")
    put("Breach", "SM_Prop_Container_01", 226.0, -79.0, 20, search=8.0, flags="col")
    put("Breach", "SM_Prop_Tether_Pole_01", 238.0, -54.0, 0, search=5.0)
    put("Breach", "SM_Prop_Tether_Pole_01", 247.0, -51.0, 0, search=5.0)
    put("Breach", "SM_Prop_Drill_03", 261.0, -55.0, 300, search=8.0, flags="col")
    put("Breach", "SM_Prop_Crate_13", 230.0, -74.0, 0, search=6.0, flags="col")
    # the field hubs: a crane lifter by Breaker's Yard, bikes and power cells at both
    put("BreakersYard", "SM_Veh_Scav_Lifter_02", -205.0, -24.0, 120, search=10.0, flags="col")
    put("BreakersYard", "SM_Veh_Hover_Bike_02", -224.0, -14.0, 30, search=8.0, flags="col")
    put("BreakersYard", "SM_Prop_Fuel_Cell_01", -221.0, -15.5, 0, search=8.0)
    put("BreakersYard", "SM_Prop_Turbine_01", -250.0, 32.0, 0, search=8.0, flags="col")
    put("BreakersYard", "SM_Prop_Scav_Barrel_01", -241.0, 29.0, 0, search=8.0)
    put("Waystation", "SM_Veh_Hover_Bike_01", 300.0, 57.0, 100, search=8.0, flags="col")
    put("Waystation", "SM_Prop_PowerCellCharger_01", 302.0, 54.0, 0, search=8.0, flags="col")
    put("Waystation", "SM_Prop_Crate_14", 330.0, 86.0, 0, search=8.0, flags="col")
    put("Waystation", "SM_Prop_Monitor_03", 322.0, 58.0, None, search=8.0, flags="col")
    put("Waystation", "SM_Bld_Light_07", 296.0, 62.0, 0, search=8.0, flags="lamp")
    # roadside wrecks, well off the roads
    put("Roadside", "SM_Veh_Apc_02", 110.0, -19.0, 20, search=10.0, flags="col")
    put("Roadside", "SM_Veh_Buggy_01", 190.0, 6.0, -30, search=10.0, flags="col")
    put("Roadside", "SM_Veh_Vendor_Tug_01", -100.0, 24.0, 100, search=10.0, flags="col")
    put("Roadside", "SM_Bld_Scav_Wreckage_03", -76.0, 120.0, 40, search=10.0, flags="col")
    put("Roadside", "SM_Veh_Barge_01", 200.0, 172.0, 15, search=14.0, flags="col")

# ------------------------------------------------------------------------------------------------ keep clear
ROUTE_W = 1.8 if STATION else 4.5          # half-width kept clear round a walk route / road (m)
MARK_R = 2.2                                # round every marker
GROUND = re.compile(r"Terrain|Ground|Road|Path|Plaza|Street|Pad|Deck|Floor|Paving|Drift|Slab|Plate|Sand|Dirt|Walkway|Track", re.I)
MARKERS = re.compile(r"NPC_|Trainer_|Seat|Door|FloorMarker|Terminal|WantedBoard|Interact|GuardPost|GuardPatrol|Spawn|ProfNode|Discovery|EchoLog|Cache_|Lore_|Secret_|RestSpot|KassiusVerse|Easter_")
## paint and grime laid over surfaces (merged decal meshes spanning the town): not ground, not an obstacle
DECAL = re.compile(r"_NoCol$")
DECAL_KIND = re.compile(r"Stain|Grime|Bolt|Scorch|Decal|Crack|Rust|Peel|Weld|Graffiti|Patch|Runs|Spray|Dust|Chevron|Stencil|Paint|Scars|Stripe|Text", re.I)
if STATION:
    _b = lambda pts: [Vector((p[0], p[1])) for p in pts]
    ROUTES = [_b([(33.5, -8), (28, -7), (12, -7), (6.5, -7), (6.5, 7), (-13, 7.2), (-13, 10), (-13, 13.5), (-13, 16.8)]),
              _b([(2.5, 25.0), (-1.15, 23.2), (-1.15, 13.4)]), _b([(-10, -1.0), (-16.5, -1.0), (-22, -1.0), (-24.8, -1.6)]),
              _b([(0, -7.5), (0, -10.5), (-12, -11.5), (-15, -14.5), (-15, -20)]), _b([(0, -8.5), (0, -14), (3, -15.6)]),
              _b([(-16, 8), (-33.5, 8), (-33.5, 16.3)]), _b([(-26, 10), (-27.3, 11.5), (-27.3, 17.6), (-29.45, 21.4)]),
              _b([(2, 40), (2, 26), (2.5, 15), (2, 8)]), _b([(-60, 8), (-38, 8), (-20, 8)]), _b([(60, -7), (33.5, -8)]),
              _b([(6, 4), (14, 6)]),
              # (the landing pad's apron and the shuttle's ramp side: the intro cinematic walks the passengers off it)
              _b([(12.0, -7.0), (12.0, -14.0), (17.5, -19.2)])]
else:
    ROUTES = [[Vector(p) for p in pts] for pts in ROADS.values()] + [[Vector(p) for p in MAIN_ROAD]]

deps = bpy.context.evaluated_depsgraph_get()
local_meshes = [o for o in bpy.data.objects if o.type == 'MESH' and o.library is None and o.visible_get() is not None]
_bvh = {}


def _obj_bvh(o):
    if o.name not in _bvh:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.transform(o.matrix_world)
        _bvh[o.name] = BVHTree.FromBMesh(bm) if len(bm.faces) else None
        bm.free()
    return _bvh[o.name]


def _aabb(o):
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
    return Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))), \
        Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))


## natural ground and roads: never an obstacle (a slope under a footprint is not a collision)
TERRAIN = re.compile(r"Terrain|Ground|Road|Path|Drift|Sand|Dirt|Track|Ridge|Boundary", re.I)
def _decal(name):
    return bool(DECAL.search(name) and DECAL_KIND.search(name))


_boxes = {o.name: _aabb(o) for o in local_meshes if not TERRAIN.search(o.name) and not _decal(o.name)}
# (a marker's place: an empty's origin, a mesh's centre -- many meshes have their origin at the world's)
markers = []
for o in bpy.data.objects:
    if o.library is not None or o.name.startswith("SFW_"):
        continue
    if o.type == 'EMPTY' or (o.type == 'MESH' and MARKERS.search(o.name)):
        if o.type == 'MESH':
            a, b = _aabb(o)
            if (b - a).length > 12.0:               # (a merged mesh of many is not a spot to keep clear)
                continue
            p = (a + b) / 2
            p.z = a.z
        else:
            p = o.matrix_world.translation.copy()
        markers.append((p, o.name))
# ... and what only the game places: the roster's NPCs and guards, quest pickups, camps, lairs, triggers, spawns
# (tools/scifi_worlds_keepclear.gd writes them from the built test scene)
KEEP = r"C:\Dev\hollowfront3d\tools\blender\scifi_worlds_keepclear.json"
assert os.path.exists(KEEP), "run tools/scifi_worlds_keepclear.gd first"
for nm, x, y, z in json.load(open(KEEP)):
    markers.append((Vector((x, y, z)), nm))


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length


def _ground(x, y):
    """The walkable surface at (x, y): the first ground-named hit going down, through paint and through anything
    overhead (an awning, a roof: the piece may stand under it, 2.2 m clear) -- None if something stands on it there."""
    origin = Vector((x, y, 400.0))
    over = []                                       # (non-ground hits on the way down)
    for _ in range(12):
        hit, loc, n, idx, ob, mx = sc.ray_cast(deps, origin, Vector((0, 0, -1)))
        if not hit:
            return None
        origin = loc - Vector((0, 0, 0.002))
        if _decal(ob.name):                         # (paint: on through it)
            continue
        if ob.name.startswith("SFW_") or not GROUND.search(ob.name):
            over.append(loc.z)
            continue
        if any(z - loc.z < 2.2 for z in over):
            return None                             # (something low stands there)
        return loc.z
    return None


def _prism(cx, cy, z, yaw, sx, sy, h, pad):
    """The footprint box (8 corners) of a piece standing at (cx, cy, z)."""
    R = Matrix.Rotation(math.radians(yaw), 3, 'Z')
    hx, hy = sx / 2 + pad, sy / 2 + pad
    out = []
    for zz in (z + 0.08, z + h):
        for dx, dy in ((-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy)):
            out.append(Vector((cx, cy, zz)) + R @ Vector((dx, dy, 0)))
    return out


def _blocked(corners):
    lo = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    hi = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    faces = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    box = BVHTree.FromPolygons(corners, faces)
    for name, (a, b) in _boxes.items():
        if a.x > hi.x or b.x < lo.x or a.y > hi.y or b.y < lo.y or a.z > hi.z or b.z < lo.z:
            continue
        o = bpy.data.objects.get(name)
        if o is None or GROUND.search(name) and (b.z - a.z) < 0.6 or "_NoCol" in name and (b.z - a.z) < 0.15:
            continue                                # (a floor slab under it, a flat decal)
        t = _obj_bvh(o)
        if t and box.overlap(t):
            return name
        # (fully inside a closed mesh: test the centre against the object's box)
        c = (lo + hi) / 2
        if a.x < lo.x and b.x > hi.x and a.y < lo.y and b.y > hi.y and a.z < lo.z and b.z > hi.z and not GROUND.search(name):
            return name
    return None


def _free(anchor, yaw, size, search, why):
    sx, sy, h = size
    r = math.hypot(sx, sy) / 2
    base_z = _ground(anchor[0], anchor[1])
    rings = [(0.0, 1)] + [(d, max(6, int(2 * math.pi * d / 0.75))) for d in [x * 0.75 for x in range(1, int(search / 0.75) + 1)]]
    for d, n in rings:
        for k in range(n):
            a = 2 * math.pi * k / n + d * 0.37
            x, y = anchor[0] + d * math.cos(a), anchor[1] + d * math.sin(a)
            if any(_seg_dist(Vector((x, y)), pts[i], pts[i + 1]) < ROUTE_W + r for pts in ROUTES for i in range(len(pts) - 1)):
                why["route"] = why.get("route", 0) + 1
                continue
            R = Matrix.Rotation(math.radians(yaw), 3, 'Z')
            zs = []
            for dx, dy in ((0, 0), (-sx / 2, -sy / 2), (sx / 2, -sy / 2), (sx / 2, sy / 2), (-sx / 2, sy / 2)):
                p = Vector((x, y, 0)) + R @ Vector((dx, dy, 0))
                zs.append(_ground(p.x, p.y))
            if any(z is None for z in zs):
                why["ground"] = why.get("ground", 0) + 1
                continue
            # (a marker at this level -- not a guard's on the wall walkway over it)
            # (quest pickups, camps and caches up on a rig's platform count too: the way up to them must stay clear)
            # (and get 2 m more room: a pickup is walked up to and around, a camp's mobs stand and path there)
            near = next((nm for m, nm in markers
                         if (Vector((m.x, m.y)) - Vector((x, y))).length < MARK_R + r + (2.0 if nm.startswith(("Gather_", "Camp", "Cache", "EchoLog")) else 0.0)
                         and abs(m.z - zs[0]) < (8.0 if nm.startswith(("Gather_", "Camp", "Cache", "EchoLog")) else 2.5)), None)
            if near:
                why["mark:" + near] = why.get("mark:" + near, 0) + 1
                continue
            # (level enough: in the zone a big piece may sit into the sand on its high side -- a wreck half buried)
            if max(zs) - min(zs) > (0.35 if STATION else min(2.0, max(0.9, 0.22 * math.hypot(sx, sy)))):
                why["slope"] = why.get("slope", 0) + 1
                continue
            z = min(zs)
            if base_z is not None and abs(z - base_z) > 2.5:
                why["level"] = why.get("level", 0) + 1     # (not down a pit or up a ledge from where it was asked for)
                continue
            hit = _blocked(_prism(x, y, z, yaw, sx, sy, h, 0.12))
            if hit:
                why["obj:" + hit] = why.get("obj:" + hit, 0) + 1
                continue
            return x, y, z
    return None


ROOT = bpy.data.collections["Hollowfront_Outpost"] if STATION else sc.collection
COLL = bpy.data.collections.new("SciFi_Worlds" if STATION else "Zone_SciFiWorlds")
ROOT.children.link(COLL)
LAMP_SRC = next((o for o in bpy.data.objects if o.type == 'LIGHT' and o.library is None and re.match(r"Light_(Pole|Street|Gate|Plaza)", o.name)), None) \
    or next(o for o in bpy.data.objects if o.type == 'LIGHT' and o.library is None and "Interior" not in o.name)
used = {}
report = []
counts = {}

# ------------------------------------------------------------------------------------------------ station: the placeholder crates
if STATION:
    swaps = [o for o in bpy.data.objects if o.library is None and o.type == 'MESH' and len(o.data.polygons) == 6
             and re.match(r"(Station|DrillHall|Plaza|Pool|Concourse|CommandPost|ForemanOffice_LeanTo|Market)_Crate_\d+(_Top)?$", o.name)]
    crate = sfw_mesh("SM_Prop_Crate_03")
    cs = list(crate["sfw_size"])
    tops = {}
    for o in sorted(swaps, key=lambda o: o.name.endswith("_Top")):
        a, b = _aabb(o)
        foot = max(b.x - a.x, b.y - a.y)
        s = foot / max(cs[0], cs[1])
        yaw = math.degrees(o.matrix_world.to_euler().z)
        z = a.z
        base = o.name[:-4] if o.name.endswith("_Top") else None
        if base and base in tops:
            z = tops[base]
        name = "SFW_Swap_" + o.name
        coll = o.users_collection[0]
        bpy.data.objects.remove(o, do_unlink=True)
        ob = sfw_place(crate, coll, name, ((a.x + b.x) / 2, (a.y + b.y) / 2, z), yaw, s)
        tops[name[9:]] = z + cs[2] * s
        used.setdefault("SM_Prop_Crate_03", []).append("Station (replaces %s)" % name[9:])
        report.append("swap %s -> pack crate x%.2f" % (name[9:], s))

# ------------------------------------------------------------------------------------------------ the placements
for site, model, anchor, yaw, scale, search, flags in S:
    me = sfw_mesh(model)
    sz = [c * scale for c in me["sfw_size"]]
    if yaw is None:
        c = CENTRES[site]
        yaw = math.degrees(math.atan2(c[1] - anchor[1], c[0] - anchor[0])) - 90.0
    why = {}
    spot = _free(anchor, yaw, sz, search, why)
    short = model.removeprefix("SM_")
    if spot is None:
        worst = sorted(why.items(), key=lambda kv: -kv[1])[:3]
        report.append("SKIP %-12s %-34s at %s: %s" % (site, short, anchor, worst))
        continue
    n = counts[(site, short)] = counts.get((site, short), 0) + 1
    base = "SFW_%s_%s_%d" % (site, short, n)
    ob = sfw_place(me, COLL, base + "_NoCol", (spot[0], spot[1], spot[2] - 0.02), yaw, scale)
    bpy.context.view_layer.update()
    _boxes[ob.name] = _aabb(ob)                      # (the next piece keeps clear of this one)
    if "col" in flags:
        box = bpy.data.meshes.new(base + "_InvisibleCol")
        bmb = bmesh.new()
        bmesh.ops.create_cube(bmb, size=1.0)
        bmesh.ops.scale(bmb, vec=Vector((sz[0] * 0.92, sz[1] * 0.92, max(sz[2], 0.5))), verts=bmb.verts)
        bmesh.ops.translate(bmb, vec=Vector((0, 0, max(sz[2], 0.5) / 2)), verts=bmb.verts)
        bmb.to_mesh(box)
        bmb.free()
        bo = bpy.data.objects.new(base + "_InvisibleCol", box)
        bo.location = ob.location
        bo.rotation_euler = ob.rotation_euler
        COLL.objects.link(bo)
    if "lamp" in flags:
        ld = LAMP_SRC.data.copy()
        ld.name = "Light_SFW_%s_%d" % (site, n)
        ld.color = (1.0, 0.72, 0.42)                 # (sodium amber, as the station's outside lamps)
        lo = bpy.data.objects.new("Light_SFW_%s_%s_%d" % (site, short, n), ld)
        lo.location = Vector((spot[0], spot[1], spot[2] + sz[2] + 0.25))
        COLL.objects.link(lo)
    used.setdefault(model, []).append(site)
    report.append("put  %-12s %-34s at (%.1f, %.1f, %.2f) yaw %.0f%s" % (site, short, spot[0], spot[1], spot[2], yaw,
                  "" if (spot[0], spot[1]) == anchor else " (moved %.1f m)" % math.hypot(spot[0] - anchor[0], spot[1] - anchor[1])))

sc["scifi_worlds_dressed"] = True
for line in report:
    print("[sfw]", line)
print("[sfw] %d placed, %d skipped, %d meshes" % (sum(1 for l in report if l.startswith("put")), sum(1 for l in report if l.startswith("SKIP")),
      sum(1 for m in bpy.data.meshes if m.name.startswith("SFW_"))))
# what is used where: read by tools/scifi_worlds_catalog.py
path = r"C:\Dev\hollowfront3d\docs\scifi_worlds_used_%s.json" % ("station" if STATION else "zone")
with open(path, "w", newline="") as f:
    json.dump(used, f, indent=1, sort_keys=True)
