class_name O42Materials
extends RefCounted
## Outpost-42's materials in the game, by name: the city's GLBs (tools/blender/outpost42_export.py) carry Blender's
## O42_<name> materials, which glTF can't express (per-face colour attributes, lit textures, neon on transparency); every
## surface named O42_<name> is swapped for the one built here from the same palette (tools/blender/o42_lib.py PALETTE,
## kept in step by hand), shared by every chunk -- one material per name, so the renderer batches them.
##   O42_Pack / O42_PackGlow     the pack pieces: the pack's atlas, a colour variant and tint per district
##                               (assets/shaders/o42_vc.gdshader; surfaces without UVs: their per-face colours)
##   hull walls                  our hull texture tinted per district, paint stripes and lit window slots on the
##                               outside walls (assets/shaders/o42_hull.gdshader)
##   textured                    our deck / hull textures tinted (UVs box-mapped in metres by the build), facades and
##                               screens lit by their texture
##   neon                        sign tubes and holo logos (o42_neon.gdshader): steady, flicker, pulse
##   holo-ads                    the screens atlas with rolling scanlines (o42_holo.gdshader)
##   glass, water, steam, force field: transparent

const TEX := "res://assets/models/zones/outpost42/"
## Emission strength in Blender -> Godot's emission energy (the WorldEnvironment glows above 2.0: strips and signs
## bloom, windows and screens just glow).
const EMIT_SCALE := 0.35
## Metalness, halved: in orbit every reflection is of black space, so a metal facing no lamp read as a black hole.
const METAL_SCALE := 0.5
## The lit window facades a shade down (they washed out white in the compact city's narrow streets).
const FACADE_GLOW := 0.6
## No lit surface brighter than this (emission energy): lamps, strips and signs over it burnt to white blobs and cones
## under ACES and the glow (a playtest: the Gambit Lounge's lamps, its holo tables). The neon and holo shaders hold their
## brightest channel to their own `cap` the same way, keeping the hue, so every sign still reads.
const EMIT_CAP := 1.5
## Light strips, lit ceiling panels and lit window bands lower still: a broad strip panel at EMIT_CAP read as a solid white
## slab (the Docks ceiling panels, the tram cars' window band at the platforms); at this they keep their colour. Their base colour dimmed too, so lamps don't add to the glow.
const STRIP_CAP := 0.8
const WINDOW_CAP := 0.55
## Unshaded see-through holograms (their colour times this, then held under EMIT_CAP on the brightest channel).
const HOLO_LIFT := 1.6
## The pack's own lit faces (screens and lamps in the atlas).
const PACK_GLOW := 1.15

