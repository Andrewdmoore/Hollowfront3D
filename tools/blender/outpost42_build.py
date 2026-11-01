## Outpost-42's exterior: the orbital capital hub (Kessler's executives live here), low-poly and flat-shaded. Builds
## assets/models/zones/outpost42_exterior.blend from nothing (no hand edits: re-run to change it) and exports
##   assets/models/zones/outpost42_exterior.glb   the station (Blender +Z up = Godot +Y; 1 unit = 1 m, ~420 m tall)
##   assets/models/ships/courier.glb               a small fast ship (nose +X, ~14 m)
##   assets/models/ships/hauler.glb                a cargo hauler (nose +X, ~32 m)
##   assets/models/ships/ashfall_shuttle.glb       the Ashfall shuttle, taken from the outpost .blend's Shuttle
##                                                  collection (flying: no legs or ramp; nose +X, ~9 m; the root at
##                                                  its hull's centre)
## The station's look keeps the 2D title art's: dark gunmetal and bronze structure, cyan light strips with magenta
## accents, a domed tower, antenna masts -- but cleaner and richer than Ashfall (pale hull plating, warm city lights).
## Parts Godot animates (scripts/world/outpost42.gd), by node name:
##   RingA, RingB       habitat rings (empties at the station's axis: spin them about Godot Y)
##   Blink_<group>      landing / beacon lights blinking together (Red_A, Red_B, Green, White, Amber)
##   Dock_<n>           empties at the docking cradles' mouths (ships arrive / leave there), facing out (+X local)
## Everything is built round the station's axis (x = y = 0): the hub drum at z -13..13.
## Run: "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" -b --factory-startup --python tools/blender/outpost42_build.py
import bpy, bmesh, math, os, random
from mathutils import Vector, Matrix

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLEND = os.path.join(REPO, "assets", "models", "zones", "outpost42_exterior.blend")
GLB = os.path.join(REPO, "assets", "models", "zones", "outpost42_exterior.glb")
SHIPS = os.path.join(REPO, "assets", "models", "ships")
OUTPOST_BLEND = os.path.join(REPO, "assets", "models", "hollowfront_outpost.blend")
SHUTTLE_KEEP = ("Shuttle_Hull", "Shuttle_Wings", "Shuttle_WingStripes", "Shuttle_Canopy", "Shuttle_Engines",
                "Shuttle_Exhaust_NoCol", "Shuttle_Fin", "Shuttle_Hatch", "Shuttle_NavLights_NoCol")
rng = random.Random(42)

# ------------------------------------------------------------------ materials (flat colours; lights emit)
PALETTE = {
    "Hull": ((0.60, 0.62, 0.66), 0.0, 0.0),            # pale clean plating: the rich side of the frontier
    "HullWarm": ((0.66, 0.62, 0.56), 0.0, 0.0),
    "HullMid": ((0.33, 0.35, 0.39), 0.0, 0.0),
    "HullDark": ((0.13, 0.145, 0.17), 0.0, 0.0),        # the 2D art's gunmetal
    "Bronze": ((0.52, 0.34, 0.17), 0.0, 0.0),           # its rust-bronze trim
    "Solar": ((0.06, 0.10, 0.22), 0.0, 0.0),
    "SolarFrame": ((0.42, 0.44, 0.48), 0.0, 0.0),
    "Radiator": ((0.80, 0.79, 0.74), 0.0, 0.0),
    "Strip_Cyan": ((0.30, 0.85, 1.0), 6.0, 0.0),
    "Strip_Magenta": ((0.95, 0.30, 0.90), 5.0, 0.0),
    "Window_Warm": ((1.0, 0.70, 0.36), 4.0, 0.0),
    "Window_Cool": ((0.78, 0.90, 1.0), 3.0, 0.0),
    "Dome": ((0.10, 0.22, 0.32), 0.6, 0.0),
    "Sign": ((1.0, 0.62, 0.20), 7.0, 0.0),
    "Light_Red": ((1.0, 0.12, 0.08), 12.0, 0.0),
    "Light_Green": ((0.20, 1.0, 0.35), 12.0, 0.0),
    "Light_White": ((1.0, 0.96, 0.88), 14.0, 0.0),
    "Light_Amber": ((1.0, 0.60, 0.15), 10.0, 0.0),
    "Engine_Glow": ((0.45, 0.85, 1.0), 10.0, 0.0),
}
MATS = {}


