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
for attr, val in (("taa_render_samples", 48), ("use_shadows", True), ("use_raytracing", True), ("shadow_ray_count", 1),
                  ("use_gtao", True), ("use_bloom", True)):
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
    # name: (camera, target, lens, caption)
    "01_arrival_docks": ((-70.0, 392.0, 14.0), (25.0, 560.0, 16.0), 22.0),
    "02_grand_concourse": (tuple(polar(62.0, 250.0, GAL_EYE := 10.7)), (0.0, 0.0, 15.0), 20.0),
    "03_view_from_the_dome": ((-18.0, -26.0, 1.7), (24.0, 44.0, 70.0), 16.0),
    "04_commerce_ring": (tuple(polar(138.0, 22.0, 2.4)), tuple(polar(150.0, 52.0, 5.0)), 22.0),
    "05_academy_wing": (tuple(polar(105.0, 325.0, 4.0)), tuple(polar(205.0, 305.0, 12.0)), 22.0),
    "06_leisure_deck": ((-36.0, -352.0, 7.0), (24.0, -432.0, 2.0), 22.0),
    "07_view_from_the_observation_lounge": ((0.0, -505.0, 2.4), (0.0, -1100.0, -160.0), 18.0),
    "08_kessler_spire": ((298.0, -26.0, 2.0), (430.0, 0.0, 96.0), 20.0),
    "09_underdecks_backwash": ((-201.0, -201.0, -9.6), (-160.0, -160.0, -10.5), 20.0),
    "10_underdecks_pipeway": (tuple(polar(305.0, 236.0, -9.8)), tuple(polar(305.0, 214.0, -9.0)), 22.0),
    "11_residential_ring": (tuple(polar(100.0, 222.0, 4.0)), tuple(polar(200.0, 232.0, 14.0)), 22.0),
    "12_civic_quarter": (tuple(polar(118.0, 140.0, 3.0)), tuple(polar(215.0, 115.0, 9.0)), 22.0),
    "13_ring_promenade_tram": (tuple(polar(296.0, 80.0, 3.0)), tuple(polar(306.0, 92.0, 11.0)), 20.0),
    "14_homestead_terraces": ((-345.0, -40.0, 6.0), (-450.0, 30.0, 2.0), 22.0),
    "15_aerial": ((520.0, -760.0, 430.0), (0.0, 0.0, -20.0), 30.0),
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
