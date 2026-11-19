## Outpost-42 stage 1b: the four inner districts as city streets (exec'd by tools/blender/outpost42_city_build.py, after
## its helpers). Every quadrant has the same street plan, so the walk flow and the gates stay as they were:
##   arc streets at r 120 (12 m), r 183 (14 m: it joins the two spoke gates -- each district's main street) and r 245
##   (12 m); radial streets at the quadrant's middle (14 m: the ring gate to the Concourse) and 22 degrees either side
##   (10 m); 4 m sidewalks along the spokes' arcades.
## Between them: blocks of lots. A lot holds one building (a deep one two, back to back over a service alley); some lots
## stay alleys; a district's special cells are plazas holding its landmarks. Buildings are cheap: a box, lit window
## facades (our texture: one quad a side), a ground floor (a shop with a lit interior, an open shop with a real room,
## a lobby, a hall), awnings, balconies, trim strips, roof clutter, holo-billboards with content.

ARCS = [(120.0, 12.0), (183.0, 14.0), (245.0, 12.0)]
BUILDINGS = []          # (district prefix, centre, w, d, h, facing degrees, ground) -- the neon pass dresses them
PLAZAS = []             # (r0, r1, t0, t1) cells with their own floor -- the pack floor tiles skip them
## Stage 1d: the pack building modules a share of the lots get (stacked pods), by kind
PACK_SETS = {"hab": ["Bld_Pod_Hab_Large_01", "Bld_Pod_Hab_Large_02", "Bld_Pod_Hab_Small_03", "Bld_Pod_Hab_Large_02"],
             "hub": ["Bld_Pod_Hub_01", "Bld_Pod_Hub_02", "Bld_Pod_Hub_03", "Bld_Pod_Research_04"],
             "research": ["Bld_Pod_Research_02", "Bld_Pod_Research_08", "Bld_Pod_Research_04"]}
LAMPS = [("Bld_Light_01", 2.0), ("Bld_Light_02", 2.0), ("Bld_Light_06", 2.2), ("Bld_Light_13", 1.4), ("Bld_Light_01", 2.0)]
BANDS = [(80.0, 114.0), (126.0, 176.0), (190.0, 238.0), (251.0, 284.0)]
RADIALS = [(-22.0, 10.0), (0.0, 14.0), (22.0, 10.0)]          # (degrees from the quadrant's middle, width)
SIDEWALK = FAC + 4.0


def quad_cells(a_from, a_to):
    """{(band, cell): (r0, r1, t0, t1)} -- t in degrees; cells 0..3 from a_from to a_to."""
    mid = (a_from + a_to) / 2
    out = {}
    for bi, (r0, r1) in enumerate(BANDS):
        rm = (r0 + r1) / 2
        edges = [a_from + math.degrees(math.asin(SIDEWALK / rm))]
        for off, w in RADIALS:
            h = math.degrees(w / 2 / rm)
            edges += [mid + off - h, mid + off + h]
        edges.append(a_to - math.degrees(math.asin(SIDEWALK / rm)))
        for ci in range(4):
            out[(bi, ci)] = (r0, r1, edges[ci * 2], edges[ci * 2 + 1])
    return out


def cell_center(c):
    r0, r1, t0, t1 = c
    return polar((r0 + r1) / 2, (t0 + t1) / 2)