def mat(name):
    if name in MATS:
        return MATS[name]
    col, emit, _ = PALETTE[name]
    m = bpy.data.materials.new("O42_" + name)
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*col, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.75
    bsdf.inputs["Metallic"].default_value = 0.0
    if emit > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*col, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit
    MATS[name] = m
    return m


# ------------------------------------------------------------------ mesh building
class Part:
    """A mesh object being built: shapes added with a material each; finish() makes the flat-shaded object."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def _tag(self, faces, m):
        i = self.mi(m)
        for f in faces:
            f.material_index = i

    def _op(self, fn, m, **kw):
        before = set(self.bm.faces)
        fn(self.bm, **kw)
        new = [f for f in self.bm.faces if f not in before]
        self._tag(new, m)
        return new

    def poly(self, pts, m):
        vs = [self.bm.verts.new(p) for p in pts]
        f = self.bm.faces.new(vs)
        self._tag([f], m)
        return f

    def cyl(self, z0, z1, r0, r1, m, seg=12, at=(0, 0), rot=None):
        """A capped prism along Z from z0 to z1 (radius r0 -> r1), seg sides."""
        h = z1 - z0
        mtx = Matrix.Translation((at[0], at[1], (z0 + z1) * 0.5))
        if rot is not None:
            mtx = rot @ mtx
        self._op(bmesh.ops.create_cone, m, cap_ends=True, cap_tris=False, segments=seg, radius1=r0, radius2=r1,
                 depth=h, matrix=mtx)

    def box(self, c, s, m, rot=None):
        mtx = Matrix.Translation(c) @ (rot.to_4x4() if rot is not None else Matrix.Identity(4)) @ Matrix.Diagonal((s[0], s[1], s[2], 1.0))
        self._op(bmesh.ops.create_cube, m, size=1.0, matrix=mtx)

    def beam(self, a, b, t, m, t2=None):
        a, b = Vector(a), Vector(b)
        d = b - a
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
        mtx = Matrix.Translation((a + b) * 0.5) @ rot.to_4x4() @ Matrix.Diagonal((t, t2 if t2 else t, d.length, 1.0))
        self._op(bmesh.ops.create_cube, m, size=1.0, matrix=mtx)

    def ball(self, c, r, m, subd=2, squash=1.0):
        mtx = Matrix.Translation(c) @ Matrix.Diagonal((r, r, r * squash, 1.0))
        self._op(bmesh.ops.create_icosphere, m, subdivisions=subd, radius=1.0, matrix=mtx)

    def cone(self, c, r0, r1, h, m, seg=10, direction=(0, 0, 1)):
        d = Vector(direction).normalized()
        rot = Vector((0, 0, 1)).rotation_difference(d).to_matrix().to_4x4()
        mtx = Matrix.Translation(Vector(c) + d * (h * 0.5)) @ rot
        self._op(bmesh.ops.create_cone, m, cap_ends=True, cap_tris=False, segments=seg, radius1=r0, radius2=r1, depth=h, matrix=mtx)

    def ring(self, R, d, w, z, m, seg=48, m_in=None, alt=None, alt_every=4):
        """A ring of rectangular cross-section round the Z axis: radii R -+ d/2, height w at z (every alt_every-th
        segment's outside in `alt`: the plating's panel bands)."""
        ri, ro, z0, z1 = R - d * 0.5, R + d * 0.5, z - w * 0.5, z + w * 0.5
        for i in range(seg):
            a0, a1 = 2 * math.pi * i / seg, 2 * math.pi * (i + 1) / seg
            c0, s0, c1, s1 = math.cos(a0), math.sin(a0), math.cos(a1), math.sin(a1)
            o = lambda r, c, s, zz: (r * c, r * s, zz)
            self.poly([o(ro, c0, s0, z0), o(ro, c1, s1, z0), o(ro, c1, s1, z1), o(ro, c0, s0, z1)], alt if alt and i % alt_every == 0 else m)      # outer
            self.poly([o(ri, c0, s0, z1), o(ri, c1, s1, z1), o(ri, c1, s1, z0), o(ri, c0, s0, z0)], m_in or m)  # inner
            self.poly([o(ri, c0, s0, z1), o(ro, c0, s0, z1), o(ro, c1, s1, z1), o(ri, c1, s1, z1)], m)      # top
            self.poly([o(ri, c1, s1, z0), o(ro, c1, s1, z0), o(ro, c0, s0, z0), o(ri, c0, s0, z0)], m)      # bottom

    def panel_on(self, a, r, z, w, h, m, out=0.15):
        """A flat quad on a cylinder's side at angle a (radians), radius r, centred at height z, facing out."""
        rh = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((-math.sin(a), math.cos(a), 0))
        c = rh * (r + out) + Vector((0, 0, z))
        zz = Vector((0, 0, 1))
        self.poly([c - t * w / 2 - zz * h / 2, c + t * w / 2 - zz * h / 2, c + t * w / 2 + zz * h / 2, c - t * w / 2 + zz * h / 2], m)

    def panel_in(self, a, r, z, w, h, m, out=0.15):
        """As panel_on, on a ring's inside, facing the axis."""
        rh = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((-math.sin(a), math.cos(a), 0))
        c = rh * (r - out) + Vector((0, 0, z))
        zz = Vector((0, 0, 1))
        self.poly([c + t * w / 2 - zz * h / 2, c - t * w / 2 - zz * h / 2, c - t * w / 2 + zz * h / 2, c + t * w / 2 + zz * h / 2], m)

    def finish(self, coll, parent=None):
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(mat(m))
        for p in me.polygons:
            p.use_smooth = False
        ob = bpy.data.objects.new(self.name, me)
        coll.objects.link(ob)
        if parent is not None:
            ob.parent = parent
        return ob


