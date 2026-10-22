import bpy, bmesh, math, os
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

TEX_DIR = r"C:\Users\adm11\OneDrive\Documents\hollowfront\assets\textures"
EXT, STEP = 200.0, 2.5
WIND = math.radians(20)
wdir = np.array((math.cos(WIND), math.sin(WIND)))
wperp = np.array((-wdir[1], wdir[0]))
ROAD_Y, ROAD_X0 = -7.0, 26.0

def srgb_to_lin(c):
    c = np.asarray(c, dtype=float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)

def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def vnoise(x, y, scale, seed):
    """smooth value noise, vectorised"""
    r = np.random.default_rng(seed).random((64, 64))
    gx, gy = x / scale, y / scale
    ix, iy = np.floor(gx).astype(int), np.floor(gy).astype(int)
    fx, fy = gx - ix, gy - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    def R(a, b): return r[a % 64, b % 64]
    return (R(ix, iy) * (1 - fx) + R(ix + 1, iy) * fx) * (1 - fy) + (R(ix, iy + 1) * (1 - fx) + R(ix + 1, iy + 1) * fx) * fy

# ---------------------------------------------------------------- perimeter polygon
# (unique: two runs can share a corner post position; a zero-length edge breaks the distance below)
posts = list({(round(o.location.x, 2), round(o.location.y, 2)): o.location for o in bpy.data.objects
              if o.name.startswith("PerimeterWall_Post_")}.values())
cx = sum(p.x for p in posts) / len(posts); cy = sum(p.y for p in posts) / len(posts)
poly = np.array(sorted([(p.x, p.y) for p in posts], key=lambda p: math.atan2(p[1] - cy, p[0] - cx)))
A, B = poly, np.roll(poly, -1, axis=0)

def outside_dist(x, y):
    """>0 outside the perimeter (distance to wall line), <0 inside"""
    P = np.stack([x, y], -1)[..., None, :]
    AB = (B - A)[None]
    t = np.clip(((P - A[None]) * AB).sum(-1) / (AB * AB).sum(-1), 0, 1)
    d = np.linalg.norm(P - (A[None] + t[..., None] * AB), axis=-1).min(-1)
    # even-odd inside test
    xi, yi = x[..., None], y[..., None]
    cond = ((A[:, 1] > yi) != (B[:, 1] > yi)) & (xi < (B[:, 0] - A[:, 0]) * (yi - A[:, 1]) / (B[:, 1] - A[:, 1] + 1e-12) + A[:, 0])
    inside = cond.sum(-1) % 2 == 1
    return np.where(inside, -d, d)

def road_mask(x, y):
    return (1 - smoothstep(5.0, 12.0, np.abs(y - ROAD_Y))) * smoothstep(ROAD_X0 - 2, ROAD_X0 + 2, x)

def height(x, y):
    d = outside_dist(x, y)
    s = x * wdir[0] + y * wdir[1]
    q = x * wperp[0] + y * wperp[1]
    h1 = 3.4 * (0.5 + 0.5 * np.sin(s * 2 * np.pi / 38 + 1.3 * np.sin(q * 2 * np.pi / 90))) ** 2
    h2 = 1.4 * (0.5 + 0.5 * np.sin(s * 2 * np.pi / 17 + 0.8 * np.sin(q * 2 * np.pi / 41) + 1.0)) ** 2
    n = 1.2 * vnoise(x, y, 23.0, 3)
    amp = 0.4 + np.clip(d / 60.0, 0, 1) * 0.85
    ramp = smoothstep(5.0, 22.0, d) * (1 - 0.95 * road_mask(x, y))
    return ramp * amp * (h1 + h2 + n), d

# ---------------------------------------------------------------- textures (seamless, stylised)
def save_img(name, arr, size):
    im = bpy.data.images.get(name)
    if im: bpy.data.images.remove(im)
    im = bpy.data.images.new(name, size, size, alpha=False)
    rgba = np.ones((size, size, 4)); rgba[..., :3] = arr
    im.pixels.foreach_set(rgba.astype(np.float32).ravel())
    im.filepath_raw = os.path.join(TEX_DIR, name + ".png"); im.file_format = "PNG"; im.save(); im.pack()
    return im

