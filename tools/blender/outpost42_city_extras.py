## Outpost-42 stage 1b: what makes the city read as a station in space, across the districts (exec'd by
## tools/blender/outpost42_city_build.py, after its helpers; run as its "extras" step, after the districts):
##  - bulkhead frames (chamfered, hazard-trimmed, lit) with airlock / gravity / atmosphere panels at every quadrant gate,
##    ring gate, Concourse arch and module mouth;
##  - heavy viewport frames along the Ring Promenade's windows, screens on its inner wall;
##  - content on every screen: the pack's billboards, vending machines and monitor towers that nothing gave content
##    yet (by district theme), the Concourse drum and counters, the bar, the game room, the Spire's forecourt, the
##    Underdecks, the tram platforms;
##  - accent lights on the landmarks.

THEMES = {
    "GrandConcourse": ["logo", "news", "district_map", "kessler_ashfall", "ad_starlane", "welcome"],
    "Boulevards": ["ad_novabrew", "ad_noodles", "ad_halo", "ad_deepcore", "ad_lumen", "ad_starlane", "kessler_prosper"],
    "RingPromenade": ["tram_map", "district_map", "ad_eventhorizon", "ad_gambit", "kessler_dig", "news", "warn_gravity"],
    "CommerceRing": ["ad_novabrew", "ad_noodles", "ad_deepcore", "ad_halo", "shop_weapons_menu", "shop_armor_menu", "shop_food_menu"],
    "AcademyWing": ["academy_notice", "kessler_loyal", "warn_gravity"],
    "CivicQuarter": ["civic_notice", "warn_security", "kessler_loyal", "logo"],
    "ResidentialRing": ["residential_notice", "ad_lumen", "ad_novabrew", "ad_noodles"],
    "LeisureDeck": ["ad_eventhorizon", "ad_gambit", "bar_menu", "ad_starlane"],
    "KesslerSpire": ["kessler_dig", "kessler_prosper", "spire_gate", "kessler_loyal"],
    "ArrivalDocks": ["arrivals", "departures", "welcome", "customs", "logo"],
    "Underdecks": ["backwash", "warn_airlock", "warn_atmos"],
}
SCREENED = ("Bld_Billboard_0", "Prop_Billboard_", "Prop_Vending_Machine_", "Bld_Tower_Monitors_")