## name: [colour (sRGB), emission, alpha, roughness, metallic] -- tools/blender/o42_lib.py PALETTE. Nothing darker than
## ~0.25: a 0.15 grey (sRGB) is 0.02 linear, black under the city's lamps and ambient (the visual sweep's "dark").
const PALETTE := {
	"Hull": [Color(0.60, 0.62, 0.66), 0.0, 1.0, 0.55, 0.1],
	"HullWarm": [Color(0.66, 0.62, 0.56), 0.0, 1.0, 0.55, 0.1],
	"HullMid": [Color(0.33, 0.35, 0.39), 0.0, 1.0, 0.5, 0.2],
	"HullDark": [Color(0.30, 0.32, 0.36), 0.0, 1.0, 0.45, 0.3],
	"Shutter": [Color(0.40, 0.42, 0.45), 0.0, 1.0, 0.45, 0.55],
	"Velvet": [Color(0.30, 0.10, 0.34), 0.0, 1.0, 0.85, 0.0],
	"Bronze": [Color(0.52, 0.34, 0.17), 0.0, 1.0, 0.35, 0.6],
	"Gold": [Color(0.78, 0.60, 0.28), 0.0, 1.0, 0.3, 0.8],
	"White": [Color(0.86, 0.87, 0.88), 0.0, 1.0, 0.5, 0.0],
	"Floor": [Color(0.72, 0.70, 0.66), 0.0, 1.0, 0.3, 0.0],
	"FloorDark": [Color(0.30, 0.31, 0.34), 0.0, 1.0, 0.35, 0.1],
	"FloorInlay": [Color(0.55, 0.40, 0.22), 0.0, 1.0, 0.3, 0.5],
	"Carpet": [Color(0.32, 0.12, 0.13), 0.0, 1.0, 0.9, 0.0],
	"CarpetBlue": [Color(0.10, 0.16, 0.30), 0.0, 1.0, 0.9, 0.0],
	"Wood": [Color(0.36, 0.22, 0.13), 0.0, 1.0, 0.6, 0.0],
	"Leather": [Color(0.28, 0.12, 0.08), 0.0, 1.0, 0.6, 0.0],
	"Grass": [Color(0.20, 0.42, 0.16), 0.0, 1.0, 0.9, 0.0],
	"Soil": [Color(0.24, 0.17, 0.11), 0.0, 1.0, 0.95, 0.0],
	"Water": [Color(0.06, 0.22, 0.30), 0.15, 0.85, 0.05, 0.0],
	"Glass": [Color(0.30, 0.45, 0.55), 0.0, 0.08, 0.15, 0.0],
	"GlassDome": [Color(0.25, 0.40, 0.50), 0.0, 0.05, 0.15, 0.0],
	"Hologram": [Color(0.30, 0.85, 1.0), 3.0, 0.45, 0.2, 0.0],
	"Strip_Cyan": [Color(0.30, 0.85, 1.0), 6.0, 1.0, 0.5, 0.0],
	"Strip_Amber": [Color(1.0, 0.62, 0.22), 6.0, 1.0, 0.5, 0.0],
	"Strip_Magenta": [Color(0.95, 0.30, 0.90), 5.0, 1.0, 0.5, 0.0],
	"Window_Warm": [Color(1.0, 0.70, 0.36), 4.0, 1.0, 0.5, 0.0],
	"Window_Cool": [Color(0.50, 0.76, 1.0), 3.0, 1.0, 0.5, 0.0],   # (a clear blue: paler read as a white band on the trams)
	"Lamp": [Color(1.0, 0.86, 0.66), 8.0, 1.0, 0.5, 0.0],
	"Sign": [Color(1.0, 0.62, 0.22), 7.0, 1.0, 0.5, 0.0],
	"SignCyan": [Color(0.30, 0.85, 1.0), 7.0, 1.0, 0.5, 0.0],
	"Light_Red": [Color(1.0, 0.12, 0.08), 12.0, 1.0, 0.5, 0.0],
	"Light_Green": [Color(0.20, 1.0, 0.35), 12.0, 1.0, 0.5, 0.0],
	"Rail": [Color(0.34, 0.35, 0.38), 0.0, 1.0, 0.3, 0.7],
	"Target": [Color(0.80, 0.78, 0.70), 0.0, 1.0, 0.8, 0.0],
	"TargetRed": [Color(0.70, 0.12, 0.10), 0.0, 1.0, 0.8, 0.0],
	"Felt": [Color(0.08, 0.30, 0.18), 0.0, 1.0, 0.9, 0.0],
	"ChessLight": [Color(0.85, 0.82, 0.74), 0.0, 1.0, 0.4, 0.0],
	"ChessDark": [Color(0.12, 0.10, 0.09), 0.0, 1.0, 0.4, 0.0],
	"Cloth_Kessler": [Color(0.62, 0.48, 0.20), 0.0, 1.0, 0.8, 0.0],
	"Cloth_Blue": [Color(0.12, 0.22, 0.42), 0.0, 1.0, 0.8, 0.0],
	"Cloth_Red": [Color(0.50, 0.10, 0.10), 0.0, 1.0, 0.8, 0.0],
	"MedWhite": [Color(0.90, 0.93, 0.92), 0.0, 1.0, 0.5, 0.0],
	"MedGreen": [Color(0.20, 0.62, 0.45), 0.0, 1.0, 0.5, 0.0],
	"Grime": [Color(0.40, 0.38, 0.35), 0.0, 1.0, 0.9, 0.1],
	"GrimeWall": [Color(0.40, 0.37, 0.33), 0.0, 1.0, 0.9, 0.1],
	"Grate": [Color(0.30, 0.30, 0.28), 0.0, 1.0, 0.6, 0.6],
	"Rust": [Color(0.40, 0.20, 0.10), 0.0, 1.0, 0.9, 0.3],
	"Pipe": [Color(0.38, 0.35, 0.30), 0.0, 1.0, 0.5, 0.6],
	"PipeCopper": [Color(0.50, 0.30, 0.18), 0.0, 1.0, 0.4, 0.7],
	"Hazard": [Color(0.80, 0.60, 0.10), 0.0, 1.0, 0.7, 0.0],
	"Steam": [Color(0.85, 0.87, 0.88), 0.4, 0.22, 0.9, 0.0],
	"Planet": [Color(0.55, 0.36, 0.22), 0.0, 1.0, 0.9, 0.0],
	"GasGiant": [Color(0.72, 0.58, 0.40), 0.0, 1.0, 0.9, 0.0],
	"GasRing": [Color(0.80, 0.72, 0.58), 0.0, 0.6, 0.9, 0.0],
	"Deck": [Color(0.78, 0.80, 0.82), 0.0, 1.0, 0.35, 0.1],
	"DeckBlue": [Color(0.46, 0.55, 0.64), 0.0, 1.0, 0.35, 0.2],
	"DeckMarble": [Color(0.30, 0.30, 0.33), 0.0, 1.0, 0.15, 0.2],
	"FacadeA": [Color(1, 1, 1), 1.6, 1.0, 0.3, 0.0],
	"FacadeB": [Color(1, 1, 1), 1.4, 1.0, 0.4, 0.0],
	"FacadeC": [Color(1, 1, 1), 1.5, 1.0, 0.4, 0.0],
	"FacadeIce": [Color(0.62, 0.80, 1.15), 1.5, 1.0, 0.2, 0.1],
	"Screen": [Color(1, 1, 1), 2.2, 1.0, 0.2, 0.0],
	"ShopGlow": [Color(1, 1, 1), 1.2, 1.0, 0.4, 0.0],
	"ForceField": [Color(0.25, 0.55, 1.0), 0.35, 0.06, 0.05, 0.0],
	"Porthole": [Color(0.55, 0.80, 0.95), 0.0, 0.10, 0.02, 0.0],
	"Neon": [Color(1, 1, 1), 10.0, 1.0, 0.3, 0.0],
	"NeonV": [Color(1, 1, 1), 10.0, 1.0, 0.3, 0.0],
	"NeonFlicker": [Color(1, 1, 1), 8.0, 1.0, 0.3, 0.0],
	"NeonFlickerV": [Color(1, 1, 1), 8.0, 1.0, 0.3, 0.0],
	"HoloAd": [Color(1, 1, 1), 2.6, 0.55, 0.3, 0.0],
	"HoloLogo": [Color(1, 1, 1), 4.0, 1.0, 0.3, 0.0],
	"Puddle": [Color(0.22, 0.24, 0.28), 0.0, 1.0, 0.22, 0.0],   # (a dark wet sheen: a black mirror reflected black space -- holes in the floor)
	"Glow_Bio": [Color(0.30, 1.0, 0.75), 6.0, 1.0, 0.5, 0.0],
	"Drone": [Color(0.30, 0.32, 0.36), 0.0, 1.0, 0.3, 0.7],
}
## name: [texture, lit by the texture]
const TEXTURED := {
	"Floor": ["T_O42_Deck.png", false], "FloorDark": ["T_O42_Deck.png", false], "Deck": ["T_O42_Deck.png", false],
	"DeckBlue": ["T_O42_Deck.png", false], "DeckMarble": ["T_O42_Deck.png", false],
	"Hull": ["T_O42_Hull.png", false], "HullWarm": ["T_O42_Hull.png", false], "HullMid": ["T_O42_Hull.png", false],
	"HullDark": ["T_O42_Hull.png", false], "White": ["T_O42_Hull.png", false], "MedWhite": ["T_O42_Hull.png", false],
	"GrimeWall": ["T_O42_Hull.png", false], "Grime": ["T_O42_Deck.png", false],
	"FacadeA": ["T_O42_FacadeA.png", true], "FacadeB": ["T_O42_FacadeB.png", true], "FacadeC": ["T_O42_FacadeC.png", true],
	"FacadeIce": ["T_O42_FacadeA.png", true], "Screen": ["T_O42_Screens.png", true], "ShopGlow": ["T_O42_Screens.png", true],
}
## neon / holo logo: [texture, mode (0 steady, 1 flicker, 2 pulse)]
const NEON := {"Neon": ["T_O42_Neon.png", 0], "NeonV": ["T_O42_NeonV.png", 0], "NeonFlicker": ["T_O42_Neon.png", 1],
	"NeonFlickerV": ["T_O42_NeonV.png", 1], "HoloLogo": ["T_O42_Neon.png", 2]}