N = 512
u = (np.arange(N)[None, :] + 0.5) / N * np.ones((N, 1))
v = (np.arange(N)[:, None] + 0.5) / N * np.ones((1, N))
g = np.random.default_rng(11)
# sand ripples: crests vary along u (wind direction), warped along v; integer frequencies => tiles
ph = 10 * u + 0.35 * np.sin(2 * np.pi * 2 * v) + 0.12 * np.sin(2 * np.pi * (3 * v + 1 * u) + 1.0)
rip = 0.5 + 0.5 * np.sin(2 * np.pi * ph)
lv = np.where(rip > 0.78, 1.0, np.where(rip > 0.35, 0.955, 0.915))
grain = g.random((N, N))
lv = lv * np.where(grain > 0.985, 0.88, 1.0) * np.where(grain < 0.01, 1.05, 1.0)
IM_SAND = save_img("T_Desert_SandRipple", np.clip(np.repeat(lv[..., None], 3, -1) * np.array((1.0, 0.985, 0.97)), 0, 1), N)
# packed dirt: blotchy tileable cells + pebbles
bl = (np.sin(2 * np.pi * (3 * u + 0.4 * np.sin(2 * np.pi * 2 * v))) * np.sin(2 * np.pi * (2 * v + 0.3 * np.sin(2 * np.pi * 3 * u)))
      + 0.6 * np.sin(2 * np.pi * (5 * u + 4 * v)) * np.sin(2 * np.pi * (4 * u - 3 * v)))
lv2 = np.where(bl > 0.45, 1.0, np.where(bl > -0.35, 0.955, 0.91))
peb = g.random((N, N))
lv2 = lv2 * np.where(peb > 0.992, 0.78, 1.0) * np.where(peb < 0.006, 1.10, 1.0)
IM_DIRT = save_img("T_Desert_PackedDirt", np.clip(np.repeat(lv2[..., None], 3, -1) * np.array((1.0, 0.98, 0.96)), 0, 1), N)

def ground_material(name, image):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial"); out.location = (500, 0)
    b = nt.nodes.new("ShaderNodeBsdfPrincipled"); b.location = (200, 0)
    b.inputs["Roughness"].default_value = 0.95; b.inputs["Metallic"].default_value = 0.0
    tx = nt.nodes.new("ShaderNodeTexImage"); tx.image = image; tx.location = (-350, 100)
    ca = nt.nodes.new("ShaderNodeVertexColor"); ca.layer_name = "Col"; ca.location = (-350, -150)
    mx = nt.nodes.new("ShaderNodeMix"); mx.data_type = "RGBA"; mx.blend_type = "MULTIPLY"; mx.location = (-50, 0)
    mx.inputs["Factor"].default_value = 1.0
    nt.links.new(tx.outputs["Color"], mx.inputs[6])
    nt.links.new(ca.outputs["Color"], mx.inputs[7])
    nt.links.new(mx.outputs[2], b.inputs["Base Color"])
    nt.links.new(b.outputs["BSDF"], out.inputs["Surface"])
    return m

M_SAND = ground_material("M_Desert_Sand", IM_SAND)
M_DIRT = ground_material("M_Desert_PackedDirt", IM_DIRT)

# ---------------------------------------------------------------- terrain mesh
n = int(2 * EXT / STEP) + 1
xs = np.linspace(-EXT, EXT, n)
X, Y = np.meshgrid(xs, xs)
H, D = height(X.ravel(), Y.ravel())
verts = np.stack([X.ravel(), Y.ravel(), H], -1)
faces = []
for j in range(n - 1):
    for i in range(n - 1):
        a, b, c, d = j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i
        if (i + j) % 2 == 0:
            faces += [(a, b, c), (a, c, d)]
        else:
            faces += [(a, b, d), (b, c, d)]