def empty(name, coll, at=(0, 0, 0), parent=None, rot_z=0.0):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "ARROWS"
    e.empty_display_size = 6.0
    e.location = at
    e.rotation_euler = (0, 0, rot_z)
    coll.objects.link(e)
    if parent is not None:
        e.parent = parent
    return e


def windows_on_cyl(part, r, z0, z1, seg, rows_every=4.2, fill=0.55, mats=("Window_Warm",), w=2.2, h=1.6, a_off=0.0):
    """Lit windows round a cylinder's side: rows every rows_every m, about `fill` of them lit."""
    n_cols = max(6, int(2 * math.pi * r / 4.0))
    z = z0 + rows_every * 0.6
    while z < z1 - 1.0:
        for k in range(n_cols):
            if rng.random() < fill:
                a = a_off + 2 * math.pi * (k + 0.5) / n_cols
                part.panel_on(a, r * math.cos(math.pi / seg), z, w, h, rng.choice(mats))
        z += rows_every


# ------------------------------------------------------------------ the station
def build_station(coll):
    root = empty("Outpost42", coll)
    hull = Part("Station_Hull")
    lights = Part("Station_Lights")          # windows, strips, the sign: all emissive, one draw call per material
    # the hub drum (z -13..13): the commercial heart
    hull.cyl(-13, 13, 46, 46, "Hull", seg=16)
    hull.cyl(13, 24, 46, 30, "HullMid", seg=16)
    hull.cyl(-24, -13, 30, 46, "HullMid", seg=16)
    hull.cyl(-1.2, 1.2, 47.5, 47.5, "Bronze", seg=16)                     # a bronze belt
    for k in range(22):                                                    # the hub's skyline: towers on its upper deck
        a = 2 * math.pi * (k + rng.uniform(-0.2, 0.2)) / 22
        r = rng.uniform(31, 39)
        h = rng.uniform(5, 16)
        c = Vector((math.cos(a) * r, math.sin(a) * r, 0))
        zb = 24 - (r - 30) / 16 * 11                                       # standing on the chamfer
        hull.box(c + Vector((0, 0, zb + h / 2)), (4.5, 4.5, h), rng.choice(("Hull", "HullWarm", "HullMid")), rot=Matrix.Rotation(a, 3, "Z"))
        for zz in range(int(h // 2.4)):
            if rng.random() < 0.7:
                lights.panel_on(a, r + 2.3, zb + 1.4 + zz * 2.4, 2.4, 1.0, "Window_Warm", out=0.05)
    windows_on_cyl(lights, 46, -12, 12, 16, rows_every=3.6, fill=0.62, mats=("Window_Warm", "Window_Warm", "Window_Cool"))
    for k in range(16):                                                    # cyan strips under the eaves
        a = 2 * math.pi * (k + 0.5) / 16
        lights.panel_on(a, 46 * math.cos(math.pi / 16), 11.6, 15.0, 0.5, "Strip_Cyan")
        lights.panel_on(a, 46 * math.cos(math.pi / 16), -11.6, 15.0, 0.5, "Strip_Cyan")
    # the upper column (z 24..128): towers of residences, a wider deck every 18 m
    hull.cyl(24, 128, 21, 18, "HullWarm", seg=12)
    for z in range(34, 128, 18):
        hull.cyl(z - 1.5, z + 1.5, 24, 24, "HullDark", seg=12)
        for k in range(12):
            lights.panel_on(2 * math.pi * (k + 0.5) / 12, 24 * math.cos(math.pi / 12), z, 5.5, 0.5, "Strip_Cyan" if k % 4 else "Strip_Magenta", out=0.1)
    windows_on_cyl(lights, 19.5, 26, 126, 12, rows_every=3.4, fill=0.5, mats=("Window_Warm", "Window_Warm", "Window_Warm", "Window_Cool"), w=1.6, h=1.3)
    # the executives' crown (z 128..175): a drum, the dome (the 2D art's domed tower), its lit band
    hull.cyl(128, 142, 30, 32, "HullDark", seg=16)
    windows_on_cyl(lights, 31, 129, 141, 16, rows_every=3.0, fill=0.8, mats=("Window_Warm",), w=3.2, h=1.8)
    hull.ball((0, 0, 142), 29, "Dome", subd=2, squash=0.9)
    for z in (150.0, 158.0):
        r = 29 * math.sqrt(max(0.0, 1.0 - ((z - 142) / (29 * 0.9)) ** 2))
        for k in range(20):
            lights.panel_on(2 * math.pi * (k + 0.5) / 20, r - 0.4, z, 4.6, 0.7, "Strip_Cyan", out=0.6)
    # the spire and its antennas (z 165..300)
    hull.cyl(165, 215, 7, 3, "HullMid", seg=8)
    hull.cyl(215, 300, 3, 0.4, "HullDark", seg=6)
    for z in (190.0, 230.0, 262.0):
        hull.cyl(z - 0.6, z + 0.6, 9 - (z - 190) * 0.04, 9 - (z - 190) * 0.04, "Bronze", seg=8)
    for k in range(6):                                                     # masts round the crown
        a = 2 * math.pi * k / 6 + 0.3
        base = Vector((math.cos(a) * 22, math.sin(a) * 22, 160))
        hull.beam(base, base + Vector((math.cos(a) * 6, math.sin(a) * 6, 40 + 12 * (k % 3))), 0.7, "HullDark")
    # dishes on the hub's upper deck
    for k, a in enumerate((0.4, 2.0, 3.9, 5.2)):
        c = Vector((math.cos(a) * 36, math.sin(a) * 36, 22))
        hull.beam(c, c + Vector((0, 0, 7)), 1.0, "HullMid")
        hull.cone(c + Vector((0, 0, 7)), 1.0, 7.5 - k % 2 * 2.5, 3.0, "Radiator", seg=10, direction=(math.cos(a) * 0.5, math.sin(a) * 0.5, 0.8))
    # the lower column (z -24..-150): industry, radiators, the docking arms
    hull.cyl(-150, -24, 12, 18, "HullMid", seg=12)
    for z in range(-140, -24, 16):
        hull.cyl(z - 1.2, z + 1.2, 17 - (-z - 24) * 0.04 + 2, 17 - (-z - 24) * 0.04 + 2, "HullDark", seg=12)
    windows_on_cyl(lights, 15.5, -148, -26, 12, rows_every=4.0, fill=0.35, mats=("Window_Warm", "Window_Cool"), w=1.4, h=1.0)
    for k in range(4):                                                     # radiator fins, edge-on to the sun
        a = 2 * math.pi * k / 4 + math.pi / 4
        rh = Vector((math.cos(a), math.sin(a), 0))
        for j in range(3):
            z = -132 + j * 22
            hull.box(rh * 32 + Vector((0, 0, z)), (28, 0.6, 16), "Radiator", rot=Matrix.Rotation(a, 3, "Z"))
            hull.beam(rh * 14 + Vector((0, 0, z)), rh * 18 + Vector((0, 0, z)), 1.4, "HullDark")
    hull.ball((0, 0, -162), 20, "HullMid", subd=2, squash=0.8)            # the freight bulb
    hull.cyl(-168, -156, 22, 22, "HullDark", seg=14)
    for k in range(14):
        lights.panel_on(2 * math.pi * (k + 0.5) / 14, 22 * math.cos(math.pi / 14), -162, 7.0, 0.6, "Strip_Cyan", out=0.1)
    # solar wings (z 100, along +-X), panels tilted to the sun
    for side in (1, -1):
        hull.beam((side * 18, 0, 112), (side * 290, 0, 112), 2.6, "SolarFrame")
        for j in range(6):
            x = side * (60 + j * 38)
            for yy in (1, -1):
                hull.box((x, yy * 12, 112), (34, 20, 0.6), "Solar", rot=Matrix.Rotation(yy * 0.35, 3, "X"))
                hull.box((x, yy * 12, 112), (35, 0.8, 0.9), "SolarFrame", rot=Matrix.Rotation(yy * 0.35, 3, "X"))
    # the sign (OUTPOST-42 on the hub drum's +Y face): the 2D art's station plate, lit
    sign_board(coll, root)
    # docking arms (z -70, at 45 + 90 k degrees), their cradles, landing lights; ships in two of them
    blink = {g: Part("Blink_" + g) for g in ("Red_A", "Red_B", "Green", "White", "Amber")}
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        rh = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((-math.sin(a), math.cos(a), 0))
        z = Vector((0, 0, -70))
        for side in (1, -1):                                               # a truss: two rails and braces
            off = t * side * 4.0
            hull.beam(rh * 16 + z + off, rh * 150 + z + off, 1.8, "HullDark")
        for j in range(8):
            r = 22 + j * 16
            hull.beam(rh * r + z + t * 4, rh * (r + 16) + z - t * 4, 0.8, "Bronze")
            blink["Amber" if j % 2 else "White"].box(rh * (r + 8) + z + Vector((0, 0, 1.6)), (1.1, 1.1, 1.1), "Light_Amber" if j % 2 else "Light_White")
        cradle_c = rh * 158 + z
        hull.box(cradle_c, (18, 22, 14), "HullMid", rot=Matrix.Rotation(a, 3, "Z"))
        hull.box(cradle_c + rh * 9.5, (1.0, 18, 10), "HullDark", rot=Matrix.Rotation(a, 3, "Z"))
        lights.panel_on(a, 167.0, -70, 14, 0.7, "Strip_Cyan", out=0.6)
        for side in (1, -1):                                               # red / green at the mouth, like a harbour
            p = cradle_c + rh * 10.5 + t * side * 10 + Vector((0, 0, 6.5))
            if side > 0:
                blink["Red_A" if k % 2 else "Red_B"].box(p, (1.6, 1.6, 1.6), "Light_Red")
            else:
                blink["Green"].box(p, (1.6, 1.6, 1.6), "Light_Green")
        empty("Dock_%d" % (k + 1), coll, at=cradle_c + rh * 12, parent=root, rot_z=a)
        if k in (0, 2):
            ship = courier_part("Docked_Courier_%d" % (k + 1))
            ob = ship.finish(coll, root)
            ob.location = cradle_c + rh * 2
            ob.rotation_euler = (0, 0, a + math.pi)
    for k in range(6):                                                     # beacons up the spire and on the wings
        blink["Red_A" if k % 2 else "Red_B"].box((0, 0, 300.5) if k == 0 else (0, 0, 216 + k * 14), (1.4, 1.4, 1.4), "Light_Red")
    for side in (1, -1):
        blink["White"].box((side * 291, 0, 113.8), (1.6, 1.6, 1.6), "Light_White")
        blink["Red_A"].box((side * 291, 0, 110.2), (1.4, 1.4, 1.4), "Light_Red")
    hull.finish(coll, root)
    lights.finish(coll, root)
    for g, p in blink.items():
        p.finish(coll, root)
    # the habitat rings: spin about the axis (Godot animates RingA / RingB)
    ring_a = empty("RingA", coll, parent=root)
    ra = Part("RingA_Hull")
    rl = Part("RingA_Lights")
    ra.ring(170, 20, 28, 0, "Hull", seg=48, m_in="HullWarm", alt="HullMid", alt_every=4)
    for k in range(16):                                                    # rooftop modules: habitats, tanks
        a = 2 * math.pi * (k + 0.3) / 16
        rh = Vector((math.cos(a), math.sin(a), 0))
        ra.box(rh * (170 + rng.uniform(-4, 4)) + Vector((0, 0, 15.5)), (rng.uniform(8, 16), rng.uniform(6, 10), rng.uniform(3, 6)),
               rng.choice(("HullMid", "HullWarm", "Bronze")), rot=Matrix.Rotation(a, 3, "Z"))
    ra.ring(170, 21.5, 2.0, 0, "Bronze", seg=48)
    for k in range(48):                                                    # outer windows, inner city glow
        a = 2 * math.pi * (k + 0.5) / 48
        for zz in (-9.0, -4.5, 0.0, 4.5, 9.0):
            if rng.random() < 0.6:
                rl.panel_on(a, 180 * math.cos(math.pi / 48), zz, 6.5, 1.8, rng.choice(("Window_Warm", "Window_Warm", "Window_Cool")))
        for zz in (-7.0, 7.0):
            if rng.random() < 0.8:
                rl.panel_in(a, 160 * math.cos(math.pi / 48), zz, 8.0, 3.0, "Window_Warm")
        if k % 6 == 0:
            rl.panel_on(a, 180 * math.cos(math.pi / 48), 13.2, 18.0, 0.8, "Strip_Magenta" if k % 12 == 0 else "Strip_Cyan")
    for k in range(4):                                                     # spokes to the hub
        a = 2 * math.pi * k / 4
        rh = Vector((math.cos(a), math.sin(a), 0))
        ra.beam(rh * 46, rh * 160, 7.0, "HullMid")
        ra.box(rh * 103, (10, 10, 10), "HullDark", rot=Matrix.Rotation(a, 3, "Z"))
    ra.finish(coll, ring_a)
    rl.finish(coll, ring_a)
    ring_b = empty("RingB", coll, at=(0, 0, 82), parent=root)
    rb = Part("RingB_Hull")
    rbl = Part("RingB_Lights")
    rb.ring(104, 12, 16, 0, "HullWarm", seg=36, m_in="Hull", alt="Bronze", alt_every=6)
    for k in range(36):
        a = 2 * math.pi * (k + 0.5) / 36
        for zz in (-4.0, 0.0, 4.0):
            if rng.random() < 0.55:
                rbl.panel_on(a, 110 * math.cos(math.pi / 36), zz, 5.0, 1.4, "Window_Warm")
        if k % 3 == 0:
            rbl.panel_on(a, 110 * math.cos(math.pi / 36), -7.4, 12.0, 0.6, "Strip_Cyan")
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        rh = Vector((math.cos(a), math.sin(a), 0))
        rb.beam(rh * 19, rh * 98, 4.5, "HullDark")
    rb.finish(coll, ring_b)
    rbl.finish(coll, ring_b)
    return root


def sign_board(coll, root):
    """OUTPOST-42 in lit letters on a dark plate, on the hub drum facing +Y."""
    plate = Part("Sign_Plate")
    plate.box((0, 47.6, 0), (64, 1.2, 9), "HullDark")
    plate.finish(coll, root)
    cu = bpy.data.curves.new("SignText", "FONT")
    cu.body = "OUTPOST-42"
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.size = 7.2
    cu.extrude = 0.25
    txt = bpy.data.objects.new("Sign_Text", cu)
    coll.objects.link(txt)
    txt.location = (0, 48.4, 0)
    txt.rotation_euler = (math.pi / 2, 0, math.pi)                    # upright, reading from +Y
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(txt.evaluated_get(dg))
    ob = bpy.data.objects.new("Sign_Letters", me)
    coll.objects.link(ob)
    ob.matrix_world = txt.matrix_world
    me.materials.clear()
    me.materials.append(mat("Sign"))
    for p in me.polygons:
        p.use_smooth = False
    bpy.data.objects.remove(txt)
    ob.parent = root


# ------------------------------------------------------------------ ships
def courier_part(name):
    p = Part(name)
    p.cone((-7, 0, 0), 2.0, 0.4, 14, "Hull", seg=4, direction=(1, 0, 0))          # the fuselage, nose +X
    p.box((-1.5, 0, -0.2), (6, 11, 0.4), "HullMid")                             # wings
    p.box((-5.5, 0, 0.8), (3, 0.4, 2.6), "HullDark")
    p.box((2.0, 0, 0.9), (2.6, 1.4, 0.8), "Dome")                               # canopy
    for y in (2.6, -2.6):
        p.box((-6.2, y, 0), (2.4, 1.6, 1.6), "HullDark")                        # engine pods
        p.box((-7.6, y, 0), (0.3, 1.2, 1.2), "Engine_Glow")
    p.box((-1.5, 5.4, -0.2), (0.6, 0.6, 0.6), "Light_Red")
    p.box((-1.5, -5.4, -0.2), (0.6, 0.6, 0.6), "Light_Green")
    return p


def hauler_part(name):
    p = Part(name)
    p.box((0, 0, 0), (26, 3, 3), "HullDark")                                    # the spine
    for i in range(4):                                                         # containers
        x = -9 + i * 6
        p.box((x, 0, 2.8), (5.4, 5.6, 2.6), rng.choice(("Bronze", "HullWarm", "HullMid", "Bronze")))
        p.box((x, 0, -2.8), (5.4, 5.6, 2.6), rng.choice(("HullWarm", "Bronze", "HullMid")))
    p.box((14, 0, 0.5), (5, 5, 4), "Hull")                                      # the bridge
    p.box((16.2, 0, 1.4), (1.0, 4, 1.2), "Window_Warm")
    for y in (2.4, -2.4):
        p.box((-14.5, y, 0), (3, 2.4, 2.4), "HullMid")
        p.box((-16.1, y, 0), (0.3, 2.0, 2.0), "Engine_Glow")
    p.box((14, 0, 2.8), (0.8, 0.8, 0.8), "Light_White")
    return p


def shuttle_objects(coll):
    """The Ashfall shuttle from the outpost .blend (read only): its flying parts, nose +X, the root at the hull's
    centre (so it turns and flies about its middle) -- every part keeps its place on the hull -- and its engine glows
    at the engines' sterns."""
    if not os.path.exists(OUTPOST_BLEND):
        print("[outpost42] no outpost .blend: no shuttle")
        return None
    with bpy.data.libraries.load(OUTPOST_BLEND, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if n in SHUTTLE_KEEP]
    parts = [ob for ob in dst.objects if ob is not None]
    for ob in parts:
        coll.objects.link(ob)
        ob.parent = None
    bpy.context.view_layer.update()

    def bounds(obs):
        pts = [ob.matrix_world @ Vector(c) for ob in obs for c in ob.bound_box]
        return (Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))),
                Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts))))
    hull = [ob for ob in parts if ob.name == "Shuttle_Hull"]
    lo, hi = bounds(hull or parts)
    centre = (lo + hi) * 0.5
    root = empty("AshfallShuttle", coll)
    for ob in parts:
        ob.location = ob.location - centre
        ob.parent = root
        ob.name = ob.name.replace("_NoCol", "")
    bpy.context.view_layer.update()
    engines = [ob for ob in parts if ob.name.startswith("Shuttle_Engines")]
    elo, ehi = bounds(engines or hull or parts)
    # engine glow discs on the engines' sterns (the shuttle's own engines are dark on the pad)
    glow = Part("Shuttle_EngineGlow")
    ey = (elo.y + ehi.y) * 0.5
    ez = (elo.z + ehi.z) * 0.5
    half = (ehi.y - elo.y) * 0.25
    for y in (ey - half, ey + half):
        glow.box((elo.x - 0.06, y, ez), (0.12, min(0.9, half * 1.6), min(0.6, (ehi.z - elo.z) * 0.7)), "Engine_Glow")
    glow.finish(coll, root)
    print("[outpost42] shuttle: hull centre", tuple(round(v, 2) for v in centre), "engines' stern x", round(elo.x, 2))
    return root