class Block:
    """One district's builders: shells, lit facades, glass, trims, screens -- one object each."""

    def __init__(self, district, prefix):
        K = D[district]
        self.K = K
        self.A, self.L, self.M, self.X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
        self.shell = Part(prefix + "_Buildings")
        self.lit = Part(prefix + "_Facades")
        self.glass = Part(prefix + "_Glass")
        self.scr = Part(prefix + "_Screens")
        self.street = Part(prefix + "_Streets")
        self.roof = Part(prefix + "_Roofs")
        self.prefix = prefix
        self.n = 0
        self.npack = 0
        self.lights = 0

    def finish(self):
        self.shell.finish(self.A)
        self.lit.finish(self.A, nocol=True)
        self.glass.finish(self.A, glass=True)
        self.scr.finish(self.X, nocol=True)
        self.street.finish(self.A)
        self.roof.finish(self.A, roof=True)

    def door(self, at, facing_deg, w=2.6, h=3.2, m="HullDark"):
        """A cheap door: a frame, a dark panel, a lit strip over it (pack doors only on the landmarks)."""
        f = polar(1.0, facing_deg + 90.0)
        q = Vector(at) + f * 0.08
        y = math.radians(facing_deg)
        self.shell.box((q.x, q.y, h / 2 + 0.1), (w + 0.6, 0.25, h + 0.2), m, yaw=y)
        q2 = q + f * 0.14
        self.shell.box((q2.x, q2.y, h / 2), (w, 0.06, h), "HullMid", yaw=y)
        self.lit.box((q2.x, q2.y, h + 0.35), (w, 0.08, 0.15), rng.choice(("Strip_Cyan", "Strip_Amber")), yaw=y)

    def building(self, c, w, d, h, facing_deg, style, ground="shop", landmark=None):
        """A building: footprint w (along its front) x d, h tall, its front facing `facing_deg` (+Y turned)."""
        self.n += 1
        nm = "%s_B%03d" % (self.prefix, self.n)
        BUILDINGS.append((self.prefix, Vector((c[0], c[1], 0.0)), w, d, h, facing_deg, ground))
        y = math.radians(facing_deg)
        R = Matrix.Rotation(y, 3, "Z")
        fwd, rt = R @ Vector((0, 1, 0)), R @ Vector((1, 0, 0))
        c = Vector((c[0], c[1], 0.0))
        wall = rng.choice(style["walls"])
        GF = 4.6
        open_shop = ground == "open"
        if open_shop:
            # an open shop: the ground floor's front 6 m is a room you can walk into
            back = c - fwd * 3.0
            self.shell.box((back.x, back.y, GF / 2), (w, d - 6.0, GF), wall, yaw=y)
            self.shell.box((c.x, c.y, (GF + h) / 2), (w, d, h - GF), wall, yaw=y)
            for s in (-1, 1):
                q = c + rt * s * (w / 2 - 0.2) + fwd * (d / 2 - 3.0)
                self.shell.box((q.x, q.y, GF / 2), (0.4, 6.0, GF), wall, yaw=y)
            fl = c + fwd * (d / 2 - 3.0)
            self.shell.box((fl.x, fl.y, 0.03), (w - 0.8, 6.0, 0.06), "Wood", yaw=y)
            bw = c + fwd * (d / 2 - 6.0 + 0.06)
            self.scr.screen((bw.x, bw.y, 2.2), fwd, w - 1.0, 3.6, rng.choice(style["shops"]), m="ShopGlow")
            ct = c + fwd * (d / 2 - 4.2)
            self.shell.box((ct.x, ct.y, 0.55), (w * 0.5, 0.9, 1.1), "Wood", yaw=y)
            place("Prop_Cash_Register_01", self.X, (ct + rt * (w * 0.15)).to_tuple()[:2] + (1.1,), facing_deg + 180.0, label=nm + "_Register")
            self.lit.box((ct.x, ct.y, 1.12), (w * 0.5, 0.95, 0.05), "Strip_Amber", yaw=y)
            for s in (-1, 1):
                sh = c + rt * s * (w / 2 - 1.0) + fwd * (d / 2 - 3.0)
                self.shell.box((sh.x, sh.y, 1.4), (0.8, 4.6, 2.8), "Wood", yaw=y)
                for k in range(3):
                    for j in range(4):
                        q = sh + fwd * (-1.6 + j * 1.05) + rt * (-s * 0.45)
                        self.lit.box((q.x, q.y, 0.7 + k * 0.85), (0.15, 0.6, 0.35), rng.choice(("Strip_Amber", "Window_Warm", "Strip_Cyan", "Strip_Magenta")), yaw=y)
            if self.lights < style.get("max_lights", 30):
                lp = c + fwd * (d / 2 - 2.5)
                lamp(self.L, "Light_O42_%s_Shop_%03d" % (self.prefix, self.n), (lp.x, lp.y, 3.8), 1800, (1.0, 0.72, 0.45), radius=0.5)
                self.lights += 1
        else:
            self.shell.box((c.x, c.y, h / 2), (w, d, h), wall, yaw=y)
        # lit window facades above the ground floor, a quad a side
        fm = style["facade"] if isinstance(style["facade"], str) else rng.choice(style["facade"])
        uo = rng.randint(0, 3) * 0.25
        vo = rng.randint(0, 3) * 0.25
        for (dx, dy, n, span) in ((0, d / 2, fwd, w), (0, -d / 2, -fwd, w), (w / 2, 0, rt, d), (-w / 2, 0, -rt, d)):
            ctr = c + rt * dx + fwd * dy + n * 0.04
            t = Vector((-n.y, n.x, 0))
            self.lit.facade(ctr - t * (span / 2 - 0.3), ctr + t * (span / 2 - 0.3), GF + 0.6, h - 0.8, n, m=fm, uoff=uo, voff=vo)
        # the ground floor's front
        front = c + fwd * (d / 2 + 0.05)
        if ground == "shop":
            self.scr.screen((front.x, front.y, 2.0), fwd, w - 3.0, 3.0, rng.choice(style["shops"]), m="ShopGlow")
            self.glass.box((front + fwd * 0.08).to_tuple()[:2] + (2.0,), (w - 2.6, 0.06, 3.4), "Glass", yaw=y)
            self.door(front + rt * (w / 2 - 1.6), facing_deg, w=1.8, h=2.8)
            if self.lights < style.get("max_lights", 30) and rng.random() < 0.35:
                lp = front + fwd * 2.0
                lamp(self.L, "Light_O42_%s_Spill_%03d" % (self.prefix, self.n), (lp.x, lp.y, 3.4), 1200, (1.0, 0.72, 0.45), radius=0.6)
                self.lights += 1
        elif ground == "lobby":
            self.door(front, facing_deg, w=3.2, h=3.4)
            self.scr.screen((front + rt * (w / 4 + 1.0)).to_tuple()[:2] + (2.2,), fwd, 2.4, 1.35, rng.choice(style["ads"]))
        elif ground == "hall":
            self.door(front, facing_deg, w=4.4, h=4.2, m="Bronze")
            for s in (-1, 1):
                for k in (1, 2):
                    q = front + rt * s * (w / 2 * k / 3) + fwd * 1.6
                    self.shell.cyl((q.x, q.y, 0.0), 0.5, 0.45, GF + 2.0, rng.choice(style.get("columns", ("White",))), seg=8)
            self.shell.box((front + fwd * 1.6).to_tuple()[:2] + (GF + 2.3,), (w, 3.6, 0.6), style.get("trim", "Gold"), yaw=y)
        # an awning, a trim strip round the ground floor, a cornice
        if ground in ("shop", "open"):
            aw = front + fwd * 1.4
            self.shell.box((aw.x, aw.y, GF - 0.1), (w - 1.2, 2.8, 0.15), rng.choice(style["awnings"]), yaw=y)
        self.lit.box((c.x, c.y, GF + 0.25), (w + 0.1, d + 0.1, 0.18), rng.choice(style["strips"]), yaw=y)
        self.roof.box((c.x, c.y, h + 0.3), (w + 0.5, d + 0.5, 0.6), style.get("trim", "HullDark"), yaw=y)
        # balconies (apartments)
        if style.get("balconies") and h > 10:
            z = GF + 3.6
            while z < h - 2.0:
                for s in (-1, 1):
                    q = c + fwd * (d / 2 + 0.7) + rt * s * (w / 4)
                    self.shell.box((q.x, q.y, z), (w * 0.38, 1.4, 0.22), "HullMid", yaw=y)
                    q2 = q + fwd * 0.68
                    self.shell.box((q2.x, q2.y, z + 0.55), (w * 0.38, 0.06, 0.9), "Rail", yaw=y)
                z += 3.6 * rng.choice((1, 2))
        # banners down the front (academy, civic)
        if style.get("banners") and rng.random() < 0.6:
            for s in (-1, 1):
                q = c + fwd * (d / 2 + 0.12) + rt * s * (w / 2 - 1.4)
                self.shell.box((q.x, q.y, h * 0.62), (1.6, 0.05, h * 0.55), rng.choice(style["banners"]), yaw=y)
        # roof clutter: greebles, a tank, an antenna, sometimes a billboard with content
        r = rng.random()
        rc = c + rt * rng.uniform(-w / 4, w / 4) - fwd * rng.uniform(0, d / 4)
        if r < 0.3:
            place("Bld_Pod_Silo_0%d" % rng.choice((1, 3, 4)), self.X, (rc.x, rc.y, h + 0.6), facing_deg, scale=0.7, label=nm + "_RoofTank")
        elif r < 0.55:
            place("Bld_Greeble_%02d" % rng.randint(1, 28), self.X, (rc.x, rc.y, h + 0.6), facing_deg, scale=2.2, label=nm + "_RoofGreeble")
        elif r < 0.7:
            self.roof.beam((rc.x, rc.y, h + 0.6), (rc.x, rc.y, h + 6.0), 0.18, "HullDark")
            self.lit.box((rc.x, rc.y, h + 6.1), (0.3, 0.3, 0.3), "Light_Red")
        if rng.random() < style.get("billboards", 0.2) and h < 22:
            q = c + fwd * (d / 4)
            ob = place("Prop_Billboard_0%d" % rng.randint(1, 6), self.X, (q.x, q.y, h + 0.6), facing_deg + 180.0, scale=1.3, label=nm + "_RoofBillboard")
            screen_on(self.scr, ob, rng.choice(style["ads"]))
        if rng.random() < style.get("holo", 0.2):
            s = rng.choice((-1, 1))
            q = c + fwd * (d / 2 + 0.3) + rt * s * (w / 2 - 1.2)
            ob = place("Bld_Billboard_0%d" % rng.choice((7, 8)), self.X, (q.x, q.y, GF + 2.4), facing_deg + 180.0, scale=1.8, label=nm + "_Holo")
            screen_on(self.scr, ob, rng.choice(style["ads"]))
        return c + fwd * (d / 2 + 2.5)

    def lot_row(self, cell, style, faces="inner", landmark_ok=True, heights=(10.0, 24.0)):
        """Buildings along a cell's arc, facing its inner street (or outer, or both back to back)."""
        r0, r1, t0, t1 = cell
        rm = (r0 + r1) / 2
        L = math.radians(t1 - t0) * rm
        D = r1 - r0
        lots = []
        s = 0.0
        while s < L - 8.0:
            w = min(rng.uniform(14.0, 22.0), L - s)
            if L - s - w < 8.0:
                w = L - s
            lots.append((s, w))
            s += w + (4.0 if rng.random() < 0.4 else 0.0)              # an alley now and then
        spots = []
        for s, w in lots:
            tm = t0 + math.degrees((s + w / 2) / rm)
            ww = max(6.0, w - 1.0)
            if D > 34 and faces == "both":
                dd = (D - 4.0) / 2
                for rr, fac in ((r0 + dd / 2, 180.0), (r1 - dd / 2, 0.0)):
                    ctr = polar(rr, tm)
                    face = tm - 90.0 + fac
                    spots.append((ctr, ww, dd - 0.5, face))
            else:
                rr = (r0 + r1) / 2
                face = tm - 90.0 + (180.0 if faces == "inner" else 0.0)
                spots.append((polar(rr, tm), ww, D - 1.0, face))
        out = []
        for ctr, ww, dd, face in spots:
            h = rng.uniform(*heights)
            if style.get("pack") and self.npack < style.get("pack_max", 0) and rng.random() < style["pack"][-1]:
                self.pack_building(ctr, ww, dd, h, face, style["pack"][0])
                continue
            g = rng.choices(("shop", "open", "lobby"), weights=style.get("ground_w", (5, 1, 2)))[0]
            out.append(self.building(ctr, ww, dd, h, face, style, ground=g))
            # an alley's mouth: crates, a pipe
            if rng.random() < 0.12:
                q = ctr + polar(ww / 2 + 1.8, face)
                place("Prop_Crate_%02d" % rng.randint(1, 15), self.X, (q.x, q.y, 0.0), rng.uniform(0, 90), label="%s_AlleyCrate_%03d" % (self.prefix, self.n))
        return out

    def pack_building(self, c, w, d, h, face, kind):
        """A lot built from the pack's modules: a pod stacked up to three high (alternate levels turned round),
        scaled to the lot; recorded so the neon pass dresses it."""
        kind = rng.choice(kind) if isinstance(kind, (list, tuple)) else kind
        nm = rng.choice(PACK_SETS[kind])
        sz = size_of(nm)
        if (sz.x >= sz.y) == (w >= d):
            mw, md, yaw = sz.x, sz.y, face
        else:
            mw, md, yaw = sz.y, sz.x, face + 90.0
        s = max(0.75, min(1.4, min(w / mw, d / md) * 0.95))
        n = 1 if kind == "research" else max(1, min(2, round(h / (sz.z * s))))
        for k in range(n):
            mk = nm if k == 0 or kind != "hub" else rng.choice(PACK_SETS["hub"])
            place(mk, self.X, (c.x, c.y, k * sz.z * s), yaw + (180.0 if k % 2 else 0.0), scale=s,
                  label="%s_Pod_%03d_%d" % (self.prefix, self.npack, k), nocol=False)
        top = None
        if kind == "research" and rng.random() < 0.6:                    # (a hub on the research pod's roof)
            top = rng.choice(PACK_SETS["hub"])
            place(top, self.X, (c.x, c.y, sz.z * s), face, scale=0.9, label="%s_Pod_%03d_top" % (self.prefix, self.npack), nocol=False)
        hh = n * sz.z * s + (size_of(top).z * 0.9 if top else 0.0)
        BUILDINGS.append((self.prefix, Vector((c.x, c.y, 0.0)), mw * s, md * s, hh, face, "pack"))
        self.npack += 1

    def street_dressing(self, a_from, a_to, tree=None):
        """Along the main street (r 183) and the middle radial: lamp posts, benches, planters, lane markings."""
        mid = (a_from + a_to) / 2
        R0 = ARCS[1][0]
        lo = a_from + math.degrees(math.asin(SIDEWALK / R0)) + 2.0
        hi = a_to - math.degrees(math.asin(SIDEWALK / R0)) - 2.0
        a = lo
        k = 0
        while a < hi:
            if abs(a - mid) > 4.0:
                q = polar(R0 + 6.2 * (1 if k % 2 else -1), a)
                lm, ls = LAMPS[k % len(LAMPS)]
                place(lm, self.X, q.to_tuple(), a, scale=ls, label="%s_StreetLamp_%02d" % (self.prefix, k))
                if tree and k % 2 == 0:
                    t = polar(R0, a + 1.5)
                    self.street.cyl(t.to_tuple(), 1.6, 1.6, 0.6, "HullWarm", seg=8)
                    place(tree[k % len(tree)], self.X, (t.x, t.y, 0.6), rng.uniform(0, 360), scale=2.0, label="%s_StreetTree_%02d" % (self.prefix, k))
                elif k % 3 == 1:
                    b = polar(R0 - 5.0, a + 1.0)
                    place("Prop_Bench_Seat_01", self.X, b.to_tuple(), a + 90, label="%s_StreetBench_%02d" % (self.prefix, k))
                    marker(self.M, "Sit_%s_Street_%02d" % (self.prefix, k), (b.x, b.y, 0.48), a + 90)
            a += 5.5
            k += 1
        # wayfinding: the pack's tall sign posts where the middle street crosses the main street, the city map on them
        for s in (-1, 1):
            q = polar(R0 + s * 8.5, mid + 3.0)
            ob = place("Prop_Sign_02", self.X, q.to_tuple(), mid, label="%s_Wayfinding_%d" % (self.prefix, (s + 1) // 2))
            screen_on(self.scr, ob, rng.choice(("district_map", "tram_map")))
            marker(self.M, "Wayfinding_%s_%d" % (self.prefix, (s + 1) // 2), q.to_tuple(), mid)
        # the main street's centre line and kerbs (lit)
        self.street.sector((0, 0), R0 - 0.15, R0 + 0.15, math.radians(lo), math.radians(hi), 0.0, 0.03, "Strip_Amber", seg=24, inner=False, outer=False, ends=False, bottom=False)
        for rr in (R0 - 7.0, R0 + 7.0):
            self.street.sector((0, 0), rr - 0.25, rr + 0.25, math.radians(lo), math.radians(hi), 0.0, 0.2, "HullMid", seg=24)

    def skybridge(self, a, z=9.0):
        """A walkway over the main street at angle a, between the buildings either side."""
        R0 = ARCS[1][0]
        p0, p1 = polar(R0 - 7.5, a, z), polar(R0 + 7.5, a, z)
        d = (p1 - p0).normalized()
        pp = Vector((-d.y, d.x, 0))
        # (the pack's bridge set: a deck along its y, rails either side)
        yaw = math.degrees(math.atan2(d.y, d.x)) - 90.0
        mid_p = (p0 + p1) / 2
        place("Bld_Bridge_01", self.X, (mid_p.x, mid_p.y, z - 0.93), yaw, scale=(0.36, 1.6, 1.0), label="%s_Skybridge_%d" % (self.prefix, int(a)), nocol=False)
        for s in (-1, 1):
            q = mid_p + pp * s * 1.75
            place("Bld_Bridge_Rail_01", self.X, (q.x, q.y, z), yaw, scale=(0.6, 1.6, 0.6), label="%s_Skybridge_%d_Rail_%d" % (self.prefix, int(a), (s + 1) // 2))
        self.lit.box(((p0 + p1) / 2 - Vector((0, 0, 0.3))).to_tuple(), (15.0, 0.2, 0.12), "Strip_Cyan", yaw=math.atan2(d.y, d.x))


STYLE_BASE = {"shops": ["shop_armor", "shop_goods", "shop_food", "shop_tech"], "ads": [c for c in ("ad_novabrew", "ad_noodles", "ad_starlane", "ad_halo", "ad_deepcore", "ad_lumen", "ad_eventhorizon", "ad_gambit", "kessler_dig", "kessler_prosper", "kessler_loyal", "kessler_ashfall")],
              "awnings": ["Cloth_Kessler", "Cloth_Blue", "Cloth_Red"], "strips": ["Strip_Amber", "Strip_Cyan"]}


def style(**kw):
    s = dict(STYLE_BASE)
    s.update(kw)
    return s


def quadrant_streets(a_from, a_to, prefix, plazas):
    """Every lot of the quadrant outside its plazas: {(band, cell): ...} -> buildings; returns the Block."""
    return quad_cells(a_from, a_to)


def plaza_floor(b, cell, m="FloorInlay", trees=None, benches=6, name="Plaza"):
    r0, r1, t0, t1 = cell
    b.street.sector((0, 0), r0 + 1.0, r1 - 1.0, math.radians(t0 + 0.5), math.radians(t1 - 0.5), 0.0, 0.05, "HullWarm", m_top=m, seg=6)
    PLAZAS.append(cell)
    c = cell_center(cell)
    for i in range(benches):
        a = i * 360.0 / benches
        q = c + polar(min(r1 - r0, math.radians(t1 - t0) * (r0 + r1) / 2) * 0.36, a)
        place("Prop_Bench_Seat_01", b.X, (q.x, q.y, 0.05), a + 90, label="%s_%s_Bench_%d" % (b.prefix, name, i))
        marker(b.M, "Sit_%s_%s_%d" % (b.prefix, name, i), (q.x, q.y, 0.53), a + 90)
    if trees:
        for i in range(4):
            q = c + polar(min(r1 - r0, math.radians(t1 - t0) * (r0 + r1) / 2) * 0.28, i * 90 + 45)
            place("Prop_Hydroponic_Planter_01", b.X, (q.x, q.y, 0.05), i * 90, label="%s_%s_Planter_%d" % (b.prefix, name, i))
            place(trees[i % len(trees)], b.X, (q.x, q.y, 0.6), rng.uniform(0, 360), scale=1.8, label="%s_%s_Tree_%d" % (b.prefix, name, i))
    return c


def fill(b, cells, skip, st, heights, faces_by_band=("outer", "both", "both", "inner")):
    for (bi, ci), cell in sorted(cells.items()):
        if (bi, ci) in skip:
            continue
        b.lot_row(cell, st, faces=faces_by_band[bi], heights=heights)


# ====================================================================== COMMERCE RING (NE)
def commerce():
    a_from, a_to = 0.0, 90.0
    quadrant_shell(D["CommerceRing"], "Commerce", a_from, a_to, floor_m="Deck")
    b = Block("CommerceRing", "Commerce")
    cells = quad_cells(a_from, a_to)
    st = style(walls=["HullWarm", "Hull", "White"], facade="FacadeA", billboards=0.3, holo=0.45, ground_w=(4, 3, 1), max_lights=34,
               pack=(["hub", "research"], 0.3), pack_max=10)
    # the named shops: band 1 (between Market Street, r 183, and the r 120 street), facing Market Street
    named = [("Commerce_Armorer", "AEGIS OUTFITTERS", "ARMOR", "NPC_Vendor_Armor", "shop_armor", "shop_armor_menu"),
             ("Commerce_Weapons", "KESSLER ARMS EXCHANGE", "WEAPONS", "NPC_Vendor_Weapons", "shop_tech", "shop_weapons_menu"),
             ("Commerce_Provisions", "STARLIGHT PROVISIONS", "CONSUMABLES", "NPC_Vendor_Consumables", "shop_food", "shop_food_menu"),
             ("Commerce_Supplies", "GUILDSMITH SUPPLY CO.", "PROFESSION SUPPLIES", "NPC_Vendor_ProfessionSupplies", "shop_goods", "news"),
             ("Commerce_Sundries", "ORBITAL SUNDRIES", "GENERAL GOODS", "NPC_Vendor_General", "shop_goods", "ad_lumen")]
    spots = [(1, 0, 0.5), (1, 1, 0.3), (1, 1, 0.75), (1, 2, 0.4), (1, 3, 0.5)]
    for (nm, title, sub, npc, shopcell, menucell), (bi, ci, f) in zip(named, spots):
        r0, r1, t0, t1 = cells[(bi, ci)]
        tm = t0 + (t1 - t0) * f
        ctr = polar((r0 + r1) / 2, tm)
        face = tm - 90.0                                  # facing out, onto Market Street
        nst = dict(st, shops=[shopcell])
        door = b.building(ctr, 18.0, r1 - r0 - 1.0, rng.uniform(14.0, 20.0), face, nst, ground="open")
        fw = polar(1.0, face + 90.0)
        sign(b.X, nm + "_Sign", title, (ctr + fw * ((r1 - r0) / 2 + 0.4) + Vector((0, 0, 6.6))).to_tuple(), face + 180.0, size=1.0, sub=sub)
        b.scr.screen((ctr + fw * ((r1 - r0) / 2 - 5.9) + polar(5.5, face) + Vector((0, 0, 3.6))).to_tuple(), fw, 2.6, 1.46, menucell)
        sym = place("Prop_Symbol_%02d" % (3 + named.index((nm, title, sub, npc, shopcell, menucell)) * 3), b.X,
                    (ctr + fw * ((r1 - r0) / 2 + 0.1) + polar(7.4, face) + Vector((0, 0, 3.2))).to_tuple(), face + 180.0, scale=3.0, label=nm + "_Symbol")
        sym.rotation_euler.x = math.radians(90.0)                     # (the pack's plates lie flat: stood up on the wall)
        marker(b.M, npc, (ctr + fw * ((r1 - r0) / 2 - 4.6)).to_tuple(), face + 180.0)
    # the other band-1 lots around them stay open: the named shops stand in a row with gaps of their own
    for (bi, ci) in ((1, 0), (1, 1), (1, 2), (1, 3)):
        pass
    # the Bazaar (band 2, cell 1): market stalls under canopies; the Artisans' Court (band 2, cell 2)
    bz = plaza_floor(b, cells[(2, 1)], m="Deck", benches=0, name="Bazaar")
    r0, r1, t0, t1 = cells[(2, 1)]
    for i in range(9):
        a = t0 + (t1 - t0) * (0.15 + 0.7 * (i % 3) / 2)
        r = r0 + (r1 - r0) * (0.2 + 0.3 * (i // 3))
        c = polar(r, a)
        yaw = math.radians(a + 90)
        b.shell.box((c.x, c.y, 0.55), (5.0, 2.0, 1.1), "Wood", yaw=yaw)
        for sx in (-1, 1):
            q = c + polar(2.3, a + 90) * sx
            b.shell.cyl((q.x, q.y, 0), 0.1, 0.1, 3.4, "Bronze", seg=6)
        b.shell.box((c.x, c.y, 3.5), (5.6, 3.0, 0.12), rng.choice(("Cloth_Kessler", "Cloth_Blue", "Cloth_Red")), yaw=yaw)
        for k in range(5):
            q = c + polar(-2.0 + k, a + 90)
            b.lit.box((q.x, q.y, 1.25), (0.35, 0.35, 0.3), rng.choice(("Strip_Amber", "Window_Warm", "Strip_Cyan", "Strip_Magenta")))
        place("Prop_Crate_0%d" % (1 + i % 9), b.X, (c + polar(1.6, a)).to_tuple(), a, scale=0.6, label="Commerce_Stall_Crate_%d" % i)
        marker(b.M, "NPC_Vendor_Stall_%d" % (i + 1), (c + polar(-1.4, a)).to_tuple(), a)
        if i % 3 == 1:
            lamp(b.L, "Light_O42_Commerce_Bazaar_%d" % i, (c.x, c.y, 3.0), 900, AMBER, radius=0.4)
    sign_facing(b.X, "Commerce_Bazaar_Sign", "THE BAZAAR", (bz + Vector((0, 0, 7.0))).to_tuple(), polar(170.0, 45.0, 7.0).to_tuple(), size=1.4, posts=5.0)
    cc = plaza_floor(b, cells[(2, 2)], benches=0, name="ArtisansCourt")
    sign_facing(b.X, "Commerce_ArtisansCourt_Sign", "ARTISANS' COURT", (cc + Vector((0, 0, 9.0))).to_tuple(), (0, 0, 9.0), size=1.6, sub="CRAFTING STATIONS")
    stations = [("Forge", "Strip_Amber"), ("Workbench", None), ("ChemLab", "Strip_Cyan"), ("CookingRange", "Strip_Amber"),
                ("EngineeringBench", "Strip_Cyan"), ("SalvagePress", None), ("Loom", None), ("Workbench2", None)]
    for i, (stn, glow) in enumerate(stations):
        q = cc + polar(13.0, i * 45.0)
        yaw = yaw_to(q, cc)
        if stn == "Forge":
            b.shell.box((q.x, q.y, 1.2), (3.0, 2.4, 2.4), "HullDark", yaw=math.radians(yaw))
            b.lit.box((q.x, q.y, 1.6), (1.6, 2.5, 0.8), "Strip_Amber", yaw=math.radians(yaw))
            b.shell.cyl((q.x, q.y, 2.4), 0.6, 0.4, 6.0, "HullMid", seg=6)
        elif stn == "ChemLab":
            place("Prop_Projection_Table_01", b.X, q.to_tuple(), yaw, scale=0.8, label="Commerce_Craft_ChemLab")
        elif stn == "CookingRange":
            b.shell.box((q.x, q.y, 0.5), (3.2, 1.4, 1.0), "Hull", yaw=math.radians(yaw))
            for sx in (-1, 0, 1):
                b.lit.cyl((q + polar(sx * 0.9, yaw)).to_tuple()[:2] + (1.0,), 0.3, 0.3, 0.04, "Strip_Amber", seg=8)
        else:
            place("Prop_Table_Large_01", b.X, q.to_tuple(), yaw + 90, label="Commerce_Craft_%s" % stn)
        marker(b.M, "Craft_%s" % stn, q.to_tuple(), yaw)
        if glow:
            lamp(b.L, "Light_O42_Craft_%s" % stn, (q.x, q.y, 3.0), 800, AMBER if glow == "Strip_Amber" else CYAN, radius=0.5)
    # Exchange Plaza (band 0, cells 1 + 2: either side of the middle street by the Concourse): the Exchange Tower
    for ci in (1, 2):
        plaza_floor(b, cells[(0, ci)], benches=3, name="ExchangePlaza%d" % ci, trees=["Env_Plant_Palm_01", "Env_Plant_Palm_02"])
    et = place("Bld_Tower_Monitors_01", b.X, cell_center(cells[(0, 1)]).to_tuple(), 225.0, fit=(2, 26.0), label="Commerce_ExchangeTower", nocol=False)
    screen_on(b.scr, et, "news")
    lamp(b.L, "Light_O42_Commerce_ExchangeTower_Accent", (cell_center(cells[(0, 1)]) + polar(10.0, 225.0) + Vector((0, 0, 1.0))).to_tuple(), 30000, CYAN,
         kind="SPOT", rot=(math.radians(70), 0, math.radians(225 + 90 + 180)), radius=0.5)
    for i, a in enumerate((20.0, 70.0)):
        place("Prop_Billboard_Large_01", b.X, polar(186.0, a, 13.0).to_tuple(), a + 90, scale=0.6, label="Commerce_Billboard_%d" % i)
    # everything else: shop buildings
    fill(b, cells, {(1, 0), (1, 1), (1, 2), (1, 3), (2, 1), (2, 2), (0, 1), (0, 2)}, st, (12.0, 26.0))
    # band 1's gaps between the named shops: small shops facing Market Street
    for (bi, ci, f0, f1) in ((1, 0, 0.0, 0.25), (1, 0, 0.75, 1.0), (1, 2, 0.75, 1.0), (1, 3, 0.0, 0.25), (1, 3, 0.75, 1.0)):
        r0, r1, t0, t1 = cells[(bi, ci)]
        sub = (r0, r1, t0 + (t1 - t0) * f0, t0 + (t1 - t0) * f1)
        if math.radians(sub[3] - sub[2]) * (r0 + r1) / 2 > 9.0:
            b.lot_row(sub, st, faces="outer", heights=(10.0, 18.0))
    b.street_dressing(a_from, a_to)
    for a in (28.0, 62.0):
        b.skybridge(a)
    for i in range(8):
        q = polar(183.0, 10 + i * 10)
        lamp(b.L, "Light_O42_Commerce_Street_%d" % i, (q.x, q.y, 16.0), 9000, (1.0, 0.8, 0.58), radius=1.5)
    b.finish()
    sign_facing(b.X, "Commerce_District_Sign", "COMMERCE RING", polar(176.0, 45.0, 14.0).to_tuple(), polar(150.0, 45.0, 14.0).to_tuple(), size=2.4, sub="SHOPS - TRADERS - ARTISANS")
    marker(b.M, "District_CommerceRing", polar(183.0, 45.0).to_tuple(), 225.0, size=8.0, display="The Commerce Ring")
    marker(b.M, "Discovery_CommerceRing", polar(183.0, 45.0).to_tuple(), 0.0, kind="SPHERE", size=3.0, radius=50.0)
    marker(b.M, "Discovery_ArtisansCourt", cc.to_tuple(), 0.0, kind="SPHERE", size=2.0, radius=24.0)
    marker(b.M, "NPC_Guard_Commerce_1", polar(183.0, 30.0).to_tuple(), 210.0)
    marker(b.M, "NPC_Guard_Commerce_2", polar(245.0, 60.0).to_tuple(), 240.0)


# ====================================================================== ACADEMY WING (SE)
def academy():
    a_from, a_to = 270.0, 360.0
    quadrant_shell(D["AcademyWing"], "Academy", a_from, a_to, floor_m="Deck")
    b = Block("AcademyWing", "Academy")
    cells = quad_cells(a_from, a_to)
    st = style(walls=["White", "Hull", "HullWarm"], facade="FacadeA", billboards=0.05, holo=0.1, ground_w=(1, 0, 3), max_lights=12,
               banners=["Cloth_Red", "Cloth_Blue", "Cloth_Kessler"], trim="Bronze", columns=("White",),
               ads=["academy_notice", "kessler_loyal", "kessler_ashfall", "warn_gravity"])
    # the Academy Quad (band 1, cells 1 + 2): a lawn courtyard with a colonnade; the Academy Tower in it
    for ci in (1, 2):
        r0, r1, t0, t1 = cells[(1, ci)]
        b.street.sector((0, 0), r0 + 1.0, r1 - 1.0, math.radians(t0 + 0.5), math.radians(t1 - 0.5), 0.0, 0.3, "HullWarm", m_top="Grass", seg=8)
        PLAZAS.append(cells[(1, ci)])
        for k in range(7):
            a = t0 + (t1 - t0) * (k + 0.5) / 7
            for rr in (r0 + 2.5, r1 - 2.5):
                q = polar(rr, a)
                place("Bld_Column_02", b.X, (q.x, q.y, 0.3), 0.0, scale=(0.17, 0.17, 0.72), label="Academy_Quad_Column_%d_%d_%d" % (ci, k, int(rr)), nocol=False)
        for i in range(3):
            q = polar((r0 + r1) / 2, t0 + (t1 - t0) * (i + 0.5) / 3)
            place("Generic_Tree_0%d" % (1 + i), b.X, (q.x, q.y, 0.3), rng.uniform(0, 360), scale=2.4, label="Academy_Quad_Tree_%d_%d" % (ci, i))
    place("Bld_Pod_Research_01", b.X, polar(151.0, 315.0).to_tuple(), 135.0, fit=(2, 28.0), label="Academy_Tower", nocol=False)
    lamp(b.L, "Light_O42_Academy_Tower_Accent", polar(140.0, 315.0, 1.0).to_tuple(), 30000, (0.75, 0.9, 1.0), kind="SPOT",
         rot=(math.radians(72), 0, math.radians(315 + 90 + 180)), radius=0.5)
    sign_facing(b.X, "Academy_Quad_Sign", "THE ACADEMY QUAD", polar(127.5, 330.0, 4.0).to_tuple(), polar(110.0, 330.0, 4.0).to_tuple(), size=0.9, posts=2.5)
    # SOLDIER BARRACKS (band 2, cell 3): barracks round a drill yard
    yard_c = cell_center(cells[(2, 3)])
    r0, r1, t0, t1 = cells[(2, 3)]
    ya = (t0 + t1) / 2
    b.street.sector((0, 0), r0 + 1.0, r1 - 1.0, math.radians(t0 + 0.5), math.radians(t1 - 0.5), 0.0, 0.05, "HullDark", m_top="FloorDark", seg=6)
    PLAZAS.append(cells[(2, 3)])
    Ry = Matrix.Rotation(math.radians(ya - 90), 3, "Z")
    for i, (dx, dy, yw) in enumerate(((-18, 8, 180), (0, 14, 180), (18, 8, 180))):
        q = yard_c + Ry @ Vector((dx, dy, 0))
        place("Bld_Corp_Barracks_01", b.X, q.to_tuple(), ya - 90 + yw, scale=1.3, label="Academy_Barracks_%d" % i, nocol=False)
    for i in range(6):
        q = yard_c + Ry @ Vector((-12 + i * 5.0, -8.0, 0))
        b.shell.cyl((q.x, q.y, 0), 0.12, 0.12, 1.2, "Wood", seg=6)
        b.shell.box((q.x, q.y, 1.6), (0.6, 0.4, 0.8), "Cloth_Kessler")
        b.shell.ball((q.x, q.y, 2.25), 0.25, "Cloth_Kessler", subd=1)
        marker(b.M, "TrainingDummy_%d" % (i + 1), q.to_tuple(), ya + 90)
    for i in range(4):
        place("Prop_Locker_01", b.X, (yard_c + Ry @ Vector((14 + i * 0.8, -2.0, 0))).to_tuple(), ya + 90, label="Academy_WeaponRack_%d" % i)
    sign_facing(b.X, "Academy_Barracks_Sign", "SOLDIER BARRACKS", (yard_c + Ry @ Vector((0, -14, 0)) + Vector((0, 0, 6.0))).to_tuple(), (0, 0, 6.0), size=1.4, posts=3.6)
    marker(b.M, "NPC_Trainer_Soldier", (yard_c + Ry @ Vector((0, 4, 0))).to_tuple(), ya + 90)
    # CORPSMAN MEDICAL INSTITUTE (band 2, cell 0): a white hall with a cyan cross, beds behind a glass front
    mc = cells[(2, 0)]
    mi = cell_center(mc)
    ma = (mc[2] + mc[3]) / 2
    myaw = ma - 90.0 + 180.0                                    # facing in, onto Market... the r 183 street
    R = Matrix.Rotation(math.radians(myaw), 3, "Z")
    fwd = R @ Vector((0, 1, 0))
    # (the ward: the front 8 m of the ground floor open behind the glass, the pack's beds and monitors in it)
    bk = mi - fwd * 4.0
    b.shell.box((bk.x, bk.y, 7.0), (36.0, 16.0, 14.0), "MedWhite", yaw=math.radians(myaw))
    up = mi + fwd * 8.0
    b.shell.box((up.x, up.y, 9.5), (36.0, 8.0, 9.0), "MedWhite", yaw=math.radians(myaw))
    for sx in (-1, 1):
        q = up + R @ Vector((sx * 17.8, 0, 0))
        b.shell.box((q.x, q.y, 2.5), (0.4, 8.0, 5.0), "MedWhite", yaw=math.radians(myaw))
    b.shell.box((up.x, up.y, 0.03), (35.0, 8.0, 0.06), "MedWhite", yaw=math.radians(myaw))
    for i in range(6):
        q = up + R @ Vector((-14.0 + i * 5.6, -1.2, 0))
        place("Prop_Bed_Single_01", b.X, q.to_tuple(), myaw, label="Academy_Medical_Bed_%d" % i)
        place("Prop_Monitor_05", b.X, (q + R @ Vector((1.2, -1.2, 0))).to_tuple(), myaw + 180.0, label="Academy_Medical_Monitor_%d" % i)
    lamp(b.L, "Light_O42_Academy_Medical_Ward", (up.x, up.y, 4.4), 2500, (0.8, 0.95, 1.0), radius=1.0)
    b.roof.box((mi.x, mi.y, 14.3), (36.6, 24.6, 0.6), "MedGreen", yaw=math.radians(myaw))
    cross = mi + fwd * 12.1 + Vector((0, 0, 10.0))
    b.lit.box(cross.to_tuple(), (5.0, 0.2, 1.4), "Strip_Cyan", yaw=math.radians(myaw))
    b.lit.box(cross.to_tuple(), (1.4, 0.2, 5.0), "Strip_Cyan", yaw=math.radians(myaw))
    b.glass.box((mi + fwd * 12.1 + Vector((0, 0, 3.0))).to_tuple(), (20.0, 0.1, 5.0), "Glass", yaw=math.radians(myaw))
    b.scr.screen((mi + fwd * 12.06 + Vector((0, 0, 6.6))).to_tuple(), fwd, 6.4, 1.6, "medbay")
    place("Bld_Door_Double_03", b.X, (mi + fwd * 12.3).to_tuple(), myaw, label="Academy_Medical_Door")
    sign(b.X, "Academy_Medical_Sign", "CORPSMAN MEDICAL INSTITUTE", (mi + fwd * 12.4 + Vector((0, 0, 15.6))).to_tuple(), myaw + 180.0, size=1.2)
    marker(b.M, "NPC_Trainer_Corpsman", (mi + fwd * 15.0).to_tuple(), myaw + 180.0)
    # OPERATOR TACTICAL RANGE (band 3, cell 1: a 70 m hall along the ring, open onto the r 245 street; the middle street
    # beside it stays clear to the ring gate)
    rcell = cells[(3, 1)]
    ra = (rcell[2] + rcell[3]) / 2
    rg = polar(268.0, ra)
    ryaw = ra - 270.0                                          # (its +Y -- the open side -- towards the street)
    R = Matrix.Rotation(math.radians(ryaw), 3, "Z")
    ex, ey = R @ Vector((1, 0, 0)), R @ Vector((0, 1, 0))
    b.shell.box((rg - ey * 9.0 + Vector((0, 0, 5.0))).to_tuple(), (70.0, 1.0, 10.0), "HullDark", yaw=math.radians(ryaw))
    for s in (-1, 1):
        b.shell.box((rg + ex * s * 35.0 + Vector((0, 0, 5.0))).to_tuple(), (1.0, 18.0, 10.0), "HullDark", yaw=math.radians(ryaw))
    b.roof.box((rg + Vector((0, 0, 10.3))).to_tuple(), (71.0, 19.0, 0.6), "HullMid", yaw=math.radians(ryaw))
    for i in range(8):
        lane = -28.0 + i * 8.0
        q = rg + ex * lane
        b.shell.box((q + ey * 6.0 + Vector((0, 0, 0.55))).to_tuple(), (6.0, 1.0, 1.1), "Wood", yaw=math.radians(ryaw))
        b.shell.box((q + ex * 4.0 + ey * 6.5 + Vector((0, 0, 1.2))).to_tuple(), (0.2, 3.0, 2.4), "HullMid", yaw=math.radians(ryaw))
        t = q - ey * 7.6
        b.shell.box((t + Vector((0, 0, 1.6))).to_tuple(), (1.8, 0.1, 2.4), "Target", yaw=math.radians(ryaw))
        for rr, mm in ((0.7, "TargetRed"), (0.45, "Target"), (0.2, "TargetRed")):
            b.shell.cyl((t + ey * 0.06 + Vector((0, 0, 1.9))).to_tuple(), rr, rr, 0.02, mm, seg=12, axis=tuple(ey))
        marker(b.M, "RangeTarget_%d" % (i + 1), t.to_tuple(), ryaw)
        b.lit.box((q + ey * 8.6 + Vector((0, 0, 9.0))).to_tuple(), (5.0, 0.2, 0.2), "Strip_Amber", yaw=math.radians(ryaw))
        if i % 2 == 0:
            lamp(b.L, "Light_O42_Academy_Range_%d" % i, (q - ey * 6.0 + Vector((0, 0, 8.0))).to_tuple(), 2500, (0.9, 0.95, 1.0), radius=0.5)
    sign(b.X, "Academy_Range_Sign", "OPERATOR TACTICAL RANGE", (rg + ey * 9.6 + Vector((0, 0, 11.6))).to_tuple(), ryaw + 180.0, size=1.2)
    marker(b.M, "NPC_Trainer_Operator", (rg + ey * 10.0).to_tuple(), ryaw + 180.0)
    # the guild workshops: band 0 cells 0 + 3 and band 3 cells 0 + 3, facing their streets
    guilds = [("Salvaging", "SALVAGERS' GUILD", "HullMid", (0, 0)), ("Botany", "BOTANY CONSERVATORY", "MedGreen", (0, 3)),
              ("Chemistry", "CHEMISTS' HALL", "White", (3, 0)), ("FieldEngineering", "FIELD ENGINEERS' WORKSHOP", "HullWarm", (3, 3)),
              ("Cooking", "CULINARY HALL", "Wood", (1, 0))]
    used = set()
    for key, title, m, cl in guilds:
        r0, r1, t0, t1 = cells[cl]
        a = (t0 + t1) / 2
        c = polar((r0 + r1) / 2, a)
        yaw = a - 90.0 if cl[0] == 0 else a + 90.0           # (band 0 faces out to the r 120 street; the others in)
        w = min(18.0, math.radians(t1 - t0) * (r0 + r1) / 2 - 2.0)
        if key == "Botany":
            b.glass.box((c.x, c.y, 4.5), (w, r1 - r0 - 4, 9.0), "Glass", yaw=math.radians(yaw))
            b.shell.box((c.x, c.y, 0.2), (w + 0.4, r1 - r0 - 3.6, 0.4), "HullDark", yaw=math.radians(yaw))
            for j in range(4):
                place("Prop_Hydroponic_Planter_0%d" % (1 + j % 2), b.X, (c + polar(-4.5 + j * 3.0, yaw)).to_tuple(), yaw, label="Academy_Botany_Planter_%d" % j)
            lamp(b.L, "Light_O42_Academy_Botany", (c.x, c.y, 7.0), 2500, (0.8, 1.0, 0.7), radius=1.0)
        else:
            b.building(c, w, r1 - r0 - 3.0, rng.uniform(10.0, 14.0), yaw, dict(st, walls=[m]), ground="hall")
        front = c + polar((r1 - r0) / 2 - 1.0, yaw + 90.0)
        sign(b.X, "Academy_Guild_%s_Sign" % key, title, (front + Vector((0, 0, 8.6))).to_tuple(), yaw + 180.0, size=0.9)
        sym = place("Prop_Symbol_%02d" % (10 + len(used) * 2), b.X, (front + polar(0.2, yaw + 90.0) + Vector((0, 0, 6.4))).to_tuple(), yaw + 180.0, scale=3.0, label="Academy_Guild_%s_Symbol" % key)
        sym.rotation_euler.x = math.radians(90.0)
        marker(b.M, "NPC_ProfTrainer_%s" % key, (front + polar(3.0, yaw + 90.0)).to_tuple(), yaw + 180.0)
        used.add(cl)
    # the rest: lecture halls and dormitories
    fill(b, cells, {(1, 1), (1, 2), (2, 3), (2, 0), (3, 1)} | used, st, (12.0, 22.0))
    b.street_dressing(a_from, a_to, tree=["Generic_Tree_01", "Generic_Tree_03"])
    b.skybridge(298.0)
    for i in range(8):
        q = polar(183.0, 280 + i * 10)
        lamp(b.L, "Light_O42_Academy_Street_%d" % i, (q.x, q.y, 16.0), 9000, (1.0, 0.82, 0.62), radius=1.5)
    b.finish()
    sign_facing(b.X, "Academy_District_Sign", "ACADEMY WING", polar(176.0, 315.0, 14.0).to_tuple(), polar(150.0, 315.0, 14.0).to_tuple(), size=2.4, sub="SOLDIER - CORPSMAN - OPERATOR - GUILDS")
    marker(b.M, "District_AcademyWing", polar(183.0, 315.0).to_tuple(), 135.0, size=8.0, display="The Academy Wing")
    marker(b.M, "Discovery_AcademyWing", polar(183.0, 315.0).to_tuple(), 0.0, kind="SPHERE", size=3.0, radius=60.0)


# ====================================================================== RESIDENTIAL RING (SW)
def residential():
    a_from, a_to = 180.0, 270.0
    quadrant_shell(D["ResidentialRing"], "Residential", a_from, a_to, floor_m="Deck")
    b = Block("ResidentialRing", "Residential")
    cells = quad_cells(a_from, a_to)
    st = style(walls=["HullWarm", "White", "Hull", "HullDark"], facade=["FacadeB", "FacadeC", "FacadeC"], balconies=True, billboards=0.08, holo=0.1, ground_w=(2, 1, 5), max_lights=16, pack=("hab", 0.5), pack_max=10,
               strips=["Strip_Amber", "Strip_Cyan", "Strip_Magenta"], ads=["residential_notice", "ad_lumen", "ad_novabrew", "ad_halo", "ad_noodles"])
    # the park (band 2, cells 1 + 2): grass, trees, benches round the middle street
    park = []
    for ci in (1, 2):
        r0, r1, t0, t1 = cells[(2, ci)]
        b.street.sector((0, 0), r0 + 1.0, r1 - 1.0, math.radians(t0 + 0.5), math.radians(t1 - 0.5), 0.0, 0.3, "Soil", m_top="Grass", seg=8)
        PLAZAS.append(cells[(2, ci)])
        for i in range(5):
            q = polar(rng.uniform(r0 + 4, r1 - 4), rng.uniform(t0 + 1.5, t1 - 1.5))
            place("Generic_Tree_0%d" % (1 + i % 4), b.X, (q.x, q.y, 0.3), rng.uniform(0, 360), scale=2.2, label="Residential_Park_Tree_%d_%d" % (ci, i))
        for i in range(3):
            q = polar((r0 + r1) / 2 + (i - 1) * 9.0, (t0 + t1) / 2)
            place("Prop_Bench_Seat_01", b.X, (q.x, q.y, 0.3), (t0 + t1) / 2, label="Residential_Park_Bench_%d_%d" % (ci, i))
            marker(b.M, "Sit_ResidentialPark_%d_%d" % (ci, i), (q.x, q.y, 0.78), (t0 + t1) / 2)
        park.append(cell_center(cells[(2, ci)]))
    pc = (park[0] + park[1]) / 2
    lamp(b.L, "Light_O42_Residential_Park", (pc.x, pc.y, 16.0), 16000, (1.0, 0.82, 0.62), radius=2.0)
    sign_facing(b.X, "Residential_Park_Sign", "HEARTHSIDE PARK", polar(191.0, 232.0, 3.4).to_tuple(), polar(180.0, 232.0, 3.4).to_tuple(), size=0.8, posts=2.4)
    # a pocket square by the Concourse (band 0, cell 1), a playground of planters
    plaza_floor(b, cells[(0, 1)], benches=4, name="Square", trees=["Generic_Tree_02", "Generic_Tree_04"])
    fill(b, cells, {(2, 1), (2, 2), (0, 1)}, st, (16.0, 27.0))
    b.street_dressing(a_from, a_to, tree=["Generic_Tree_01", "Generic_Tree_02", "Generic_Tree_04"])
    for a in (204.0, 248.0):
        b.skybridge(a, z=12.6)
    for i in range(8):
        q = polar(183.0, 190 + i * 10)
        lamp(b.L, "Light_O42_Residential_Street_%d" % i, (q.x, q.y, 14.0), 7000, (1.0, 0.78, 0.55), radius=1.0)
    b.finish()
    sign_facing(b.X, "Residential_District_Sign", "RESIDENTIAL RING", polar(176.0, 225.0, 14.0).to_tuple(), polar(150.0, 225.0, 14.0).to_tuple(), size=2.4, sub="HOMES OF OUTPOST-42")
    marker(b.M, "District_ResidentialRing", polar(183.0, 225.0).to_tuple(), 45.0, size=8.0, display="The Residential Ring")
    marker(b.M, "Discovery_ResidentialRing", polar(183.0, 225.0).to_tuple(), 0.0, kind="SPHERE", size=3.0, radius=60.0)
    marker(b.M, "Discovery_HearthsidePark", pc.to_tuple(), 0.0, kind="SPHERE", size=2.0, radius=30.0)
    marker(b.M, "NPC_Guard_Residential_1", polar(183.0, 240.0).to_tuple(), 60.0)


# ====================================================================== CIVIC QUARTER (NW)
def civic():
    a_from, a_to = 90.0, 180.0
    quadrant_shell(D["CivicQuarter"], "Civic", a_from, a_to, floor_m="Deck")
    b = Block("CivicQuarter", "Civic")
    cells = quad_cells(a_from, a_to)
    st = style(walls=["White", "MedWhite", "Hull"], facade="FacadeIce", billboards=0.0, holo=0.05, ground_w=(1, 0, 3), max_lights=10, pack=("research", 0.45), pack_max=7,
               banners=["Cloth_Blue", "Cloth_Kessler"], trim="Gold", columns=("White",), ads=["civic_notice", "warn_security", "kessler_loyal", "logo"])
    # COUNCIL PLAZA: band 1 + band 2, cells 1 + 2 (either side of Market... the r 183 street), flags, a monument, a fountain
    for bi in (1, 2):
        for ci in (1, 2):
            r0, r1, t0, t1 = cells[(bi, ci)]
            b.street.sector((0, 0), r0 + 1.0, r1 - 1.0, math.radians(t0 + 0.5), math.radians(t1 - 0.5), 0.0, 0.05, "HullWarm", m_top="FloorInlay" if (bi + ci) % 2 else "Floor", seg=6)
            PLAZAS.append(cells[(bi, ci)])
    pz = polar(183.0, 135.0)
    b.shell.cyl(pz.to_tuple(), 9.0, 9.0, 0.6, "White", seg=24)
    b.shell.cyl((pz.x, pz.y, 0.0), 8.2, 8.2, 0.62, "Water", seg=24)
    b.shell.cyl((pz.x, pz.y, 0.0), 1.8, 1.4, 3.0, "White", seg=8)
    b.shell.cyl((pz.x, pz.y, 3.0), 0.9, 0.2, 14.0, "Gold", seg=4)
    b.lit.box((pz.x, pz.y, 17.4), (0.6, 0.6, 0.6), "Strip_Cyan")
    lamp(b.L, "Light_O42_Civic_Monument", (pz.x, pz.y, 0.8), 20000, (1.0, 0.85, 0.6), kind="SPOT", rot=(0, 0, 0), radius=0.5)
    for i in range(8):
        q = pz + polar(22.0, i * 45.0 + 22.5)
        b.shell.cyl((q.x, q.y, 0.0), 0.12, 0.12, 12.0, "Gold", seg=6)
        b.shell.box((q + polar(1.0, i * 45.0 + 112.5) + Vector((0, 0, 10.0))).to_tuple(), (2.0, 0.06, 3.2), ("Cloth_Blue", "Cloth_Kessler", "Cloth_Red")[i % 3], yaw=math.radians(i * 45.0 + 112.5))
        place("Prop_Bench_Seat_01", b.X, (pz + polar(14.0, i * 45.0)).to_tuple(), i * 45.0 + 90, label="Civic_Plaza_Bench_%d" % i)
        marker(b.M, "Sit_CouncilPlaza_%d" % i, (pz + polar(14.0, i * 45.0) + Vector((0, 0, 0.48))).to_tuple(), i * 45.0 + 90)
    sign_facing(b.X, "Civic_Plaza_Sign", "COUNCIL PLAZA", (pz + polar(30.0, 135.0 + 180.0) + Vector((0, 0, 3.4))).to_tuple(), pz.to_tuple(), size=1.0, posts=2.4)
    marker(b.M, "Discovery_CouncilPlaza", pz.to_tuple(), 0.0, kind="SPHERE", size=2.0, radius=34.0)
    # SECURITY HQ (band 3, cells 2 + 3): the control tower in its walled compound
    hq = polar(268.0, 150.0)
    hyaw = yaw_to(hq, (0, 0))
    R = Matrix.Rotation(math.radians(hyaw), 3, "Z")
    place("Bld_Corp_Control_Tower_01", b.X, hq.to_tuple(), hyaw + 180.0, label="Civic_SecurityHQ_Tower", nocol=False)
    for i, (dx, dy, yw) in enumerate(((-24, -2, 90), (24, -2, 90))):
        place("Bld_Corp_Wall_01", b.X, (hq + R @ Vector((dx, dy, 0))).to_tuple(), hyaw + yw, fit=(2, 8.0), label="Civic_SecurityHQ_Wall_%d" % i, nocol=False)
    place("Bld_Corp_Wall_Gate_01", b.X, (hq + R @ Vector((0, 14, 0))).to_tuple(), hyaw, fit=(2, 12.0), label="Civic_SecurityHQ_Gate", nocol=False)
    place("Bld_Corp_Comms_Tower_01", b.X, (hq + R @ Vector((-18, -6, 0))).to_tuple(), hyaw, fit=(2, 27.0), label="Civic_SecurityHQ_Comms", nocol=False)
    for sx in (-1, 1):
        place("Bld_Corp_Wall_Tower_Corner_01", b.X, (hq + R @ Vector((sx * 31, 14, 0))).to_tuple(), hyaw + (90.0 if sx > 0 else 0.0), label="Civic_SecurityHQ_Tower_%d" % ((sx + 1) // 2), nocol=False)
    place("Bld_Corp_Generator_01", b.X, (hq + R @ Vector((18, -8, 0))).to_tuple(), hyaw + 90.0, label="Civic_SecurityHQ_Generator", nocol=False)
    place("Bld_Corp_Radar_01", b.X, (hq + R @ Vector((0, -16, 0))).to_tuple(), hyaw, scale=0.45, label="Civic_SecurityHQ_Radar", nocol=False)
    sign(b.X, "Civic_SecurityHQ_Sign", "SECURITY HQ", (hq + R @ Vector((0, 18, 0)) + Vector((0, 0, 13.5))).to_tuple(), hyaw + 180.0, size=1.6, sub="OUTPOST-42 STATION SECURITY")
    b.scr.screen((hq + R @ Vector((9, 17.5, 0)) + Vector((0, 0, 3.0))).to_tuple(), R @ Vector((0, 1, 0)), 3.2, 1.8, "warn_security")
    marker(b.M, "NPC_Guard_Captain", (hq + R @ Vector((0, 8, 0))).to_tuple(), hyaw)
    for i in range(2):
        marker(b.M, "NPC_Guard_SecurityHQ_%d" % (i + 1), (hq + R @ Vector((-7 + 14 * i, 18, 0))).to_tuple(), hyaw)
    lamp(b.L, "Light_O42_Civic_SecurityHQ", (hq + R @ Vector((0, 12, 12))).to_tuple(), 9000, (0.85, 0.92, 1.0), radius=1.0)
    # MED BAY (band 1, cell 0)
    mc = cells[(1, 0)]
    mb = cell_center(mc)
    myaw = (mc[2] + mc[3]) / 2 - 90.0
    R = Matrix.Rotation(math.radians(myaw), 3, "Z")
    fwd = R @ Vector((0, 1, 0))
    DD = mc[1] - mc[0] - 4.0
    bk = mb - fwd * 4.0
    b.shell.box((bk.x, bk.y, 5.0), (26.0, DD - 8.0, 10.0), "MedWhite", yaw=math.radians(myaw))
    up = mb + fwd * (DD / 2 - 4.0)
    b.shell.box((up.x, up.y, 7.5), (26.0, 8.0, 5.0), "MedWhite", yaw=math.radians(myaw))
    for sx in (-1, 1):
        q = up + R @ Vector((sx * 12.8, 0, 0))
        b.shell.box((q.x, q.y, 2.5), (0.4, 8.0, 5.0), "MedWhite", yaw=math.radians(myaw))
    for i in range(4):
        q = up + R @ Vector((-9.0 + i * 6.0, -1.0, 0))
        place("Prop_Bed_Single_01", b.X, q.to_tuple(), myaw, label="Civic_MedBay_Bed_%d" % i)
        place("Prop_Monitor_05", b.X, (q + R @ Vector((1.2, -1.2, 0))).to_tuple(), myaw + 180.0, label="Civic_MedBay_Monitor_%d" % i)
    lamp(b.L, "Light_O42_Civic_MedBay_Ward", (up.x, up.y, 4.2), 2000, (0.8, 1.0, 0.9), radius=1.0)
    b.roof.box((mb.x, mb.y, 10.3), (26.6, mc[1] - mc[0] - 3.4, 0.6), "MedGreen", yaw=math.radians(myaw))
    fr = mb + fwd * ((mc[1] - mc[0]) / 2 - 1.9)
    b.glass.box((fr.x, fr.y, 2.6), (16.0, 0.1, 4.2), "Glass", yaw=math.radians(myaw))
    b.scr.screen((fr + Vector((0, 0, 6.2))).to_tuple(), fwd, 4.8, 1.2, "medbay")
    b.lit.box((fr + Vector((0, 0, 7.6))).to_tuple(), (3.6, 0.1, 1.0), "MedGreen", yaw=math.radians(myaw))
    b.lit.box((fr + Vector((0, 0, 7.6))).to_tuple(), (1.0, 0.1, 3.6), "MedGreen", yaw=math.radians(myaw))
    place("Bld_Door_Double_05", b.X, (fr + fwd * 0.2).to_tuple(), myaw, label="Civic_MedBay_Door")
    sign(b.X, "Civic_MedBay_Sign", "MED BAY", (fr + fwd * 0.3 + Vector((0, 0, 11.4))).to_tuple(), myaw + 180.0, size=1.5)
    marker(b.M, "NPC_Medic", (fr + fwd * 3.0).to_tuple(), myaw + 180.0)
    marker(b.M, "Spawn_Graveyard", (fr + fwd * 6.0).to_tuple(), myaw + 180.0)
    # EMBASSY HALL (band 2, cell 0) and the COUNCIL HALL (band 2, cell 3), facing the plaza's street
    for key, cl, title, sub in (("Embassy", (2, 0), "EMBASSY HALL", "OF THE OUTER WORLDS"), ("Council", (2, 3), "COUNCIL HALL", "STATION COUNCIL OF OUTPOST-42")):
        r0, r1, t0, t1 = cells[cl]
        eh = cell_center(cells[cl])
        eyaw = (t0 + t1) / 2 - 90.0 + 180.0
        R = Matrix.Rotation(math.radians(eyaw), 3, "Z")
        fwd, rt = R @ Vector((0, 1, 0)), R @ Vector((1, 0, 0))
        w = min(44.0, math.radians(t1 - t0) * (r0 + r1) / 2 - 4.0)
        dd = r1 - r0 - 12.0
        b.shell.box((eh - fwd * 4.0 + Vector((0, 0, 8.0))).to_tuple(), (w, dd, 16.0), "White", yaw=math.radians(eyaw))
        b.roof.box((eh - fwd * 4.0 + Vector((0, 0, 16.4))).to_tuple(), (w + 4.0, dd + 4.0, 0.8), "Gold", yaw=math.radians(eyaw))
        fr = eh - fwd * 4.0 + fwd * (dd / 2)
        b.shell.box((fr + fwd * 3.5 + Vector((0, 0, 0.4))).to_tuple(), (w + 2, 7.0, 0.8), "Floor", yaw=math.radians(eyaw))
        b.shell.box((fr + fwd * 3.5 + Vector((0, 0, 15.6))).to_tuple(), (w + 2, 7.0, 1.2), "White", yaw=math.radians(eyaw))
        for i in range(8):
            q = fr + fwd * 5.5 + rt * (-w / 2 + 2.0 + i * (w - 4.0) / 7)
            place("Bld_Column_02", b.X, (q.x, q.y, 0.8), 0.0, scale=(0.26, 0.26, 1.2), label="Civic_%s_Column_%d" % (key, i), nocol=False)
        b.facade_ok = True
        b.lit.facade(fr - rt * (w / 2 - 1) + fwd * 0.05, fr + rt * (w / 2 - 1) + fwd * 0.05, 6.0, 14.0, fwd, m="FacadeA", uoff=0.5)
        place("Bld_Door_Double_01", b.X, (fr + fwd * 0.1).to_tuple(), eyaw, scale=1.4, label="Civic_%s_Door" % key)
        sign(b.X, "Civic_%s_Sign" % key, title, (fr + fwd * 7.2 + Vector((0, 0, 17.8))).to_tuple(), eyaw + 180.0, size=1.8, sub=sub)
        lamp(b.L, "Light_O42_Civic_%s_Accent" % key, (fr + fwd * 14.0 + Vector((0, 0, 1.0))).to_tuple(), 25000, (1.0, 0.88, 0.7), kind="SPOT",
             rot=(math.radians(65), 0, math.radians(eyaw + 180.0)), radius=0.5)
        if key == "Embassy":
            for i, cm in enumerate(("Cloth_Blue", "Cloth_Red", "Cloth_Kessler", "Cloth_Blue", "Cloth_Red")):
                q = fr + fwd * 0.2 + rt * (-w / 2 + 4.0 + i * (w - 8.0) / 4)
                b.shell.box((q + Vector((0, 0, 9.0))).to_tuple(), (2.6, 0.1, 7.0), cm, yaw=math.radians(eyaw))
                marker(b.M, "Reserved_Embassy_%d" % (i + 1), (fr - fwd * 6.0 + rt * (-w / 2 + 4.0 + i * (w - 8.0) / 4)).to_tuple(), eyaw)
            marker(b.M, "NPC_Ambassador_Kessler", (fr + fwd * 3.0).to_tuple(), eyaw)
        else:
            marker(b.M, "NPC_Councillor", (fr + fwd * 3.0).to_tuple(), eyaw)
            b.scr.screen((fr + fwd * 0.12 + rt * (w / 2 - 6.0) + Vector((0, 0, 3.2))).to_tuple(), fwd, 3.6, 2.0, "civic_notice")
    # THE RECORDS TOWER (band 3, cell 1): the pack's big research pod, a civic landmark
    rt_c = cell_center(cells[(3, 1)])
    place("Bld_Pod_Research_07", b.X, rt_c.to_tuple(), (cells[(3, 1)][2] + cells[(3, 1)][3]) / 2 + 90.0, scale=0.95, label="Civic_RecordsTower", nocol=False)
    BUILDINGS.append(("Civic", rt_c, 28.0, 26.0, 25.0, (cells[(3, 1)][2] + cells[(3, 1)][3]) / 2 + 90.0, "pack"))
    sign_facing(b.X, "Civic_Records_Sign", "HALL OF RECORDS", (rt_c + polar(17.0, (cells[(3, 1)][2] + cells[(3, 1)][3]) / 2 + 180.0) + Vector((0, 0, 4.0))).to_tuple(), (0, 0, 4.0), size=0.9, posts=2.4)
    # the rest: offices, records, the registry
    fill(b, cells, {(1, 1), (1, 2), (2, 1), (2, 2), (3, 2), (3, 3), (1, 0), (2, 0), (2, 3), (3, 1)}, st, (12.0, 22.0))
    b.street_dressing(a_from, a_to)
    for i in range(8):
        q = polar(183.0, 100 + i * 10)
        lamp(b.L, "Light_O42_Civic_Street_%d" % i, (q.x, q.y, 16.0), 9000, (1.0, 0.82, 0.62), radius=1.5)
    b.finish()
    sign_facing(b.X, "Civic_District_Sign", "CIVIC QUARTER", polar(176.0, 135.0 - 14.0, 14.0).to_tuple(), polar(150.0, 135.0 - 14.0, 14.0).to_tuple(), size=2.4, sub="SECURITY HQ - MED BAY - EMBASSY HALL")
    marker(b.M, "District_CivicQuarter", pz.to_tuple(), 315.0, size=8.0, display="The Civic Quarter")
    marker(b.M, "Discovery_CivicQuarter", polar(160.0, 135.0).to_tuple(), 0.0, kind="SPHERE", size=3.0, radius=60.0)
