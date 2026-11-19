## Outpost-42 stage 1c: the NEON pass (exec'd by tools/blender/outpost42_city_build.py; its "neon" step, after the
## districts and the extras). Cyberpunk under perpetual station night, still a station in space:
##   the corporate top (the Kessler Spire, the Civic Quarter): cold clean gleam -- icy light, ice-tinted facades,
##     giant Kessler holo-logos, security drones;
##   the Commerce Ring: dense neon streets -- stacked and blade signs on every building, giant holo-ads over Market
##     Street, cables strung across it with lanterns, street-food stalls, vending machines, puddles;
##   the Leisure Deck: nightlife -- the Event Horizon's and the Gambit Lounge's neon, club lights, a glowing arboretum;
##   the Underdecks: the sleaziest -- flickering broken neon, red and purple light, steam;
##   the Residential Ring: coloured window light, small neon at its shops; the Arrival Docks: industrial signage;
##   the boulevards, the Concourse, the ring: neon over their shopfronts, holo-ads drifting over them;
##   everywhere: glossy floors, the light rig re-tinted for night, haze (fog-volume markers for Godot; render-only
##   volumes for the review renders).
## Animate-ready: materials O42_NeonFlicker* (flicker), O42_HoloAd (scroll), O42_HoloLogo (pulse) carry "o42_anim";
## floating holograms and drones are their own objects with "o42_anim" (rotate / hover) for Godot to drive.

FOOD = ["noodles", "ramen", "dumplings", "diner", "noodlebar", "synthsake", "bar", "drinks"]
SHOPS = ["cyberware", "implants", "pawn", "tattoo", "repairs", "clinic", "credits", "open", "lucky", "karaoke", "pixel", "zerog", "void", "hotel", "rooms"]
VERT = ["v_ramen", "v_hotel", "v_bar", "v_noodle", "v_clinic", "v_chrome", "v_lucky", "v_open", "v_dive", "v_sake", "v_pawn", "v_club"]
ICE = (0.62, 0.80, 1.0)
NEON_COLS = {"pink": (1.0, 0.25, 0.65), "cyan": (0.30, 0.85, 1.0), "amber": (1.0, 0.62, 0.22), "violet": (0.65, 0.35, 1.0)}


def holo_panel(coll, name, c, facing, w, cell, anim="scroll", logo=False):
    """A floating hologram (its own object: Godot animates it): two faces back to back."""
    p = Part(name)
    f = Vector(facing).normalized()
    if logo:
        p.neon((0, 0, 0), f, w, cell, m="HoloLogo")
        p.neon((0, 0, 0), -f, w, cell, m="HoloLogo")
    else:
        p.screen((0, 0, 0), f, w, w * 0.5625, cell, m="HoloAd")
        p.screen((0, 0, 0), -f, w, w * 0.5625, cell, m="HoloAd")
    ob = p.finish(coll, nocol=True)
    ob.location = c
    ob.visible_shadow = False
    ob["o42_anim"] = anim
    return ob


def drone(coll, name, at, yaw=0.0):
    """A security drone: a flattened body, four rotor rings, a red eye, a lamp under it (Godot hovers it)."""
    p = Part(name)
    p.ball((0, 0, 0), 0.55, "Drone", subd=2, squash=0.45)
    for k in range(4):
        a = 45 + k * 90
        q = polar(0.95, a, 0.05)
        p.beam((0, 0, 0.05), q, 0.08, "HullDark")
        p.sector((q.x, q.y), 0.32, 0.42, 0, 2 * math.pi, 0.05, 0.12, "HullDark", seg=10)
    p.box((0, 0.48, 0.0), (0.18, 0.06, 0.1), "Light_Red")
    p.cyl((0, 0, -0.3), 0.12, 0.12, 0.08, "Strip_Cyan", seg=8)
    ob = p.finish(coll, nocol=True)
    ob.location = at
    ob.rotation_euler = (0, 0, math.radians(yaw))
    ob["o42_anim"] = "hover"
    return ob


def puddles(p, centers, rr=(0.8, 3.0)):
    for c in centers:
        r = rng.uniform(*rr)
        n = 9
        pts = []
        for k in range(n):
            a = 2 * math.pi * k / n
            q = r * rng.uniform(0.6, 1.15)
            pts.append(Vector((c.x + q * math.cos(a), c.y + q * 0.7 * math.sin(a), 0.012)))
        p.poly(pts, "Puddle")


