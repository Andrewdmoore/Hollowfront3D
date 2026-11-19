## Outpost-42 review renders (docs/OUTPOST42.md): the top-down overview map with district labels and a flythrough set
## (a hero shot per district, the views from the dome and the Observation Lounge) -> assets/renders/outpost42/.
## Opens assets/models/zones/outpost42.blend and never saves it (cameras and map labels are made per run).
##   "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b assets/models/zones/outpost42.blend --python tools/blender/outpost42_city_render.py [-- <shot> ...]
import bpy, math, os, sys
from mathutils import Vector

exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "o42_lib.py")).read())
REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(REPO, "assets", "renders", "outpost42")
os.makedirs(OUT, exist_ok=True)
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SC = bpy.context.scene

SC.render.engine = "BLENDER_EEVEE"
ee = SC.eevee
for attr, val in (("taa_render_samples", 32), ("use_shadows", True), ("use_raytracing", True), ("ray_tracing_method", "SCREEN"),
                  ("shadow_ray_count", 1), ("shadow_pool_size", "512"), ("use_gtao", True), ("use_bloom", True),
                  ("volumetric_tile_size", "8"), ("volumetric_samples", 48), ("volumetric_start", 0.5), ("volumetric_end", 260.0),
                  ("use_volumetric_shadows", False), ("volumetric_light_clamp", 8.0)):
    try:
        setattr(ee, attr, val)
    except (AttributeError, TypeError):
        pass
SC.view_settings.view_transform = "AgX"
try:
    SC.view_settings.look = "AgX - Medium High Contrast"
except TypeError:
    pass
SC.render.image_settings.file_format = "PNG"


def look_cam(name, loc, target, lens=24.0, ortho=None):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    cd.clip_start = 0.1
    cd.clip_end = 60000.0
    if ortho:
        cd.type = "ORTHO"
        cd.ortho_scale = ortho
    ob = bpy.data.objects.new(name, cd)
    SC.collection.objects.link(ob)
    ob.location = loc
    d = Vector(target) - Vector(loc)
    ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return ob


def hide(pred, state=True):
    for o in SC.objects:
        if pred(o):
            o.hide_render = state


def render(name, cam, w=1920, h=1080):
    SC.camera = cam
    SC.render.resolution_x = w
    SC.render.resolution_y = h
    SC.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("[o42r] wrote", SC.render.filepath)


SHOTS = {
    # name: (camera, target, lens)
    "01_arrival_docks_shield": ((-8.0, 438.0, 16.0), (14.0, 660.0, 2.0), 20.0),
    "02_grand_concourse_dome": (tuple(polar(62.0, 250.0, 10.7)), (0.0, 0.0, 24.0), 18.0),
    "03_commerce_neon_street": (tuple(polar(183.0, 14.0, 1.8)), tuple(polar(183.0, 34.0, 6.0)), 22.0),
    "04_academy_wing": (tuple(polar(186.0, 326.0, 2.2)), tuple(polar(140.0, 312.0, 11.0)), 22.0),
    "05_leisure_event_horizon": ((92.0, -352.0, 2.2), (124.0, -390.0, 2.4), 22.0),
    "06_leisure_game_room": ((-76.0, -350.0, 2.4), (-110.0, -392.0, 1.4), 22.0),
    "07_observation_lounge_view": ((6.0, -592.0, 3.4), (300.0, -2600.0, -1300.0), 18.0),
    "08_ring_promenade_viewport": (tuple(polar(319.6, 298.6, 2.0)), tuple(polar(2400.0, 308.0, -1000.0)), 18.0),
    "09_underdecks_pipeway": (tuple(polar(305.0, 238.0, -10.2)), tuple(polar(312.0, 222.0, -7.6)), 22.0),
    "10_residential_ring": (tuple(polar(183.0, 196.0, 1.8)), tuple(polar(183.0, 216.0, 8.0)), 22.0),
    "11_concourse_oculus": ((-6.0, -30.0, 6.0), (0.0, -18.0, -20.0), 22.0),
}


