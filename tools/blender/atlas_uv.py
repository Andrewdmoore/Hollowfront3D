import bpy, bmesh, os
import numpy as np
from mathutils import Vector

TEX_DIR = r"C:\Users\adm11\OneDrive\Documents\hollowfront\assets\textures"
os.makedirs(TEX_DIR, exist_ok=True)
SIZE, T, PAD = 1024, 64, 4
IN = T - 2 * PAD   # 56 px usable per tile
rng = np.random.default_rng(7)

# ---------------------------------------------------------------- palette (sRGB), metallic, roughness, emissive
TONES = [
    ("ash_grey",      (0.56, 0.56, 0.54), 0.15, 0.75, False),
    ("ash_grey_dark", (0.40, 0.41, 0.42), 0.15, 0.80, False),
    ("dark_metal",    (0.25, 0.26, 0.28), 0.60, 0.45, False),
    ("concrete",      (0.70, 0.67, 0.61), 0.00, 0.90, False),
    ("rust",          (0.58, 0.33, 0.19), 0.30, 0.80, False),
    ("floor_metal",   (0.31, 0.33, 0.34), 0.60, 0.50, False),
    ("cyan",          (0.30, 0.92, 1.00), 0.00, 0.40, True),
    ("amber",         (1.00, 0.66, 0.22), 0.00, 0.40, True),
    ("sand_light",    (0.84, 0.76, 0.60), 0.00, 0.95, False),
    ("sand_ash",      (0.70, 0.64, 0.54), 0.00, 0.95, False),
    ("packed_dirt",   (0.52, 0.44, 0.35), 0.00, 0.95, False),
    ("hazard",        (0.92, 0.74, 0.18), 0.00, 0.60, False),
    ("wood",          (0.52, 0.38, 0.25), 0.00, 0.90, False),
    ("wood_dark",     (0.36, 0.26, 0.18), 0.00, 0.90, False),
    ("glass_dark",    (0.10, 0.15, 0.18), 0.40, 0.20, False),
    ("olive",         (0.42, 0.44, 0.30), 0.30, 0.70, False),
    ("coolant",       (0.10, 0.62, 0.52), 0.00, 0.40, True),
    ("white_panel",   (0.92, 0.96, 1.00), 0.00, 0.50, True),
    ("screen",        (0.18, 0.70, 0.86), 0.00, 0.20, True),
    ("rock",          (0.46, 0.41, 0.35), 0.00, 0.95, False),
    ("sign_paint",    (0.80, 0.70, 0.48), 0.00, 0.60, False),
    ("bulb",          (1.00, 0.76, 0.42), 0.00, 0.30, True),
]
TI = {t[0]: i for i, t in enumerate(TONES)}
V_SOLID, V_WALL, V_WORN, V_RUST, V_LIGHT, V_DARK, V_EMIT, V_SPECK = range(8)

def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def smooth_noise(n_cells, size, seed):
    r = np.random.default_rng(seed).random((n_cells + 1, n_cells + 1))
    c = np.linspace(0, n_cells, size, endpoint=False)
    i = c.astype(int); f = c - i
    f = f * f * (3 - 2 * f)
    a = r[np.ix_(i, i)]; b = r[np.ix_(i, i + 1)]; cc = r[np.ix_(i + 1, i)]; d = r[np.ix_(i + 1, i + 1)]
    fx = f[None, :]; fy = f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (cc * (1 - fx) + d * fx) * fy

yy = (np.arange(IN)[:, None] + 0.5) / IN * np.ones((1, IN))   # v (0 bottom .. 1 top)
xx = (np.arange(IN)[None, :] + 0.5) / IN * np.ones((IN, 1))

def grime(strength):
    return 1 - strength * (1 - smoothstep(0.0, 0.30, yy)) - 0.06 * strength * (yy < 0.05)

def tile(rgb, variant, seed):
    base = np.ones((IN, IN, 3)) * np.array(rgb)
    sub = 1 + 0.025 * (smooth_noise(4, IN, seed) - 0.5)          # very subtle variation
    if variant in (V_SOLID, V_EMIT):
        out = base
    elif variant == V_LIGHT:
        out = base * 1.15 + 0.03
    elif variant == V_DARK:
        out = base * 0.70
    elif variant == V_WALL:
        out = base * (grime(0.40) * sub)[..., None]
    elif variant == V_WORN:
        out = base * (grime(0.22) * sub)[..., None]
        d = np.minimum.reduce([xx * IN, (1 - xx) * IN, yy * IN, (1 - yy) * IN])
        edge = np.clip(1 - (d - 1.5) / 2.0, 0, 1)[..., None]       # ~3 px worn rim
        worn = np.clip(np.array(rgb) * 1.30 + 0.10, 0, 1)
        worn = worn * 0.6 + worn.mean() * 0.4                        # exposed, slightly desaturated
        out = out * (1 - 0.75 * edge) + worn * 0.75 * edge
    elif variant == V_RUST:
        out = base * (grime(0.30) * sub)[..., None]
        streak_col = np.array((0.30, 0.15, 0.08)) if rgb == TONES[TI["rust"]][1] else np.array((0.50, 0.25, 0.11))
        r = np.random.default_rng(seed + 99)
        a = np.zeros((IN, IN))
        for _ in range(r.integers(6, 10)):
            x0 = r.integers(0, IN - 2); w = r.integers(1, 4)
            L = r.uniform(0.25, 0.85)
            strength = r.uniform(0.45, 0.85)
            prof = np.clip(1 - (1 - yy[:, 0]) / L, 0, 1) ** 1.3 * strength
            a[:, x0:x0 + w] = np.maximum(a[:, x0:x0 + w], prof[:, None])
        a = np.maximum(a, 0.55 * smoothstep(0.93, 1.0, yy))            # rust lip along the top
        out = out * (1 - a[..., None]) + streak_col * a[..., None]
    elif variant == V_SPECK:
        n = smooth_noise(6, IN, seed)
        lv = np.where(n < 0.33, 0.82, np.where(n < 0.66, 1.0, 1.12))
        out = base * lv[..., None] * grime(0.15)[..., None]
    return np.clip(out, 0, 1)

