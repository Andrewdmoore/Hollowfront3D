## Outpost-42 stage 1b: the Arrival Docks (exec'd by tools/blender/outpost42_city_build.py, after its helpers).
## The hangar (|x| < 120, y 372..600, 56 m high) is OPEN TO SPACE along its whole north side behind a blue shield;
## Bay 1 (west) holds a heavy freighter, Bay 2 (east) a drop ship, the pad in the middle the Ashfall shuttle; a courier
## flies in through the shield and a drop ship leaves. Cargo stacks, overhead cranes, loading gantries, fuel lines,
## catwalks, control booths with live screens, bay and lane markings; customs, the ship terminal (south-west) and the
## ceremony stage (south-east) dressed.

HW, H0, H1 = 120.0, 372.0, 600.0


def gantry_tower(p, lit, c, h, w=6.0):
    """A loading gantry: four legs, cross braces, a deck at h with railings, a ladder."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.beam((c.x + sx * w / 2, c.y + sy * w / 2, 0.0), (c.x + sx * w / 2, c.y + sy * w / 2, h), 0.4, "Hazard")
        p.beam((c.x + sx * w / 2, c.y - w / 2, 0.5), (c.x + sx * w / 2, c.y + w / 2, h - 0.5), 0.2, "HullDark")
        p.beam((c.x - w / 2, c.y + sx * w / 2, 0.5), (c.x + w / 2, c.y + sx * w / 2, h - 0.5), 0.2, "HullDark")
    p.box((c.x, c.y, h), (w + 1.0, w + 1.0, 0.3), "Grate")
    for sx in (-1, 1):
        railing(p, (c.x - w / 2, c.y + sx * w / 2), (c.x + w / 2, c.y + sx * w / 2), h)
    lit.box((c.x, c.y, h - 0.3), (w + 1.0, 0.2, 0.15), "Strip_Amber")


def outline(lit, x0, y0, x1, y1, m="Hazard", t=0.5):
    for (a, b) in (((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))):
        d = Vector((b[0] - a[0], b[1] - a[1], 0))
        lit.box(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 0.025), (d.length + t, t, 0.03), m, yaw=math.atan2(d.y, d.x))


def docks():
    K = D["ArrivalDocks"]
    A, L, M, X = K["Arch"], K["Lights"], K["Markers"], K["Dress"]
    arch, lit, glass, roof = Part("Docks_Shell"), Part("Docks_Lit"), Part("Docks_Glass"), Part("Docks_Roof")
    scr, kit = Part("Docks_Screens"), Part("Docks_Equipment")
    k = "N"
    # ------------------------------------------------------------ customs hall (the neck): |x| < 44, ring .. y 372
    neck_floor(arch, k, MODULE_HALF[k], H0, m="Deck")
    for s in (-1, 1):
        wall_seg(arch, (s * 44.5, 316.0), (s * 44.5, H0), 0.0, 18.0, 1.0, "Hull")
        glass_wall(arch, glass, (s * 45.2, 326.0), (s * 45.2, 366.0), 4.0, 14.0, bay=5.0, transoms=(9.0,))
    roof.slab(-45.0, 316.0, 45.0, H0, 18.0, 19.0, "HullMid")
    for i in range(6):                                   # a ribbed ceiling
        arch.box((0, 322.0 + i * 9.0, 17.5), (88.0, 0.8, 1.0), "HullDark")
        lit.box((0, 322.0 + i * 9.0, 16.95), (60.0, 0.3, 0.1), "Strip_Cyan")
    for i, x in enumerate((-27.0, -9.0, 9.0, 27.0)):
        place("Bld_Portal_01", X, (x, 344.0, 0.0), 0.0, label="Docks_Customs_Scanner_%d" % (i + 1), nocol=False)
        marker(M, "NPC_CustomsOfficer_%d" % (i + 1), (x + 5.0, 350.0, 0.0), 180.0)
        arch.box((x + 5.0, 351.6, 0.55), (3.0, 1.0, 1.1), "HullMid")                       # the officer's desk
        place("Prop_Monitor_05", X, (x + 6.4, 352.3, 0.0), 180.0, label="Docks_Customs_Monitor_%d" % (i + 1))
        scr.screen((x + 5.0, 351.0, 1.45), (0, -1, 0), 0.9, 0.5, "customs")
        scr.screen((x, 344.0, 7.6), (0, 1, 0), 3.2, 1.8, rng.choice(("welcome", "logo", "customs")))
        lamp(L, "Light_O42_Docks_Scanner_%d" % (i + 1), (x, 344.0, 6.0), 1500, CYAN, radius=0.4)
    for x in (-36.0, -18.0, 0.0, 18.0, 36.0):
        place("Bld_Platform_Barrier_Long_01", X, (x, 336.0, 0.0), 90.0, label="Docks_Customs_Barrier_%d" % int(x + 50))
    for i, x in enumerate((-40.0, 40.0)):                # Kessler flags, the welcome boards
        arch.cyl((x, 368.0, 0.0), 0.12, 0.12, 12.0, "Gold", seg=6)
        arch.box((x + 1.2, 368.0, 10.0), (2.2, 0.06, 3.4), "Cloth_Kessler")
        scr.screen((x * 0.9, 371.3, 9.0), (0, -1, 0), 8.0, 4.5, ("arrivals", "welcome")[i])
        scr.screen((x * 0.9, 317.6, 9.0), (0, 1, 0), 8.0, 4.5, ("departures", "district_map")[i])
    for x in (-30.0, 30.0):
        scr.screen((x, 371.3, 3.2), (0, -1, 0), 3.2, 1.8, "warn_atmos" if x < 0 else "warn_gravity")
    sign(X, "Docks_Customs_Sign", "CUSTOMS", (0.0, 330.0, 12.0), 180.0, size=2.2, sub="ARRIVALS - PLEASE PRESENT YOUR PAPERS", m="SignCyan")
    # ------------------------------------------------------------ the hangar shell
    floor_tiles(arch, -HW, H0, HW, H1, 0.0, "DeckBlue", tile=12.0)
    for s in (-1, 1):
        wall_seg(arch, (s * (HW + 0.5), H0), (s * (HW + 0.5), H1), 0.0, 56.0, 1.0, "Hull")
        glass_wall(arch, glass, (s * (HW + 1.2), H0 + 14.0), (s * (HW + 1.2), H1 - 14.0), 24.0, 50.0, bay=10.0, transoms=(37.0,))
        wall_seg(arch, (s * 44.0, H0), (s * HW, H0), 0.0, 56.0, 1.0, "Hull")
        for y in range(int(H0) + 12, int(H1), 24):            # wall ribs
            arch.box((s * (HW - 0.4), y, 28.0), (1.4, 1.6, 56.0), "HullDark")
    wall_seg(arch, (-44.0, H0), (44.0, H0), 18.0, 56.0, 1.0, "Hull")
    # ------------------------------------------------------------ THE MOUTH: open to space, a shimmering blue shield
    arch.box((0.0, H1 + 1.5, 57.0), (2 * HW + 6, 5.0, 4.0), "HullDark")                       # the lintel
    for s in (-1, 1):
        arch.box((s * (HW + 1.5), H1 + 1.5, 27.5), (5.0, 5.0, 55.0), "HullDark")              # the jambs
        for z in range(3, 54, 6):
            lit.box((s * (HW - 1.2), H1 + 1.5, z), (0.3, 3.0, 1.4), "Light_Red" if s > 0 else "Light_Green")
        scr.screen((s * (HW - 2.6), H1 - 6.0, 4.0), (-s, -0.3, 0), 3.6, 2.0, "warn_shield")
        scr.screen((s * (HW - 2.6), H1 - 16.0, 4.0), (-s, 0, 0), 3.6, 2.0, "warn_traffic")
    for z in (0.15, 54.8):                                                                       # emitter bars
        lit.box((0.0, H1 + 0.2, z), (2 * HW, 0.6, 0.3), "Strip_Cyan")
    for s in (-1, 1):
        lit.box((s * (HW - 0.6), H1 + 0.2, 27.5), (0.3, 0.6, 54.0), "Strip_Cyan")
    for x in range(int(-HW) + 4, int(HW) - 3, 8):                                                        # hazard chevrons at the edge
        lit.poly([(x - 3.0, H1 - 5.0, 0.03), (x + 1.0, H1 - 5.0, 0.03), (x + 3.0, H1 - 1.0, 0.03), (x - 1.0, H1 - 1.0, 0.03)], "Hazard")
    field = Part("Docks_Shield")
    for i in range(12):                                                                          # panels: a faint shimmer
        x0 = -HW + i * 2 * HW / 12
        field.poly([(x0, H1 + 0.6, 0.0), (x0 + 2 * HW / 12, H1 + 0.6, 0.0), (x0 + 2 * HW / 12, H1 + 0.6, 55.0), (x0, H1 + 0.6, 55.0)][::-1], "ForceField")
    fo = field.finish(A, nocol=True)
    fo.visible_shadow = False
    fo["shield"] = True
    marker(M, "Shield_Docks", (0.0, H1 + 0.6, 27.5), 180.0, size=6.0, width=2 * HW, height=55.0)
    shield = lamp(L, "Light_O42_Docks_Shield", (0.0, H1 - 2.0, 27.0), 60000, (0.35, 0.6, 1.0), kind="AREA", rot=(math.radians(-90), 0, 0))
    shield.data.shape = "RECTANGLE"
    shield.data.size = 2 * HW
    shield.data.size_y = 54.0
    # ------------------------------------------------------------ the roof: hull bays, skylights, ribs, overhead cranes
    for i in range(8):
        y0 = H0 + i * (H1 - H0) / 8
        y1 = y0 + (H1 - H0) / 8
        if i % 2:
            glass.box((0.0, (y0 + y1) / 2, 56.4), (2 * HW, y1 - y0, 0.1), "GlassDome")
        else:
            roof.slab(-HW - 1, y0, HW + 1, y1, 56.0, 57.0, "HullMid")
        arch.box((0.0, y0, 54.5), (2 * HW, 1.6, 3.0), "HullDark")
    for s in (-1, 1):                                                                            # crane rails on the walls
        arch.box((s * (HW - 1.5), (H0 + H1) / 2, 40.0), (2.0, H1 - H0, 1.6), "HullDark")
    for i, y in enumerate((470.0, 548.0)):
        arch.box((0.0, y, 41.5), (2 * HW - 2.0, 3.0, 3.0), "Hazard")
        for s in (-1, 1):
            arch.box((s * (HW - 3.0), y, 40.6), (4.0, 5.0, 3.6), "HullDark")
        tx = (-58.0, 62.0)[i]
        arch.box((tx, y, 39.0), (6.0, 6.0, 3.0), "HullMid")
        arch.beam((tx, y, 37.5), (tx, y, 16.0 if i == 0 else 22.0), 0.15, "Rail")
        arch.box((tx, y, 15.4 if i == 0 else 21.4), (2.4, 2.4, 1.2), "Hazard")
        lit.box((tx, y, 37.3), (0.6, 0.6, 0.2), "Light_Red")
        marker(M, "Crane_%d" % (i + 1), (tx, y, 39.0), 0.0, rail_x=[-HW + 3, HW - 3])
    # ------------------------------------------------------------ catwalks (z 10) round the walls, stairs down
    CW = 10.0
    for s in (-1, 1):
        x = s * (HW - 2.0)
        for j in range(21):                                        # (the pack's bridge sections as the catwalk deck)
            place("Bld_Bridge_01", X, (x, H0 + 13.0 + j * 10.0, CW - 0.9), 0.0, scale=(0.36, 1.0, 1.0), label="Docks_Catwalk_%d_%02d" % ((s + 1) // 2, j), nocol=False)
        railing(arch, (x - s * 1.8, H0 + 8.0), (x - s * 1.8, H1 - 4.0), CW + 0.15, glass=None)
        for y in range(int(H0) + 16, int(H1) - 4, 16):
            arch.beam((x - s * 1.6, y, 0.0), (x - s * 1.6, y, CW), 0.3, "HullDark")
        stairs(arch, (s * (HW - 6.0), H0 + 44.0, 0.0), (0, -1, 0), 3.0, CW, 22.0, "Grate", steps=30, m_side="Hazard")
    for j in range(23):
        place("Bld_Bridge_01", X, (-HW + 7.0 + j * 10.27, H0 + 2.2, CW - 0.9), 90.0, scale=(0.36, 1.03, 1.0), label="Docks_Catwalk_S_%02d" % j, nocol=False)
    railing(arch, (-HW + 2.0, H0 + 4.0), (-46.0, H0 + 4.0), CW + 0.15)
    railing(arch, (46.0, H0 + 4.0), (HW - 2.0, H0 + 4.0), CW + 0.15)
    # control booths over the south wall's catwalk: glass fronts, desks, live screens
    for i, x in enumerate((-70.0, 70.0)):
        arch.box((x, H0 + 4.5, 15.0), (16.0, 8.0, 0.4), "HullDark")
        arch.box((x, H0 + 4.5, 20.4), (16.0, 8.0, 0.4), "HullDark")
        for sx in (-1, 1):
            arch.box((x + sx * 7.8, H0 + 4.5, 17.7), (0.4, 8.0, 5.0), "HullMid")
        glass.box((x, H0 + 8.4, 17.7), (15.6, 0.1, 5.0), "Glass")
        lit.box((x, H0 + 8.45, 15.35), (15.6, 0.1, 0.12), "Strip_Cyan")
        arch.box((x, H0 + 7.0, 15.9), (14.0, 1.2, 1.4), "HullDark")
        for j in range(3):                                           # (the pack's monitors at the controllers' seats)
            place("Prop_Monitor_05", X, (x - 4.0 + j * 4.0, H0 + 7.4, 15.2), 180.0, label="Docks_Booth_%d_Monitor_%d" % (i + 1, j))
        for j, cellname in enumerate(("control_radar", "control_status", "arrivals", "control_radar" if i else "departures")):
            scr.screen((x - 5.4 + j * 3.6, H0 + 6.6, 17.6), (0, 1, 0.25), 3.2, 1.8, cellname)
        stairs(arch, (x - 12.0 * (1 if x > 0 else -1), H0 + 2.2, CW), (1 if x > 0 else -1, 0), 2.4, 5.0, 4.0, "Grate", steps=12)
        lamp(L, "Light_O42_Docks_Booth_%d" % (i + 1), (x, H0 + 4.5, 19.0), 1500, (0.7, 0.9, 1.0), radius=0.5)
        marker(M, "NPC_DockController_%d" % (i + 1), (x, H0 + 4.0, 15.2), 0.0)
    sign(X, "Docks_Control_Sign", "DOCK CONTROL", (0.0, H0 + 0.8, 24.0), 180.0, size=1.6, m="SignCyan")
    # ------------------------------------------------------------ floor markings: bays, the pad, the walkway to customs
    outline(lit, -100.0, 440.0, -30.0, 592.0)
    outline(lit, 30.0, 450.0, 100.0, 592.0)
    for s in (-1, 1):                                                                            # the pedestrian walkway
        lit.box((s * 5.0, 412.0, 0.025), (0.4, 76.0, 0.03), "Strip_Cyan")
    for y in range(384, 446, 10):
        lit.poly([(-1.5, y + 2.5, 0.03), (0.0, y, 0.03), (1.5, y + 2.5, 0.03), (0.0, y + 1.0, 0.03)][::-1], "Strip_Cyan")
    for (bx, by, cellname) in ((-65.0, 595.0, "bay_1"), (65.0, 595.0, "bay_2")):
        t = text_mesh(cellname.upper().replace("_", " "), 9.0, X, "Docks_Floor_%s" % cellname, (bx, 452.0 if bx < 0 else 462.0, 0.04), m="Hazard", extrude=0.0, rot_x=0.0)
        scr.screen((bx, H1 - 1.0, 30.0) if False else (bx * 1.0, 598.0, 46.0), (0, -1, 0), 12.0, 6.75, cellname)
    for s in (-1, 1):
        scr.screen((s * (HW - 0.2), 440.0, 18.0), (-s, 0, 0), 12.0, 6.75, rng.choice(("kessler_dig", "kessler_ashfall", "logo")))
        scr.screen((s * (HW - 0.2), 520.0, 18.0), (-s, 0, 0), 12.0, 6.75, rng.choice(("arrivals", "control_status", "news")))
    # ------------------------------------------------------------ the pack's industrial pieces: garage doors, loading bay, containment
    for s_, y in ((-1, 410.0), (-1, 470.0), (1, 470.0), (1, 540.0)):
        place("Bld_Door_Garage_02", X, (s_ * (HW - 0.2), y, 0.0), 90.0 * s_, scale=1.3, label="Docks_GarageDoor_%d_%d" % ((s_ + 1) // 2, int(y)), nocol=False)
    place("Bld_Corp_Loading_Bay_01", X, (HW - 6.5, 571.0, 0.0), 0.0, label="Docks_LoadingBay", nocol=False)
    for i in range(4):
        place("Bld_Corp_Containment_01", X, (-92.0 + i * 5.0, 446.0, 0.0), 0.0, label="Docks_Containment_%d" % i)
    place("Bld_Corp_Generator_01", X, (-HW + 6.0, 540.0, 0.0), 90.0, label="Docks_Generator", nocol=False)
    # ------------------------------------------------------------ the pad and the Ashfall shuttle
    pad = Vector((0.0, 480.0, 0.0))
    PS = 1.4                                                       # (the pack's corporate landing pad: raised, its ramp to customs)
    place("Bld_Corp_LandingPad_02", X, pad.to_tuple(), 0.0, scale=PS, label="Docks_ShuttlePad", nocol=False)
    PAD_Z = size_of("Bld_Corp_LandingPad_02").z * PS
    for i in range(16):
        lit.box((pad + polar(14.0, i * 22.5, PAD_Z + 0.05)).to_tuple(), (0.5, 0.5, 0.12), "Strip_Cyan")
    for bx, by in ((-65.0, 520.0), (65.0, 528.0)):                # (the bays: the pack's 20 m octagon deck panel, 1.6 x)
        place("Bld_Platform_Large_12", X, (bx, by, 0.02), 0.0, scale=1.6, label="Docks_BayPad_%d" % (1 if bx < 0 else 2))
    sh = import_ship("ashfall_shuttle", X, name="Docks_AshfallShuttle")
    if sh:
        sh.location = (pad.x, pad.y + 4.0, PAD_Z + 2.4)
        sh.rotation_euler = (0, 0, math.radians(-90.0))
        sh.scale = (1.4, 1.4, 1.4)
        for sx in (-1, 1):
            for sy in (-1, 1):
                kit.beam((pad.x + sx * 3.0, pad.y + 4.0 + sy * 4.0, PAD_Z), (pad.x + sx * 3.4, pad.y + 4.0 + sy * 4.4, PAD_Z + 1.8), 0.3, "HullDark")
    marker(M, "Spawn_Arrival", (0.0, 452.0, 0.0), 180.0, size=2.0)
    marker(M, "ShuttlePad_Ashfall", (pad.x, pad.y + 4.0, PAD_Z), 180.0, size=4.0)
    # ------------------------------------------------------------ Bay 1: the heavy freighter, a gantry, fuel
    fr = import_ship("hauler", X, name="Docks_Bay1_Freighter")
    if fr:
        fr.location = (-65.0, 520.0, 7.0)
        fr.rotation_euler = (0, 0, math.radians(-90.0))
        fr.scale = (2.2, 2.2, 2.2)
    for sy in (480.0, 520.0, 560.0):
        for sx in (-76.0, -54.0):
            kit.cyl((sx, sy, 0.0), 1.2, 0.9, 5.4, "HullDark", seg=8)                             # landing cradle legs
    gantry_tower(kit, lit, Vector((-24.0, 505.0, 0.0)), 14.0)
    place("Bld_Bridge_01", X, (-37.0, 505.0, 12.2), 90.0, scale=(0.3, 2.6, 1.0), label="Docks_BoardingArm_1", nocol=False)   # the boarding arm
    lit.box((-37.0, 505.0, 12.8), (26.0, 0.2, 0.12), "Strip_Amber")
    # ------------------------------------------------------------ Bay 2: the drop ship, a gantry, fuel
    place("Veh_DropShip_01", X, (65.0, 528.0, 0.0), 180.0, scale=1.25, label="Docks_Bay2_DropShip")
    gantry_tower(kit, lit, Vector((26.0, 520.0, 0.0)), 10.0)
    place("Bld_Bridge_01", X, (35.0, 520.0, 8.2), 90.0, scale=(0.3, 1.8, 1.0), label="Docks_BoardingArm_2", nocol=False)
    # fuel: tanks by the walls, lines along the floor to the bays (hazard-banded)
    for s, by in ((-1, 520.0), (1, 528.0)):
        for j in range(3):
            place("Bld_Pod_Silo_01", X, (s * (HW - 6.0), by - 14.0 + j * 9.0, 0.0), 0.0, scale=1.6, label="Docks_FuelTank_%d_%d" % (s, j))
        kit.cyl((s * (HW - 8.0), by, 0.45), 0.45, 0.45, abs(s * (HW - 8.0) - s * 92.0), "PipeCopper", seg=8, axis=(-s, 0, 0))
        kit.cyl((s * (HW - 8.0), by + 2.0, 0.45), 0.35, 0.35, abs(s * (HW - 8.0) - s * 92.0), "Hazard", seg=8, axis=(-s, 0, 0))
        for x in range(int(HW - 12), 92, -8):
            kit.box((s * x, by + 1.0, 0.25), (0.6, 3.2, 0.5), "HullDark")
    # ------------------------------------------------------------ cargo: container stacks along the walls, crates, loaders
    n = 0
    for s in (-1, 1):                                    # two rows along each side wall, clear of the fuel tanks
        for col, x in enumerate((s * (HW - 13.0),)):
            for yy in (446.0, 457.5, 469.0, 480.5, 554.0, 565.5, 577.0, 588.5):
                if col == 0 and s > 0 and yy > 550.0:
                    continue                                       # (the loading bay stands there)
                for h in range(rng.choice((1, 2, 2)) if col == 0 else 1):
                    place("Bld_Crate_Building_0%d" % (1 + (n % 3)), X, (x, yy, h * 3.85), 0.0 + (h % 2) * 180.0, label="Docks_Container_%03d" % n, nocol=h > 0)
                    n += 1
    for i in range(14):
        q = (rng.uniform(32.0, 100.0), rng.uniform(560.0, 588.0), 0.0) if i % 2 else (rng.uniform(-100.0, -32.0), rng.uniform(380.0, 430.0) if i < 8 else rng.uniform(560.0, 588.0), 0.0)
        place("Prop_Crate_%02d" % (1 + i % 15), X, q, rng.choice((0, 90)), scale=1.4, label="Docks_Cargo_%02d" % i)
    for i, q in enumerate(()):
        place("Veh_HoverCraft_01", X, (q[0], q[1], 0.0), rng.uniform(0, 360), label="Docks_Hovercraft_%d" % i)
    # ------------------------------------------------------------ THE SHIP TERMINAL (south-west): gates, the board, seats, a gangway
    tx0, tx1, ty0, ty1 = -118.0, -50.0, 376.0, 428.0
    arch.box(((tx0 + tx1) / 2, (ty0 + ty1) / 2, 0.03), (tx1 - tx0, ty1 - ty0, 0.06), "CarpetBlue")
    ob = place("Prop_Billboard_Large_01", X, (-84.0, 377.5, 2.0), 0.0, scale=0.75, label="Docks_Terminal_DepartureBoard")
    screen_on(scr, ob, "departures")
    for i in range(3):
        x = -110.0 + i * 20.0
        arch.box((x, 420.0, 0.55), (8.0, 2.0, 1.1), "Wood")
        place("Prop_Monitor_01", X, (x + 5.0, 420.0, 0.0), 180.0, label="Docks_Terminal_Kiosk_%d" % (i + 1))
        place("Prop_Cash_Register_01", X, (x - 2.5, 420.0, 1.1), 180.0, label="Docks_Terminal_Register_%d" % (i + 1))
        lit.box((x, 420.0, 1.12), (8.0, 2.0, 0.05), "Strip_Cyan")
        scr.screen((x, 421.2, 3.6), (0, 1, 0), 3.2, 1.8, "departures" if i != 1 else "ad_starlane")
        sign(X, "Docks_Terminal_Gate_%d_Sign" % (i + 1), "GATE %d" % (i + 1), (x, 421.0, 6.6), 180.0, size=1.1, m="SignCyan")
        marker(M, "Reserved_ShipTerminal_Gate_%d" % (i + 1), (x, 418.0, 0.0), 180.0)
        for r in range(2):
            for j in range(3):
                b = (x - 4.0 + j * 4.0, 404.0 - r * 5.0, 0.0)
                place("Prop_Sofa_01", X, b, 0.0, label="Docks_Terminal_Seat_%d_%d_%d" % (i, r, j))
                marker(M, "Sit_Terminal_%d_%d_%d" % (i, r, j), (b[0], b[1], 0.45), 0.0)
    marker(M, "NPC_ShipTerminalAttendant", (-90.0, 422.0, 0.0), 180.0)
    sign(X, "Docks_Terminal_Sign", "SHIP TERMINAL", (-84.0, 430.0, 12.0), 0.0, size=2.2, sub="DEPARTURES TO OTHER WORLDS", m="SignCyan")
    wall_seg(arch, (-HW - 1.5, 396.0), (-150.0, 396.0), 0.0, 6.0, 0.4, "HullMid")                # the gangway tube
    wall_seg(arch, (-HW - 1.5, 404.0), (-150.0, 404.0), 0.0, 6.0, 0.4, "HullMid")
    glass.box((-136.0, 400.0, 6.2), (30.0, 8.4, 0.2), "Glass")
    arch.box((-136.0, 400.0, -0.2), (30.0, 8.4, 0.4), "HullDark")
    for x in range(-148, -121, 6):
        arch.box((x, 400.0, 3.1), (0.6, 8.8, 6.6), "HullDark")
    place("Veh_DropShip_01", X, (-172.0, 400.0, -6.0), 90.0, scale=1.3, label="Docks_Terminal_DockedShip")
    # ------------------------------------------------------------ THE CEREMONY STAGE (south-east), facing the hangar
    st = Vector((85.0, 398.0, 0.0))
    arch.box((st.x, st.y, 0.8), (46.0, 22.0, 1.6), "Wood")
    arch.box((st.x, st.y + 11.2, 0.8), (46.4, 0.4, 1.7), "Gold")
    stairs(arch, (st.x, st.y + 15.0, 0.0), (0, -1, 0), 16.0, 1.6, 3.6, "Floor", steps=5)
    arch.box((st.x, st.y - 2.0, 2.4), (2.4, 1.6, 1.6), "Bronze")                                 # the podium
    lit.box((st.x, st.y - 1.15, 3.0), (1.8, 0.1, 0.2), "Strip_Amber")
    arch.box((st.x, st.y - 10.6, 13.0), (46.0, 0.6, 26.0), "HullDark")                            # the backdrop
    scr.screen((st.x, st.y - 10.2, 14.0), (0, 1, 0), 24.0, 13.5, "ceremony")
    for i, cm in enumerate(("Cloth_Kessler", "Cloth_Blue", "Cloth_Blue", "Cloth_Kessler")):
        arch.box((st.x - 21.0 + i * 14.0 if i < 2 else st.x + 7.0 + (i - 2) * 14.0, st.y - 10.2, 15.0), (4.0, 0.12, 18.0), cm)
    for s in (-1, 1):                                                                             # the light truss
        arch.beam((st.x + s * 22.0, st.y + 9.0, 0.0), (st.x + s * 22.0, st.y + 9.0, 14.0), 0.5, "HullMid")
    arch.beam((st.x - 22.0, st.y + 9.0, 14.0), (st.x + 22.0, st.y + 9.0, 14.0), 0.6, "HullMid")
    for i in range(5):
        q = Vector((st.x - 16.0 + i * 8.0, st.y + 9.0, 13.4))
        kit.cyl(q.to_tuple(), 0.35, 0.5, 0.9, "HullDark", seg=8, axis=(0, -0.6, -0.8))
        lamp(L, "Light_O42_Docks_Stage_%d" % i, q.to_tuple(), 9000, (1.0, 0.82, 0.6) if i % 2 else (1.0, 0.7, 0.4), kind="SPOT",
             rot=(math.radians(35), 0, math.radians(180)), radius=0.3)
    sign(X, "Docks_Ceremony_Sign", "IN HONOR OF ASHFALL", (st.x, st.y - 10.0, 25.0), 0.0, size=2.2, sub="OUTPOST-42 THANKS ITS DEFENDERS")
    arch.box((st.x - 4.0, 440.0, 0.04), (5.0, 66.0, 0.04), "Carpet")                             # the red carpet from the pad
    arch.box(((st.x - 4.0 + 0.0) / 2, 470.0, 0.04), (st.x - 4.0, 5.0, 0.04), "Carpet")
    for j in range(6):
        for s in (-1, 1):
            arch.cyl((st.x - 4.0 + s * 3.4, 418.0 + j * 9.0, 0.0), 0.08, 0.08, 1.0, "Gold", seg=6)
    marker(M, "NPC_CeremonySpeaker", (st.x, st.y - 3.4, 1.6), 0.0)
    marker(M, "Ceremony_HonoreeSpot", (st.x - 4.0, st.y + 4.0, 1.6), 180.0)
    for row in range(4):
        for j in range(6):
            b = (st.x - 15.0 + j * 6.0 - (0.0 if j < 3 else -0.0), st.y + 22.0 + row * 3.0, 0.0)
            if abs(b[0] - (st.x - 4.0)) < 3.5:
                continue
            place("Prop_Bench_Seat_01", X, b, 180.0, label="Docks_Ceremony_Bench_%d_%d" % (row, j))
            marker(M, "Sit_Ceremony_%d_%d" % (row, j), (b[0], b[1], 0.48), 180.0)
    # ------------------------------------------------------------ outside: cradles, ships coming and going
    out = Part("Docks_Cradles")
    for i, x in enumerate((-180.0, -70.0, 70.0, 180.0)):
        out.box((x, 700.0, -24.0), (40.0, 30.0, 18.0), "HullMid")
        out.box((x, 700.0, -14.4), (36.0, 26.0, 1.0), "HullDark")
        out.beam((x, 610.0, -30.0), (x, 700.0, -30.0), 4.0, "HullDark")
        lit.box((x - 18.0, 686.0, -13.6), (1.2, 1.2, 1.2), "Light_Red")
        lit.box((x + 18.0, 686.0, -13.6), (1.2, 1.2, 1.2), "Light_Green")
    out.beam((-220.0, 610.0, -30.0), (220.0, 610.0, -30.0), 6.0, "HullDark")
    for s in (-1, 1):                                                                             # the docking arms reaching out
        out.beam((s * 130.0, 600.0, -8.0), (s * 260.0, 900.0, -40.0), 10.0, "HullMid")
        place("Bld_Overhang_01", X, (s * 260.0, 900.0, -52.0), 90.0 * s, scale=1.6, label="Docks_ArmTower_%d" % ((s + 1) // 2))
        lit.box((s * 260.0, 915.5, -30.0), (24.0, 0.4, 1.0), "Strip_Cyan")
    out.finish(A, nocol=True)
    place("Ship_Block_03", X, (-180.0, 700.0, -13.9), 180.0, scale=1.5, label="Docks_Cradle_Ship_1")
    place("Ship_Block_02", X, (180.0, 700.0, -13.9), 0.0, scale=1.2, label="Docks_Cradle_Ship_2")
    inbound = import_ship("courier", X, name="Docks_Inbound_Courier")
    if inbound:
        inbound.location = (8.0, 660.0, 22.0)
        inbound.rotation_euler = (math.radians(-4), 0, math.radians(-90.0))
        inbound.scale = (1.6, 1.6, 1.6)
    ob = import_ship("courier", X, name="Docks_Outbound_Courier")
    if ob:
        ob.location = (90.0, 780.0, 60.0)
        ob.rotation_euler = (math.radians(6), 0, math.radians(70.0))
        ob.scale = (1.6, 1.6, 1.6)
    # ------------------------------------------------------------ light: cool work lights, warm customs
    for i in range(8):
        q = ((i % 4 - 1.5) * 52.0, 430.0 + (i // 4) * 110.0, 52.0)
        lamp(L, "Light_O42_Docks_Work_%d" % i, q, 160000, (0.82, 0.92, 1.0), kind="SPOT", rot=(0, 0, 0), radius=1.0)
    lamp(L, "Light_O42_Docks_Customs", (0.0, 344.0, 15.0), 25000, (1.0, 0.85, 0.65), radius=2.0)
    lamp(L, "Light_O42_Docks_Terminal", (-84.0, 402.0, 12.0), 15000, (1.0, 0.82, 0.62), radius=2.0)
    for i, (x, y) in enumerate(((-65.0, 520.0), (65.0, 528.0))):
        lamp(L, "Light_O42_Docks_Bay_%d" % (i + 1), (x, y, 30.0), 50000, (0.9, 0.95, 1.0), kind="SPOT", rot=(0, 0, 0), radius=1.0)
    arch.finish(A)
    lit.finish(A, nocol=True)
    glass.finish(A, glass=True)
    roof.finish(A, roof=True)
    scr.finish(X, nocol=True)
    kit.finish(A)
    sign(X, "Docks_District_Sign", "ARRIVAL DOCKS", (0.0, 371.0, 32.0), 180.0, size=4.0, sub="WELCOME TO OUTPOST-42")
    marker(M, "District_ArrivalDocks", (0.0, 470.0, 0.0), 180.0, size=8.0, display="The Arrival Docks")
    marker(M, "Discovery_ArrivalDocks", (0.0, 470.0, 0.0), 0.0, kind="SPHERE", size=3.0, radius=90.0)
    for i, q in enumerate(((-40.0, 378.0), (40.0, 378.0), (-30.0, 322.0), (30.0, 322.0))):
        marker(M, "NPC_Guard_Docks_%d" % (i + 1), (q[0], q[1], 0.0), 180.0)