ter = bpy.data.objects["Terrain_Ground"]
old_me = ter.data
# the ground as it was, to move the wastes props (campfire, beacons, wrecks...) by however much it changes under them
_om = [ter.matrix_world @ v.co for v in old_me.vertices]
OLD_BVH = BVHTree.FromPolygons([tuple(v) for v in _om], [tuple(p.vertices) for p in old_me.polygons])
me = bpy.data.meshes.new("Terrain_Ground")
me.from_pydata(verts.tolist(), [], faces)
me.validate()
ter.data = me
ter.location = (0, 0, 0); ter.rotation_euler = (0, 0, 0); ter.scale = (1, 1, 1)
for md in list(ter.modifiers): ter.modifiers.remove(md)
if old_me.users == 0: bpy.data.meshes.remove(old_me)
me.materials.append(M_SAND); me.materials.append(M_DIRT)

# face attributes
F = len(me.polygons)
cen = np.zeros(F * 3); me.polygons.foreach_get("center", cen); cen = cen.reshape(-1, 3)
nor = np.zeros(F * 3); me.polygons.foreach_get("normal", nor); nor = nor.reshape(-1, 3)
fx, fy, fz = cen[:, 0], cen[:, 1], cen[:, 2]
fd = outside_dist(fx, fy)
jit = np.random.default_rng(5).random(F)
SAND = np.array((0.74, 0.67, 0.56)); SAND_L = np.array((0.84, 0.77, 0.63)); SAND_D = np.array((0.62, 0.55, 0.45))
DIRT = np.array((0.56, 0.48, 0.39)); GRAVEL = np.array((0.53, 0.47, 0.40)); BASE_DARK = np.array((0.47, 0.40, 0.33))
col = np.tile(SAND, (F, 1))
crest = np.clip(fz / 4.5, 0, 1)[:, None]
col = col * (1 - crest) + SAND_L * crest
lee = smoothstep(-0.05, -0.30, nor[:, 0] * wdir[0] + nor[:, 1] * wdir[1])[:, None]
col = col * (1 - 0.45 * lee) + SAND_D * 0.45 * lee
gn = vnoise(fx, fy, 14.0, 21) * 0.75 + vnoise(fx, fy, 5.0, 22) * 0.25
gravel = smoothstep(0.68, 0.74, gn + 0.05 * (jit - 0.5))[:, None]
col = col * (1 - 0.85 * gravel) + GRAVEL * 0.85 * gravel
pd_raw = 1 - smoothstep(2.0, 9.0, fd + 3.0 * (vnoise(fx, fy, 6.0, 31) - 0.5))
pd = np.maximum(pd_raw, road_mask(fx, fy) * 0.9 * (1 - smoothstep(4.0, 12.0, np.abs(fy - ROAD_Y))))
col = col * (1 - pd[:, None]) + (DIRT * (1 - 0.5 * gravel) + GRAVEL * 0.5 * gravel) * pd[:, None]
near_base = (1 - smoothstep(0.0, 2.5, np.abs(fd)))[:, None]          # grime band along the wall line
col = col * (1 - 0.6 * near_base) + BASE_DARK * 0.6 * near_base
col = col * (0.97 + 0.06 * jit)[:, None]                               # per-facet variation
lin = srgb_to_lin(np.clip(col, 0, 1))

attr = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
loop_tot = np.zeros(F, dtype=int); me.polygons.foreach_get("loop_total", loop_tot)
lc = np.repeat(lin, loop_tot, axis=0)
rgba = np.concatenate([lc, np.ones((len(lc), 1))], -1)
attr.data.foreach_set("color", rgba.astype(np.float32).ravel())
me.color_attributes.active_color = attr
me.attributes.default_color_name = "Col"

mat_idx = (pd > 0.5).astype(int)
me.polygons.foreach_set("material_index", mat_idx)
me.polygons.foreach_set("use_smooth", np.zeros(F, dtype=bool))

# UVs: world-space tiling, rotated so ripples run across the wind
uvl = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
li = np.zeros(len(me.loops), dtype=int); me.loops.foreach_get("vertex_index", li)
lx, ly = verts[li, 0], verts[li, 1]
s = lx * wdir[0] + ly * wdir[1]; q = lx * wperp[0] + ly * wperp[1]
lm = np.repeat(mat_idx, loop_tot)
tile = np.where(lm == 0, 6.0, 5.0)
uvs = np.stack([s / tile, q / tile], -1)
uvl.data.foreach_set("uv", uvs.astype(np.float32).ravel())
me.update()