def cable(p, a, b, sag, lanterns=0):
    a, b = Vector(a), Vector(b)
    pts = [a.lerp(b, t / 6) - Vector((0, 0, sag * 4 * (t / 6) * (1 - t / 6))) for t in range(7)]
    for i in range(6):
        p.beam(pts[i], pts[i + 1], 0.05, "Rail")
    for k in range(lanterns):
        t = (k + 1) / (lanterns + 1)
        q = a.lerp(b, t) - Vector((0, 0, sag * 4 * t * (1 - t) + 0.3))
        p.box(q.to_tuple(), (0.3, 0.3, 0.45), rng.choice(("Strip_Amber", "Strip_Magenta", "Strip_Cyan", "Light_Red")))


def stall(p, lit, coll, M, at, facing, cell, name):
    """A street-food stall: a counter cart, a canopy, a neon sign, steam, a warm light."""
    f = polar(1.0, facing + 90.0)
    rt = polar(1.0, facing)
    y = math.radians(facing)
    c = Vector(at)
    p.box((c.x, c.y, 0.55), (2.6, 1.2, 1.1), "HullMid", yaw=y)
    p.box((c.x, c.y, 1.12), (2.8, 1.3, 0.06), "Wood", yaw=y)
    for s in (-1, 1):
        q = c + rt * s * 1.3 - f * 0.5
        p.beam((q.x, q.y, 0.0), (q.x, q.y, 2.6), 0.08, "Rail")
    p.box((c - f * 0.1).to_tuple()[:2] + (2.7,), (3.2, 1.9, 0.08), rng.choice(("Cloth_Red", "Cloth_Kessler", "Cloth_Blue")), yaw=y)
    lit.neon((c + f * 0.7 + Vector((0, 0, 3.05))).to_tuple(), f, 2.4, cell)
    for k in range(3):
        lit.box((c + rt * (k - 1) * 0.7 + Vector((0, 0, 1.2))).to_tuple(), (0.4, 0.4, 0.15), "Strip_Amber", yaw=y)
    lamp(coll, "Light_O42_%s" % name, (c + f * 1.0 + Vector((0, 0, 2.3))).to_tuple(), 500, (1.0, 0.6, 0.35), radius=0.3)
    marker(M, "Steam_%s" % name, (c.x, c.y, 1.3), 0.0, size=0.5)
    marker(M, "NPC_StreetVendor_%s" % name.split("_")[-1], (c - f * 1.2).to_tuple(), facing)


def dress_building(lit, lights, bx, density, cells_h, cells_v, light_cols, flicker=False, tubes=False):
    """Neon on one building's front: a sign over the shopfront, blade signs, stacked signs higher up."""
    _, c, w, d, h, face, ground = bx
    f = polar(1.0, face + 90.0)
    rt = polar(1.0, face)
    front = c + f * (d / 2 + 0.12)
    mh = "NeonFlicker" if flicker else "Neon"
    mv = "NeonFlickerV" if flicker else "NeonV"
    if rng.random() < density:
        lit.neon((front + Vector((0, 0, 5.5))).to_tuple(), f, min(w * 0.55, 7.0), rng.choice(cells_h), m=mh)
    if rng.random() < density * 0.9 and h > 10:
        s = rng.choice((-1, 1))
        q = front + rt * s * (w / 2 - 0.9) + f * 1.0
        z = rng.uniform(6.5, min(h - 6.0, 12.0))
        lit.neon((q.x, q.y, z + 3.0), rt, rng.uniform(1.1, 1.5), rng.choice(cells_v), m=mv, vertical=True, double=True)
        lit.beam((q - f * 1.0 + Vector((0, 0, z + 0.4))).to_tuple(), (q + Vector((0, 0, z + 0.4))).to_tuple(), 0.06, "Rail")
        lit.beam((q - f * 1.0 + Vector((0, 0, z + 5.6))).to_tuple(), (q + Vector((0, 0, z + 5.6))).to_tuple(), 0.06, "Rail")
    if rng.random() < density * 0.7 and h > 14:
        q = front + rt * rng.uniform(-w / 4, w / 4) + f * 0.05
        lit.neon((q.x, q.y, rng.uniform(9.0, h - 3.0)), f, min(w * 0.45, 6.0), rng.choice(cells_h), m=mh)
    if tubes and rng.random() < density * 0.6:                       # neon tubes up the front corners, along the roofline
        col = rng.choice(("Strip_Magenta", "Strip_Cyan", "Strip_Amber"))
        for s in (-1, 1):
            q = front + rt * s * (w / 2 - 0.1)
            lit.box((q.x, q.y, (5.0 + h) / 2), (0.12, 0.12, h - 5.0), col)
        lit.box((front.x, front.y, h - 0.4), (w, 0.12, 0.12), col, yaw=math.radians(face))
    if light_cols and rng.random() < density * 0.4:
        q = front + f * 2.2
        lamp(lights, "Light_O42_Neon_%04d" % rng.randint(0, 9999), (q.x, q.y, 4.4), 700, rng.choice(light_cols), radius=0.4)