def bulkhead(arch, lit, scr, c, facing, w, h, cells=("warn_airlock", "warn_gravity"), depth=2.4):
    """A bulkhead frame round an opening w x h (bottom centre c, its +facing side out): jambs, a lintel, chamfered
    corners, hazard trim, light strips, two panels beside it."""
    f = Vector((facing[0], facing[1], 0)).normalized()
    t = Vector((-f.y, f.x, 0))
    c = Vector((c[0], c[1], 0.0))
    yaw = math.atan2(t.y, t.x)
    k = min(2.4, w * 0.15, h * 0.25)                                    # the chamfer
    for s in (-1, 1):
        q = c + t * s * (w / 2 + 0.7)
        arch.box((q.x, q.y, h / 2), (1.4, depth, h + 1.4), "HullDark", yaw=yaw)
        lit.box((c + t * s * (w / 2 + 0.02)).to_tuple()[:2] + ((h - k) / 2,), (0.06, depth + 0.1, h - k), "Hazard", yaw=yaw)
        lit.box((c + t * s * (w / 2 + 1.42) + f * (depth / 2 + 0.02)).to_tuple()[:2] + (h / 2,), (0.15, 0.05, h - 0.6), "Strip_Cyan", yaw=yaw)
        a = c + t * s * (w / 2) + Vector((0, 0, h - k))
        b = c + t * s * (w / 2 - k) + Vector((0, 0, h))
        arch.beam(a, b, depth, "HullDark", t2=1.2)
        p = c + t * s * (w / 2 + 3.4) + f * (depth / 2 + 0.03) + Vector((0, 0, 2.6))
        scr.screen(p.to_tuple(), f, 3.2, 1.8, cells[(s + 1) // 2])
    q = c + Vector((0, 0, h + 0.7))
    arch.box(q.to_tuple(), (w + 2.8, depth, 1.4), "HullDark", yaw=yaw)
    lit.box((c + f * (depth / 2 + 0.02) + Vector((0, 0, h + 0.7))).to_tuple(), (w - 2 * k, 0.05, 0.2), "Strip_Cyan", yaw=yaw)


def extras():
    K = D["RingPromenade"]
    ring_arch, ring_lit, ring_scr = Part("Ring_Bulkheads"), Part("Ring_Viewports_Lit"), Part("Ring_Screens")
    # ---- bulkheads: the ring's quadrant gates (12 x 8), the spokes' quadrant gates (8 x 7), the Concourse's arches,
    #      the modules' mouths
    for a in QUAD_GATES:
        bulkhead(ring_arch, ring_lit, ring_scr, polar(R_IN - 1.0, a), polar(1.0, a), 12.0, 8.0, cells=("warn_gravity", "tram_map"))
    bk = D["Boulevards"]
    b_arch, b_lit, b_scr = Part("Spoke_Bulkheads"), Part("Spoke_Bulkheads_Lit"), Part("Spoke_Screens")
    for k in SPOKES:
        ax, pp = spoke_frame(k)
        for side in (1, -1):
            bulkhead(b_arch, b_lit, b_scr, sp(k, 182.0, side * FAC), -side * pp, 8.0, 7.0, cells=("warn_atmos", "district_map"), depth=1.8)
    cc = D["GrandConcourse"]
    c_arch, c_lit, c_scr = Part("Concourse_Bulkheads"), Part("Concourse_Bulkheads_Lit"), Part("Concourse_Screens")
    for k, a in SPOKES.items():
        bulkhead(c_arch, c_lit, c_scr, polar(R_CON + 1.0, a), polar(-1.0, a), 40.0, 16.0, cells=("district_map", "tram_map"), depth=3.0)
    for k, a in SPOKES.items():
        h = {"N": 18.0, "E": 14.0, "S": 26.0, "W": 22.0}[k]
        bulkhead(ring_arch, ring_lit, ring_scr, polar(R_OUT + 1.5, a), polar(-1.0, a), 2 * MODULE_HALF[k] - 2.0, h, cells=("warn_airlock", "warn_atmos"), depth=3.0)
    # ---- the ring's viewports: heavy frames every 6 degrees between the modules, ribs up into the vault
    for i in range(0, 360, 6):
        if any(abs(((i - a + 180) % 360) - 180) < math.degrees(math.asin(MODULE_HALF[k] / R_OUT)) + 2.0 for k, a in SPOKES.items()):
            continue
        q = polar(R_OUT - 0.6, i, 0)
        ring_arch.box((q.x, q.y, 11.0), (1.2, 1.8, 22.0), "HullDark", yaw=math.radians(i + 90))
        ring_arch.beam(polar(R_OUT - 0.6, i, 21.5), polar(R_OUT - 7.0, i, 25.6), 1.2, "HullDark", t2=1.6)
        ring_lit.box(polar(R_OUT - 1.25, i, 11.0).to_tuple(), (0.12, 0.3, 20.0), "Strip_Cyan" if i % 18 else "Strip_Amber", yaw=math.radians(i + 90))
        ring_arch.box(polar(R_OUT - 1.4, i + 3, 0.45).to_tuple(), (1.2, 30.0 * math.radians(6) * 0.3 + 6.0, 0.9), "HullMid", yaw=math.radians(i + 3 + 90))  # the sill
    # ---- screens on the ring's inner wall, between the gates
    th = THEMES["RingPromenade"]
    for n, i in enumerate(range(7, 360, 15)):
        if any(abs(((i - a + 180) % 360) - 180) < 6 for a in list(SPOKES.values()) + QUAD_GATES):
            continue
        ring_scr.screen(polar(R_IN + 0.05, i, 7.0).to_tuple(), polar(1.0, i), 8.0, 4.5, th[n % len(th)])
    ring_arch.finish(K["Arch"])
    ring_lit.finish(K["Arch"], nocol=True)
    b_arch.finish(bk["Arch"])
    b_lit.finish(bk["Arch"], nocol=True)
    b_scr.finish(bk["Dress"], nocol=True)
    # ---- the Concourse: screens round the drum at the upper terrace, over the counters
    for i in range(8):
        a = 45.0 * i + 22.5
        c_scr.screen(polar(R_CON - 0.1, a, 22.0).to_tuple(), polar(-1.0, a), 9.6, 5.4, THEMES["GrandConcourse"][i % 6])
    for key, a, cell in (("Bank", 67.5, "logo"), ("AuctionHouse", 112.5, "news"), ("Mail", 22.5, "tram_map"), ("Concierge", 157.5, "district_map")):
        c_scr.screen(polar(R_CON - 0.15, a, 4.0).to_tuple(), polar(-1.0, a), 4.8, 2.7, cell)
    lamp(cc["Lights"], "Light_O42_Concourse_Orrery_Accent_1", polar(56.0, 200.0, GAL + 6.0).to_tuple(), 40000, (1.0, 0.85, 0.6), kind="SPOT",
         rot=(math.radians(70), 0, math.radians(200 + 90)), radius=0.5)
    lamp(cc["Lights"], "Light_O42_Concourse_Orrery_Accent_2", polar(56.0, 20.0, GAL + 6.0).to_tuple(), 40000, (0.7, 0.9, 1.0), kind="SPOT",
         rot=(math.radians(70), 0, math.radians(20 + 90)), radius=0.5)
    c_arch.finish(cc["Arch"])
    c_lit.finish(cc["Arch"], nocol=True)
    # ---- the Leisure Deck: the bar's menus, the stage's screen, the game room's walls
    ld = D["LeisureDeck"]
    l_scr = Part("Leisure_Screens")
    for y, cell in ((-394.0, "bar_menu"), (-376.0, "ad_eventhorizon")):
        l_scr.screen((126.85, y, 6.2), (-1, 0, 0), 6.4, 3.6, cell)
    l_scr.screen((88.0, -406.55, 4.6), (0, 1, 0), 9.6, 5.4, "ad_eventhorizon")
    for y, cell in ((-400.0, "ad_gambit"), (-360.0, "arcade_1")):
        l_scr.screen((-127.6, y, 5.0), (1, 0, 0), 8.0, 4.5, cell)
    l_scr.screen((0.0, -341.6, 9.0), (0, -1, 0), 8.0, 4.5, "news")
    l_scr.finish(ld["Dress"], nocol=True)
    # the Event Horizon's mood: neon bands round the walls, a lit ceiling cove, pendants low over the booths, the bar lit
    eh = Part("Leisure_EventHorizon_Neon")
    x0, x1, y0, y1 = 72.6, 127.4, -409.4, -344.6
    for z, m in ((2.6, "Strip_Magenta"), (6.2, "Strip_Cyan")):
        for (a, b) in (((x0, y0), (x1, y0)), ((x0, y1), (x1, y1)), ((x1, y0), (x1, y1))):
            d = Vector((b[0] - a[0], b[1] - a[1], 0))
            eh.box(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, z), (d.length, 0.08, 0.12), m, yaw=math.atan2(d.y, d.x))
    for (a, b) in (((x0 + 1, y0 + 1), (x1 - 1, y0 + 1)), ((x0 + 1, y1 - 1), (x1 - 1, y1 - 1)), ((x0 + 1, y0 + 1), (x0 + 1, y1 - 1)), ((x1 - 1, y0 + 1), (x1 - 1, y1 - 1))):
        d = Vector((b[0] - a[0], b[1] - a[1], 0))
        eh.box(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 9.4), (d.length, 1.6, 0.3), "HullMid", yaw=math.atan2(d.y, d.x))
        eh.box(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 9.2), (d.length, 1.2, 0.06), "Strip_Amber", yaw=math.atan2(d.y, d.x))
    for i in range(5):
        q = Vector((80.0 + (i % 2) * 14.0, -380.0 + (i // 2) * 12.0, 0.0))
        eh.beam((q.x, q.y, 9.6), (q.x, q.y, 3.4), 0.04, "Rail")
        eh.cyl((q.x, q.y, 2.9), 0.55, 0.2, 0.5, "Lamp", seg=8)
        lamp(ld["Lights"], "Light_O42_EventHorizon_Pendant_%d" % i, (q.x, q.y, 2.7), 350, (1.0, 0.68, 0.40), radius=0.3)
    eh.box((120.8, -385.0, 1.2), (0.08, 30.0, 0.12), "Strip_Amber")               # under the bar's lip
    for i in range(4):
        lamp(ld["Lights"], "Light_O42_EventHorizon_Bar_%d" % i, (124.5, -397.0 + i * 8.0, 4.4), 500, (1.0, 0.55, 0.85) if i % 2 else (1.0, 0.7, 0.45), radius=0.3)
    eh.finish(ld["Dress"], nocol=True)
    # the Gambit Lounge: rows of arcade cabinets back to back down the middle, a lounge corner, neon, pendants
    gm = Part("Leisure_GameRoom_Fill")
    gx0, gx1, gy0, gy1 = -127.4, -72.6, -409.4, -344.6
    for row in range(2):
        for j in range(8):
            for s in (-1, 1):
                q = Vector((-100.0 + j * 2.6 - 9.0, -383.0 + row * 6.5 + s * 0.55, 0.0))   # (between the chess and the card tables)
                yaw = 0.0 if s > 0 else 180.0
                fwd = polar(1.0, yaw + 90.0)
                gm.box((q.x, q.y, 1.0), (1.0, 1.0, 2.0), "HullDark", yaw=math.radians(yaw))
                gm.screen((q + fwd * 0.53 + Vector((0, 0, 1.35))).to_tuple(), fwd, 0.8, 0.55, "arcade_%d" % (1 + (j + row + (s > 0)) % 3))
                gm.box((q + fwd * 0.46 + Vector((0, 0, 1.92))).to_tuple(), (0.9, 0.04, 0.16), rng.choice(("Strip_Amber", "Strip_Magenta", "Strip_Cyan")), yaw=math.radians(yaw))
                gm.box((q + fwd * 0.62 + Vector((0, 0, 0.95))).to_tuple(), (0.9, 0.3, 0.08), "HullMid", yaw=math.radians(yaw))
        lamp(ld["Lights"], "Light_O42_GameRoom_Row_%d" % row, (-100.0, -383.0 + row * 6.5, 4.0), 1200, (0.6, 0.7, 1.0), radius=0.5)
    for i in range(4):                                                               # a lounge corner with a big screen
        b = (-80.0 - (i % 2) * 4.0, -404.0 + (i // 2) * 4.0, 0.0)
        place("Prop_Sofa_01", ld["Dress"], b, 0.0 if i < 2 else 180.0, label="Leisure_GameRoom_Sofa_%d" % i)
        marker(ld["Markers"], "Sit_GameRoom_%d" % i, (b[0], b[1], 0.45), 0.0 if i < 2 else 180.0)
    gm.screen((-73.2, -402.0, 4.0), (-1, 0, 0), 9.6, 5.4, "arcade_1")
    for z, m in ((2.6, "Strip_Cyan"), (6.2, "Strip_Magenta")):
        for (a, b) in (((gx0, gy0), (gx1, gy0)), ((gx0, gy1), (gx1, gy1)), ((gx0, gy0), (gx0, gy1))):
            d = Vector((b[0] - a[0], b[1] - a[1], 0))
            gm.box(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, z), (d.length, 0.08, 0.12), m, yaw=math.atan2(d.y, d.x))
    for (a, b) in (((gx0 + 1, gy0 + 1), (gx1 - 1, gy0 + 1)), ((gx0 + 1, gy1 - 1), (gx1 - 1, gy1 - 1)), ((gx0 + 1, gy0 + 1), (gx0 + 1, gy1 - 1)), ((gx1 - 1, gy0 + 1), (gx1 - 1, gy1 - 1))):
        d = Vector((b[0] - a[0], b[1] - a[1], 0))
        gm.box(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 9.2), (d.length, 1.2, 0.06), "Strip_Cyan", yaw=math.atan2(d.y, d.x))
    for i in range(6):                                                               # pendants over the chess and card tables
        q = Vector((-112.0 + (i % 3) * 12.0, -395.0 if i < 3 else -364.0, 0.0))
        gm.beam((q.x, q.y, 9.6), (q.x, q.y, 3.6), 0.04, "Rail")
        gm.cyl((q.x, q.y, 3.1), 0.6, 0.2, 0.5, "Lamp", seg=8)
        lamp(ld["Lights"], "Light_O42_GameRoom_Pendant_%d" % i, (q.x, q.y, 2.9), 450, (1.0, 0.75, 0.5), radius=0.3)
    gm.finish(ld["Dress"], nocol=True)
    for o in ld["Lights"].objects:
        pass
    for o in ld["Lights"].objects:                                                   # the old ceiling lights: lower, softer
        if o.name.startswith("Light_O42_EventHorizon_") and o.name[-1].isdigit() and len(o.name) == len("Light_O42_EventHorizon_0"):
            o.location.z = 6.5
            o.data.energy = 1200
    lamp(ld["Lights"], "Light_O42_EventHorizon_Sign_Accent", (60.0, -376.0, 0.5), 8000, MAGENTA, kind="SPOT", rot=(math.radians(-60), 0, math.radians(-90)), radius=0.3)
    # ---- the Kessler Spire: propaganda on the gate wall, the restricted panel
    kd = D["KesslerSpire"]
    k_scr = Part("Spire_Screens")
    for y, cell in ((-40.0, "kessler_dig"), (40.0, "kessler_prosper"), (-16.0, "spire_gate")):
        k_scr.screen((349.6, y, 9.0 if abs(y) > 20 else 4.0), (-1, 0, 0), 9.6 if abs(y) > 20 else 3.2, 5.4 if abs(y) > 20 else 1.8, cell)
    k_scr.finish(kd["Dress"], nocol=True)
    # ---- the Underdecks: the Backwash's crude board by its passage, warnings at the stair
    ud = D["Underdecks"]
    u_scr = Part("Underdecks_Screens")
    u_scr.screen((-198.0, -204.4, UD + 3.0), (0, -1, 0), 4.8, 2.7, "backwash")
    u_scr.screen((-11.0, -128.0, UD + 3.5), (1, 0, 0), 3.2, 1.8, "warn_atmos")
    u_scr.screen(tuple(polar(292.3, 230.0, UD + 4.0)), polar(1.0, 230.0), 3.2, 1.8, "warn_airlock")
    u_scr.finish(ud["Dress"], nocol=True)
    # ---- the Homestead Terraces: the residents' board
    hd = D["ResidentialRing"]
    h_scr = Part("Homestead_Screens")
    h_scr.screen((-341.6, 20.0, 5.0), (1, 0, 0), 6.4, 3.6, "residential_notice")
    h_scr.screen((-341.6, -20.0, 5.0), (1, 0, 0), 6.4, 3.6, "ad_lumen")
    h_scr.finish(hd["Dress"], nocol=True)
    # ---- the tram platforms: the line's map at each
    for n, (a, title) in enumerate(STATIONS, 1):
        ring_scr.screen(polar(R_TRAM + 9.9, a + 2.0, TRAM_Z + 2.2).to_tuple(), polar(-1.0, a + 2.0), 3.2, 1.8, "tram_map")
    ring_scr.finish(K["Dress"], nocol=True)
    c_scr.finish(cc["Dress"], nocol=True)
    # ---- content on every pack screen nothing gave content yet
    done = 0
    for d, th in THEMES.items():
        coll = bpy.data.collections.get("O42_" + d)
        if coll is None:
            continue
        part = Part(d + "_PackScreens")
        for ob in coll.all_objects:
            if ob.type != "MESH" or ob.get("screened"):
                continue
            src = ob.data.get("sfw_source", "")
            if not src.startswith(SCREENED):
                continue
            cell = rng.choice(th)
            if "NoticeBoard" in ob.name:
                cell = ("news", "district_map", "tram_map", "civic_notice")[done % 4]
            if screen_on(part, ob, cell):
                done += 1
        part.finish(D[d]["Dress"], nocol=True)
    print("[o42] pack screens given content:", done)