col = np.zeros((SIZE, SIZE, 4)); col[..., 3] = 1
mr = np.zeros((SIZE, SIZE, 4)); mr[..., 3] = 1
for ti, (name, rgb, metal, rough, emit) in enumerate(TONES):
    row = ti // 2
    for v in range(8):
        c = (ti % 2) * 8 + v
        img = tile(rgb, v, ti * 31 + v)
        img = np.pad(img, ((PAD, PAD), (PAD, PAD), (0, 0)), mode="edge")
        y0, x0 = row * T, c * T
        col[y0:y0 + T, x0:x0 + T, :3] = img
        r_ = rough + (0.15 if v == V_WORN else 0.0) * 0
        mr[y0:y0 + T, x0:x0 + T, 1] = rough
        mr[y0:y0 + T, x0:x0 + T, 2] = metal
        if v == V_WORN:   # worn rims are a bit shinier / more metallic
            d = np.minimum.reduce([xx * IN, (1 - xx) * IN, yy * IN, (1 - yy) * IN])
            edge = np.pad(np.clip(1 - (d - 1.5) / 2.0, 0, 1), PAD, mode="edge")
            mr[y0:y0 + T, x0:x0 + T, 1] = rough - 0.2 * edge
            mr[y0:y0 + T, x0:x0 + T, 2] = np.clip(metal + 0.25 * edge * (metal > 0.1), 0, 1)

def make_image(name, arr, noncolor):
    im = bpy.data.images.get(name)
    if im:
        bpy.data.images.remove(im)
    im = bpy.data.images.new(name, SIZE, SIZE, alpha=False)
    if noncolor:
        im.colorspace_settings.name = "Non-Color"
    im.pixels.foreach_set(arr.astype(np.float32).ravel())
    path = os.path.join(TEX_DIR, name + ".png")
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    im.pack()
    return im

IM_COL = make_image("T_Outpost_Atlas", col, False)
IM_MR = make_image("T_Outpost_Atlas_MR", mr, True)