## Floors a shade darker than Blender's (they face the key light and every lamp).
const FLOORS := ["Floor", "Deck", "DeckBlue", "FloorInlay", "White", "MedWhite"]
const FLOOR_TONE := 0.62

## The pack atlas's twelve colour variants (PolygonScifiWorlds_Texture_01..04 _A.._C, at 2048), as a texture array.
const ATLAS := "res://assets/models/zones/outpost42/atlas/T_O42_PackAtlas.png"
## Our hull walls: the hull shader (district tint, stripes, window slots).
const HULLS := ["Hull", "HullWarm", "HullMid", "HullDark", "White", "MedWhite", "GrimeWall"]

## Each district's look: the pack atlas variant (0 01_A grey / orange, 1 01_B blue, 2 01_C blue / white, 3 02_A red,
## 4 02_B orange / purple, 5 02_C olive, 6 03_A oxblood, 7 03_B sand, 8 03_C orange / dark, 9 04_A green / purple,
## 10 04_B teal, 11 04_C graphite), the pack tint, grime, the hull tint, the paint stripe's colour, the window slots'
## colour, how much stripe / window detail (0..1), hazard chevrons on the stripe.
const LOOKS := {
	"ArrivalDocks": {"facade": Color(1.0, 0.8, 0.55), "variant": 0, "tint": Color(1.0, 0.94, 0.84), "grime": 0.15, "hull": Color(0.95, 0.9, 0.82),
		"accent": Color(1.0, 0.62, 0.08), "window": Color(1.0, 0.75, 0.4), "detail": 1.0, "hazard": 1.0},
	"CommerceRing": {"facade": Color(1.0, 0.72, 0.6), "variant": 4, "tint": Color(1.05, 0.92, 0.85), "grime": 0.0, "hull": Color(1.05, 0.9, 0.82),
		"accent": Color(0.95, 0.3, 0.75), "window": Color(1.0, 0.68, 0.38), "detail": 1.0, "hazard": 0.0},
	"ResidentialRing": {"facade": Color(1.0, 0.78, 0.5), "variant": 8, "tint": Color(1.05, 0.95, 0.85), "grime": 0.0, "hull": Color(1.04, 0.93, 0.82),
		"accent": Color(1.0, 0.55, 0.2), "window": Color(1.0, 0.72, 0.42), "detail": 1.0, "hazard": 0.0},
	"CivicQuarter": {"facade": Color(0.7, 0.88, 1.1), "variant": 2, "tint": Color(0.95, 1.0, 1.08), "grime": 0.0, "hull": Color(1.0, 1.04, 1.12),
		"accent": Color(0.3, 0.75, 1.0), "window": Color(0.75, 0.9, 1.0), "detail": 0.8, "hazard": 0.0},
	"KesslerSpire": {"facade": Color(0.7, 0.9, 1.15), "variant": 1, "tint": Color(0.98, 1.02, 1.1), "grime": 0.0, "hull": Color(1.05, 1.08, 1.15),
		"accent": Color(0.35, 0.7, 1.0), "window": Color(0.7, 0.88, 1.0), "detail": 0.8, "hazard": 0.0},
	"GrandConcourse": {"facade": Color(1.0, 0.85, 0.65), "variant": 7, "tint": Color(1.0, 0.97, 0.92), "grime": 0.0, "hull": Color(1.0, 0.97, 0.92),
		"accent": Color(0.85, 0.62, 0.3), "window": Color(1.0, 0.8, 0.5), "detail": 0.6, "hazard": 0.0},
	"LeisureDeck": {"facade": Color(0.95, 0.55, 1.0), "variant": 6, "tint": Color(0.82, 0.72, 0.85), "grime": 0.0, "hull": Color(0.78, 0.7, 0.86),
		"accent": Color(0.9, 0.25, 0.85), "window": Color(0.95, 0.5, 0.9), "detail": 1.0, "hazard": 0.0},
	"Underdecks": {"facade": Color(0.9, 0.6, 0.35), "variant": 5, "tint": Color(0.86, 0.81, 0.72), "grime": 1.0, "hull": Color(0.72, 0.66, 0.56),
		"accent": Color(0.75, 0.55, 0.12), "window": Color(1.0, 0.6, 0.3), "detail": 0.5, "hazard": 1.0},
	"AcademyWing": {"facade": Color(0.75, 1.0, 0.95), "variant": 10, "tint": Color(0.96, 1.0, 1.02), "grime": 0.0, "hull": Color(0.96, 1.02, 1.04),
		"accent": Color(0.2, 0.85, 0.7), "window": Color(0.8, 0.95, 1.0), "detail": 0.9, "hazard": 0.0},
	"Boulevards": {"facade": Color(1.0, 0.75, 0.6), "variant": 3, "tint": Color(1.0, 0.95, 0.9), "grime": 0.1, "hull": Color(1.0, 0.95, 0.9),
		"accent": Color(1.0, 0.4, 0.25), "window": Color(1.0, 0.72, 0.42), "detail": 1.0, "hazard": 0.0},
	"RingPromenade": {"facade": Color(0.8, 0.9, 1.05), "variant": 11, "tint": Color(0.95, 0.98, 1.05), "grime": 0.0, "hull": Color(0.95, 0.98, 1.05),
		"accent": Color(0.3, 0.85, 1.0), "window": Color(0.8, 0.9, 1.0), "detail": 0.7, "hazard": 0.0},
	"Views": {"facade": Color(0.8, 0.85, 1.0), "variant": 11, "tint": Color(0.9, 0.92, 1.0), "grime": 0.0, "hull": Color(0.9, 0.92, 1.0),
		"accent": Color(0.3, 0.85, 1.0), "window": Color(0.8, 0.9, 1.0), "detail": 0.5, "hazard": 0.0},
}

