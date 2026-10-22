## Ashfall Station, weathered: twelve years after Kessler Deepworks pulled out, the town lives on salvage and every
## repair is improvised. ONE-TIME pass over hollowfront_outpost.blend (2026-10-22), kept as the record of how it was
## done, like station_v2.py: the .blend stays the source of truth, and re-running this on the saved .blend stops at the
## first check.
##   blender -b assets/models/hollowfront_outpost.blend --python tools/blender/station_weathering.py --python-expr "import bpy; bpy.ops.wm.save_mainfile()"
## What it does (Blender metres, +y north):
##   atlas     eight new tones in the free rows of T_Outpost_Atlas (+ _MR): paving, plating, canvas, decal, spray,
##             patch, plank, paintover -- eight variants each (tiles 24..31)
##   ground    the plaza's clean slab becomes the bedding under cracked concrete slabs and worn steel plates (some
##             missing, some broken and heaved), oil stains, plates laid over the streets, sand drifted against
##             walls, steps, corners and building bases
##   buildings rust streaks from roof edges and bolt rows, welded patch panels, scorch, peeled paint, dents, boarded and
##             cracked windows, graffiti, old Kessler chevron signs half painted over; the Drill Hall's north-west
##             corner is blown in, with scaffolding, rubble and a tarp
##   life      sandbag walls and scrap barricades at the gates, cables strung between buildings and crooked poles,
##             patched canvas awnings, crates, barrels, junk piles, laundry lines
##   market    the Trade Deck's awning is rebuilt as a makeshift market shelter (pipe framing, patched sagging canvas,
##             cage lamps, a salvaged neon sign, crate / drum / spool / ship-seat seating, a heater drum)
##   shuttle   scorch, a mismatched replacement panel, worn paint, oil under it, a tarp over one engine
##   lights    sodium amber outside, warmer interiors, dead lamps (meshes dark, lights gone); the flickering ones are
##             named in scripts/fx/atmosphere.gd (STATION_FLICKER)
## Everything decorative is _NoCol; the obstacles that are piles of small pieces (sandbags, barricades, junk) stand
## in an _InvisibleCol box. Walk paths (tools/verify_outpost_test.gd routes), NPC / guard markers and seats keep clear.
import math, random
import numpy as np
exec(open(r"C:\Dev\hollowfront3d\tools\blender\ashfall_lib.py").read())
from mathutils import Vector, Matrix
D = math.radians
sc = bpy.context.scene
assert sc.get("station_v2"), "run on the station v2 .blend"
assert not sc.get("station_weathered"), "Ashfall Station is already weathered: the .blend is the source of truth (edit it by hand)"
rnd = random.Random(1212)
ROOT = bpy.data.collections["Hollowfront_Outpost"]
WC = "Weathering"                                   # the pass's own decals / drifts / clutter (under Hollowfront_Outpost)
collection(WC, ROOT)

# ======================================================================= atlas: eight new tones (tiles 24..31)
for t in ("red_optic", "toxic"):
    if t not in TONE_NAMES:
        TONE_NAMES.append(t)
        TI[t] = TONE_NAMES.index(t)
EMISSIVE.update({"red_optic", "toxic"})
NEW_TONES = ["paving", "plating", "canvas", "decal", "spray", "patch", "plank", "paintover"]
for t in NEW_TONES:
    TONE_NAMES.append(t)
    TI[t] = TONE_NAMES.index(t)
assert TI["paving"] == 24 and TI["paintover"] == 31
IN = T - 2 * PAD
yy = (np.arange(IN)[:, None] + 0.5) / IN * np.ones((1, IN))       # v (0 bottom .. 1 top)
xx = (np.arange(IN)[None, :] + 0.5) / IN * np.ones((IN, 1))
rr = np.sqrt((xx - 0.5) ** 2 + (yy - 0.5) ** 2) / 0.5               # 0 centre .. 1 edge midpoints
EDGE = np.minimum.reduce([xx * IN, (1 - xx) * IN, yy * IN, (1 - yy) * IN])   # px to the tile edge


def sn(cells, seed, sx=None):
    """Smooth value noise over the tile (cells across; sx: cells along x if different)."""
    sx = sx or cells
    r = np.random.default_rng(seed).random((cells + 1, sx + 1))
    cy = np.linspace(0, cells, IN, endpoint=False); cx = np.linspace(0, sx, IN, endpoint=False)
    iy = cy.astype(int); fy = cy - iy; ix = cx.astype(int); fx = cx - ix
    fy = (fy * fy * (3 - 2 * fy))[:, None]; fx = (fx * fx * (3 - 2 * fx))[None, :]
    a = r[np.ix_(iy, ix)]; b = r[np.ix_(iy, ix + 1)]; c = r[np.ix_(iy + 1, ix)]; d = r[np.ix_(iy + 1, ix + 1)]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def fbm(seed):
    return 0.5 * sn(3, seed) + 0.3 * sn(7, seed + 1) + 0.2 * sn(14, seed + 2)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def crack_mask(g, n, seed, length=40, start=None):
    """Random-walk cracks (1 px)."""
    m = np.zeros((IN, IN))
    for k in range(n):
        x, y = start if (start and k == 0) else (g.uniform(4, IN - 4), g.uniform(4, IN - 4))
        a = g.uniform(0, 2 * math.pi)
        for s in range(int(length * g.uniform(0.5, 1.2))):
            a += g.normal(0, 0.45)
            x += math.cos(a); y += math.sin(a)
            if not (0 <= x < IN and 0 <= y < IN):
                break
            m[int(y), int(x)] = 1.0
            if g.random() < 0.07:                                 # a branch
                bx, by, ba = x, y, a + g.choice([-1, 1]) * g.uniform(0.6, 1.2)
                for _ in range(int(g.uniform(4, 12))):
                    ba += g.normal(0, 0.4); bx += math.cos(ba); by += math.sin(ba)
                    if 0 <= bx < IN and 0 <= by < IN:
                        m[int(by), int(bx)] = 0.8
    return m


def blobs(g, n, rmin, rmax):
    m = np.zeros((IN, IN))
    for _ in range(n):
        cx, cy, r = g.uniform(0.15, 0.85), g.uniform(0.15, 0.85), g.uniform(rmin, rmax)
        m = np.maximum(m, 1 - smooth(0.4, 1.0, np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / r))
    return m