def map_render():
    """Top-down: ceilings off, the planet off; labels, the tram's stations and the Underdecks' outline drawn on."""
    lab = collection("O42_MapLabels")
    hide(lambda o: o.get("o42_roof") or any(c.name == "O42_RenderOnly" for c in o.users_collection) and o.type == "MESH")
    labels = [("ARRIVAL DOCKS", (0.0, 470.0)), ("GRAND\nCONCOURSE", (0.0, -40.0)), ("COMMERCE RING", tuple(polar(190.0, 45.0))[:2]),
              ("ACADEMY WING", tuple(polar(190.0, 315.0))[:2]), ("RESIDENTIAL RING", tuple(polar(190.0, 225.0))[:2]),
              ("CIVIC QUARTER", tuple(polar(190.0, 135.0))[:2]), ("KESSLER\nSPIRE", (430.0, -70.0)), ("LEISURE DECK", (0.0, -360.0)),
              ("OBSERVATION LOUNGE", (0.0, -560.0)), ("HOMESTEAD\nTERRACES", (-410.0, 0.0)), ("UNDERDECKS (BELOW)", (-230.0, -255.0))]
    for i, (t, q) in enumerate(labels):
        ob = text_mesh(t, 20.0 if "\n" not in t else 18.0, lab, "MapLabel_%d" % i, (q[0], q[1], 120.0), m="Window_Cool", rot_x=0.0, extrude=0.0)
    for i, (t, q) in enumerate((("ARRIVAL WAY", (36.0, 180.0)), ("MERIDIAN AVE", (180.0, 36.0)), ("HORIZON WALK", (36.0, -180.0)), ("HEARTH ROW", (-180.0, 36.0)),
                                ("RING PROMENADE + TRAM", tuple(polar(345.0, 112.0))[:2]))):
        text_mesh(t, 9.0, lab, "MapStreet_%d" % i, (q[0], q[1], 120.0), m="Sign", rot_x=0.0, extrude=0.0)
    for n, (a, title) in enumerate([(90, 1), (45, 2), (0, 3), (315, 4), (270, 5), (225, 6), (180, 7), (135, 8)]):
        q = polar(305.0, a, 119.0)
        p = Part("MapTram_%d" % n)
        p.cyl(tuple(q), 7.0, 7.0, 0.2, "SignCyan", seg=16)
        p.finish(lab, nocol=True)
        text_mesh("T%d" % title, 8.0, lab, "MapTramLabel_%d" % n, (q.x, q.y, 120.0), m="HullDark", rot_x=0.0, extrude=0.0)
    ud = Part("MapUnderdecks")
    for a, b in (((-8.0, -60.0), (-8.0, -292.0)), ((-205.0, -205.0), (-145.0, -205.0)), ((-145.0, -205.0), (-145.0, -145.0)),
                 ((-145.0, -145.0), (-205.0, -145.0)), ((-205.0, -145.0), (-205.0, -205.0)),
                 (tuple(polar(291.0, 225.0))[:2], tuple(polar(250.0, 225.0))[:2])):
        ud.beam((a[0], a[1], 118.0), (b[0], b[1], 118.0), 2.0, "Hazard")
    for i in range(178, 272, 2):
        ud.beam(tuple(polar(305.0, i, 118.0)), tuple(polar(305.0, i + 1.2, 118.0)), 2.0, "Hazard")
    ud.finish(lab, nocol=True)
    text_mesh("OUTPOST-42  |  CITY MAP  |  stage 1 layout  |  100 m grid", 14.0, lab, "MapTitle", (-120.0, 700.0, 120.0), m="Sign", rot_x=0.0, extrude=0.0, align="CENTER")
    grid = Part("MapGrid")
    for x in range(-600, 601, 100):
        grid.box((x, 50.0, 117.0), (0.6, 1400.0, 0.1), "HullMid")
    for y in range(-650, 751, 100):
        grid.box((0.0, y, 117.0), (1300.0, 0.6, 0.1), "HullMid")
    grid.finish(lab, nocol=True)
    cam = look_cam("Cam_Map", (-60.0, 50.0, 1500.0), (-60.0, 50.0, 0.0), ortho=1460.0)
    cam.rotation_euler = (0.0, 0.0, 0.0)
    w = SC.world
    SC.world = None
    sun = bpy.data.lights.new("Map_Sun", "SUN")
    sun.energy = 2.5
    so = bpy.data.objects.new("Map_Sun", sun)
    so.rotation_euler = (math.radians(25), 0, math.radians(30))
    SC.collection.objects.link(so)
    render("00_overview_map", cam, 2400, 2400)
    SC.world = w
    hide(lambda o: True, False)
    so.hide_render = True
    for o in lab.all_objects:
        o.hide_render = True


only = [a for a in ARGS if not a.startswith("--")]
if not only or "map" in only:
    map_render()
for name, (loc, tgt, lens) in SHOTS.items():
    if only and not any(o in name for o in only):
        continue
    render(name, look_cam("Cam_" + name, loc, tgt, lens))