def neon_pass():
    for nm in ("HoloAd", "HoloLogo", "Neon", "NeonV", "NeonFlicker", "NeonFlickerV"):
        mat(nm).use_backface_culling = True         # (each hologram face reads right from its own side only)
    # ---------------------------------------------------------------- night: the light rig, the floors
    for o in list(SC.objects):
        if o.type != "LIGHT":
            continue
        if o.name == "RO_Sun":
            o.data.energy = 0.55
            continue
        if not o.name.startswith("Light_O42_") or o.data.type == "SUN":
            continue
        dist = o.users_collection[0].name.split("_")[0] if o.users_collection else ""
        e = o.data.energy
        if dist == "CommerceRing" and ("_Street_" in o.name):
            o.data.color = list(NEON_COLS.values())[hash(o.name) % 4]
            o.data.energy = e * 0.55
        elif dist in ("CivicQuarter", "KesslerSpire"):
            o.data.color = ICE
            o.data.energy = e * 0.75
        elif dist == "Underdecks":
            o.data.color = (1.0, 0.18, 0.22) if hash(o.name) % 2 else (0.62, 0.22, 1.0)
            o.data.energy = e * 2.6
        elif dist in ("Boulevards", "RingPromenade"):
            o.data.color = (0.85, 0.45, 1.0) if hash(o.name) % 3 == 0 else (0.45, 0.8, 1.0) if hash(o.name) % 3 == 1 else (1.0, 0.7, 0.45)
            o.data.energy = e * 0.5
        elif dist in ("GrandConcourse", "ResidentialRing", "AcademyWing", "LeisureDeck"):
            o.data.energy = e * 0.6
    for nm in ("Floor", "FloorDark", "Deck", "DeckBlue", "DeckMarble", "FloorInlay"):
        bsdf = next(n for n in mat(nm).node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Roughness"].default_value = 0.1 if nm != "DeckMarble" else 0.05
        try:
            bsdf.inputs["Specular IOR Level"].default_value = 0.75
        except KeyError:
            pass
    # ---------------------------------------------------------------- the inner districts' buildings
    per = {"Commerce": (0.95, FOOD + SHOPS, VERT, list(NEON_COLS.values())), "Residential": (0.35, ["rooms", "open", "ramen", "noodles", "clinic", "dumplings", "bar", "karaoke", "lucky"], VERT, [NEON_COLS["pink"], NEON_COLS["violet"], NEON_COLS["amber"]]),
           "Civic": (0.18, ["security", "council", "kessler", "outpost"], [], [ICE]), "Academy": (0.06, ["open", "outpost"], [], [ICE])}
    parts = {}
    for bx in BUILDINGS:
        pre = bx[0]
        if pre not in per:
            continue
        dname = {"Commerce": "CommerceRing", "Residential": "ResidentialRing", "Civic": "CivicQuarter", "Academy": "AcademyWing"}[pre]
        if pre not in parts:
            parts[pre] = (Part(pre + "_Neon"), dname)
        dens, ch, cv, lc = per[pre]
        dress_building(parts[pre][0], D[dname]["Lights"], bx, dens, ch, cv or VERT, lc, tubes=pre in ("Commerce", "Residential"))
    # ---------------------------------------------------------------- COMMERCE: holo-ads, cables, stalls, puddles, vending
    K = D["CommerceRing"]
    cp = parts["Commerce"][0]
    street = Part("Commerce_NeonStreet")
    for i, a in enumerate(range(16, 80, 8)):
        q = polar(183.0, a, rng.uniform(11.0, 15.0))
        holo_panel(K["Dress"], "Commerce_HoloAd_%d" % i, q, polar(1.0, a + 90.0 * (1 if i % 2 else -1)), rng.uniform(8.0, 11.0),
                   rng.choice(screen_cells("ad_")), anim="scroll")
    for a in range(12, 82, 5):
        cable(street, polar(176.5, a, rng.uniform(8.5, 11.0)), polar(189.5, a + rng.uniform(-1.5, 1.5), rng.uniform(8.5, 11.0)), 1.2, lanterns=3)
    for a in range(14, 80, 11):
        cable(street, polar(114.5, a, 8.0), polar(125.5, a + 1.0, 8.5), 0.8, lanterns=2)
        cable(street, polar(238.5, a, 9.0), polar(250.5, a - 1.0, 9.0), 0.9, lanterns=2)
    for i, a in enumerate((18.0, 29.0, 52.0, 61.0, 70.0, 38.0)):
        s = 1 if i % 2 else -1
        stall(street, cp, K["Lights"], K["Markers"], polar(183.0 + s * 5.4, a), a + 90.0 + (180.0 if s > 0 else 0.0), rng.choice(FOOD), "Commerce_FoodStall_%d" % (i + 1))
    for i, a in enumerate(range(20, 76, 7)):
        ob = place("Prop_Vending_Machine_0%d" % (1, 3, 4, 5)[i % 4], K["Dress"], polar(175.2 if i % 2 else 190.8, a).to_tuple(), a + (90 if i % 2 else -90), label="Commerce_NeonVending_%d" % i)
        screen_on(cp, ob, rng.choice(screen_cells("ad_")))
    pc = []
    for k in range(70):
        r = rng.choice((183.0, 183.0, 120.0, 245.0))
        a = rng.uniform(12.0, 78.0)
        pc.append(polar(r + rng.uniform(-5.0, 5.0), a))
    for k in range(20):
        pc.append(polar(rng.uniform(80.0, 285.0), 45.0 + rng.uniform(-1.5, 1.5)))
    puddles(street, pc)
    street.finish(K["Arch"], nocol=True)
    # ---------------------------------------------------------------- THE CORPORATE TOP: the Spire and the Civic Quarter
    S = D["KesslerSpire"]
    for i in range(3):
        a = 30 + i * 120
        holo_panel(S["Dress"], "Spire_HoloLogo_%d" % i, polar(24.0, a, 78.0, (430.0, 0.0)), polar(1.0, a), 34.0, "logo_kessler", anim="rotate", logo=True)
    sp_lit = Part("Spire_Neon")
    sp_lit.neon((347.6, 0.0, 22.5), (-1, 0, 0), 18.0, "kessler")
    for i, q in enumerate(((336.0, -16.0, 9.0), (336.0, 16.0, 10.0), (342.0, 0.0, 15.0), (322.0, -20.0, 7.0))):
        drone(S["Dress"], "Spire_Drone_%d" % (i + 1), q, 90.0)
        marker(S["Markers"], "Drone_Spire_%d" % (i + 1), q, 270.0, anim="hover", radius=6.0)
    for i in range(6):
        a = i * 60.0
        lamp(S["Lights"], "Light_O42_Spire_IceBeam_%d" % i, polar(29.0, a, 6.5, (430.0, 0.0)).to_tuple(), 80000, ICE, kind="SPOT", rot=(0, 0, 0), radius=0.3)
        S["Lights"].objects["Light_O42_Spire_IceBeam_%d" % i].rotation_euler = (math.radians(180), 0, 0)
    sp_lit.finish(S["Dress"], nocol=True)
    for ob in S["Arch"].objects:                      # the tower's windows: cold
        if ob.type == "MESH" and ob.name.startswith("Spire_Lit"):
            for i, m in enumerate(ob.data.materials):
                if m and m.name == "O42_Window_Warm":
                    ob.data.materials[i] = mat("Window_Cool")
    C = D["CivicQuarter"]
    holo_panel(C["Dress"], "Civic_HoloLogo", polar(183.0, 135.0, 24.0), polar(1.0, 135.0), 22.0, "logo_kessler", anim="rotate", logo=True)
    holo_panel(C["Dress"], "Civic_HoloLogo_Outpost", polar(140.0, 135.0, 18.0), polar(1.0, 135.0), 14.0, "logo_outpost", anim="rotate", logo=True)
    for i in range(6):
        q = polar(183.0 + rng.uniform(-30, 30), 105.0 + i * 12.0, rng.uniform(9.0, 15.0))
        drone(C["Dress"], "Civic_Drone_%d" % (i + 1), q.to_tuple(), rng.uniform(0, 360))
        marker(C["Markers"], "Drone_Civic_%d" % (i + 1), q.to_tuple(), 0.0, anim="hover", radius=10.0)
    # ---------------------------------------------------------------- THE BOULEVARDS: neon over the shopfronts, holo-ads drifting
    B = D["Boulevards"]
    bp = Part("Spoke_Neon")
    a0 = math.sqrt(R_CON ** 2 - FAC ** 2) + 1.0
    a1 = math.sqrt(R_IN ** 2 - FAC ** 2)
    for k in SPOKES:
        ax, pp = spoke_frame(k)
        for side in (1, -1):
            for n, along in enumerate(range(int(a0) + 18, int(a1) - 16, 30)):
                if abs(along - 182.0) < 14:
                    continue
                f = sp(k, along, side * (FAC - 0.45))
                inward = -side * pp
                bp.neon((f + inward * 0.05 + Vector((0, 0, 5.4))).to_tuple(), inward, 6.0, rng.choice(FOOD + SHOPS))
                if n % 2 == 0:
                    q = f + inward * 1.2 + ax * 5.5
                    bp.neon((q.x, q.y, 11.0), ax, 1.3, rng.choice(VERT), vertical=True, double=True)
        for i, along in enumerate(range(int(a0) + 40, int(a1), 60)):
            holo_panel(B["Dress"], "Spoke_%s_HoloAd_%d" % (k, i), sp(k, along, 0.0, 13.0), ax * (1 if i % 2 else -1), 7.0, rng.choice(screen_cells("ad_") + screen_cells("kessler_")))
    bp.finish(B["Dress"], nocol=True)
    # ---------------------------------------------------------------- THE CONCOURSE: holo-ads orbiting the Orrery, a magenta ring
    G = D["GrandConcourse"]
    for i in range(4):
        a = 45 + i * 90
        holo_panel(G["Dress"], "Concourse_HoloAd_%d" % i, polar(31.0, a, 12.5), polar(1.0, a), 8.0, rng.choice(("logo", "welcome", "ad_starlane", "kessler_ashfall")), anim="rotate")
    gl = Part("Concourse_Neon")
    gl.sector((0, 0), 56.15, 56.35, 0, 2 * math.pi, GAL - 0.95, GAL - 0.8, "Strip_Magenta", seg=72)
    gl.sector((0, 0), 63.15, 63.35, 0, 2 * math.pi, 2 * GAL - 0.95, 2 * GAL - 0.8, "Strip_Cyan", seg=72)
    for cell, a in (("drinks", 202.5), ("open", 157.5), ("credits", 67.5)):
        gl.neon(polar(70.6, a, 7.0).to_tuple(), polar(-1.0, a), 5.0, cell)
    gl.finish(G["Dress"], nocol=True)
    # ---------------------------------------------------------------- THE LEISURE DECK: nightlife
    Lz = D["LeisureDeck"]
    ll = Part("Leisure_Neon")
    ll.neon((71.2, -376.0, 9.0), (-1, 0, 0), 14.0, "eventhorizon")
    ll.neon((71.2, -362.0, 4.8), (-1, 0, 0), 4.0, "drinks")
    ll.neon((71.2, -390.0, 4.8), (-1, 0, 0), 4.0, "karaoke")
    ll.neon((-71.2, -376.0, 9.0), (1, 0, 0), 10.0, "gambit")
    ll.neon((-71.2, -362.0, 4.8), (1, 0, 0), 4.0, "arcade")
    ll.neon((-71.2, -390.0, 4.8), (1, 0, 0), 4.0, "pixel")
    for i, (q, col) in enumerate((((84.0, -396.0, 9.0), (1.0, 0.2, 0.7)), ((92.0, -396.0, 9.0), (0.3, 0.6, 1.0)), ((100.0, -380.0, 9.0), (0.6, 0.3, 1.0)), ((86.0, -370.0, 9.0), (0.2, 1.0, 0.8)))):
        lamp(Lz["Lights"], "Light_O42_EventHorizon_Club_%d" % i, q, 6000, col, kind="SPOT", rot=(math.radians(20 * (1 if i % 2 else -1)), 0, 0), radius=0.2)
    pk = Vector((0.0, -405.0, 0.0))
    for i in range(46):                                   # the arboretum glows at night: bioluminescent pods
        q = pk + polar(rng.uniform(6.0, 44.0), rng.uniform(0, 360))
        z = 0.45 if rng.random() < 0.6 else rng.uniform(2.0, 5.0)
        ll.ball((q.x, q.y, z), rng.uniform(0.12, 0.32), rng.choice(("Glow_Bio", "Glow_Bio", "Strip_Cyan", "Strip_Magenta")), subd=1)
    for i in range(6):
        q = pk + polar(rng.uniform(12.0, 38.0), i * 60.0 + 15.0)
        lamp(Lz["Lights"], "Light_O42_Arboretum_Glow_%d" % i, (q.x, q.y, 1.2), 900, (0.3, 1.0, 0.75) if i % 2 else (0.4, 0.6, 1.0), radius=0.6)
    lamp(Lz["Lights"], "Light_O42_Arboretum_Pond", (16.0, -417.0, 0.2), 1500, (0.2, 0.8, 1.0), radius=2.0)
    ll.finish(Lz["Dress"], nocol=True)
    # ---------------------------------------------------------------- THE UNDERDECKS: flickering, broken, red and purple
    U = D["Underdecks"]
    ul = Part("Underdecks_Neon")
    ul.neon((-175.0, -145.6, UD + 7.6), (0, -1, 0), 10.0, "backwash", m="NeonFlicker")
    for i, (cell, q) in enumerate((("pawn", (-195.0, -192.0)), ("implants", (-181.0, -192.0)), ("cyberware", (-167.0, -192.0)), ("rooms", (-153.0, -192.0)),
                                    ("credits", (-195.0, -168.0)), ("open", (-181.0, -168.0)), ("tattoo", (-167.0, -168.0)), ("lucky", (-153.0, -168.0)))):
        ul.neon((q[0], q[1] - 0.6, UD + 4.3), (0, -1, 0), 3.6, cell, m="NeonFlicker")
    for i, a in enumerate((190.0, 206.0, 232.0, 250.0, 262.0)):
        ul.neon(polar(293.0, a, UD + 4.0).to_tuple(), polar(1.0, a), 1.3, rng.choice(("v_dive", "v_chrome", "v_open", "v_pawn")), m="NeonFlickerV", vertical=True)
        lamp(U["Lights"], "Light_O42_Underdecks_Neon_%d" % i, polar(296.0, a, UD + 3.0).to_tuple(), 700, (1.0, 0.15, 0.25) if i % 2 else (0.6, 0.2, 1.0), radius=0.3)
    for i in range(4):
        lamp(U["Lights"], "Light_O42_Underdecks_Backwash_Red_%d" % i, (-195.0 + i * 14.0, -175.0, UD + 6.0), 1500, (1.0, 0.12, 0.25) if i % 2 else (0.55, 0.18, 1.0), radius=0.4)
    ul.finish(U["Dress"], nocol=True)
    # ---------------------------------------------------------------- THE DOCKS: strong industrial signage
    Dk = D["ArrivalDocks"]
    dl = Part("Docks_Neon")
    dl.neon((0.0, 373.0, 46.0), (0, 1, 0), 40.0, "arrivals")
    for s in (-1, 1):
        dl.neon((s * 119.2, 486.0, 46.0), (-s, 0, 0), 34.0, "outpost")
    dl.finish(Dk["Dress"], nocol=True)
    for i, q in enumerate(((-30.0, 560.0, 18.0), (40.0, 420.0, 14.0))):
        drone(Dk["Dress"], "Docks_Drone_%d" % (i + 1), q, 180.0)
        marker(Dk["Markers"], "Drone_Docks_%d" % (i + 1), q, 180.0, anim="hover", radius=8.0)
    # ---------------------------------------------------------------- THE RING: blade signs between the gates
    R = D["RingPromenade"]
    rl = Part("Ring_Neon")
    for i in range(0, 360, 20):
        if any(abs(((i - a + 180) % 360) - 180) < 7 for a in list(SPOKES.values()) + QUAD_GATES):
            continue
        rl.neon(polar(R_IN + 1.6, i, 9.0).to_tuple(), polar(1.0, i + 90.0), 1.3, rng.choice(VERT), vertical=True, double=True)
        rl.beam(polar(R_IN, i, 6.6), polar(R_IN + 1.6, i, 6.6), 0.06, "Rail")
    rl.finish(R["Dress"], nocol=True)
    # ---------------------------------------------------------------- the city's neon parts
    for pre, (p, dname) in parts.items():
        p.finish(D[dname]["Dress"], nocol=True)
    # ---------------------------------------------------------------- haze: fog-volume markers (Godot) + render-only volumes
    fogs = {"CommerceRing": ((155.0, 155.0, 14.0), (270.0, 270.0, 28.0), 0.006, (0.95, 0.85, 1.0)),
            "ResidentialRing": ((-155.0, -155.0, 14.0), (270.0, 270.0, 28.0), 0.004, (0.9, 0.85, 1.0)),
            "CivicQuarter": ((-155.0, 155.0, 14.0), (270.0, 270.0, 28.0), 0.0025, (0.85, 0.92, 1.0)),
            "AcademyWing": ((155.0, -155.0, 14.0), (270.0, 270.0, 28.0), 0.0025, (0.9, 0.9, 1.0)),
            "GrandConcourse": ((0.0, 0.0, 30.0), (150.0, 150.0, 60.0), 0.0018, (0.95, 0.9, 1.0)),
            "LeisureDeck": ((0.0, -465.0, 15.0), (262.0, 270.0, 30.0), 0.004, (1.0, 0.85, 1.0)),
            "Underdecks": ((-120.0, -200.0, -7.2), (340.0, 300.0, 10.0), 0.02, (1.0, 0.75, 0.8)),
            "ArrivalDocks": ((0.0, 460.0, 27.0), (240.0, 300.0, 56.0), 0.003, (0.85, 0.92, 1.0)),
            "KesslerSpire": ((420.0, 0.0, 40.0), (180.0, 150.0, 80.0), 0.0025, (0.85, 0.92, 1.0)),
            "Boulevards": ((0.0, 0.0, 12.0), (580.0, 580.0, 24.0), 0.002, (0.95, 0.9, 1.0))}
    for d, (c, size, dens, col) in fogs.items():
        marker(D[d]["Markers"], "FogVolume_%s" % d, c, 0.0, size=4.0, kind="CUBE", extents=list(size), density=dens, albedo=list(col))
        if d == "Boulevards":
            continue                                  # (the marker only: a render volume that size would fog the districts twice)
        me = bpy.data.meshes.new("RO_Fog_" + d)
        import bmesh as _bm
        bm = _bm.new()
        _bm.ops.create_cube(bm, size=1.0)
        bm.to_mesh(me)
        bm.free()
        fm = bpy.data.materials.new("RO_Fog_" + d)
        fm.use_nodes = True
        nt = fm.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        vol = nt.nodes.new("ShaderNodeVolumePrincipled")
        vol.inputs["Density"].default_value = dens
        vol.inputs["Color"].default_value = (*col, 1.0)
        nt.links.new(vol.outputs["Volume"], out.inputs["Volume"])
        me.materials.append(fm)
        ob = bpy.data.objects.new("RO_Fog_" + d, me)
        ob.location = c
        ob.scale = size
        RENDER.objects.link(ob)
    print("[o42] neon: %d buildings dressed" % len(BUILDINGS))