# ground plane is now redundant (and z-fought with the terrain)
gp = bpy.data.objects.get("Ground_Plane.001")
if gp:
    gme = gp.data; bpy.data.objects.remove(gp, do_unlink=True)
    if gme.users == 0: bpy.data.meshes.remove(gme)

# ---------------------------------------------------------------- seat props on the new ground
dg = bpy.context.evaluated_depsgraph_get()
bvh = BVHTree.FromPolygons([tuple(v) for v in verts], faces)
def ground_z(x, y):
    hit = bvh.ray_cast(Vector((x, y, 100)), Vector((0, 0, -1)))
    return hit[0].z if hit[0] else 0.0
moved = 0
for o in bpy.data.objects:
    if o.name.startswith(("Rock_", "Debris_")):
        if "_orig_z" not in o:
            o["_orig_z"] = o.location.z
        o.location.z = o["_orig_z"] + ground_z(o.location.x, o.location.y)
        moved += 1
wastes = bpy.data.collections.get("Ashen_Wastes")
for o in (wastes.all_objects if wastes else []):
    x, y = o.matrix_world.translation.x, o.matrix_world.translation.y
    was = OLD_BVH.ray_cast(Vector((x, y, 100)), Vector((0, 0, -1)))[0]
    if was is not None:
        o.location.z += ground_z(x, y) - was.z
        moved += 1

# ---------------------------------------------------------------- low-poly rock outcrops beyond the wall
coll = bpy.data.collections.get("Desert_Outcrops") or bpy.data.collections.new("Desert_Outcrops")
if coll.name not in bpy.context.scene.collection.children:
    bpy.context.scene.collection.children.link(coll)
for ob in list(coll.objects):
    m_ = ob.data; bpy.data.objects.remove(ob, do_unlink=True); bpy.data.meshes.remove(m_)
rock_mat = bpy.data.materials.get("M_Rock") or bpy.data.materials.new("M_Rock")
r = np.random.default_rng(42)
centres = [(-44, 12), (-40, -24), (-12, 34), (18, 31), (46, 20), (44, -30), (5, -36), (-58, -6)]
made = 0
for k, (ox, oy) in enumerate(centres):
    for j in range(int(r.integers(3, 7))):
        x = ox + r.uniform(-4, 4); y = oy + r.uniform(-4, 4)
        if outside_dist(np.array([x]), np.array([y]))[0] < 8 or road_mask(np.array([x]), np.array([y]))[0] > 0.1:
            continue
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
        for vv in bm.verts:
            vv.co += Vector(r.uniform(-0.22, 0.22, 3))
        size = r.uniform(0.8, 1.0) * (2.4 if j == 0 else 1.0)
        sx, sy, sz = r.uniform(1.0, 2.6) * size, r.uniform(0.9, 2.2) * size, r.uniform(0.7, 1.8) * size
        bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
        rot = Matrix.Rotation(r.uniform(0, 6.28), 4, "Z") @ Matrix.Rotation(r.uniform(-0.25, 0.25), 4, "X")
        bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
        nm = f"Outcrop_{k+1:02d}_Rock_{j+1:02d}"
        rme = bpy.data.meshes.new(nm); bm.to_mesh(rme); bm.free()
        rme.materials.append(rock_mat)
        ob = bpy.data.objects.new(nm, rme)
        ob["atlas_tone"] = "rock"
        ob.location = (x, y, ground_z(x, y) - 0.3 * sz)
        coll.objects.link(ob)
        made += 1

print("terrain verts", len(verts), "faces", F, "| dirt faces", int(mat_idx.sum()),
      "| max h", round(float(H.max()), 2), "| yard max |h|", round(float(np.abs(H[D < 0]).max()), 4),
      "| props reseated", moved, "| outcrop rocks", made)
print("gate cam ground z", round(ground_z(54.41, -2.48), 3), "| outside gate z", round(ground_z(33.5, -8), 3))

# ---------------------------------------------------------------- outcrops onto the shared palette atlas (as atlas_uv.py)
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
for ob in coll.objects:
    map_object(ob)
if rock_mat.users == 0:
    bpy.data.materials.remove(rock_mat)