# ---------------------------------------------------------------- materials
def atlas_material(name, emissive):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); out.location = (400, 0)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled"); b.location = (100, 0)
    tc = nt.nodes.new("ShaderNodeTexImage"); tc.image = IM_COL; tc.location = (-400, 150); tc.interpolation = "Linear"
    tm = nt.nodes.new("ShaderNodeTexImage"); tm.image = IM_MR; tm.location = (-400, -200); tm.interpolation = "Linear"
    sp = nt.nodes.new("ShaderNodeSeparateColor"); sp.location = (-120, -200)
    nt.links.new(tc.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(tm.outputs["Color"], sp.inputs["Color"])
    nt.links.new(sp.outputs[1], b.inputs["Roughness"])
    nt.links.new(sp.outputs[2], b.inputs["Metallic"])
    if emissive:
        nt.links.new(tc.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = 4.0
    nt.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    return m

M_ATLAS = atlas_material("M_Outpost_Atlas", False)
M_EMIT = atlas_material("M_Outpost_Atlas_Emissive", True)

# ---------------------------------------------------------------- old material -> tone
MAT_TONE = {
    "M_AshGrey": "ash_grey", "M_AshGrey_Dark": "ash_grey_dark", "M_DarkMetal": "dark_metal",
    "M_Concrete": "concrete", "M_Rust": "rust", "M_FloorPanel": "floor_metal",
    "M_Accent_Cyan": "cyan", "M_Light_Cyan_Emit": "cyan", "M_Accent_Amber": "amber",
    "M_Hazard_Yellow": "hazard", "M_WeatheredWood": "wood", "M_WeatheredWood_Dark": "wood_dark",
    "M_Glass_Dark": "glass_dark", "M_Crate_Olive": "olive", "M_CoolantWater": "coolant",
    "M_LightPanel_White": "white_panel", "M_Screen_Cyan": "screen", "M_Rock": "rock",
    "M_SignPaint": "sign_paint", "M_StringBulb": "bulb",
}
import json
ORIG_MATS = json.load(open(r"C:/Users/adm11/AppData/Local/Temp/claude/C--Users-adm11/b0256721-c050-4b6e-be90-2d9e7062683c/scratchpad/obj_materials.json"))
STRUCT = {"ash_grey", "ash_grey_dark", "concrete"}
WORN = {"dark_metal", "floor_metal", "olive", "wood", "wood_dark"}
SOLID = {"glass_dark", "hazard", "sign_paint"}

def tile_uv(tone, variant, u, v):
    ti = TI[tone]
    row, c = ti // 2, (ti % 2) * 8 + variant
    e = 0.5 / IN
    u = min(max(u, e), 1 - e); v = min(max(v, e), 1 - e)
    return ((c * T + PAD + u * IN) / SIZE, (row * T + PAD + v * IN) / SIZE)

Z = Vector((0, 0, 1))
report = {}
def map_object(ob):
    tone = ob.get("atlas_tone")
    if tone not in TI:
        old = ob.material_slots[0].material if ob.material_slots else None
        mname = ORIG_MATS.get(ob.name) or (old.name if old else "")
        tone = MAT_TONE.get(mname, "ash_grey")
        ob["atlas_tone"] = tone
    emissive = TONES[TI[tone]][4]
    mw = ob.matrix_world
    me = ob.data
    bm = bmesh.new(); bm.from_mesh(me)
    for layer in list(bm.loops.layers.uv):
        bm.loops.layers.uv.remove(layer)
    uvl = bm.loops.layers.uv.new("UVMap")
    zs = [(mw @ v.co).z for v in bm.verts]
    zmin = min(zs) if zs else 0
    is_container = ob.name.startswith("Container_") and "DoorEnd" not in ob.name
    nmat = mw.to_3x3().inverted().transposed()
    for f in bm.faces:
        f.smooth = False
        n = (nmat @ f.normal).normalized()
        P = [mw @ l.vert.co for l in f.loops]
        vertical = abs(n.z) < 0.35
        if vertical:
            t = Vector((-n.y, n.x, 0)).normalized() if Vector((n.x, n.y, 0)).length > 1e-6 else Vector((1, 0, 0))
            b = Z
        else:
            le = max(f.edges, key=lambda e: e.calc_length())
            t = (mw.to_3x3() @ (le.verts[1].co - le.verts[0].co)).normalized()
            b = n.cross(t).normalized()
        us = [p.dot(t) for p in P]; vs = [p.dot(b) for p in P]
        u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
        wu, wv = max(u1 - u0, 1e-6), max(v1 - v0, 1e-6)
        def nu(x, w=wu, lo=u0):
            r = (x - lo) / w
            return 0.5 + (r - 0.5) * 0.3 if w < 0.12 else r
        def nv(x, w=wv, lo=v0):
            r = (x - lo) / w
            return 0.5 + (r - 0.5) * 0.3 if w < 0.12 else r
        # choose variant
        if emissive:
            var, mode = V_EMIT, "point"
        elif tone in SOLID:
            var, mode = V_SOLID, "point"
        elif tone == "rock":
            var, mode = V_SPECK, "face"
        elif tone == "rust" or is_container:
            var, mode = (V_RUST, "face") if vertical else (V_WORN, "face")
        elif tone in WORN:
            var, mode = V_WORN, "face"
        elif tone in STRUCT:
            if vertical:
                var, mode = V_WALL, "height"
            elif n.z < -0.35:
                var, mode = V_DARK, "point"
            else:
                var, mode = V_SOLID, "point"
        else:
            var, mode = V_SOLID, "point"
        for l, p, uu, vv in zip(f.loops, P, us, vs):
            if mode == "point":
                l[uvl].uv = tile_uv(tone, var, 0.5, 0.5)
            elif mode == "height":
                l[uvl].uv = tile_uv(tone, var, nu(uu), (p.z - zmin) / 3.0)
            else:
                l[uvl].uv = tile_uv(tone, var, nu(uu), nv(vv))
    bm.to_mesh(me); bm.free()
    for uvlayer in list(me.uv_layers):
        if uvlayer.name != "UVMap":
            me.uv_layers.remove(uvlayer)
    me.uv_layers["UVMap"].active = True
    me.uv_layers["UVMap"].active_render = True
    me.materials.clear()
    me.materials.append(M_EMIT if emissive else M_ATLAS)
    # drop smooth-by-angle style modifiers so everything stays flat
    for md in list(ob.modifiers):
        if md.type == "NODES" and md.node_group and "Smooth" in md.node_group.name:
            ob.modifiers.remove(md)
    report[tone] = report.get(tone, 0) + 1

for ob in bpy.data.objects:
    if ob.type != "MESH" or ob.name.startswith(("Terrain", "Ground_Plane", "Desert_")):
        continue
    map_object(ob)
print(report)
print("objects mapped:", sum(report.values()))