def mix(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a * (1 - t) + np.asarray(b) * t


def paint_paving(v, g, seed):
    base = np.array((0.60, 0.57, 0.52)) * (0.90 + 0.18 * fbm(seed))[..., None]
    base *= (1 + 0.05 * (g.random((IN, IN)) - 0.5))[..., None]
    rough = np.full((IN, IN), 0.92); metal = np.zeros((IN, IN))
    if v == 7:                                                    # a patched (newer, darker) slab
        base = base * 0.80
    if v == 5:                                                    # sand blown over it
        base = mix(base, (0.80, 0.70, 0.54), 0.75 * smooth(0.45, 0.62, fbm(seed + 9)))
    if v == 6:                                                    # a chipped corner, gravel showing
        corner = smooth(0.0, 0.06, (xx + yy) - 0.42 + 0.06 * sn(5, seed + 3))
        base = mix(base, np.array((0.40, 0.36, 0.31)) * (0.85 + 0.3 * g.random((IN, IN)))[..., None], 1 - corner)
    stain = blobs(g, 2 if v in (2, 4) else 1, 0.1, 0.3) * (0.18 if v != 4 else 0.0)
    base = base * (1 - stain[..., None])
    if v == 4:                                                    # oil
        oil = blobs(g, 1, 0.2, 0.35)
        base = mix(base, (0.10, 0.09, 0.08), 0.85 * oil)
        rough = rough - 0.5 * oil
    ncr = {0: 0, 1: 1, 2: 2, 3: 5, 4: 1, 5: 1, 6: 2, 7: 1}[v]
    if ncr:
        cm = crack_mask(g, ncr, seed, 34 if v != 3 else 26)
        base = mix(base, (0.20, 0.19, 0.17), 0.9 * cm)
    base *= (1 - 0.18 * (EDGE < 1.5))[..., None]                     # the slab's chipped rim
    return base, rough, metal


def paint_plating(v, g, seed):
    base = np.array((0.34, 0.35, 0.35)) * (0.88 + 0.22 * fbm(seed))[..., None]
    ix = np.arange(IN)[None, :] * np.ones((IN, 1)); iy = np.arange(IN)[:, None] * np.ones((1, IN))
    tread = (((ix + iy) % 7 < 1.5) & (((ix // 4) + (iy // 4)) % 2 == 0)) | (((ix - iy) % 7 < 1.5) & (((ix // 4) + (iy // 4)) % 2 == 1))
    base = base * (1 + 0.16 * tread)[..., None]
    if v == 6:
        base = base * 1.25
    rough = np.full((IN, IN), 0.48); metal = np.full((IN, IN), 0.65)
    amount = {0: 0.5, 1: 1.0, 2: 0.4, 3: 0.5, 4: 0.6, 5: 0.5, 6: 0.25, 7: 0.5}[v]
    rust = np.clip(1 - EDGE / (5 + 9 * sn(5, seed + 4)), 0, 1) * amount
    if v == 5:
        rust = np.maximum(rust, blobs(g, 2, 0.15, 0.3))
    rust = rust * (0.6 + 0.4 * sn(9, seed + 5))
    base = mix(base, np.array((0.45, 0.24, 0.12)) * (0.8 + 0.4 * sn(11, seed + 6))[..., None], rust)
    rough = rough + 0.4 * rust; metal = metal - 0.45 * rust
    if v == 2:
        oil = blobs(g, 1, 0.25, 0.4)
        base = mix(base, (0.07, 0.065, 0.06), 0.8 * oil); rough = rough - 0.3 * oil
    if v == 3:                                                    # a weld seam across
        seam = np.abs(yy - 0.5 - 0.04 * np.sin(xx * 40)) < 0.035
        base = mix(base, (0.22, 0.21, 0.20), 0.9 * seam)
    if v == 4:                                                    # a dent
        d = np.sqrt((xx - 0.55) ** 2 + (yy - 0.45) ** 2)
        base = base * (1 - 0.35 * (1 - smooth(0.05, 0.3, d)) * (yy > 0.45))[..., None] * (1 + 0.2 * (1 - smooth(0.05, 0.3, d)) * (yy <= 0.45))[..., None]
    if v == 7:                                                    # a faded hazard band
        band = (np.abs(yy - 0.5) < 0.12) & (((ix + iy) // 6) % 2 == 0)
        base = mix(base, np.array((0.72, 0.58, 0.20)) * (0.75 + 0.3 * sn(6, seed))[..., None], 0.7 * band * (1 - rust))
    for cx, cy in ((4, 4), (IN - 5, 4), (4, IN - 5), (IN - 5, IN - 5)):     # corner bolts
        base[cy - 1:cy + 2, cx - 1:cx + 2] *= 0.45
    return base, rough, metal


CANVAS = [(0.62, 0.54, 0.40), (0.62, 0.54, 0.40), (0.40, 0.42, 0.28), (0.40, 0.42, 0.28), (0.30, 0.40, 0.50),
          (0.30, 0.40, 0.50), (0.50, 0.26, 0.18), (0.50, 0.50, 0.47)]


def paint_canvas(v, g, seed):
    col = np.array(CANVAS[v])
    ix = np.arange(IN)[None, :] * np.ones((IN, 1)); iy = np.arange(IN)[:, None] * np.ones((1, IN))
    weave = 1 + 0.05 * (((ix % 2) + (iy % 2)) % 2) - 0.025
    base = col * (weave * (0.82 + 0.3 * fbm(seed)))[..., None]
    rings = blobs(g, 2, 0.15, 0.3)
    base = base * (1 - 0.18 * (rings > 0.15) * (rings < 0.4))[..., None]       # water marks
    base = mix(base, (0.36, 0.31, 0.25), 0.35 * smooth(0.55, 0.8, sn(4, seed + 7)))   # dirt
    seam_y = g.uniform(0.25, 0.75)
    seam = np.abs(yy - seam_y) < 0.022
    stitch = (np.abs(yy - seam_y - 0.04) < 0.012) & ((ix % 4) < 2)
    base = base * (1 - 0.35 * seam - 0.25 * stitch)[..., None]
    if v in (1, 3, 5, 7):                                         # a patch of something else, stitched on
        pc = np.array(CANVAS[(v + 3) % 8]) * 0.9
        x0, x1 = sorted(g.uniform(0.1, 0.9, 2)); y0, y1 = sorted(g.uniform(0.1, 0.9, 2))
        x1 = max(x1, x0 + 0.3); y1 = max(y1, y0 + 0.3)
        inside = (xx > x0) & (xx < x1) & (yy > y0) & (yy < y1)
        border = inside & ((xx - x0 < 0.03) | (x1 - xx < 0.03) | (yy - y0 < 0.03) | (y1 - yy < 0.03))
        base = mix(base, pc * (0.85 + 0.25 * fbm(seed + 3))[..., None], inside * 1.0)
        base = base * (1 - 0.4 * border * ((ix + iy) % 3 == 0))[..., None]
    return base, np.full((IN, IN), 0.96), np.zeros((IN, IN))


def paint_decal(v, g, seed):
    n = fbm(seed)
    rough = np.full((IN, IN), 0.9); metal = np.zeros((IN, IN))
    if v == 0:      # oil stain
        t = np.clip(rr + 0.25 * (n - 0.5), 0, 1) ** 2
        base = mix(np.full((IN, IN, 3), (0.05, 0.045, 0.04)), (0.17, 0.15, 0.12), t)
        rough = 0.3 + 0.35 * t
    elif v == 1:    # scorch
        t = smooth(0.2, 1.0, rr + 0.35 * (n - 0.5))
        base = mix(np.full((IN, IN, 3), (0.035, 0.03, 0.028)), (0.27, 0.19, 0.13), t)
    elif v == 2:    # rust run (dark at the source, top)
        st = sn(1, seed + 3, 9)
        base = mix(np.full((IN, IN, 3), (0.34, 0.16, 0.07)), (0.56, 0.34, 0.20), smooth(0.2, 1.0, 1 - yy) * 0.8 + 0.2 * st)
    elif v == 3:    # grime run
        st = sn(1, seed + 4, 9)
        base = mix(np.full((IN, IN, 3), (0.26, 0.23, 0.19)), (0.42, 0.38, 0.32), smooth(0.0, 1.0, 1 - yy) * 0.7 + 0.3 * st)
    elif v == 4:    # paint peeled to grey primer
        base = np.array((0.42, 0.42, 0.40)) * (0.85 + 0.3 * n)[..., None]
        base = base * (1 - 0.3 * smooth(0.75, 0.95, rr))[..., None]
    elif v == 5:    # paint peeled to bare concrete / plaster
        base = np.array((0.52, 0.49, 0.44)) * (0.85 + 0.25 * n + 0.08 * (g.random((IN, IN)) - 0.5))[..., None]
        base = base * (1 - 0.25 * smooth(0.8, 0.98, rr))[..., None]
    elif v == 6:    # glass crack (light)
        base = np.full((IN, IN, 3), (0.78, 0.82, 0.84)); rough = np.full((IN, IN), 0.25)
    else:           # a breach: dark inside, broken edge round it
        t = smooth(0.55, 0.98, rr + 0.2 * (n - 0.5))
        base = mix(np.full((IN, IN, 3), (0.02, 0.02, 0.02)), (0.30, 0.27, 0.24), t)
    return base, rough, metal


SPRAY = [(0.62, 0.12, 0.10), (0.86, 0.85, 0.80), (0.08, 0.08, 0.08), (0.86, 0.68, 0.15), (0.18, 0.32, 0.62),
         (0.25, 0.52, 0.26), (0.50, 0.26, 0.22), (0.84, 0.42, 0.12)]


def paint_spray(v, g, seed):
    base = np.array(SPRAY[v]) * (0.9 + 0.15 * fbm(seed))[..., None]
    return base, np.full((IN, IN), 0.7), np.zeros((IN, IN))


PATCH = [(0.48, 0.22, 0.15), (0.55, 0.57, 0.58), (0.38, 0.40, 0.26), (0.33, 0.40, 0.46), (0.45, 0.27, 0.16),
         (0.45, 0.46, 0.47), (0.70, 0.60, 0.25), (0.74, 0.73, 0.69)]


def paint_patch(v, g, seed):
    base = np.array(PATCH[v]) * (0.85 + 0.25 * fbm(seed))[..., None]
    if v == 1:
        base = base * (0.9 + 0.2 * sn(18, seed + 8))[..., None]               # galvanised spangle
    rust = np.clip(1 - EDGE / (3 + 6 * sn(6, seed + 2)), 0, 1) * (1.0 if v == 4 else 0.55)
    rust = np.maximum(rust, (1 - smooth(0.0, 0.5, yy)) * (sn(1, seed + 5, 8) > 0.6) * 0.6)   # runs from the bottom bolts
    base = mix(base, (0.42, 0.22, 0.11), rust * (0.6 + 0.4 * sn(9, seed + 3)))
    worn = np.clip(1 - (EDGE - 1.0) / 1.5, 0, 1) * (1 - rust)
    base = mix(base, np.clip(np.array(PATCH[v]) * 1.35 + 0.08, 0, 1), 0.6 * worn)
    for f in (0.1, 0.5, 0.9):                                     # bolt rows along the top and bottom
        for yb in (3, IN - 4):
            xb = int(f * (IN - 1))
            base[yb - 1:yb + 1, xb - 1:xb + 1] *= 0.4
    rough = np.full((IN, IN), 0.6) + 0.3 * rust; metal = np.full((IN, IN), 0.5) - 0.35 * rust
    return base, rough, metal


def paint_plank(v, g, seed):
    tint = np.array((0.55, 0.50, 0.42)) * (1 - v * 0.045) + np.array((0.0, -0.01, -0.02)) * v
    grain = 0.5 + 0.5 * np.sin(yy * 60 + 6 * sn(2, seed, 6))
    base = tint * (0.85 + 0.12 * grain + 0.1 * fbm(seed))[..., None]
    for xn in (3, IN - 4):
        for yn in (int(IN * 0.3), int(IN * 0.7)):
            base[yn - 1:yn + 1, xn - 1:xn + 1] = (0.15, 0.12, 0.10)
    cm = crack_mask(g, 1, seed, 18)
    base = mix(base, (0.18, 0.15, 0.12), 0.8 * cm)
    return base, np.full((IN, IN), 0.9), np.zeros((IN, IN))


PAINTOVER = [(0.80, 0.78, 0.72), (0.52, 0.53, 0.52), (0.72, 0.64, 0.50), (0.45, 0.30, 0.22), (0.28, 0.28, 0.28),
             (0.60, 0.59, 0.55), (0.70, 0.53, 0.36), (0.78, 0.60, 0.41)]          # 6, 7: drifted sand (the terrain's)


def paint_paintover(v, g, seed):
    if v >= 6:                                                    # sand: ripples, no roller
        base = np.array(PAINTOVER[v]) * (0.9 + 0.1 * np.sin(yy * 30 + 4 * sn(3, seed)) * 0.5 + 0.1 * fbm(seed))[..., None]
        return base, np.full((IN, IN), 0.97), np.zeros((IN, IN))
    roll = 0.96 + 0.07 * sn(10, seed, 1)
    base = np.array(PAINTOVER[v]) * (roll * (0.94 + 0.08 * fbm(seed)))[..., None]
    return base, np.full((IN, IN), 0.8), np.zeros((IN, IN))


PAINTERS = {"paving": paint_paving, "plating": paint_plating, "canvas": paint_canvas, "decal": paint_decal,
            "spray": paint_spray, "patch": paint_patch, "plank": paint_plank, "paintover": paint_paintover}


def paint_atlas():
    im_c = bpy.data.images["T_Outpost_Atlas"]; im_m = bpy.data.images["T_Outpost_Atlas_MR"]
    assert tuple(im_c.size) == (SIZE, SIZE) and tuple(im_m.size) == (SIZE, SIZE)
    C = np.empty(SIZE * SIZE * 4, np.float32); im_c.pixels.foreach_get(C); C = C.reshape(SIZE, SIZE, 4)
    M = np.empty(SIZE * SIZE * 4, np.float32); im_m.pixels.foreach_get(M); M = M.reshape(SIZE, SIZE, 4)
    assert C[12 * T:, :, :3].max() < 0.02, "atlas rows 12..15 are not free"
    for tone in NEW_TONES:
        ti = TI[tone]
        row = ti // 2
        for v in range(8):
            g = np.random.default_rng(ti * 101 + v)
            rgb, rough, metal = PAINTERS[tone](v, g, ti * 37 + v * 5)
            pad = lambda a: np.pad(a, ((PAD, PAD), (PAD, PAD)) + (((0, 0),) if a.ndim == 3 else ()), mode="edge")
            y0, x0 = row * T, ((ti % 2) * 8 + v) * T
            C[y0:y0 + T, x0:x0 + T, :3] = pad(np.clip(rgb, 0, 1)); C[y0:y0 + T, x0:x0 + T, 3] = 1
            M[y0:y0 + T, x0:x0 + T, 0] = 0
            M[y0:y0 + T, x0:x0 + T, 1] = pad(np.clip(rough, 0.05, 1))
            M[y0:y0 + T, x0:x0 + T, 2] = pad(np.clip(metal, 0, 1))
            M[y0:y0 + T, x0:x0 + T, 3] = 1
    # red_optic (tile 22: the drones' red, never painted in this atlas) becomes the salvaged neon's red
    ti = TI["red_optic"]
    y0, x0 = (ti // 2) * T, (ti % 2) * 8 * T
    assert C[y0:y0 + T, x0:x0 + 8 * T, :3].max() < 0.02, "the red_optic tile is already painted"
    C[y0:y0 + T, x0:x0 + 8 * T, :3] = (1.0, 0.24, 0.16)
    M[y0:y0 + T, x0:x0 + 8 * T, :3] = (0.0, 0.3, 0.0)
    for im, a in ((im_c, C), (im_m, M)):
        im.pixels.foreach_set(a.ravel()); im.update(); im.pack()


paint_atlas()


# ======================================================================= mapping for the new tones
def map_custom(ob):
    """Map every face of `ob` to one tile (atlas_tone / atlas_variant): 'face' stretches the tile over each face,
    'point' samples its centre."""
    tone, var, mode = ob["atlas_tone"], int(ob["atlas_variant"]), ob.get("atlas_mode", "face")
    mw = ob.matrix_world
    me = ob.data
    bm = bmesh.new(); bm.from_mesh(me)
    for layer in list(bm.loops.layers.uv):
        bm.loops.layers.uv.remove(layer)
    uvl = bm.loops.layers.uv.new("UVMap")
    nmat = mw.to_3x3().inverted().transposed()
    if mode == "planar":                                           # one tile over the whole object, projected on its flattest axis
        P = [mw @ v.co for v in bm.verts]
        lo = [min(p[i] for p in P) for i in range(3)]; hi = [max(p[i] for p in P) for i in range(3)]
        ext = [hi[i] - lo[i] for i in range(3)]
        flat = ext.index(min(ext))
        ax = [i for i in range(3) if i != flat]
    for f in bm.faces:
        f.smooth = False
        if mode == "planar":
            for l in f.loops:
                p = mw @ l.vert.co
                l[uvl].uv = tile_uv(tone, var, (p[ax[0]] - lo[ax[0]]) / max(ext[ax[0]], 1e-6), (p[ax[1]] - lo[ax[1]]) / max(ext[ax[1]], 1e-6))
            continue
        if mode == "point":
            for l in f.loops:
                l[uvl].uv = tile_uv(tone, var, 0.5, 0.5)
            continue
        n = (nmat @ f.normal).normalized()
        P = [mw @ l.vert.co for l in f.loops]
        if abs(n.z) < 0.35:
            t = Vector((-n.y, n.x, 0)).normalized() if Vector((n.x, n.y, 0)).length > 1e-6 else Vector((1, 0, 0)); b = Z
        else:
            le = max(f.edges, key=lambda e: e.calc_length())
            t = (mw.to_3x3() @ (le.verts[1].co - le.verts[0].co)).normalized(); b = n.cross(t).normalized()
        us = [p.dot(t) for p in P]; vs = [p.dot(b) for p in P]
        u0, v0 = min(us), min(vs); wu, wv = max(max(us) - u0, 1e-6), max(max(vs) - v0, 1e-6)
        for l, uu, vv in zip(f.loops, us, vs):
            l[uvl].uv = tile_uv(tone, var, (uu - u0) / wu, (vv - v0) / wv)
    bm.to_mesh(me); bm.free()
    me.uv_layers["UVMap"].active = True
    me.uv_layers["UVMap"].active_render = True
    me.materials.clear()
    me.materials.append(M_EMIT if tone in EMISSIVE else M_ATLAS)


def cobj(name, parts, tone, variant, coll=WC, mode="face", **props):
    """A mesh in one of the new tones (one tile for the whole object)."""
    if not parts:
        return None
    ob = obj(name, parts, tone, coll, **props)
    ob["atlas_variant"] = variant
    ob["atlas_mode"] = mode
    return ob


def retone(name, tone):
    ob = bpy.data.objects[name]
    ob["atlas_tone"] = tone
    map_object(ob)


# ======================================================================= geometry helpers
def crate(name, coll, x, y, z, s, tone="olive", yaw=0.0):
    obj(name, [box(-s[0] / 2, s[0] / 2, -s[1] / 2, s[1] / 2, 0, s[2])], tone, coll, WORLD, (x, y, z), yaw, rusty=True)


def barrel(name, coll, pts, tone="rust", r=0.3, h=0.9, z=0.0):
    obj(name, [cylz(x, y, z, z + h, r, 10) for x, y in pts], tone, coll, rusty=True)


def cyl_between(p0, p1, r, seg=6):
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    return xform(cylz(0, 0, 0, d.length, r, seg), Matrix.Translation(p0) @ rot)


def bar_between(p0, p1, w):
    """A thin square bar from p0 to p1 (cables, wires, ropes)."""
    return cyl_between(p0, p1, w * 0.5, 4)


def frame_at(loc, n):
    """Surface frame: columns t (horizontal along the surface), b (up the surface), n (out); right-handed."""
    n = Vector(n).normalized()
    t = Z.cross(n)
    t = t.normalized() if t.length > 1e-4 else Vector((1, 0, 0))
    b = n.cross(t).normalized()
    return Matrix(((t.x, b.x, n.x, loc[0]), (t.y, b.y, n.y, loc[1]), (t.z, b.z, n.z, loc[2]), (0, 0, 0, 1)))


def poly(pts):
    """One flat face from local (u, v) points, CCW = facing local +d (out of the surface)."""
    return [(p[0], p[1], 0.0) for p in pts], [tuple(range(len(pts)))]


def blob_pts(rx, ry, k=11, jit=0.28, g=rnd):
    out = []
    for i in range(k):
        a = 2 * math.pi * i / k
        j = 1 + g.uniform(-jit, jit)
        out.append((math.cos(a) * rx * j, math.sin(a) * ry * j))
    return out


def run_pts(w, length, g=rnd):
    """A rust / grime run: wide at the source, wandering down to a few drips."""
    k = 5
    left = [(-w / 2 * (1 - 0.55 * i / k) + g.uniform(-0.03, 0.03), -length * i / k * g.uniform(0.85, 1.0)) for i in range(k + 1)]
    right = [(w / 2 * (1 - 0.55 * i / k) + g.uniform(-0.03, 0.03), -length * i / k * g.uniform(0.6, 1.0)) for i in range(k + 1)]
    return left + list(reversed(right))                         # down the left side, up the right: CCW


def streak_pts(w_top, w_bot, length):
    return [(-w_bot / 2, -length), (w_bot / 2, -length), (w_top / 2, 0.0), (-w_top / 2, 0.0)]


def at(M, part, du=0.0, dv=0.0, dd=0.0):
    return xform(part, M @ Matrix.Translation((du, dv, dd)))


def dg():
    bpy.context.view_layer.update()
    return bpy.context.evaluated_depsgraph_get()


def hit(origin, direction, maxd=1.0, depsgraph=None):
    ok, loc, nrm, _i, ob, _m = sc.ray_cast(depsgraph or dg(), Vector(origin), Vector(direction).normalized(), distance=maxd)
    return (loc, nrm, ob) if ok else None


def sheet(fn, nu, nv, holes=(), double=True):
    """A grid sheet: fn(i/nu, j/nv) -> world point; faces CCW for (u, v) increasing (u x v = the front)."""
    v = [tuple(fn(i / nu, j / nv)) for j in range(nv + 1) for i in range(nu + 1)]
    f = []
    for j in range(nv):
        for i in range(nu):
            if (i, j) in holes:
                continue
            a = j * (nu + 1) + i
            f.append((a, a + 1, a + nu + 2, a + nu + 1))
    parts = [(v, f)]
    if double:                                                     # the back, 6 mm behind (no culling holes)
        nb = len(v)
        vb = []
        for j in range(nv + 1):
            for i in range(nu + 1):
                p = Vector(v[j * (nu + 1) + i])
                pu = Vector(v[j * (nu + 1) + min(i + 1, nu)]) - Vector(v[j * (nu + 1) + max(i - 1, 0)])
                pv = Vector(v[min(j + 1, nv) * (nu + 1) + i]) - Vector(v[max(j - 1, 0) * (nu + 1) + i])
                nn = pu.cross(pv)
                nn = nn.normalized() if nn.length > 1e-9 else Z
                vb.append(tuple(p - nn * 0.006))
        parts.append((vb, [tuple(reversed(fc)) for fc in f]))
    return parts


# ======================================================================= what must stay clear
def walk_segments():
    """tools/verify_outpost_test.gd's routes (Blender x, y) and the gate lanes: nothing new stands within 1.2 m."""
    R = [[(33.5, -8), (28, -7), (12, -7), (6.5, -7), (6.5, 7), (-13, 7.2), (-13, 10), (-13, 13.5), (-13, 16.8)],
         [(2.5, 25.0), (-1.15, 23.2), (-1.15, 22.4)],
         [(-10, -1.0), (-16.5, -1.0), (-22, -1.0), (-24.8, -1.6)],
         [(0, -7.5), (0, -10.5), (-12, -11.5), (-15, -14.5), (-15, -17), (-15, -20)],
         [(0, -8.5), (0, -14), (3, -15.6)],
         [(-16, 8), (-33.5, 8), (-33.5, 11.5), (-33.5, 14), (-33.5, 16.3)],
         [(-26, 10), (-27.3, 11.5), (-27.3, 17.6), (-27.6, 19.0), (-29.4, 20.6), (-29.45, 21.4)],
         [(2, 31), (2, 26), (2.5, 15), (2, 8)],
         [(-44, 8), (-38, 8), (-20, 8)],
         [(12, -7), (12, -11), (16.5, -16.5)]]                     # the landing pad's walk-up
    return [(Vector(a), Vector(b)) for r in R for a, b in zip(r, r[1:])]


WALK = walk_segments()
MARKERS = [Vector((o.location.x, o.location.y)) for o in bpy.data.objects
           if o.type == "EMPTY" and o.name.startswith(("NPC_", "GuardPost_"))]


def clear_of_paths(x, y, r=0.0, margin=1.2):
    p = Vector((x, y))
    for a, b in WALK:
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
        if (a + ab * t - p).length < margin + r:
            return False
    return all((m - p).length > 1.4 + r for m in MARKERS)


def need_clear(name, x, y, r):
    assert clear_of_paths(x, y, r), "%s at (%.1f, %.1f) blocks a walk path or a marker" % (name, x, y)


# ======================================================================= (7) the market shelter (rebuilds the Trade Deck awning)
for n in ("TradeDeck_Awning", "TradeDeck_Awning_Posts", "Plaza_Planter_01", "Plaza_Planter_02", "Plaza_Planter_01_Scrub_NoCol",
          "Plaza_Planter_02_Scrub_NoCol", "Plaza_StringLights_NoCol"):
    remove(n)
MK = "Market"
collection(MK, bpy.data.collections["Trade_Deck"])
FX0, FXM, FX1 = -18.78, -15.4, -11.8                     # the facade, the middle poles, the front poles
POLE_Y = [-7.4, -2.75, 0.75, 3.4]                         # the aisle to Sol's counter runs between -2.75 and 0.75
ROOF = {FX0: 3.42, FXM: 3.12, FX1: 2.68}


def roof_z(x, y):
    """The canvas: down from the facade to the front, sagging between the supports, two badly sagging spots."""
    if x >= FXM:
        z = ROOF[FXM] + (ROOF[FX1] - ROOF[FXM]) * (x - FXM) / (FX1 - FXM)
    else:
        z = ROOF[FX0] + (ROOF[FXM] - ROOF[FX0]) * (x - FX0) / (FXM - FX0)
    xs = [FX0, FXM, FX1]
    bx = 0.0
    for a, b in zip(xs, xs[1:]):
        if a <= x <= b:
            bx = math.sin(math.pi * (x - a) / (b - a))
    if x > FX1:
        bx = -0.25 * (x - FX1)                                  # the overhang droops past the front beam
    by = 0.0
    for a, b in zip(POLE_Y, POLE_Y[1:]):
        if a <= y <= b:
            by = math.sin(math.pi * (y - a) / (b - a))
    if y < POLE_Y[0] or y > POLE_Y[-1]:
        by = 0.3
    sag = 0.13 * max(bx, 0) * by + (bx if bx < 0 else 0)
    for cx, cy, depth in ((-13.7, -5.0, 0.30), (-17.0, 2.1, 0.24)):
        sag += depth * math.exp(-((x - cx) ** 2 + (y - cy) ** 2) / 0.9)
    return z - sag


# crooked scrap poles: two or three welded lengths, a collar at each weld, a base plate
poles = []
for k, (px, py) in enumerate([(FX1, y) for y in POLE_Y] + [(FXM, y) for y in POLE_Y]):
    top = roof_z(px, py) - 0.02
    lean = (rnd.uniform(-0.12, 0.12), rnd.uniform(-0.12, 0.12))
    kink = rnd.uniform(1.0, 1.9)
    p0 = Vector((px + rnd.uniform(-0.04, 0.04), py + rnd.uniform(-0.04, 0.04), 0.0))
    p1 = Vector((px + lean[0] * 0.5, py + lean[1] * 0.5, kink))
    p2 = Vector((px + rnd.uniform(-0.05, 0.05), py + rnd.uniform(-0.05, 0.05), top))
    r = rnd.choice([0.045, 0.055, 0.06])
    poles.append((p2, r))
    obj("Market_Pole_%02d" % (k + 1), [cyl_between(p0, p1 + Vector((0, 0, 0.03)), r, 7), cyl_between(p1, p2, r * rnd.uniform(0.8, 1.0), 7),
                                       cylz(p1.x, p1.y, p1.z - 0.07, p1.z + 0.07, r + 0.025, 8),
                                       box(p0.x - 0.16, p0.x + 0.16, p0.y - 0.16, p0.y + 0.16, 0.0, 0.025)], rnd.choice(["rust", "dark_metal"]), MK)
    need_clear("Market_Pole_%02d" % (k + 1), px, py, 0.0)
# salvaged pipe framing: a beam along each pole line, rafters to the facade, a ledger pipe bolted to the facade
frame = []
for x in (FX1, FXM):
    zs = [roof_z(x, y) for y in POLE_Y]
    for (y0, z0), (y1, z1) in zip(zip(POLE_Y, zs), zip(POLE_Y[1:], zs[1:])):
        frame.append(cyl_between((x, y0 - 0.05, z0 + 0.03), (x, y1 + 0.05, z1 + 0.03), 0.04, 6))
frame.append(cyl_between((FX0 + 0.06, -7.75, ROOF[FX0] + 0.03), (FX0 + 0.06, 3.75, ROOF[FX0] + 0.03), 0.045, 6))
for y in POLE_Y:
    frame.append(cyl_between((FX0 + 0.06, y, roof_z(FX0 + 0.06, y) + 0.04), (FXM, y, roof_z(FXM, y) + 0.04), 0.035, 6))
    frame.append(cyl_between((FXM, y, roof_z(FXM, y) + 0.04), (FX1 + 0.12, y, roof_z(FX1 + 0.12, y) + 0.04), 0.035, 6))
for y in (-7.75, -2.75, 0.75, 3.75):                              # facade brackets
    frame.append(box(FX0, FX0 + 0.14, y - 0.06, y + 0.06, ROOF[FX0] - 0.08, ROOF[FX0] + 0.1))
obj("Market_Frame_NoCol", frame, "dark_metal", MK, rusty=True)

# patched canvas: three sheets across the bays (tan patched, faded blue tarp, olive patched), overlapping, a few
# torn holes, patches stitched on top, ragged strips hanging off the front
BAYS = [(-7.85, -2.6, 1, 0.0), (-2.9, 0.9, 4, 0.012), (0.75, 3.85, 3, 0.0)]
for k, (y0, y1, var, lift) in enumerate(BAYS):
    nu, nv = 14, max(4, int((y1 - y0) / 0.5))
    holes = {(rnd.randrange(3, nu - 1), rnd.randrange(1, nv - 1)) for _ in range(1 + k % 2)}
    fn = lambda u, v, y0=y0, y1=y1, lift=lift: Vector((FX0 + (FX1 + 0.55 - FX0) * u, y0 + (y1 - y0) * v,
                                                     roof_z(FX0 + (FX1 + 0.55 - FX0) * u, y0 + (y1 - y0) * v) + 0.09 + lift))
    cobj("Market_Canvas_%02d_NoCol" % (k + 1), sheet(fn, nu, nv, holes), "canvas", var, MK, mode="planar")
patches = []
for (cx, cy, w, h) in [(-16.2, -5.6, 1.1, 0.8), (-13.0, 1.8, 0.9, 1.0), (-17.4, -0.6, 0.8, 0.7), (-12.9, -6.3, 0.7, 0.6)]:
    fn = lambda u, v, cx=cx, cy=cy, w=w, h=h: Vector((cx - w / 2 + w * u, cy - h / 2 + h * v, roof_z(cx - w / 2 + w * u, cy - h / 2 + h * v) + 0.12))
    patches += sheet(fn, 3, 3)
cobj("Market_Canvas_Patches_NoCol", patches, "canvas", 6, MK, mode="planar")
flaps = []
y = -7.8
while y < 3.8:
    w = rnd.uniform(0.35, 0.8)
    drop = rnd.uniform(0.18, 0.55)
    x = FX1 + 0.55
    zt = roof_z(x, y + w / 2) + 0.08
    fn = lambda u, v, y=y, w=w, drop=drop, x=x, zt=zt: Vector((x + 0.02 * v, y + w * u, zt - drop * (1 - v) * (1 - 0.4 * abs(math.sin(u * 7 + y)))))
    flaps += sheet(fn, 3, 1)
    y += w + rnd.uniform(-0.05, 0.25)
cobj("Market_Canvas_Flaps_NoCol", flaps, "canvas", 0, MK)

# the stall awnings under it become patched canvas too
for n, v in (("TradeDeck_Stall_01_Awning", 7), ("TradeDeck_Stall_02_Awning", 5)):
    o = bpy.data.objects[n]; o["atlas_tone"] = "canvas"; o["atlas_variant"] = v; o["atlas_mode"] = "face"; NEW.append(n)

# industrial cage lamps (no string lights): a chain, a shade, a wire cage, a bulb -- and their lights
CAGES = [(-13.6, -4.6), (-13.6, 2.3), (-17.2, -1.0)]
for k, (lx, ly) in enumerate(CAGES):
    zt = roof_z(lx, ly) + 0.04
    zb = zt - 0.55
    cage = [bar_between((lx, ly, zt), (lx, ly, zb + 0.16), 0.012), cylz(lx, ly, zb + 0.12, zb + 0.18, 0.16, 10, 0.05)]
    for a in range(4):
        ca, sa = math.cos(a * math.pi / 2 + 0.4), math.sin(a * math.pi / 2 + 0.4)
        cage.append(bar_between((lx + 0.1 * ca, ly + 0.1 * sa, zb + 0.13), (lx + 0.09 * ca, ly + 0.09 * sa, zb - 0.12), 0.012))
    cage.append(ring(lx, ly, zb - 0.02, zb, 0.085, 0.1, 10))
    cage.append(ring(lx, ly, zb - 0.13, zb - 0.11, 0.075, 0.09, 10))
    obj("Market_CageLamp_%02d_Cage_NoCol" % (k + 1), cage, "dark_metal", MK)
    obj("Market_CageLamp_%02d_Bulb_NoCol" % (k + 1), [cylz(lx, ly, zb - 0.1, zb + 0.08, 0.055, 8, 0.03)], "bulb", MK)
    light("Light_Market_CageLamp_%02d" % (k + 1), WORLD, (lx, ly, zb - 0.02), 70, (1.0, 0.62, 0.30), radius=0.05)

# the salvaged neon sign over the front beam, facing the plaza: SALVAGE (the V's tube is dead) / & SUPPLY
NX = FX1 + 0.12
nz = roof_z(NX, -1.0) + 0.25
obj("Market_Neon_Board", [box(NX - 0.04, NX + 0.02, -2.3, 0.3, nz, nz + 0.78)], "rust", MK, rusty=True)
obj("Market_Neon_Brackets_NoCol", [box(NX - 0.05, NX + 0.03, y - 0.04, y + 0.04, nz - 0.3, nz + 0.1) for y in (-2.0, 0.0)], "dark_metal", MK)


def text_obj(name, body, size, tone, coll, loc, n, extrude=0.01, up=(0, 0, 1)):
    """Flat text facing n, centred at loc (as station_v2.py's text_obj)."""
    remove(name)
    cu = bpy.data.curves.new(name + "_crv", "FONT")
    cu.body = body; cu.size = size; cu.extrude = extrude
    cu.align_x = "CENTER"; cu.align_y = "CENTER"
    tmp = bpy.data.objects.new(name + "_tmp", cu)
    sc.collection.objects.link(tmp)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(tmp); bpy.data.curves.remove(cu)
    n = Vector(n).normalized(); u = Vector(up).normalized(); r = u.cross(n)
    me.transform(Matrix(((r.x, u.x, n.x, 0), (r.y, u.y, n.y, 0), (r.z, u.z, n.z, 0), (0, 0, 0, 1))))
    me.name = name
    ob = bpy.data.objects.new(name, me)
    ob.location = loc
    ob["atlas_tone"] = tone
    collection(coll).objects.link(ob)
    NEW.append(name)
    return ob


def split_letter(ob, index, new_name, tone):
    """Moves the index-th letter (loose part, left to right) of a text mesh into its own object."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    parts, seen = [], set()
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, isl = [f], []
        seen.add(f.index)
        while stack:
            c = stack.pop(); isl.append(c)
            for e in c.edges:
                for nf in e.link_faces:
                    if nf.index not in seen:
                        seen.add(nf.index); stack.append(nf)
        parts.append(isl)
    parts.sort(key=lambda isl: sum((v.co.dot(TEXT_AXIS) for f in isl for v in f.verts)) / max(1, sum(len(f.verts) for f in isl)))
    letter = parts[index]
    me2 = bpy.data.meshes.new(new_name)
    bm2 = bmesh.new()
    vmap = {}
    for f in letter:
        vs = []
        for v in f.verts:
            if v.index not in vmap:
                vmap[v.index] = bm2.verts.new(v.co)
            vs.append(vmap[v.index])
        bm2.faces.new(vs)
    bm2.to_mesh(me2); bm2.free()
    bmesh.ops.delete(bm, geom=letter, context="FACES")
    bm.to_mesh(ob.data); bm.free()
    o2 = bpy.data.objects.new(new_name, me2)
    o2.location = ob.location
    o2["atlas_tone"] = tone
    collection(MK).objects.link(o2)
    NEW.append(new_name)


TEXT_AXIS = Vector((0, 1, 0))                                      # reading direction of text facing +x (r = up x n)
neon = text_obj("Market_Neon_Sign_Tube_NoCol", "SALVAGE", 0.36, "red_optic", MK, (NX + 0.035, -1.0, nz + 0.5), (1, 0, 0), extrude=0.012)
split_letter(neon, 3, "Market_Neon_DeadTube_NoCol", "glass_dark")
text_obj("Market_Neon_Sign_Text_NoCol", "& SUPPLY", 0.16, "amber", MK, (NX + 0.035, -1.0, nz + 0.14), (1, 0, 0), extrude=0.008)
light("Light_Market_Neon", WORLD, (NX + 0.45, -1.0, nz + 0.4), 45, (1.0, 0.32, 0.25), radius=0.3)

# seating and tables: cable spools, crate-lid tables, cut-down drums, crates, old ship seats
def spool(name, x, y, r, h, tone="wood_dark", seg=12):
    """A cable spool on end: one closed solid of revolution (so a seat spool is one seat, not three pieces)."""
    prof = [(0.0, 0.0), (r, 0.0), (r, 0.07), (r * 0.45, 0.07), (r * 0.45, h - 0.07), (r, h - 0.07), (r, h), (0.0, h)]
    ring_ = list(range(1, len(prof) - 1))
    v = [(x, y, 0.0), (x, y, h)]
    for k in range(seg):
        a = 2 * math.pi * k / seg
        v += [(x + math.cos(a) * pr, y + math.sin(a) * pr, pz) for pr, pz in prof[1:-1]]
    m = len(ring_)
    f = []
    for k in range(seg):
        i0, i1 = 2 + k * m, 2 + ((k + 1) % seg) * m
        f.append((0, i1, i0))
        f.append((1, i0 + m - 1, i1 + m - 1))
        for j in range(m - 1):
            f.append((i0 + j, i1 + j, i1 + j + 1, i0 + j + 1))
    obj(name, [(v, f)], tone, MK)


def drum(name, x, y, h=0.55, r=0.29, tone="rust"):
    obj(name, [cylz(x, y, 0.0, h, r, 12), ring(x, y, h * 0.35, h * 0.35 + 0.03, r, r + 0.015, 12), ring(x, y, h * 0.7, h * 0.7 + 0.03, r, r + 0.015, 12)],
        tone, MK, rusty=True)


def ship_seat(name, x, y, yaw):
    """An old flight seat on a crate: the sitter faces the seat's local +y (the back at local -y)."""
    f = Frame((x, y, 0.0), yaw)
    obj(name, [box(-0.27, 0.27, -0.25, 0.25, 0.0, 0.28), box(-0.29, 0.29, -0.26, 0.28, 0.28, 0.46),
               box(-0.29, 0.29, -0.34, -0.2, 0.46, 1.12), box(-0.18, 0.18, -0.33, -0.21, 1.12, 1.32)], "olive", MK, f, (0, 0, 0))
    obj(name + "_Frame_NoCol", [box(-0.3, 0.3, -0.36, -0.33, 0.3, 1.0)], "dark_metal", MK, f, (0, 0, 0))


def face_yaw(dx, dy):
    return math.atan2(-dx, dy)


TS = (-14.2, -5.1)                     # south cluster: a cable-spool table
spool("Market_Table_Spool_01", TS[0], TS[1], 0.55, 0.74)
# (a seat's stand spot is on the floor 0.55 m in front of it -- 0.8 m for a seat with a back -- and a 0.28 m capsule there
# must touch nothing, not the table, not the seat itself: seats stay under 0.25 m round; tools/verify_sitting.gd)
drum("Market_Seat_Drum_01", TS[0], TS[1] - 1.75, 0.55, 0.24)
crate("Market_Seat_Crate_01", MK, TS[0] + 1.75, TS[1], 0.0, (0.5, 0.5, 0.45), "olive", 0.0)
ship_seat("Market_ShipSeat_01", TS[0] - 1.95, TS[1] + 0.15, face_yaw(1, -0.08))
TN = (-14.4, 2.35)                     # north cluster: a crate-lid table on two crates
obj("Market_Table_CrateLid_01", [box(-0.75, 0.75, -0.42, 0.42, 0.70, 0.76), box(-0.68, -0.18, -0.3, 0.3, 0.0, 0.70), box(0.18, 0.68, -0.3, 0.3, 0.0, 0.70)],
    "wood", MK, WORLD, (TN[0], TN[1], 0), D(4), rusty=True)
obj("Market_Table_CrateLid_01_Plate_NoCol", [box(-0.32, 0.25, -0.22, 0.24, 0.76, 0.775)], "dark_metal", MK, WORLD, (TN[0], TN[1], 0), D(-9))
spool("Market_Seat_Spool_01", TN[0] + 1.95, TN[1] - 0.1, 0.25, 0.46, "wood")
drum("Market_Seat_Drum_02", TN[0] - 0.55, TN[1] - 1.55, 0.52, 0.24, "olive")
crate("Market_Seat_Crate_02", MK, TN[0] + 0.55, TN[1] - 1.55, 0.0, (0.5, 0.5, 0.45), "rust", 0.0)
ship_seat("Market_ShipSeat_02", TN[0] - 0.35, TN[1] + 1.8, face_yaw(0, -1))
ship_seat("Market_ShipSeat_03", TN[0] + 0.35, TN[1] + 1.8, face_yaw(0, -1))
# a scrap-plate table on a drum by the stall, with a crate seat
drum("Market_Table_Drum_02", -16.4, -3.9, 0.82, 0.3, "dark_metal")
obj("Market_Table_Drum_02_Plate", [cylz(-16.4, -3.9, 0.82, 0.85, 0.48, 7)], "rust", MK, rusty=True)
crate("Market_Crate_03", MK, -16.9, -4.8, 0.0, (0.48, 0.48, 0.42), "olive", 0.15)
# the heater drum: a rusty drum, holes punched round it glowing, a grate, a small fire
HX, HY = -12.45, -4.3
need_clear("Market_HeaterDrum", HX, HY, 0.3)
obj("Market_HeaterDrum", [cylz(HX, HY, 0.0, 0.86, 0.3, 12), ring(HX, HY, 0.86, 0.9, 0.27, 0.32, 12)], "rust", MK, rusty=True)
holes = []
for k in range(14):
    a = 2 * math.pi * k / 14 + (0.2 if k % 2 else 0)
    zc = 0.25 + 0.2 * (k % 3)
    n = Vector((math.cos(a), math.sin(a), 0))
    holes.append(at(frame_at((HX + n.x * 0.302, HY + n.y * 0.302, zc), n), poly(blob_pts(0.035, 0.03, 7, 0.2))))
obj("Market_HeaterDrum_Embers_NoCol", holes, "amber", MK)
obj("Market_HeaterDrum_Grate_NoCol", [box(HX - 0.26, HX + 0.26, HY + d - 0.012, HY + d + 0.012, 0.88, 0.9) for d in (-0.18, -0.06, 0.06, 0.18)], "dark_metal", MK)
flames = []
for k in range(5):
    fx, fy = HX + rnd.uniform(-0.12, 0.12), HY + rnd.uniform(-0.12, 0.12)
    h = rnd.uniform(0.18, 0.34)
    flames.append(cylz(fx, fy, 0.78, 0.78 + h, rnd.uniform(0.05, 0.08), 5, 0.004))
obj("Market_HeaterDrum_Flames_NoCol", flames, "amber", MK)
light("Light_Market_Heater", WORLD, (HX, HY, 1.15), 70, (1.0, 0.5, 0.18), radius=0.2)
# sand drifted in under the shelter
for k, (cx, cy, rx, ry) in enumerate([(-18.2, -7.3, 1.1, 0.5), (-18.3, 3.2, 1.0, 0.55), (-12.2, -7.5, 0.8, 0.45), (-16.0, -7.6, 0.9, 0.35)]):
    fn = lambda u, v, cx=cx, cy=cy, rx=rx, ry=ry: Vector((cx + rx * (2 * u - 1), cy + ry * (2 * v - 1),
                                                          0.07 + 0.22 * max(0.0, 1 - ((2 * u - 1) ** 2 + (2 * v - 1) ** 2)) ** 0.8))
    cobj("Market_Sand_%02d_NoCol" % (k + 1), sheet(fn, 6, 4, double=False), "paintover", 7, MK)

# ======================================================================= (1) the ground: the plaza
PX0, PX1, PY0, PY1 = -16.0, 10.0, -9.0, 9.0
pv = bpy.data.objects["Plaza_Paving"]
for v in pv.data.vertices:                                         # the old slab is the bedding now (top 0.02)
    if (pv.matrix_world @ v.co).z > 0.0:
        v.co.z = (pv.matrix_world.inverted() @ Vector((0, 0, 0.02))).z
pv.data.update()
retone("Plaza_Paving", "packed_dirt")
remove("Plaza_PavingJoints_NoCol")
dgs = dg()


def occupied():
    """Footprints of what stands on the plaza (slabs under them stay whole)."""
    out = []
    for o in bpy.data.objects:
        if o.type != "MESH" or o.name.startswith(("Plaza_Paving", "Plaza_Curb", "Street_", "Terrain")) or "_NoCol" in o.name:
            continue
        bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
        x0, x1 = min(v.x for v in bb), max(v.x for v in bb)
        y0, y1 = min(v.y for v in bb), max(v.y for v in bb)
        if min(v.z for v in bb) < 0.4 and x1 > PX0 and x0 < PX1 and y1 > PY0 and y0 < PY1 and (x1 - x0) < 12:
            out.append((x0 - 0.25, x1 + 0.25, y0 - 0.25, y1 + 0.25))
    return out


OCC = occupied()
MON = (-5.75, -0.25, -2.75, 2.75)                                   # the monument step
NX_, NY_ = 20, 14
dx, dy = (PX1 - PX0) / NX_, (PY1 - PY0) / NY_
GAP = 0.025
plating_zone = lambda x, y: (1.0 < x < 9.2 and -5.5 < y < 1.5) or (-16 < x < -11.3 and -7.8 < y < 3.8) or (-9.5 < y < -7.7 and -8 < x < 2)
slabs = {("paving", v): [] for v in range(8)}
slabs.update({("plating", v): [] for v in range(8)})
fill, rubble = [], []
stats = {"slab": 0, "missing": 0, "broken": 0, "plate": 0}
for i in range(NX_):
    for j in range(NY_):
        x0, x1 = PX0 + i * dx + GAP, PX0 + (i + 1) * dx - GAP
        y0, y1 = PY0 + j * dy + GAP, PY0 + (j + 1) * dy - GAP
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        if x1 > MON[0] and x0 < MON[1] and y1 > MON[2] and y0 < MON[3]:
            continue
        free = not any(x1 > a and x0 < b and y1 > c and y0 < d for a, b, c, d in OCC)
        on_path = not clear_of_paths(cx, cy, 0.0, 0.9)
        tone = "plating" if plating_zone(cx, cy) else "paving"
        if tone == "paving":
            var = rnd.choices(range(8), weights=[3, 4, 3, 1.5, 1.2, 2, 1.5, 1.5])[0]
        else:
            var = rnd.choices(range(8), weights=[3, 2, 1.5, 2, 1, 1.5, 1.5, 1])[0]
        roll = rnd.random()
        if free and not on_path and roll < 0.06:                     # a missing slab: sand and grit in the hole
            stats["missing"] += 1
            fill.append(xform(prism(blob_pts((x1 - x0) * 0.38, (y1 - y0) * 0.38, 9, 0.3), 0.02, 0.034), Matrix.Translation((cx, cy, 0))))
            for _ in range(rnd.randint(1, 3)):
                s = rnd.uniform(0.08, 0.25)
                rubble.append(xform(box(-s, s, -s * 0.7, s * 0.7, 0, s * 0.5), Matrix.Translation((rnd.uniform(x0 + 0.2, x1 - 0.2), rnd.uniform(y0 + 0.2, y1 - 0.2), 0.03)) @ Matrix.Rotation(rnd.uniform(0, 6), 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.3, 0.3), 4, "X")))
            continue
        if free and roll < 0.13:                                     # broken: two or three shards, settled or heaved
            stats["broken"] += 1
            k = rnd.choice([2, 3])
            cuts = sorted(rnd.uniform(0.25, 0.75) for _ in range(k - 1))
            edges = [0.0] + cuts + [1.0]
            horizontal = rnd.random() < 0.5
            for a, b in zip(edges, edges[1:]):
                if horizontal:
                    sx0, sx1, sy0, sy1 = x0 + (x1 - x0) * a + 0.012, x0 + (x1 - x0) * b - 0.012, y0, y1
                else:
                    sx0, sx1, sy0, sy1 = x0, x1, y0 + (y1 - y0) * a + 0.012, y0 + (y1 - y0) * b - 0.012
                lift = rnd.uniform(-0.015, 0.03 if not on_path else 0.0)
                tilt = rnd.uniform(-0.035, 0.035)
                piece = box(sx0 - cx, sx1 - cx, sy0 - cy, sy1 - cy, 0.02 + lift, 0.06 + lift)
                slabs[(tone, var)].append(xform(piece, Matrix.Translation((cx, cy, 0)) @ Matrix.Rotation(tilt, 4, "X" if horizontal else "Y")))
            continue
        stats["plate" if tone == "plating" else "slab"] += 1
        top = 0.06 if tone == "paving" else 0.055
        slabs[(tone, var)].append(box(x0, x1, y0, y1, 0.02, top))
for (tone, var), parts in slabs.items():
    cobj("Plaza_Ground_%s_%d_NoCol" % (tone.capitalize(), var), parts, tone, var, "Plaza")
cobj("Plaza_Ground_SandFill_NoCol", fill, "paintover", 6, "Plaza")
obj("Plaza_Ground_Rubble_NoCol", rubble, "concrete", "Plaza")
print("plaza ground:", stats)
dgs = dg()


# oil stains (ground decals: flat blobs a few mm over whatever is there)
def ground_blob(x, y, rx, ry, var=0, k=12):
    h = hit((x, y, 3.0), (0, 0, -1), 4.0, dgs)
    if not h:
        return None
    return at(frame_at(h[0] + Vector((0, 0, 0.006)), (0, 0, 1)), poly(blob_pts(rx, ry, k, 0.3)))


oil = [ground_blob(x, y, rx, ry) for x, y, rx, ry in [
    (-13.5, -2.2, 0.5, 0.35), (-3.3, -3.4, 0.45, 0.3), (5.2, -2.6, 0.7, 0.45), (7.6, 4.8, 0.4, 0.3), (-9.6, 6.6, 0.35, 0.3),
    (17.3, -13.4, 1.2, 0.7), (15.4, -13.6, 0.7, 0.5), (19.6, -12.9, 0.55, 0.4), (21.0, -18.5, 0.6, 0.35), (13.0, -21.5, 0.4, 0.3),
    (26.5, -7.2, 0.6, 0.4), (18.0, -6.4, 0.45, 0.3), (2.2, 20.0, 0.5, 0.35), (-30.0, 8.3, 0.45, 0.3), (-34.0, -15.5, 0.7, 0.4)]]
cobj("Station_OilStains_NoCol", [o for o in oil if o], "decal", 0)
# worn plates laid over the dirt streets where the haulers churn them up
plates = []
for x, y, yaw in [(14.0, -7.0, 0.05), (16.6, -6.6, -0.04), (22.5, -7.4, 0.08), (27.3, -6.9, -0.06), (2.4, 14.5, 1.62), (2.6, 20.8, 1.5),
                  (-21.0, 8.1, 0.03), (-29.0, 7.6, -0.07)]:
    plates.append(xform(box(-1.15, 1.15, -0.62, 0.62, 0.0, 0.03), Matrix.Translation((x, y, 0.005)) @ Matrix.Rotation(yaw, 4, "Z")))
cobj("Street_Plates_NoCol", plates, "plating", 1)


# ======================================================================= wall faces (outward) for the decal passes
def outward_faces(ob, centre=None, inward_to=None, min_w=0.9, min_h=1.0):
    mw = ob.matrix_world
    bb = [mw @ Vector(c) for c in ob.bound_box]
    bx0, bx1 = min(v.x for v in bb), max(v.x for v in bb)
    by0, by1 = min(v.y for v in bb), max(v.y for v in bb)
    out = []
    for p in ob.data.polygons:
        n = (mw.to_3x3() @ p.normal).normalized()
        if abs(n.z) > 0.05:
            continue
        n = Vector((n.x, n.y, 0)).normalized()
        vs = [mw @ ob.data.vertices[i].co for i in p.vertices]
        c = sum(vs, Vector()) / len(vs)
        t = Z.cross(n).normalized()
        us = [v.dot(t) for v in vs]; zs = [v.z for v in vs]
        if max(us) - min(us) < min_w or max(zs) - min(zs) < min_h:
            continue
        probe = c + n * 0.7
        if inward_to is not None:
            if n.dot(Vector((inward_to[0] - c.x, inward_to[1] - c.y, 0))) <= 0:
                continue
        elif bx0 < probe.x < bx1 and by0 < probe.y < by1:
            continue                                                # a face inside the building
        out.append({"ob": ob, "c": c, "n": n, "t": t, "u0": min(us), "u1": max(us), "z0": min(zs), "z1": max(zs),
                    "plane": Vector((c.x, c.y, 0)).dot(n), "w": max(us) - min(us), "h": max(zs) - min(zs)})
    return out


def surface_M(f, u, z, depsgraph, size=0.0):
    """The frame on face f at (u along it, height z), at the outermost surface there (trim bands stand proud)."""
    base = f["t"] * u + f["n"] * f["plane"] + Vector((0, 0, z))
    best = None
    for du, dz in ((0, 0), (-size, -size), (size, -size), (size, size), (-size, size)):
        p = base + f["t"] * du + Vector((0, 0, dz))
        h = hit(p + f["n"] * 0.4, -f["n"], 0.6, depsgraph)
        if not h or h[1].dot(f["n"]) < 0.9 or not (h[2] == f["ob"] or h[2].name.endswith(("_Weathering_NoCol", "Facade_Bands_NoCol"))):
            return None
        s = 0.4 - (p + f["n"] * 0.4 - h[0]).length
        if s > 0.13 or s < -0.05:
            continue
        best = s if best is None else max(best, s)
    if best is None:
        return None
    return frame_at(base + f["n"] * (best + 0.012), f["n"])


def metal_host(ob):
    return ob.get("atlas_tone") in ("rust", "dark_metal", "floor_metal", "ash_grey_dark") or ob.name.startswith(("PerimeterWall_Seg", "Container_", "Gate_"))


acc = {k: [] for k in ("rust", "grime", "scorch", "peel", "bare", "bolts", "welds", "breach")}
acc_patch = {v: [] for v in range(8)}
acc_dents = {}
acc_drift = []
DEC_COUNT = {"faces": 0}


def decorate(faces, density=1.0, drifts=True, depsgraph=None, scorch=0.15, patch=0.35):
    for f in faces:
        DEC_COUNT["faces"] += 1
        w, h = f["w"], f["h"]
        top = f["z1"]
        # rust runs from the roof edge / top of the face
        for _ in range(int(w / 1.3 * density + rnd.random())):
            u = rnd.uniform(f["u0"] + 0.15, f["u1"] - 0.15)
            L = rnd.uniform(0.35, min(2.4, h * 0.75))
            wt = rnd.uniform(0.14, 0.42)
            M = surface_M(f, u, top - 0.04, depsgraph, 0.02)
            if M:
                acc["rust" if rnd.random() < 0.7 else "grime"].append(at(M, poly(run_pts(wt, L))))
        # a row of bolts with runs under some of them
        if rnd.random() < 0.3 * density and w > 1.5:
            zb = top - rnd.uniform(0.25, 0.6)
            u = f["u0"] + 0.25
            while u < f["u1"] - 0.25:
                M = surface_M(f, u, zb, depsgraph)
                if M:
                    acc["bolts"].append(at(M, box(-0.03, 0.03, -0.03, 0.03, -0.004, 0.018)))
                    if rnd.random() < 0.45:
                        L = rnd.uniform(0.2, 0.9)
                        acc["rust"].append(at(M, poly(streak_pts(0.05, 0.015, L)), dv=-0.03, dd=0.001))
                u += 0.55
        # welded patch panels, mismatched
        if rnd.random() < patch * density and w > 1.2 and h > 1.0:
            pw, ph = rnd.uniform(0.5, min(1.6, w - 0.5)), rnd.uniform(0.4, min(1.2, h - 0.5))
            u = rnd.uniform(f["u0"] + pw / 2 + 0.2, f["u1"] - pw / 2 - 0.2)
            z = rnd.uniform(max(f["z0"], 0.0) + ph / 2 + 0.25, top - ph / 2 - 0.2) if top - ph - 0.45 > max(f["z0"], 0.0) else None
            M = surface_M(f, u, z, depsgraph, pw / 2) if z is not None else None
            if M:
                tilt = Matrix.Rotation(rnd.uniform(-0.05, 0.05), 4, "Z")
                acc_patch[rnd.randrange(8)].append(xform(box(-pw / 2, pw / 2, -ph / 2, ph / 2, -0.004, 0.022), M @ tilt))
                for a, b in (((-pw / 2, -ph / 2), (pw / 2, -ph / 2)), ((pw / 2, -ph / 2), (pw / 2, ph / 2)), ((pw / 2, ph / 2), (-pw / 2, ph / 2)), ((-pw / 2, ph / 2), (-pw / 2, -ph / 2))):
                    acc["welds"].append(xform(bar_between((a[0], a[1], 0.02), (b[0], b[1], 0.02), 0.022), M @ tilt))
        # scorch
        if rnd.random() < scorch * density:
            r = rnd.uniform(0.3, 0.8)
            u = rnd.uniform(f["u0"] + r, f["u1"] - r) if w > 2 * r + 0.1 else (f["u0"] + f["u1"]) / 2
            z = rnd.uniform(max(f["z0"], 0.0) + 0.3, min(top - 0.3, 1.8))
            M = surface_M(f, u, z, depsgraph, r * 0.7)
            if M:
                acc["scorch"].append(at(M, poly(blob_pts(r, r * rnd.uniform(0.6, 1.1), 13, 0.35)), dd=0.003))
        # paint peeled off (to primer on metal, to plaster on concrete)
        for _ in range(rnd.choice([0, 0, 1, 1, 2])):
            r = rnd.uniform(0.1, 0.35)
            if w < 2 * r + 0.2 or h < 2 * r + 0.3:
                continue
            u = rnd.uniform(f["u0"] + r + 0.1, f["u1"] - r - 0.1)
            z = rnd.uniform(max(f["z0"], 0.0) + r + 0.2, top - r - 0.15)
            M = surface_M(f, u, z, depsgraph, r * 0.7)
            if M:
                acc["peel" if metal_host(f["ob"]) else "bare"].append(at(M, poly(blob_pts(r, r * rnd.uniform(0.35, 0.8), 15, 0.5)), dd=0.002))
        # dents in sheet metal: a shallow crumpled dish in the host's own colours
        if metal_host(f["ob"]) and rnd.random() < 0.3 * density:
            r = rnd.uniform(0.12, 0.3)
            u = rnd.uniform(f["u0"] + r + 0.1, f["u1"] - r - 0.1) if w > 2 * r + 0.3 else None
            z = rnd.uniform(max(f["z0"], 0.0) + 0.4, min(top - 0.3, 2.0))
            M = surface_M(f, u, z, depsgraph, r) if u is not None else None
            if M:
                k = 7
                rim = [(math.cos(2 * math.pi * i / k) * r * rnd.uniform(0.8, 1.15), math.sin(2 * math.pi * i / k) * r * rnd.uniform(0.8, 1.15), 0.014) for i in range(k)]
                v = rim + [(rnd.uniform(-0.03, 0.03), rnd.uniform(-0.04, 0.0), -0.006)]
                fcs = [(i, (i + 1) % k, k) for i in range(k)]
                acc_dents.setdefault(f["ob"]["atlas_tone"], []).append(at(M, (v, fcs)))
        # sand drifted against the base
        if drifts and f["z0"] < 0.08 and rnd.random() < 0.65:
            L = rnd.uniform(1.2, min(5.0, w - 0.3)) if w > 1.6 else None
            if L:
                u = rnd.uniform(f["u0"] + L / 2 + 0.1, f["u1"] - L / 2 - 0.1)
                acc_drift.append(drift(f, u, L, rnd.uniform(0.14, 0.38), rnd.uniform(0.55, 1.2)))


def drift(f, u, L, hgt, depth, ground=0.0):
    """A wedge of sand against face f, centred at u, tapering to nothing at the ends and the toe."""
    prof = [(0.0, 1.0), (0.22, 0.86), (0.5, 0.55), (0.78, 0.2), (1.0, 0.0)]
    k = max(4, int(L / 0.35))
    verts = []
    for i in range(k + 1):
        s = i / k
        taper = math.sin(math.pi * s) ** 0.6 * (0.85 + 0.3 * rnd.random()) if 0 < i < k else 0.0
        for dd, hh in prof:
            p = f["t"] * (u - L / 2 + L * s) + f["n"] * (f["plane"] + dd * depth * (0.55 + 0.45 * taper) - 0.03) + Vector((0, 0, ground + hh * hgt * taper + 0.002))
            verts.append(tuple(p))
    m = len(prof)
    faces = [(i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j) for i in range(k) for j in range(m - 1)]
    return verts, faces


# the buildings (outside faces) and the perimeter wall (both sides)
BUILDINGS = ["MainHall_Walls", "TradeDeck_Walls", "DrillHall_Walls", "MedBay_Walls", "GuardBooth_East_Walls", "GuardBooth_North_Walls",
             "GuardBooth_West_Walls", "ForemanOffice_Body"]
dgs = dg()
for n in BUILDINGS:
    decorate(outward_faces(bpy.data.objects[n]), 1.0, True, dgs)
segs = [o for o in bpy.data.objects if o.name.startswith("PerimeterWall_Seg")]
for o in segs:
    decorate(outward_faces(o, inward_to=(-4.5, -1.0)), 0.8, True, dgs, scorch=0.1)
    out_f = [f for f in outward_faces(o, min_w=0.9) if f["n"].dot(Vector((f["c"].x + 4.5, f["c"].y + 1.0, 0))) > 0]
    decorate(out_f, 0.6, False, dgs, scorch=0.05)
for g in ("Gate_East_Pillars", "Gate_North_Pillars", "Gate_West_Pillars", "Gate_East_Doors", "Gate_North_Doors", "Gate_West_Doors"):
    decorate(outward_faces(bpy.data.objects[g], inward_to=(-4.5, -1.0), min_w=0.6), 1.2, False, dgs, scorch=0.6)
for o in bpy.data.objects:
    if o.name.startswith("Container_") and o.type == "MESH" and "NoCol" not in o.name and "DoorEnd" not in o.name:
        decorate(outward_faces(o), 1.0, True, dgs, scorch=0.1, patch=0.5)
print("decorated faces:", DEC_COUNT["faces"])


# bullet scars round the gates: little dark pocks in clusters
pocks = []
for gname, cx, cy, n in (("East", 30.3, -7.0, (-1, 0, 0)), ("North", 2.0, 27.3, (0, -1, 0)), ("West", -39.3, 8.0, (1, 0, 0))):
    n = Vector(n)
    t = Z.cross(n)
    for _ in range(26):
        side = rnd.choice([-1, 1])
        u = side * rnd.uniform(3.1, 5.5) if gname != "West" else side * rnd.uniform(2.3, 4.0)
        z = rnd.uniform(0.6, 2.6)
        p = Vector((cx, cy, z)) + t * u
        h = hit(p + n * 0.6, -n, 1.0, dgs)
        if h and h[1].dot(n) > 0.9:
            pocks.append(at(frame_at(h[0] + n * 0.008, n), poly(blob_pts(0.035, 0.035, 6, 0.3))))
cobj("Gate_BulletScars_NoCol", pocks, "decal", 7)


# windows: some boarded up, some cracked
def islands(ob):
    bm = bmesh.new(); bm.from_mesh(ob.data); bm.transform(ob.matrix_world)
    bm.verts.ensure_lookup_table()
    seen, out = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, isl = [v], []
        seen.add(v.index)
        while stack:
            c = stack.pop(); isl.append(c.co.copy())
            for e in c.link_edges:
                o = e.other_vert(c)
                if o.index not in seen:
                    seen.add(o.index); stack.append(o)
        out.append(isl)
    bm.free()
    return out


boards, cracks = [], []
for gname, wname in (("MainHall_Windows_Glass", "MainHall_Walls"), ("TradeDeck_Windows_Glass", "TradeDeck_Walls"), ("DrillHall_Windows_Glass", "DrillHall_Walls"),
                     ("MedBay_Windows_Glass", "MedBay_Walls"), ("GuardBooth_East_Windows_Glass", None), ("GuardBooth_North_Windows_Glass", None),
                     ("GuardBooth_West_Windows_Glass", None)):
    g = bpy.data.objects[gname]
    wb = [g.matrix_world @ Vector(c) for c in (bpy.data.objects[wname] if wname else g).bound_box]
    centre = sum(wb, Vector()) / 8
    for isl in islands(g):
        x0, x1 = min(p.x for p in isl), max(p.x for p in isl)
        y0, y1 = min(p.y for p in isl), max(p.y for p in isl)
        z0, z1 = min(p.z for p in isl), max(p.z for p in isl)
        if x1 - x0 < y1 - y0:
            n = Vector((1 if (x0 + x1) / 2 > centre.x else -1, 0, 0)); span = y1 - y0
        else:
            n = Vector((0, 1 if (y0 + y1) / 2 > centre.y else -1, 0)); span = x1 - x0
        c = Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
        h = hit(c + n * 0.5, -n, 0.7, dgs)
        if not h or span < 0.4:
            continue
        roll = rnd.random()
        M = frame_at(h[0], n)
        if roll < 0.22:                                                       # boarded up
            k = max(2, int((z1 - z0) / 0.24))
            for i in range(k):
                zz = -(z1 - z0) / 2 + (i + 0.5) * (z1 - z0) / k + rnd.uniform(-0.03, 0.03)
                if rnd.random() < 0.15:
                    continue
                pl = rotz(box(-span / 2 - 0.14, span / 2 + 0.14, -0.08, 0.08, 0.03, 0.055), 0)
                boards.append(xform(pl, M @ Matrix.Translation((rnd.uniform(-0.05, 0.05), zz, 0)) @ Matrix.Rotation(rnd.uniform(-0.12, 0.12), 4, "Z")))
        elif roll < 0.5:                                                      # cracked: lines out from a strike
            s = Vector((rnd.uniform(-span * 0.3, span * 0.3), rnd.uniform(-(z1 - z0) * 0.3, (z1 - z0) * 0.3)))
            for _ in range(rnd.randint(5, 8)):
                a = rnd.uniform(0, 2 * math.pi)
                p = s.copy()
                for _ in range(3):
                    a += rnd.uniform(-0.5, 0.5)
                    q = p + Vector((math.cos(a), math.sin(a))) * rnd.uniform(0.08, 0.25)
                    q.x = max(-span / 2 + 0.02, min(span / 2 - 0.02, q.x)); q.y = max(-(z1 - z0) / 2 + 0.02, min((z1 - z0) / 2 - 0.02, q.y))
                    d = (q - p); d = Vector((-d.y, d.x)).normalized() * 0.006
                    cracks.append(at(M, poly([(p.x - d.x, p.y - d.y), (q.x - d.x, q.y - d.y), (q.x + d.x, q.y + d.y), (p.x + d.x, p.y + d.y)]), dd=0.006))
                    p = q
cobj("Station_WindowBoards_NoCol", boards, "plank", 3)
cobj("Station_WindowCracks_NoCol", cracks, "decal", 6)


# ======================================================================= (2) the Drill Hall's blown-in corner: scaffold, rubble, tarp
DH = bpy.data.objects["DrillHall_Walls"]
north = [f for f in outward_faces(DH) if f["n"].y > 0.9]
dgs = dg()
wall_y = max(f["plane"] for f in north)
BX0, BX1 = -21.0, -17.4
doors = bpy.data.objects["DrillHall_Door_Frame"]
for isl in islands(doors):
    assert min(p.x for p in isl) > BX1 + 0.4 or max(p.y for p in isl) < wall_y - 1.0, "the scaffold would stand in a doorway"
nN = Vector((0, 1, 0))
breach_c = Vector((-19.4, wall_y, 2.3))
h = hit(breach_c + nN * 0.5, -nN, 0.8, dgs)
assert h, "no Drill Hall wall at the breach"
Mb = frame_at(h[0] + nN * 0.03, nN)
pts = [(-1.1, -0.9), (-0.4, -1.25), (0.3, -0.95), (0.95, -1.05), (1.15, -0.3), (0.85, 0.35), (1.05, 0.95), (0.25, 1.15), (-0.35, 0.8), (-1.0, 1.05), (-1.25, 0.2)]
cobj("DrillHall_Breach_NoCol", [at(Mb, poly(pts))], "decal", 7)
cobj("DrillHall_Breach_Scorch_NoCol", [at(Mb, poly(blob_pts(1.9, 1.6, 15, 0.3)), dd=-0.01)], "decal", 1)
rebar = []
for k in range(9):
    a = 2 * math.pi * k / 9 + rnd.uniform(-0.2, 0.2)
    p0 = Vector((math.cos(a) * 1.0, math.sin(a) * 0.95, -0.05))
    p1 = p0 * 0.8 + Vector((rnd.uniform(-0.2, 0.2), rnd.uniform(-0.25, 0.1), rnd.uniform(0.15, 0.4)))
    rebar.append(xform(bar_between(p0, p1, 0.022), Mb))
obj("DrillHall_Breach_Rebar_NoCol", rebar, "rust", WC)
hang = sheet(lambda u, v: Vector((-20.4 + 1.6 * u, wall_y + 0.12 + 0.35 * (1 - v) * u, 4.45 - 1.1 * (1 - v) * (0.3 + 0.7 * u))), 4, 2)
obj("DrillHall_RoofTrim_Hanging_NoCol", hang, "rust", WC, rusty=True)
rub = []
for _ in range(26):
    s = rnd.uniform(0.08, 0.3)
    x, y = rnd.uniform(BX0 + 0.2, BX1 - 0.3), wall_y + rnd.uniform(0.1, 1.0) ** 1.6 * 1.2
    rub.append(xform(box(-s, s, -s * 0.8, s * 0.8, -s * 0.3, s * 0.6), Matrix.Translation((x, y, 0.0)) @ Matrix.Rotation(rnd.uniform(0, 6), 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.6, 0.6), 4, "X")))
obj("DrillHall_Rubble_NoCol", rub, "concrete", WC)
tN = Z.cross(nN).normalized()
acc_drift.append(drift({"t": tN, "n": nN, "plane": wall_y}, Vector((-19.2, 0, 0)).dot(tN), 3.4, 0.4, 1.3))
# the scaffold: pipe standards, ledgers, braces, two plank decks, a ladder
SY0, SY1 = wall_y + 0.25, wall_y + 1.35
need_clear("DrillHall_Scaffold", (BX0 + BX1) / 2, (SY0 + SY1) / 2, 0.0)
sc_parts, sc_nocol = [], []
xs = [BX0 + 0.1, (BX0 + BX1) / 2, BX1 - 0.1]
for x in xs:
    for yv in (SY0, SY1):
        sc_parts.append(cyl_between((x, yv, 0.0), (x, yv, 4.3), 0.03, 6))
        sc_parts.append(box(x - 0.1, x + 0.1, yv - 0.1, yv + 0.1, 0.0, 0.02))
for z in (0.25, 1.45, 2.85, 4.1):
    for yv in (SY0, SY1):
        sc_nocol.append(cyl_between((xs[0] - 0.15, yv, z), (xs[-1] + 0.15, yv, z), 0.025, 6))
    for x in xs:
        sc_nocol.append(cyl_between((x, SY0 - 0.12, z), (x, SY1 + 0.12, z), 0.025, 6))
for a, b in zip(xs, xs[1:]):
    sc_nocol.append(cyl_between((a, SY1, 0.25), (b, SY1, 1.45), 0.022, 6))
    sc_nocol.append(cyl_between((b, SY1, 1.45), (a, SY1, 2.85), 0.022, 6))
obj("DrillHall_Scaffold", sc_parts, "dark_metal", WC, rusty=True)
obj("DrillHall_Scaffold_Pipes_NoCol", sc_nocol, "rust", WC)
planks = []
for z in (1.47, 2.87):
    yv = SY0 + 0.05
    while yv < SY1 - 0.2:
        planks.append(xform(box(xs[0] - 0.2, xs[-1] + 0.2, 0, 0.24, 0, 0.04), Matrix.Translation((rnd.uniform(-0.1, 0.1), yv, z)) @ Matrix.Rotation(rnd.uniform(-0.02, 0.02), 4, "Z")))
        yv += 0.27
cobj("DrillHall_Scaffold_Planks", planks, "plank", 5)
lad = [bar_between((BX1 + 0.05, SY1 + 0.15, 0.0), (BX1 + 0.05, SY1 + 0.15 + 0.05, 2.95), 0.04), bar_between((BX1 + 0.5, SY1 + 0.15, 0.0), (BX1 + 0.5, SY1 + 0.2, 2.95), 0.04)]
lad += [bar_between((BX1 + 0.05, SY1 + 0.15 + z / 60, z), (BX1 + 0.5, SY1 + 0.15 + z / 60, z), 0.03) for z in np.arange(0.3, 2.9, 0.3)]
obj("DrillHall_Scaffold_Ladder_NoCol", lad, "wood_dark", WC)
cobj("DrillHall_Scaffold_Tarp_NoCol", sheet(lambda u, v: Vector((BX0 + 0.35 + 2.4 * u + 0.08 * math.sin(v * 9 + u * 4), SY1 + 0.1 + 0.12 * math.sin(u * 6.0) * (1 - v),
                                                                4.2 - 2.9 * (1 - v) * (1 - 0.18 * abs(math.sin(u * 11))))), 8, 6, {(5, 0), (6, 0), (2, 1)}), "canvas", 4, mode="planar")
obj("DrillHall_Scaffold_Tarp_Ropes_NoCol", [bar_between((BX0 + 0.35 + 2.4 * u, SY1 + 0.1, 4.2), (xs[min(2, int(u * 3))], SY1, 4.1), 0.012) for u in (0.0, 0.5, 1.0)], "wood", WC)


# ======================================================================= (3) improvised life
def sandbags(name, p0, p1, layers=3, depth=0.36, tone_var=(0, 1)):
    """A sandbag wall from p0 to p1 (bags staggered, a bit squashed and turned), plus its collision box."""
    p0, p1 = Vector(p0), Vector(p1)
    d = (p1 - p0); L = d.length; a = math.atan2(d.y, d.x)
    bags = []
    for layer in range(layers):
        off = 0.3 * (layer % 2)
        s = -off
        while s < L - 0.15:
            bl = rnd.uniform(0.52, 0.62)
            c = p0 + d.normalized() * (s + bl / 2)
            bw = depth * rnd.uniform(0.9, 1.0)
            z = layer * 0.17
            bag = prism([(-bl / 2, -bw / 2 + 0.06), (-bl / 2 + 0.06, -bw / 2), (bl / 2 - 0.06, -bw / 2), (bl / 2, -bw / 2 + 0.06),
                         (bl / 2, bw / 2 - 0.06), (bl / 2 - 0.06, bw / 2), (-bl / 2 + 0.06, bw / 2), (-bl / 2, bw / 2 - 0.06)], 0.0, 0.19)
            bags.append(xform(bag, Matrix.Translation((c.x, c.y, z)) @ Matrix.Rotation(a + rnd.uniform(-0.08, 0.08), 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.04, 0.04), 4, "X")))
            s += bl + 0.01
    half = [[], []]
    for i, b in enumerate(bags):
        half[i % 2].append(b)
    for k in (0, 1):
        cobj("%s_%d_NoCol" % (name, k + 1), half[k], "canvas", tone_var[k])
    mid = (p0 + p1) / 2
    obj(name + "_InvisibleCol", [xform(box(-L / 2 - 0.1, L / 2 + 0.1, -depth / 2, depth / 2, 0.0, layers * 0.17 + 0.05),
                                       Matrix.Translation((mid.x, mid.y, 0)) @ Matrix.Rotation(a, 4, "Z"))], "sand_ash", WC)


def barricade(name, cx, cy, yaw, length=2.4):
    """Scrap barricade: corrugated sheets and plates leaning on a welded pipe frame, a tank trap at one end."""
    f = Frame((cx, cy, 0.0), yaw)
    sheets = {v: [] for v in range(8)}
    x = -length / 2
    while x < length / 2 - 0.3:
        w = rnd.uniform(0.6, 1.0)
        hgt = rnd.uniform(0.9, 1.35)
        lean = rnd.uniform(0.12, 0.3)
        plate = xform(box(0, w, -0.012, 0.012, 0, hgt), Matrix.Translation((x, 0.0, 0.0)) @ Matrix.Rotation(lean, 4, "X") @ Matrix.Rotation(rnd.uniform(-0.06, 0.06), 4, "Y"))
        sheets[rnd.randrange(8)].append(xform(plate, Matrix.Translation(f.at(0, 0)) @ Matrix.Rotation(yaw, 4, "Z")))
        x += w * rnd.uniform(0.75, 0.95)
    for v, parts in sheets.items():
        cobj("%s_Sheets_%d_NoCol" % (name, v), parts, "patch", v)
    pipes = [cyl_between(f.at(-length / 2, 0.25, 0.0), f.at(-length / 2, 0.25, 1.0), 0.035), cyl_between(f.at(length / 2 - 0.3, 0.25, 0.0), f.at(length / 2 - 0.3, 0.25, 1.0), 0.035),
             cyl_between(f.at(-length / 2, 0.25, 0.95), f.at(length / 2 - 0.3, 0.25, 0.95), 0.03)]
    tx = f.at(length / 2 + 0.1, 0.2)
    for ang in (0, 2.1, 4.2):
        d = Vector((math.cos(ang), math.sin(ang), 0)) * 0.55
        pipes.append(cyl_between(tx - d + Vector((0, 0, 0.05)), tx + d * 0.6 + Vector((0, 0, 0.85)), 0.05, 6))
    obj(name + "_Frame_NoCol", pipes, "rust", WC, rusty=True)
    obj(name + "_InvisibleCol", [xform(box(-length / 2 - 0.1, length / 2 + 0.6, -0.15, 0.6, 0.0, 1.2), Matrix.Translation(f.at(0, 0)) @ Matrix.Rotation(yaw, 4, "Z"))], "rust", WC)


GATE_CLUTTER = [("sandbags", "Gate_East_Sandbags_A", (26.6, -10.7), (28.4, -10.4)), ("sandbags", "Gate_East_Sandbags_B", (27.6, -3.4), (29.6, -3.6)),
                ("barricade", "Gate_East_Barricade", (23.5, -9.95), 0.0),
                ("sandbags", "Gate_North_Sandbags", (-3.9, 25.8), (-0.9, 25.9)), ("barricade", "Gate_North_Barricade", (6.4, 26.6), math.pi),
                ("sandbags", "Gate_West_Sandbags", (-38.9, 12.0), (-38.9, 13.8)), ("barricade", "Gate_West_Barricade", (-37.9, 15.6), -math.pi / 2)]
for kind, name, a, b in GATE_CLUTTER:
    if kind == "sandbags":
        need_clear(name, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 0.2)
        sandbags(name, a, b)
    else:
        need_clear(name, a[0], a[1], 0.6)
        barricade(name, a[0], a[1], b)

# crooked utility poles and the cables strung between them and the buildings
POLES = {"P1": (-24.5, 11.4), "P2": (9.6, -10.5), "P3": (-6.5, -9.5), "P4": (21.0, -3.9), "P5": (16.3, 21.0), "P6": (-35.0, -9.6)}
pole_top = {}
for k, (pn, (x, y)) in enumerate(POLES.items()):
    need_clear("Station_Pole_%s" % pn, x, y, 0.15)
    hgt = rnd.uniform(5.6, 6.3)
    lx, ly = rnd.uniform(-0.18, 0.18), rnd.uniform(-0.18, 0.18)
    top = Vector((x + lx, y + ly, hgt))
    pole_top[pn] = top
    obj("Station_Pole_%s" % pn, [cyl_between((x, y, -0.3), (x + lx * 0.5, y + ly * 0.5, hgt * 0.55), 0.11, 7), cyl_between((x + lx * 0.5, y + ly * 0.5, hgt * 0.55 - 0.05), top, 0.09, 7)],
        "wood_dark", WC)
    arm = Vector((math.cos(k), math.sin(k), 0)) * 0.7
    obj("Station_Pole_%s_Arm_NoCol" % pn, [bar_between(top - arm + Vector((0, 0, -0.3)), top + arm + Vector((0, 0, -0.3)), 0.08)]
        + [cylz((top + arm * s).x, (top + arm * s).y, top.z - 0.26, top.z - 0.12, 0.035, 6) for s in (-0.9, 0.9)], "dark_metal", WC)


def anchor(name, dx=0.0, dy=0.0, dz=0.0, which="top"):
    o = bpy.data.objects[name]
    bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
    c = sum(bb, Vector()) / 8
    return Vector((c.x + dx, c.y + dy, max(v.z for v in bb) + dz))


CABLES = [
    (Vector((-2.7, 11.7, 7.6)), anchor("LastLight_Beacon_Mast", dz=-0.6)),
    (anchor("Plaza_LampPost_06", dz=-0.25), Vector((-3.2, 11.65, 4.1))),
    (anchor("Plaza_LampPost_03", dz=-0.25), pole_top["P1"] - Vector((0, 0, 0.3))),
    (pole_top["P1"] - Vector((0, 0, 0.3)), Vector((-30.0, 12.75, 3.55))),
    (pole_top["P1"] - Vector((0, 0, 0.3)), Vector((-23.15, 11.9, 6.9))),
    (anchor("Plaza_LampPost_01", dz=-0.25), Vector((-18.6, -8.35, 4.3))),
    (anchor("Plaza_LampPost_02", dz=-0.25), pole_top["P2"] - Vector((0, 0, 0.3))),
    (pole_top["P2"] - Vector((0, 0, 0.3)), pole_top["P4"] - Vector((0, 0, 0.3))),
    (pole_top["P4"] - Vector((0, 0, 0.3)), Vector((25.6, -1.4, 2.95))),
    (pole_top["P4"] - Vector((0, 0, 0.3)), anchor("LastLight_Beacon_Mast", dz=-0.8)),
    (pole_top["P2"] - Vector((0, 0, 0.3)), pole_top["P3"] - Vector((0, 0, 0.3))),
    (pole_top["P3"] - Vector((0, 0, 0.3)), Vector((-8.6, -15.6, 4.6))),
    (pole_top["P3"] - Vector((0, 0, 0.3)), anchor("Plaza_LampPost_05", dz=-0.25)),
    (pole_top["P5"] - Vector((0, 0, 0.3)), Vector((18.0, 22.4, 2.6))),
    (pole_top["P5"] - Vector((0, 0, 0.3)), Vector((-2.6, 20.0, 7.7))),
    (pole_top["P6"] - Vector((0, 0, 0.3)), Vector((-31.35, -8.4, 4.2))),
    (pole_top["P6"] - Vector((0, 0, 0.3)), Vector((-32.4, -20.9, 5.2))),
]
cab = []
low = 99.0
for a, b in CABLES:
    L = (b - a).length
    sag = min(0.03 * L + 0.15, 0.9)
    k = max(6, int(L / 0.8))
    pts = [a.lerp(b, i / k) - Vector((0, 0, sag * 4 * (i / k) * (1 - i / k))) for i in range(k + 1)]
    low = min(low, min(p.z for p in pts))
    for p, q in zip(pts, pts[1:]):
        cab.append(bar_between(p, q, 0.022 if L > 8 else 0.018))
    if L > 9 and rnd.random() < 0.6:                                    # a junction box hung on the run
        m = pts[len(pts) // 3]
        cab.append(box(m.x - 0.09, m.x + 0.09, m.y - 0.06, m.y + 0.06, m.z - 0.22, m.z - 0.02))
assert low > 2.45, "a cable hangs at %.2f m (head height)" % low
obj("Station_Cables_NoCol", cab, "dark_metal", WC)
# a sodium lamp on two of the poles (the darker corners keep theirs dark)
for pn in ("P1", "P6"):
    t = pole_top[pn]
    obj("Station_Pole_%s_Lamp_NoCol" % pn, [cylz(t.x + 0.35, t.y, t.z - 0.7, t.z - 0.55, 0.16, 8, 0.05)], "dark_metal", WC)
    obj("Station_Pole_%s_LampHead_NoCol" % pn, [cylz(t.x + 0.35, t.y, t.z - 0.76, t.z - 0.7, 0.1, 8)], "bulb", WC)
    light("Light_Pole_%s" % pn, WORLD, (t.x + 0.35, t.y, t.z - 0.85), 110, (1.0, 0.55, 0.2), radius=0.1)

# patched canvas awnings: over the Med Bay door, a lean-to on the foreman's shack
def awning(name, x0, x1, ywall, yfront, zwall, zfront, var, poles_at=()):
    fn = lambda u, v: Vector((x0 + (x1 - x0) * u, ywall + (yfront - ywall) * v,
                              zwall + (zfront - zwall) * v - 0.16 * math.sin(math.pi * u) * math.sin(math.pi * v)))
    cobj(name + "_Canvas_NoCol", sheet(fn, 6, 3, {(rnd.randrange(1, 5), 1)}), "canvas", var, mode="planar")
    pp = []
    for px in poles_at:
        need_clear(name, px, yfront, 0.05)
        pp.append(cyl_between((px + rnd.uniform(-0.05, 0.05), yfront, 0.0), (px, yfront, zfront - 0.02), 0.045, 6))
    if pp:
        obj(name + "_Poles", pp, "rust", WC, rusty=True)
    obj(name + "_Ropes_NoCol", [bar_between((x0, yfront, zfront), (x0 + (x1 - x0) * 0.1, yfront + (yfront - ywall) * 0.35, 0.0), 0.01),
                                 bar_between((x1, yfront, zfront), (x1 - (x1 - x0) * 0.1, yfront + (yfront - ywall) * 0.35, 0.0), 0.01)], "wood", WC)


awning("MedBay_Awning", -35.1, -31.9, 12.8, 11.55, 2.98, 2.5, 4, (-34.85, -32.15))
# a lean-to along the foreman's shack's west wall, crates kept dry under it
fn = lambda u, v: Vector((18.0 - 1.5 * v, 22.2 + 2.4 * u, 2.45 - 0.55 * v - 0.12 * math.sin(math.pi * u) * math.sin(math.pi * v)))
cobj("ForemanOffice_LeanTo_Canvas_NoCol", sheet(fn, 5, 3), "canvas", 2, mode="planar")
need_clear("ForemanOffice_LeanTo", 16.6, 23.4, 0.3)
obj("ForemanOffice_LeanTo_Poles", [cyl_between((16.52, y, 0.0), (16.52, y, 1.9), 0.04, 6) for y in (22.25, 24.55)], "wood_dark", WC)
for k, (x, y) in enumerate([(17.1, 22.8), (17.15, 23.55)]):
    crate("ForemanOffice_LeanTo_Crate_%02d" % (k + 1), WC, x, y, 0.0, (0.6, 0.6, 0.55), rnd.choice(["olive", "rust"]), rnd.uniform(-0.3, 0.3))


# crates, barrels and junk under the walkway and in the corners
def junk_pile(name, cx, cy, r):
    need_clear(name, cx, cy, r * 0.6)
    tones = {"rust": [], "dark_metal": [], "wood": [], "olive": [], "ash_grey_dark": []}
    for _ in range(int(14 * r)):
        a = rnd.uniform(0, 2 * math.pi); d = rnd.uniform(0, r) ** 0.8
        x, y = cx + math.cos(a) * d, cy + math.sin(a) * d
        hgt = (1 - d / r) * 0.8 * r
        kind = rnd.random()
        if kind < 0.35:                                                    # a plate
            s = rnd.uniform(0.3, 0.8)
            p = xform(box(-s, s, -s * 0.6, s * 0.6, -0.01, 0.01), Matrix.Translation((x, y, hgt * rnd.random() + 0.05)) @ Matrix.Rotation(rnd.uniform(0, 6), 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.9, 0.9), 4, "X"))
            tones[rnd.choice(["rust", "dark_metal", "ash_grey_dark"])].append(p)
        elif kind < 0.55:                                                  # a pipe
            L = rnd.uniform(0.6, 1.6); aa = rnd.uniform(0, 6)
            p0 = Vector((x, y, rnd.uniform(0.05, hgt + 0.1)))
            tones["rust"].append(cyl_between(p0, p0 + Vector((math.cos(aa) * L, math.sin(aa) * L, rnd.uniform(-0.2, 0.4))), rnd.uniform(0.03, 0.08), 6))
        elif kind < 0.7:                                                   # a tyre
            tones["dark_metal"].append(xform(ring(0, 0, -0.1, 0.1, 0.18, 0.36, 10), Matrix.Translation((x, y, 0.1 + hgt * rnd.random())) @ Matrix.Rotation(rnd.uniform(-1.2, 1.2), 4, "X")))
        elif kind < 0.85:                                                  # a broken crate
            s = rnd.uniform(0.25, 0.4)
            tones[rnd.choice(["wood", "olive"])].append(xform(box(-s, s, -s, s, 0, s * 1.4), Matrix.Translation((x, y, 0.0)) @ Matrix.Rotation(rnd.uniform(0, 6), 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.3, 0.3), 4, "X")))
        else:                                                              # a beam
            L = rnd.uniform(0.8, 1.8); aa = rnd.uniform(0, 6)
            tones["dark_metal"].append(xform(box(-L / 2, L / 2, -0.06, 0.06, -0.06, 0.06), Matrix.Translation((x, y, 0.1 + hgt * rnd.random())) @ Matrix.Rotation(aa, 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.4, 0.4), 4, "Y")))
    for tone, parts in tones.items():
        if parts:
            obj("%s_%s_NoCol" % (name, tone), parts, tone, WC, rusty=True)
    obj(name + "_InvisibleCol", [cylz(cx, cy, 0.0, 0.75 * r, r * 0.8, 8)], "rust", WC)


for k, (x, y, r) in enumerate([(-38.4, -27.6, 1.3), (27.9, -26.4, 1.1), (29.2, 17.0, 1.0), (-38.8, 23.0, 1.1), (-12.5, -28.4, 1.2), (12.3, 26.8, 0.9)]):
    junk_pile("Station_Junk_%02d" % (k + 1), x, y, r)
for k, (x, y, yaw) in enumerate([(-6.5, -28.6, 0.1), (-5.6, -28.5, -0.2), (29.4, 3.0, 0.3), (29.3, 3.9, 0.0), (-38.7, -5.0, 0.2), (-38.6, -4.1, -0.1), (-15.2, 26.6, 0.0), (-14.3, 26.7, 0.25)]):
    need_clear("Station_Crate", x, y, 0.4)
    crate("Station_Crate_%02d" % (k + 1), WC, x, y, 0.0, (0.75, 0.75, 0.7), rnd.choice(["olive", "rust", "wood"]), yaw)
    if k % 2 == 0:
        crate("Station_Crate_%02d_Top" % (k + 1), WC, x + 0.05, y - 0.05, 0.7, (0.55, 0.55, 0.45), rnd.choice(["olive", "ash_grey_dark"]), yaw + 0.3)
for k, (cx, cy) in enumerate([(-7.6, -28.6), (29.5, 5.2), (-38.7, -3.0), (-13.1, 26.6), (8.3, -28.6)]):
    need_clear("Station_Barrels", cx, cy, 0.6)
    barrel("Station_Barrels_%02d" % (k + 1), WC, [(cx, cy), (cx + 0.62, cy + rnd.uniform(-0.1, 0.1)), (cx + 0.3, cy + 0.55 * (1 if cy < 0 else -1))],
           rnd.choice(["rust", "olive", "dark_metal"]))


# laundry lines: two posts, a line, clothes (shirts, trousers, rags)
def laundry(name, a, b, z=2.05):
    a, b = Vector((a[0], a[1], 0.0)), Vector((b[0], b[1], 0.0))
    need_clear(name, a.x, a.y, 0.1); need_clear(name, b.x, b.y, 0.1)
    obj(name + "_Posts", [cyl_between((a.x, a.y, 0.0), (a.x, a.y, z + 0.15), 0.04, 6), cyl_between((b.x, b.y, 0.0), (b.x, b.y, z + 0.15), 0.04, 6)], "wood_dark", WC)
    L = (b - a).length
    pts = [a.lerp(b, i / 8) + Vector((0, 0, z - 0.2 * 4 * (i / 8) * (1 - i / 8))) for i in range(9)]
    obj(name + "_Line_NoCol", [bar_between(p, q, 0.01) for p, q in zip(pts, pts[1:])], "wood", WC)
    d = (b - a).normalized(); nrm = Vector((-d.y, d.x, 0))
    cl = {v: [] for v in range(8)}
    s = 0.35
    while s < L - 0.5:
        w = rnd.uniform(0.35, 0.6)
        p = a.lerp(b, (s + w / 2) / L)
        zt = z - 0.2 * 4 * ((s + w / 2) / L) * (1 - (s + w / 2) / L) - 0.01
        kind = rnd.random()
        if kind < 0.4:
            shape = [(-w / 2, 0), (w / 2, 0), (w / 2 + 0.12, -0.18), (w / 2, -0.15), (w / 2 - 0.02, -0.62), (-w / 2 + 0.02, -0.62), (-w / 2, -0.15), (-w / 2 - 0.12, -0.18)]
        elif kind < 0.7:
            shape = [(-w / 2, 0), (w / 2, 0), (w / 2, -0.75), (0.05, -0.75), (0.0, -0.3), (-0.05, -0.75), (-w / 2, -0.75)]
        else:
            shape = [(-w / 2, 0), (w / 2, 0), (w / 2 - 0.03, -0.45), (-w / 2 + 0.04, -0.5)]
        M = frame_at(Vector((p.x, p.y, zt)), nrm) @ Matrix.Rotation(rnd.uniform(-0.06, 0.06), 4, "Z")
        v, fc = poly(shape)
        cl[rnd.randrange(8)].append(xform((v + [(x, y, -0.004) for x, y, _ in v], fc + [tuple(reversed([i + len(v) for i in fc[0]]))]), M @ Matrix.Rotation(rnd.uniform(-0.15, 0.15), 4, "X")))
        s += w + rnd.uniform(0.08, 0.3)
    for v, parts in cl.items():
        cobj("%s_Clothes_%d_NoCol" % (name, v), parts, "canvas", v)


laundry("Station_Laundry_01", (-37.4, -12.2), (-31.6, -13.4))
laundry("Station_Laundry_02", (-37.0, 20.9), (-37.0, 25.6))

# graffiti, and the old Kessler signs half painted over
def on_wall(p, n, depsgraph):
    """The wall surface at p (or a little along it, past a door or a window)."""
    n = Vector(n)
    t = Z.cross(n).normalized()
    for du in (0.0, 0.6, -0.6, 1.2, -1.2):
        h = hit(Vector(p) + t * du + n * 0.8, -n, 1.4, depsgraph)
        if h and h[1].dot(n) > 0.9 and h[2].name.endswith(("Walls", "Body")) or (h and h[1].dot(n) > 0.9 and h[2].name.startswith(("PerimeterWall_Seg", "Container_"))):
            return h[0]
    raise AssertionError("no wall at %s" % (p,))


dgs = dg()
GRAFFITI = [("KESSLER LEFT US", (-2.0, -29.7, 1.55), (0, 1, 0), 0.30, 0), ("12 YEARS", (-10.6, -15.8, 1.35), (0, 1, 0), 0.34, 1),
            ("NO WATER\nNO WORK", (-27.4, 4.18, 1.6), (0, 1, 0), 0.24, 2), ("ASHFALL HOLDS", (-39.7, -12.0, 1.6), (1, 0, 0), 0.30, 3),
            ("RATS OUT", (30.7, 10.0, 1.5), (-1, 0, 0), 0.34, 7), ("IIII IIII IIII II", (26.3, -2.9, 1.45), (0, -1, 0), 0.14, 1),
            ("WE'RE STILL HERE", (21.0, 27.7, 1.5), (0, -1, 0), 0.26, 4)]
drips = {}
for k, (body, p, n, size, var) in enumerate(GRAFFITI):
    loc = on_wall(p, n, dgs) + Vector(n) * 0.014
    ob = text_obj("Station_Graffiti_%02d_NoCol" % (k + 1), body, size, "spray", WC, loc, n, extrude=0.002)
    ob["atlas_variant"] = var; ob["atlas_mode"] = "point"
    M = frame_at(loc, n)
    lines = body.count("\n") + 1
    for _ in range(rnd.randint(4, 8)):
        u = rnd.uniform(-len(body.split("\n")[0]) * size * 0.3, len(body.split("\n")[0]) * size * 0.3)
        L = rnd.uniform(0.04, 0.28)
        drips.setdefault(var, []).append(at(M, poly(streak_pts(0.012, 0.006, L)), du=u, dv=-size * 0.45 * lines))
for var, parts in drips.items():
    cobj("Station_Graffiti_Drips_%d_NoCol" % var, parts, "spray", var, mode="point")

CHEV = [(0.0, 0.0), (0.35, 0.0), (0.7, 0.45), (1.05, 0.0), (1.4, 0.0), (0.88, 0.7), (0.52, 0.7)]
for k, (p, n, over_var) in enumerate([((-9.0, 27.7, 1.9), (0, -1, 0), 0), ((-26.0, -8.18, 2.1), (0, -1, 0), 5), ((30.7, -21.0, 1.9), (-1, 0, 0), 1)]):
    loc = on_wall(p, n, dgs)
    M = frame_at(loc + Vector(n) * 0.02, n)
    nm = "Station_KesslerSign_%02d" % (k + 1)
    obj(nm + "_NoCol", [at(M, box(-1.2, 1.2, -0.5, 0.5, -0.02, 0.0))], "sign_paint", WC)
    obj(nm + "_Chevron_NoCol", [xform(prism(CHEV, 0.0, 0.004), M @ Matrix.Translation((-1.05, -0.28, 0.001)) @ Matrix.Scale(0.62, 4))], "hazard", WC)
    obj(nm + "_Stripe_NoCol", [at(M, box(-1.2, 1.2, -0.46, -0.38, 0.0, 0.003))], "hazard", WC)
    text_obj(nm + "_Text_NoCol", "KESSLER DEEPWORKS\nPROPERTY - KEEP OUT", 0.13, "dark_metal", WC, M @ Vector((0.25, 0.05, 0.004)), n, extrude=0.002)
    # painted over from the right, the brush running out on the left: the chevron and half the name still show
    edge = [(rnd.uniform(-0.35, -0.05) + 0.08 * math.sin(i * 1.7), -0.62 + 1.24 * i / 8) for i in range(9)]
    pts = [(1.32, -0.62), (1.32, 0.62)] + list(reversed(edge))
    cobj(nm + "_PaintOver_NoCol", [at(M, poly(pts), dd=0.008)], "paintover", over_var)
    if k == 1:
        ob = text_obj(nm + "_Graffiti_NoCol", "ASHFALL", 0.3, "spray", WC, M @ Vector((0.6, 0.0, 0.012)), n, extrude=0.002)
        ob["atlas_variant"] = 0; ob["atlas_mode"] = "point"
# the old stencil on the container: half painted out too
c1 = bpy.data.objects["Container_01"]
mw = c1.matrix_world
cn = (mw.to_3x3() @ Vector((0, 1, 0))).normalized()
loc = on_wall(mw @ Vector((0.3, 1.21, 0.22)), cn, dgs)
cobj("Container_01_KesslerStencil_PaintOver_NoCol", [at(frame_at(loc + cn * 0.01, cn), poly([(-0.2, -0.32), (0.95, -0.3), (0.98, 0.3), (-0.1, 0.33), (-0.28, 0.1), (-0.15, -0.05)]))], "paintover", 3)


# ======================================================================= (5) the shuttle
dgs = dg()
sh = {}
north_n = Vector((0, 1, 0))
def hull_hit(x, z, side=1):
    n = Vector((0, side, 0))
    h = hit(Vector((x, -13.5 + side * 3.0, z)), -n, 4.0, dgs)
    if h and h[2].name.startswith("Shuttle_"):
        return h
    return None


# scorch behind and round the engines
sc_parts = []
for x, z, r in [(14.3, 2.3, 0.6), (15.0, 2.0, 0.4), (13.6, 2.8, 0.5)]:
    for side in (1, -1):
        h = hull_hit(x, z, side)
        if h:
            sc_parts.append(at(frame_at(h[0] + h[1] * 0.01, h[1]), poly(blob_pts(r, r * 0.6, 12, 0.35))))
cobj("Shuttle_Scorch_NoCol", sc_parts, "decal", 1)
# a mismatched replacement panel on the north flank, welded on
h = hull_hit(18.2, 2.1, 1)
assert h, "no shuttle hull for the panel"
M = frame_at(h[0], h[1])
cobj("Shuttle_ReplacementPanel", [at(M, box(-0.9, 0.9, -0.35, 0.35, -0.01, 0.025))], "patch", 2)
obj("Shuttle_ReplacementPanel_Welds_NoCol", [at(M, bar_between(a + (0.025,), b + (0.025,), 0.025)) for a, b in
                                             (((-0.9, -0.35), (0.9, -0.35)), ((0.9, -0.35), (0.9, 0.35)), ((0.9, 0.35), (-0.9, 0.35)), ((-0.9, 0.35), (-0.9, -0.35)))], "dark_metal", WC)
# worn paint: chips to primer and bare metal along the flanks
chips = []
for _ in range(22):
    side = rnd.choice([1, -1])
    h = hull_hit(rnd.uniform(14.5, 21.6), rnd.uniform(1.6, 3.0), side)
    if h:
        chips.append(at(frame_at(h[0] + h[1] * 0.006, h[1]), poly(blob_pts(rnd.uniform(0.05, 0.22), rnd.uniform(0.04, 0.12), 8, 0.4))))
cobj("Shuttle_PaintChips_NoCol", chips, "decal", 4)
runs = []
for _ in range(10):
    side = rnd.choice([1, -1])
    x = rnd.uniform(15, 21.5)
    h = hull_hit(x, 2.9, side)
    if h:
        runs.append(at(frame_at(h[0] + h[1] * 0.005, h[1]), poly(streak_pts(0.08, 0.02, rnd.uniform(0.3, 0.8)))))
cobj("Shuttle_GrimeRuns_NoCol", runs, "decal", 3)
# oil and fuel stains on the pad under it
pad_top = hit((17.0, -13.5, 2.0), (0, 0, -1), 3.0, dgs)
under = []
for x, y, rx, ry in [(16.8, -13.4, 1.4, 0.8), (14.2, -13.6, 0.6, 0.45), (19.9, -13.1, 0.5, 0.35), (13.2, -12.3, 0.35, 0.3), (21.6, -14.0, 0.4, 0.25)]:
    hh = hit((x, y, 1.0), (0, 0, -1), 1.5, dgs)
    if hh and not hh[2].name.startswith("Shuttle_"):
        under.append(at(frame_at(hh[0] + Vector((0, 0, 0.008)), Z), poly(blob_pts(rx, ry, 13, 0.3))))
cobj("LandingPad_OilStains_NoCol", under, "decal", 0)
# a tarp lashed over the north engine nacelle (ragged hem, ropes to the legs)
eng = bpy.data.objects["Shuttle_Engines"]
bb = [eng.matrix_world @ Vector(c) for c in eng.bound_box]
ex0, ex1 = min(v.x for v in bb), max(v.x for v in bb)
ey0, ey1 = min(v.y for v in bb), max(v.y for v in bb)
ez0, ez1 = min(v.z for v in bb), max(v.z for v in bb)
nv_ = [eng.matrix_world @ v.co for v in eng.data.vertices if (eng.matrix_world @ v.co).y > (ey0 + ey1) / 2]
ncy = (min(v.y for v in nv_) + max(v.y for v in nv_)) / 2               # the north nacelle's axis
ncz = (min(v.z for v in nv_) + max(v.z for v in nv_)) / 2
R = (max(v.z for v in nv_) - min(v.z for v in nv_)) / 2 + 0.07


def tarp_pt(u, v):
    a = -0.15 * math.pi + 1.3 * math.pi * v                          # round over the top, hanging down both sides
    x = ex0 - 0.25 + (ex1 - ex0 + 0.45) * u
    rr_ = R * (1 + 0.06 * math.sin(u * 13 + v * 5))
    y = ncy + math.cos(a) * rr_
    z = ncz + math.sin(a) * rr_
    if v < 0.12 or v > 0.88:
        z -= 0.25 * abs(math.sin(u * 9))                              # the ragged hem
    return Vector((x, y, z))


cobj("Shuttle_EngineTarp_NoCol", sheet(lambda u, v: tarp_pt(u, 1 - v), 8, 8), "canvas", 0, mode="planar")
legs = bpy.data.objects["Shuttle_LandingLegs"]
lb = [legs.matrix_world @ Vector(c) for c in legs.bound_box]
obj("Shuttle_EngineTarp_Ropes_NoCol", [bar_between(tarp_pt(u, 0.02), Vector((min(v.x for v in lb) + 0.1, max(v.y for v in lb) - 0.05, 0.3)), 0.012) for u in (0.2, 0.8)]
    + [bar_between(tarp_pt(u, 0.98), Vector((min(v.x for v in lb) + 0.1, min(v.y for v in lb) + 0.05, 0.3)), 0.012) for u in (0.3,)], "wood", WC)


# ======================================================================= sand drifts in the perimeter's inside corners and round the steps
def corner_mound(cx, cy, sx, sy, hgt):
    """A quarter-dome drift in a corner: (cx, cy) the corner, (sx, sy) its reach (signs point into the yard)."""
    fn = lambda u, v: Vector((cx + sx * u, cy + sy * v, 0.002 + hgt * max(0.0, 1 - (u * u + v * v)) ** 0.7))
    pts = sheet(fn, 6, 6, double=False)
    if sx * sy < 0:                                               # keep the faces up
        pts = [(v, [tuple(reversed(f)) for f in fc]) for v, fc in pts]
    return pts


mounds = []
for cx, cy, sx, sy in [(-39.6, -29.6, 2.6, 2.2), (30.6, -29.6, -2.4, 2.4), (30.6, 27.6, -2.6, -2.0), (-39.6, 27.6, 2.2, -2.6)]:
    mounds += corner_mound(cx, cy, sx, sy, 0.55)
for cx, cy, sx, sy in [(-5.68, -2.68, 1.0, -0.6), (-0.32, 2.68, -1.2, 0.7), (-23.2, 11.8, -0.9, -1.0), (-2.8, 24.2, 1.0, 0.9)]:
    mounds += corner_mound(cx, cy, sx, sy, 0.22)
cobj("Station_SandMounds_NoCol", mounds, "paintover", 7)
cobj("Station_SandDrifts_NoCol", acc_drift, "paintover", 7)

# the accumulated wall decals
cobj("Station_RustRuns_NoCol", acc["rust"], "decal", 2)
cobj("Station_GrimeRuns_NoCol", acc["grime"], "decal", 3)
cobj("Station_Scorch_NoCol", acc["scorch"], "decal", 1)
cobj("Station_PeelPrimer_NoCol", acc["peel"], "decal", 4)
cobj("Station_PeelPlaster_NoCol", acc["bare"], "decal", 5)
obj("Station_Bolts_NoCol", acc["bolts"], "dark_metal", WC)
obj("Station_PatchWelds_NoCol", acc["welds"], "dark_metal", WC)
for v, parts in acc_patch.items():
    cobj("Station_Patches_%d_NoCol" % v, parts, "patch", v)
for tone, parts in acc_dents.items():
    obj("Station_Dents_%s_NoCol" % tone, parts, tone, WC, rusty=tone == "rust")


# ======================================================================= (4) lighting: sodium amber outside, warmer inside, dead lamps
SODIUM = (1.0, 0.56, 0.22)
DEAD = {"Light_Plaza_Lamp_05": "Plaza_LampPost_05_Lamp", "Light_LandingPad_LightHead_3": "LandingPad_LightHead_3",
        "Light_PerimeterWall_Light_009": "PerimeterWall_Light_009", "Light_PerimeterWall_Light_039": "PerimeterWall_Light_039"}
for ln, mesh in DEAD.items():
    remove(ln)
    retone(mesh, "glass_dark")
for o in bpy.data.objects:
    if o.type != "LIGHT" or o.name.startswith(("Light_Sun_", "Light_Market_", "Light_Pole_")):
        continue
    n = o.name
    if n.startswith("Light_Plaza_Lamp_"):
        o.data.color = SODIUM; o.data.energy = 135
    elif n.startswith("Light_LandingPad_LightHead_"):
        o.data.color = (1.0, 0.62, 0.3); o.data.energy = 140
    elif n.startswith("Light_DrillHall_Yard_Flood"):
        o.data.color = (1.0, 0.68, 0.38); o.data.energy = 210
    elif n.startswith("Light_PerimeterWall_Light_"):
        o.data.color = (1.0, 0.58, 0.26); o.data.energy = 110
    elif "_Interior_" in n and o.data.color[2] > 0.75 and o.data.color[0] > 0.95:
        o.data.color = (1.0, 0.85, 0.66)
retone("Shuttle_Exhaust_NoCol", "dark_metal")                      # cold engines on the pad
for n in ("LandingPad_LightHead_1", "LandingPad_LightHead_2", "LandingPad_LightHead_4", "DrillHall_Yard_FloodPole_01_LightHead", "DrillHall_Yard_FloodPole_02_LightHead"):
    retone(n, "bulb")

# ======================================================================= map, record, done
bpy.context.view_layer.update()
nc = nm = 0
for name in NEW:
    ob = bpy.data.objects.get(name)
    if ob and ob.type == "MESH" and "atlas_tone" in ob:
        if "atlas_variant" in ob:
            map_custom(ob); nc += 1
        else:
            map_object(ob); nm += 1
sc["station_weathered"] = True
print("station_weathering: %d custom-mapped, %d atlas-mapped objects, %d in %s" % (nc, nm, len(bpy.data.collections[WC].objects), WC))