static var _cache := {}
static var _lock := Mutex.new()


## The game's material for Blender's O42_<name> (null for a name that isn't ours).
static func get_material(blender_name: String) -> Material:
	var n := blender_name.trim_prefix("O42_")
	n = n.get_slice(".", 0)                              # (Blender's duplicates: O42_Hull.001)
	_lock.lock()                                         # (chunks are built on worker threads: Outpost42City)
	var m: Material = _cache.get(n)
	if m == null and not _cache.has(n):
		m = _build(n)
		if m:
			m.resource_name = "O42_" + n
		_cache[n] = m
	_lock.unlock()
	return m


static func _build(n: String) -> Material:
	if n == "Shutter":                                   # (ribbed, in world space: assets/shaders/o42_shutter.gdshader)
		var shm := ShaderMaterial.new()
		shm.shader = load("res://assets/shaders/o42_shutter.gdshader")
		return shm
	if n in ["Pack", "PackGlow", "PackVC", "PackGlowVC"]:
		var sm := ShaderMaterial.new()
		sm.shader = load("res://assets/shaders/o42_vc.gdshader")
		sm.set_shader_parameter("atlas", load(ATLAS))
		sm.set_shader_parameter("glow", PACK_GLOW if n.begins_with("PackGlow") else 0.0)
		sm.set_shader_parameter("use_vc", n.ends_with("VC"))
		return sm
	if n.begins_with("Facade"):
		var pf: Array = PALETTE[n]
		var fm := ShaderMaterial.new()
		fm.shader = load("res://assets/shaders/o42_facade.gdshader")
		fm.set_shader_parameter("tex", load(TEX + String(TEXTURED[n][0])))
		fm.set_shader_parameter("base", pf[0])
		fm.set_shader_parameter("energy", float(pf[1]) * EMIT_SCALE * FACADE_GLOW)
		fm.set_shader_parameter("roughness_v", float(pf[3]))
		return fm
	if n in HULLS:
		var p0: Array = PALETTE[n]
		var hm0 := ShaderMaterial.new()
		hm0.shader = load("res://assets/shaders/o42_hull.gdshader")
		hm0.set_shader_parameter("tex", load(TEX + String(TEXTURED[n][0])))
		hm0.set_shader_parameter("base", (p0[0] as Color) * (FLOOR_TONE if n in FLOORS else 1.0))
		hm0.set_shader_parameter("roughness_v", float(p0[3]))
		hm0.set_shader_parameter("metallic_v", float(p0[4]) * METAL_SCALE)
		hm0.set_shader_parameter("windows", 0.0 if n in ["Hull", "White", "MedWhite"] else 1.0)
		return hm0
	if NEON.has(n):
		var nm := ShaderMaterial.new()
		nm.shader = load("res://assets/shaders/o42_neon.gdshader")
		nm.set_shader_parameter("tex", load(TEX + String(NEON[n][0])))
		nm.set_shader_parameter("mode", int(NEON[n][1]))
		nm.set_shader_parameter("energy", float(PALETTE[n][1]) * EMIT_SCALE)
		nm.render_priority = 2
		return nm
	if n == "HoloAd":
		var hm := ShaderMaterial.new()
		hm.shader = load("res://assets/shaders/o42_holo.gdshader")
		hm.set_shader_parameter("tex", load(TEX + "T_O42_Screens.png"))
		hm.set_shader_parameter("energy", 2.6 * EMIT_SCALE * 1.4)
		hm.set_shader_parameter("alpha", 0.62)
		hm.render_priority = 1
		return hm
	if not PALETTE.has(n):
		return null
	var p: Array = PALETTE[n]
	var col: Color = p[0]
	var emit: float = p[1]
	var alpha: float = p[2]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col, alpha)
	m.roughness = p[3]
	m.metallic = float(p[4]) * METAL_SCALE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if n in FLOORS:
		m.albedo_color = Color(col * FLOOR_TONE, alpha)     # (floors face every lamp and the key light: a shade down)
	if TEXTURED.has(n):
		var tex := load(TEX + String(TEXTURED[n][0])) as Texture2D
		m.albedo_texture = tex
		if bool(TEXTURED[n][1]):
			m.albedo_color = Color(col * 0.25, alpha)       # (lit by its own windows: the wall itself stays dark)
			m.emission_enabled = true
			m.emission_texture = tex
			m.emission = col
			m.emission_energy_multiplier = minf(emit * EMIT_SCALE * (FACADE_GLOW if n.begins_with("Facade") else 1.0), EMIT_CAP)
			if n == "Screen" or n == "ShopGlow":
				var sm2 := ShaderMaterial.new()                 # the solid screens scroll too
				sm2.shader = load("res://assets/shaders/o42_holo.gdshader")
				sm2.set_shader_parameter("tex", tex)
				sm2.set_shader_parameter("energy", emit * EMIT_SCALE * 1.3)
				sm2.set_shader_parameter("alpha", 1.0)
				sm2.set_shader_parameter("scroll", n == "Screen")
				return sm2
	elif emit > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = minf(emit * EMIT_SCALE, EMIT_CAP)
		if n.begins_with("Strip_") or n.begins_with("Window_"):
			m.emission_energy_multiplier = minf(emit * EMIT_SCALE, WINDOW_CAP if n.begins_with("Window_") else STRIP_CAP)
			m.albedo_color = Color(col * 0.4, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.shadow_to_opacity = false
		if n in ["Glass", "GlassDome", "Porthole", "ForceField"]:
			m.metallic_specular = 0.8
			m.roughness = 0.05
		if n in ["Steam", "ForceField", "Hologram"]:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			var lit := col * (1.0 + minf(emit, HOLO_LIFT - 1.0))
			var hi := maxf(lit.r, maxf(lit.g, lit.b))
			m.albedo_color = Color(lit * minf(1.0, EMIT_CAP / maxf(hi, 0.001)), alpha)
			m.emission_enabled = false
	return m


## The pack's floor tiles (the MultiMesh of every Bld_Platform_*: flat slabs with one colour each): our deck texture
## laid over them in world space (triplanar, a panel every DECK_TILE m), in the tile's own colour.
const DECK_TILE := 4.0


static func tile_material() -> Material:
	_lock.lock()
	var m: Material = _cache.get("__tiles")
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.resource_name = "O42_PackTiles"
		sm.albedo_texture = load(TEX + "T_O42_Deck.png")
		sm.albedo_color = Color(0.82, 0.84, 0.88)
		sm.vertex_color_use_as_albedo = true
		sm.vertex_color_is_srgb = true
		sm.uv1_triplanar = true
		sm.uv1_world_triplanar = true
		sm.uv1_scale = Vector3.ONE / DECK_TILE
		sm.roughness = 0.4
		sm.metallic = 0.1
		sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_cache["__tiles"] = sm
		m = sm
	_lock.unlock()
	return m


## Every material made now, on the main thread (Outpost42City at its start): the chunks are built on worker threads,
## which must only read the cache (a material made off the main thread came out null in the renderer).
static var _retired: Array[Material] = []


static func prewarm() -> void:
	for n: String in PALETTE.keys() + ["Pack", "PackGlow", "PackVC", "PackGlowVC"]:
		get_material("O42_" + n)
	tile_material()


## Swaps every O42_* surface material under `root` for the game's (meshes are shared resources: done once per mesh).
static func apply(root: Node) -> int:
	var n := 0
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		n += apply_mesh((mi as MeshInstance3D).mesh)
	return n


static func apply_mesh(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	_lock.lock()
	var done := mesh.has_meta(&"o42_mats")
	if not done:
		mesh.set_meta(&"o42_mats", true)
	_lock.unlock()
	if done:
		return 0
	var n := 0
	for i in mesh.get_surface_count():
		var cur := mesh.surface_get_material(i)
		if cur == null:
			continue
		var cn := String(cur.resource_name).get_slice(".", 0)
		if cn in ["O42_Pack", "O42_PackGlow"] and not (mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_TEX_UV):
			cn += "VC"                                       # (no atlas UVs on this one: its per-face colours)
		var m := get_material(cn)
		if m:
			_lock.lock()
			_retired.append(cur)                         # (released on the main thread: release_retired())
			_lock.unlock()
			mesh.surface_set_material(i, m)
			n += 1
	return n


## The imported materials apply_mesh() swapped out, let go here, on the main thread: a material freed on a worker
## thread (the chunk builders) races the renderer's dirty-material list -- it can corrupt it, and the main thread then
## loops on a dead material ("material_set_shader: Parameter "material" is null", forever).
static func release_retired() -> void:
	if _retired.is_empty():
		return
	_lock.lock()
	_retired.clear()
	_lock.unlock()


## The ceiling decks' lit plating (assets/shaders/o42_ceiling.gdshader), its light panels in the district's window
## colour; one per district look.
static func ceiling_material(look: Dictionary) -> ShaderMaterial:
	var key := "__ceiling_%s" % str(look.get("window", Color.WHITE))
	_lock.lock()
	var m: ShaderMaterial = _cache.get(key)
	if m == null:
		m = ShaderMaterial.new()
		m.shader = load("res://assets/shaders/o42_ceiling.gdshader")
		var w: Color = look.get("window", Color(1.0, 0.86, 0.66))
		m.set_shader_parameter(&"light_tint", w.lerp(Color.WHITE, 0.35))
		var h: Color = look.get("hull", Color.WHITE)
		m.set_shader_parameter(&"plate", Color(0.42 * h.r, 0.44 * h.g, 0.48 * h.b))
		_cache[key] = m
	_lock.unlock()
	return m


## A chunk's district look (LOOKS) on everything in it that wears the pack atlas or our hull walls: per-instance
## shader parameters (the materials stay shared, one per name -- batching unchanged). Main thread (Outpost42City).
static func dress(node: Node, district: String) -> void:
	var look: Dictionary = LOOKS.get(district, {})
	if look.is_empty():
		return
	for g in node.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if String(gi.name).contains("_Ceiling_Deck"):
			gi.material_override = ceiling_material(look)
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		var mesh: Mesh = null
		if gi is MeshInstance3D:
			mesh = (gi as MeshInstance3D).mesh
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh:
			mesh = (gi as MultiMeshInstance3D).multimesh.mesh
		if mesh == null or gi.material_override != null:
			continue
		var pack := false
		var hull := false
		var facade := false
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			if m is ShaderMaterial:
				var sh := (m as ShaderMaterial).shader
				if sh and sh.resource_path.ends_with("o42_vc.gdshader"):
					pack = true
				elif sh and sh.resource_path.ends_with("o42_hull.gdshader"):
					hull = true
				elif sh and sh.resource_path.ends_with("o42_facade.gdshader"):
					facade = true
		if pack:
			gi.set_instance_shader_parameter(&"variant", int(look.variant))
			gi.set_instance_shader_parameter(&"tint", look.tint)
			gi.set_instance_shader_parameter(&"grime", float(look.grime))
		if facade:
			gi.set_instance_shader_parameter(&"glow_tint", look.facade)
		if hull:
			gi.set_instance_shader_parameter(&"tint", look.hull)
			gi.set_instance_shader_parameter(&"accent", look.accent)
			gi.set_instance_shader_parameter(&"window", look.window)
			gi.set_instance_shader_parameter(&"detail", float(look.detail))
			gi.set_instance_shader_parameter(&"hazard", float(look.hazard))


## Is `m` see-through (glass, holograms): no collision, no occluder, no shadow.
static func is_clear(m: Material) -> bool:
	if m is StandardMaterial3D:
		return (m as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	return m is ShaderMaterial and String(m.resource_name) in ["O42_HoloAd", "O42_Neon", "O42_NeonV", "O42_NeonFlicker", "O42_NeonFlickerV", "O42_HoloLogo"]