# ------------------------------------------------------------------ export
def export(objs_root, path):
    bpy.ops.object.select_all(action="DESELECT")
    stack = [objs_root]
    while stack:
        o = stack.pop()
        o.select_set(True)
        stack.extend(o.children)
    bpy.context.view_layer.objects.active = objs_root
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True, export_apply=True,
                              export_extras=True, export_lights=False, export_cameras=False, export_animations=False)
    print("[outpost42] ->", path)


def main():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    scene = bpy.context.scene
    station = bpy.data.collections.new("Outpost42")
    ships = bpy.data.collections.new("Ships")
    scene.collection.children.link(station)
    scene.collection.children.link(ships)
    root = build_station(station)
    courier = empty("Courier", ships, at=(0, 400, 0))
    courier_part("Courier_Body").finish(ships, courier)
    hauler = empty("Hauler", ships, at=(0, 440, 0))
    hauler_part("Hauler_Body").finish(ships, hauler)
    shuttle = shuttle_objects(ships)
    if shuttle:
        shuttle.location = (0, 480, 0)
    tris = sum(len(o.data.polygons) for o in station.all_objects if o.type == "MESH")
    print("[outpost42] station faces:", tris)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)
    export(root, GLB)
    for r, n in ((courier, "courier"), (hauler, "hauler"), (shuttle, "ashfall_shuttle")):
        if r is None:
            continue
        keep = r.location.copy()
        r.location = (0, 0, 0)
        export(r, os.path.join(SHIPS, n + ".glb"))
        r.location = keep


main()
