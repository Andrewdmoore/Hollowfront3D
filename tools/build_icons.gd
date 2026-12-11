extends SceneTree
## Builds the HUD's 64x64 icons from simple vector symbols (signed distance fields, so every edge is antialiased) in
## one style: a dark rounded-square frame with a metal rim, a radial glow in the category colour, a bold light
## symbol with a dark outline and a soft glow. Categories (colour): damage (red), damage_amber (amber: shots, burns,
## damage buffs), heal (green), control (cyan: slows, freezes, interrupts), utility (blue), spec (purple: the spec
## routes' abilities -- baselines, trainer and talent abilities), talent (bronze: the talent trees' passive nodes; the
## talent window frames them in their tree's colour), status (buff / debuff states), ui (micro-menu / bags: gunmetal
## with an amber symbol).
##   assets/icons/abilities/<slug>.png   every ability (Ability.from_dict finds it by the ability's name), incl. Attack
##   assets/icons/status/<slug>.png      Slowed, Rooted, Frozen, Shield, Burning
##   assets/icons/ui/<slug>.png          the micro-menu and bag slots
##   assets/icons/talents/<symbol>.png   talent nodes without an ability (data/talents.json icon "talent:<symbol>")
## slug = the name lower-case, non-alphanumerics to "_" (UIIcons.slug). Run: godot --headless --path . -s res://tools/build_icons.gd

const SIZE := 64
const OUT := "res://assets/icons"

const COLORS := {
	"damage": Color(0.92, 0.26, 0.18), "damage_amber": Color(1.0, 0.6, 0.16), "heal": Color(0.36, 0.86, 0.42),
	"control": Color(0.3, 0.82, 0.97), "utility": Color(0.38, 0.56, 1.0), "spec": Color(0.72, 0.42, 0.98),
	"talent": Color(0.86, 0.6, 0.32), "ui": Color(1.0, 0.68, 0.22),
	# Angling's catches (the pool's radioactive green; rare ones blue, salvage grey, lore cyan, the Wraith relic orange)
	"pool": Color(0.42, 0.95, 0.32), "pool_rare": Color(0.38, 0.56, 1.0), "salvage": Color(0.55, 0.57, 0.58),
	"lore": Color(0.3, 0.82, 0.97), "relic": Color(1.0, 0.6, 0.1), "dish": Color(0.95, 0.62, 0.3),
	"pond": Color(1.0, 0.78, 0.35),
}

## name -> [category, symbol, folder]
const ICONS := {
	# general + Operator
	"Attack": ["damage_amber", "crosshair", "abilities"],
	"Rail Shot": ["damage", "rail", "abilities"],
	"Holo-Decoy": ["utility", "decoy", "abilities"],
	"Hotshot": ["damage_amber", "hot_round", "abilities"],
	"Target Acquired": ["damage_amber", "eye_reticle", "abilities"],
	"Rimeshot": ["control", "ice_round", "abilities"],
	# Soldier
	"Crush": ["damage", "hammer", "abilities"],
	"Plasma Bash": ["damage_amber", "shield_bash", "abilities"],
	"Shockwave": ["damage_amber", "shockwave", "abilities"],
	# Corpsman
	"Nano Beam": ["heal", "beam_plus", "abilities"],
	"Triage": ["heal", "cross", "abilities"],
	"Pulse": ["damage", "burst", "abilities"],
	"Regen Field": ["heal", "field", "abilities"],
	"Adrenal Boost": ["utility", "bolt", "abilities"],
	# the general kit, levels 2-36 (data/classes.json abilities)
	"Battle Cry": ["damage_amber", "battle_cry", "abilities"],
	"Breach Charge": ["damage_amber", "charge", "abilities"],
	"Lacerate": ["damage", "claws", "abilities"],
	"Hobble": ["control", "hobble", "abilities"],
	"Disrupt": ["control", "disrupt", "abilities"],
	"Second Wind": ["heal", "second_wind", "abilities"],
	"Intimidating Roar": ["control", "roar", "abilities"],
	"Counterstrike": ["damage", "counter", "abilities"],
	"Grit": ["utility", "grit", "abilities"],
	"Cleave": ["damage", "cleave", "abilities"],
	"Rally": ["heal", "rally", "abilities"],
	"Berserk Protocol": ["damage_amber", "broken_chain", "abilities"],
	"Hurl": ["damage", "hurl", "abilities"],
	"Toxin Dart": ["damage", "toxin_dart", "abilities"],
	"Nanite Ward": ["utility", "hex_ward", "abilities"],
	"Neural Boost": ["utility", "neural_up", "abilities"],
	"Mask Signature": ["utility", "mask", "abilities"],
	"Neural Jolt": ["control", "jolt", "abilities"],
	"Purge": ["heal", "purge", "abilities"],
	"Sedate": ["control", "sleep", "abilities"],
	"Synapse Spike": ["damage", "spike", "abilities"],
	"Resuscitate": ["heal", "ecg_heart", "abilities"],
	"Nanite Swarm": ["damage", "swarm", "abilities"],
	"Synthesize Rations": ["utility", "ration", "abilities"],
	"Emergency Protocol": ["utility", "alarm", "abilities"],
	"Mass Mend": ["heal", "multi_cross", "abilities"],
	"Overflow": ["utility", "overflow", "abilities"],
	"Combat Knife": ["damage", "knife", "abilities"],
	"Mark Target": ["damage_amber", "paint_mark", "abilities"],
	"Tactical Uplink": ["damage_amber", "antenna", "abilities"],
	"Disruptor Round": ["control", "disruptor", "abilities"],
	"Sidewinder": ["utility", "back_arrow", "abilities"],
	"Flashbang": ["control", "flashbang", "abilities"],
	"Scatter Shot": ["control", "scatter", "abilities"],
	"Camo Field": ["utility", "eye_slash", "abilities"],
	"Snare Trap": ["control", "bear_trap", "abilities"],
	"Volley": ["damage_amber", "volley", "abilities"],
	"Adrenal Stim": ["damage_amber", "syringe", "abilities"],
	"Overwatch": ["damage_amber", "watchtower", "abilities"],
	# spec routes: baselines, trainer and talent abilities (data/classes.json spec_abilities)
	"Mending Pulse": ["spec", "shield_plus", "abilities"],
	"Suture": ["spec", "suture", "abilities"],
	"Triage Protocol": ["spec", "hex_cross", "abilities"],
	"Overcharge": ["spec", "ring_bolt", "abilities"],
	"Wasting": ["spec", "skull", "abilities"],
	"Parasite": ["spec", "bug", "abilities"],
	"Outbreak": ["spec", "spores", "abilities"],
	"Pandemic": ["spec", "chain_spores", "abilities"],
	"Blight": ["spec", "drop", "abilities"],
	"Taunt": ["spec", "shout", "abilities"],
	"Blade Rush": ["spec", "blade", "abilities"],
	"Frag Grenade": ["spec", "grenade", "abilities"],
	"Cryo Round": ["spec", "snowflake", "abilities"],
	"Shield Wall": ["spec", "shield_wall", "abilities"],
	"Magnetic Grasp": ["spec", "magnet", "abilities"],
	"Bulwark": ["spec", "tower_shield", "abilities"],
	"Guardian's Call": ["spec", "banner", "abilities"],
	"Fortress Protocol": ["spec", "fortress", "abilities"],
	"Whirlblade": ["spec", "whirl", "abilities"],
	"Execute": ["spec", "axe", "abilities"],
	"Bladestorm": ["spec", "blades_ring", "abilities"],
	"Phase Strike": ["spec", "phase_blade", "abilities"],
	"Ascendant Blade": ["spec", "rising_blade", "abilities"],
	"Aimed Shot": ["spec", "scope_round", "abilities"],
	"Piercing Shot": ["spec", "pierce", "abilities"],
	"Killshot": ["spec", "skull_reticle", "abilities"],
	"Perfect Shot": ["spec", "star_reticle", "abilities"],
	"Web Mine": ["spec", "web", "abilities"],
	"EMP Burst": ["spec", "emp", "abilities"],
	"Flash Freeze": ["spec", "ice_block", "abilities"],
	"Absolute Zero": ["spec", "zero_burst", "abilities"],
	"Lifebloom": ["spec", "flower", "abilities"],
	"Salvation": ["spec", "wings_cross", "abilities"],
	# talent tree passives (by symbol)
	"plating": ["talent", "plating", "talents"],
	"threat": ["talent", "threat", "talents"],
	"vitality": ["talent", "heart", "talents"],
	"last_stand": ["talent", "last_stand", "talents"],
	"kinetic": ["talent", "kinetic", "talents"],
	"edge": ["talent", "blade", "talents"],
	"crit": ["talent", "crit_star", "talents"],
	"momentum": ["talent", "chevrons", "talents"],
	"scope": ["talent", "crosshair", "talents"],
	"velocity": ["talent", "velocity", "talents"],
	"mark": ["talent", "mark", "talents"],
	"frost": ["talent", "snowflake", "talents"],
	"trap": ["talent", "web", "talents"],
	"heal": ["talent", "cross", "talents"],
	"shield": ["talent", "shield", "talents"],
	"efficiency": ["talent", "battery", "talents"],
	"virus": ["talent", "spores", "talents"],
	"clock": ["talent", "clock", "talents"],
	"spread": ["talent", "chain_spores", "talents"],
	# states on the buff / debuff rows
	"Slowed": ["control", "hourglass", "status"],
	"Rooted": ["control", "shackle", "status"],
	"Frozen": ["control", "snowflake", "status"],
	"Shield": ["utility", "shield", "status"],
	"Burning": ["damage_amber", "flame", "status"],
	"Poisoned": ["damage", "venom_drop", "status"],
	"Asleep": ["control", "sleep", "status"],
	# micro-menu and bags
	"Character": ["ui", "person", "ui"],
	"Spellbook": ["ui", "book", "ui"],
	"Talents": ["ui", "tree", "ui"],
	"Quest Log": ["ui", "scroll", "ui"],
	"Collections": ["ui", "journal", "ui"],
	"Map": ["ui", "map", "ui"],
	"Social": ["ui", "people", "ui"],
	"Settings": ["ui", "gear", "ui"],
	"Help": ["ui", "question", "ui"],
	"Reputation": ["ui", "banner", "ui"],
	"Achievements": ["ui", "trophy", "ui"],
	"Backpack": ["ui", "backpack", "ui"],
	"Bag Slot": ["ui", "bag_empty", "ui"],
	"Patched Satchel": ["ui", "satchel", "ui"],
	"Hauler's Pack": ["ui", "backpack", "ui"],
	"Trader's Frame Pack": ["ui", "frame_pack", "ui"],
	# the collections journal's cards
	"Ash Echo": ["control", "datapad", "ui"],
	"Verse": ["spec", "note", "ui"],
	"Cache": ["damage_amber", "crate", "ui"],
	"Discovery": ["heal", "pin", "ui"],
	"Easter Egg": ["utility", "egg", "ui"],
	"Fishing Log": ["heal", "rod", "ui"],
	# Angling (data/fishing.json): the catches and Tamsin's dishes (bag icons: GearCatalog.icon(), the fishing log)
	"Filter-Eel": ["pool", "eel", "ui"],
	"Rust-Carp": ["pool", "fish", "ui"],
	"Coolant-Shrimp": ["pool", "shrimp", "ui"],
	"Corroded Scrap": ["salvage", "scrap", "ui"],
	"Waterlogged Data-Core": ["lore", "chip", "ui"],
	"Old Boot": ["salvage", "boot", "ui"],
	"Thermal Slug": ["pool", "slug", "ui"],
	"Sealed Sample Vial": ["lore", "vial", "ui"],
	"Void-Angler": ["pool_rare", "angler", "ui"],
	"Circuit Jellyfish": ["pool_rare", "jelly", "ui"],
	"Memory Leech": ["pool_rare", "leech", "ui"],
	"Tank Wraith": ["relic", "wraith", "ui"],
	# the Arboretum pond on Outpost-42 (the pond's own catches: "pool": "arboretum_pond")
	"Orbital Koi": ["pond", "fish", "ui"],
	"Glasswing Minnow": ["pond", "fish", "ui"],
	"Hydro-Lily Bulb": ["salvage", "scrap", "ui"],
	"Lost Credit Chip": ["salvage", "chip", "ui"],
	"Arboretum Perch": ["pond", "fish", "ui"],
	"Waterlogged Survey Badge": ["lore", "chip", "ui"],
	"Moonscale Koi": ["pool_rare", "fish", "ui"],
	"Writhing Bait": ["spec", "leech", "ui"],
	"Grilled Filter-Eel": ["dish", "dish", "ui"],
	"Rust-Carp Chowder": ["dish", "dish", "ui"],
	"Coolant-Shrimp Skewer": ["dish", "skewer", "ui"],
	"Slug Hotpot": ["dish", "dish", "ui"],
	"Void-Angler Fillet": ["dish", "skewer", "ui"],
	"Jellied Circuits": ["dish", "dish", "ui"],
	"Leech Broth": ["dish", "dish", "ui"],
}


func _initialize() -> void:
	var n := 0
	for icon_name: String in ICONS:
		var spec: Array = ICONS[icon_name]
		var dir := OUT.path_join(spec[2])
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
		var img := render(spec[0], _symbol(String(spec[1])))
		img.save_png(dir.path_join(slug(icon_name) + ".png"))
		n += 1
	render_cursor(_symbol("gather_hand")).save_png(OUT.path_join("ui/gather_cursor.png"))     # the gather cursor (no frame)
	print("[icons] %d icons -> %s" % [n, OUT])
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:                            # a quick contact sheet (review): 10 per row at 2x
		var cols := 10
		var sheet := Image.create(cols * 136, ceili(ICONS.size() / float(cols)) * 136, false, Image.FORMAT_RGBA8)
		sheet.fill(Color(0.2, 0.2, 0.22))
		var i := 0
		for icon_name: String in ICONS:
			var spec: Array = ICONS[icon_name]
			var im := Image.load_from_file(ProjectSettings.globalize_path(OUT.path_join(spec[2]).path_join(slug(icon_name) + ".png")))
			im.resize(128, 128, Image.INTERPOLATE_NEAREST)
			sheet.blend_rect(im, Rect2i(0, 0, 128, 128), Vector2i((i % cols) * 136 + 4, (i / cols) * 136 + 4))
			i += 1
		sheet.save_png(args[0])
	quit()


static func slug(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_suffix("_").trim_prefix("_")


# ------------------------------------------------------------------ rendering
## Renders one icon: frame + symbol (ops in unit coordinates, y down).
static func render(category: String, ops: Array) -> Image:
	var col: Color = COLORS[category]
	var ui := category == "ui"
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var px := 1.0 / SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(category) ^ ops.size()
	for y in SIZE:
		for x in SIZE:
			var p := Vector2((x + 0.5) * px, (y + 0.5) * px)
			# the frame: a rounded square, 2 px metal rim, the well inside
			var df := _sd_rbox(p, Vector2(0.5, 0.5), Vector2(0.5, 0.5), 0.17)
			var a_frame := clampf(0.5 - df / px, 0.0, 1.0)
			if a_frame <= 0.0:
				continue
			var di := _sd_rbox(p, Vector2(0.5, 0.5), Vector2(0.5 - 3.0 * px, 0.5 - 3.0 * px), 0.14)
			var inner := clampf(0.5 - di / px, 0.0, 1.0)
			var r := p.distance_to(Vector2(0.5, 0.42)) / 0.62
			var bg: Color
			if ui:
				bg = Color(0.13, 0.14, 0.155).lerp(Color(0.05, 0.055, 0.06), clampf(r, 0.0, 1.0))
			else:
				bg = (col * 0.55).lerp(col * 0.13, clampf(r, 0.0, 1.0))
				bg.a = 1.0
			bg = bg * (0.94 + 0.08 * rng.randf())
			bg.a = 1.0
			var rim := Color(0.42, 0.44, 0.46).lerp(Color(0.16, 0.17, 0.18), p.y)
			var c := rim.lerp(bg, inner)
			# the symbol: shadow, glow, outline, fill
			var d := _sdf(p, ops)
			var shadow := clampf(0.5 - (_sdf(p - Vector2(0, 2.0 * px), ops) - 1.5 * px) / px, 0.0, 1.0) * 0.55 * inner
			c = c.lerp(Color(0, 0, 0), shadow)
			var glow := clampf(1.0 - d / (5.0 * px), 0.0, 1.0)
			c = c.lerp(col.lightened(0.2), glow * glow * 0.45 * inner)
			var outline := clampf(0.5 - (d - 1.6 * px) / px, 0.0, 1.0)
			c = c.lerp(Color(0.03, 0.03, 0.035), outline * inner)
			var fill := clampf(0.5 - d / px, 0.0, 1.0)
			var top := Color(1.0, 0.97, 0.9) if ui else Color(1, 1, 1).lerp(col, 0.18)
			var bottom := UIKit.AMBER.darkened(0.15) if ui else col.lightened(0.45)
			var sym := top.lerp(bottom, clampf((p.y - 0.15) / 0.75, 0.0, 1.0))
			c = c.lerp(sym, fill * inner)
			# gloss on the upper half, bevel line under the rim
			c = c.lerp(Color(1, 1, 1), 0.06 * inner * clampf(1.0 - p.y * 2.2, 0.0, 1.0))
			c.a = a_frame
			img.set_pixel(x, y, c)
	return img


## A 32 x 32 mouse cursor of `ops`: the symbol in quest gold with a dark outline and a soft shadow, no frame.
static func render_cursor(ops: Array) -> Image:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var px := 1.0 / n
	for y in n:
		for x in n:
			var p := Vector2((x + 0.5) * px, (y + 0.5) * px)
			var d := _sdf(p, ops)
			var shadow := clampf(0.5 - (_sdf(p - Vector2(1.5 * px, 1.5 * px), ops) - 1.0 * px) / px, 0.0, 1.0) * 0.5
			var outline := clampf(0.5 - (d - 1.4 * px) / px, 0.0, 1.0)
			var fill := clampf(0.5 - d / px, 0.0, 1.0)
			var c := Color(0, 0, 0, shadow)
			c = c.lerp(Color(0.06, 0.05, 0.03, 1.0), outline)
			c = c.lerp(Color(1.0, 0.86, 0.45).lerp(Color(0.85, 0.6, 0.2), p.y), fill)
			img.set_pixel(x, y, c)
	return img


## Signed distance of p to the symbol (union of ops; "sub" ops cut holes).
static func _sdf(p: Vector2, ops: Array) -> float:
	var d := 1e9
	for op: Array in ops:
		var kind: String = op[0]
		var cut := kind.begins_with("-")
		var k := kind.trim_prefix("-")
		var v: float
		match k:
			"circle":
				v = p.distance_to(Vector2(op[1], op[2])) - float(op[3])
			"ring":
				v = absf(p.distance_to(Vector2(op[1], op[2])) - float(op[3])) - float(op[4])
			"seg":
				v = _sd_seg(p, Vector2(op[1], op[2]), Vector2(op[3], op[4])) - float(op[5])
			"poly":
				v = _sd_poly(p, op[1])
			"box":
				v = _sd_rbox(p, Vector2(op[1], op[2]), Vector2(op[3], op[4]), float(op[5]) if op.size() > 5 else 0.0)
			"arc":
				v = _sd_arc(p, Vector2(op[1], op[2]), float(op[3]), float(op[4]), deg_to_rad(op[5]), deg_to_rad(op[6]))
			_:
				continue
		d = maxf(d, -v) if cut else minf(d, v)
	return d


static func _sd_seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _sd_rbox(p: Vector2, c: Vector2, half: Vector2, r: float) -> float:
	var q := (p - c).abs() - half + Vector2(r, r)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


static func _sd_poly(p: Vector2, v: PackedVector2Array) -> float:
	var d := (p - v[0]).length_squared()
	var s := 1.0
	var j := v.size() - 1
	for i in v.size():
		var e := v[j] - v[i]
		var w := p - v[i]
		var b := w - e * clampf(w.dot(e) / e.dot(e), 0.0, 1.0)
		d = minf(d, b.length_squared())
		var c1 := p.y >= v[i].y
		var c2 := p.y < v[j].y
		var c3 := e.x * w.y > e.y * w.x
		if (c1 and c2 and c3) or (not c1 and not c2 and not c3):
			s = -s
		j = i
	return s * sqrt(d)


## A band of half-width w round radius r, from angle a0 to a1 (radians, y down), round ends.
static func _sd_arc(p: Vector2, c: Vector2, r: float, w: float, a0: float, a1: float) -> float:
	var q := p - c
	var ang := atan2(q.y, q.x)
	var span := wrapf(a1 - a0, 0.0, TAU)
	var rel := wrapf(ang - a0, 0.0, TAU)
	if rel <= span:
		return absf(q.length() - r) - w
	var e0 := c + Vector2(cos(a0), sin(a0)) * r
	var e1 := c + Vector2(cos(a0 + span), sin(a0 + span)) * r
	return minf(p.distance_to(e0), p.distance_to(e1)) - w


# ------------------------------------------------------------------ the symbols
static func _pts(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, arr.size(), 2):
		out.append(Vector2(arr[i], arr[i + 1]))
	return out


## Rotates / scales a point list about a centre.
static func _xf(pts: PackedVector2Array, ang_deg: float, c := Vector2(0.5, 0.5), s := 1.0, move := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	var a := deg_to_rad(ang_deg)
	for p in pts:
		out.append(c + ((p - c) * s).rotated(a) + move)
	return out


static func _star_lines(c: Vector2, r0: float, r1: float, n: int, w: float, phase := 0.0) -> Array:
	var out: Array = []
	for i in n:
		var a := phase + TAU * i / n
		var d := Vector2(cos(a), sin(a))
		out.append(["seg", c.x + d.x * r0, c.y + d.y * r0, c.x + d.x * r1, c.y + d.y * r1, w])
	return out


static func _snowflake(c: Vector2, r: float, w: float) -> Array:
	var out: Array = _star_lines(c, 0.0, r, 6, w, PI / 2.0)
	for i in 6:
		var a := PI / 2.0 + TAU * i / 6
		var d := Vector2(cos(a), sin(a))
		var m := c + d * r * 0.62
		for s in [-1.0, 1.0]:
			var b := d.rotated(s * 0.75)
			out.append(["seg", m.x, m.y, m.x + b.x * r * 0.3, m.y + b.y * r * 0.3, w * 0.8])
	return out


static func _bullet(c: Vector2, ang: float, l: float, w: float) -> PackedVector2Array:
	# a round pointing along +x before rotation
	var pts := _pts([-0.5, -0.5, 0.15, -0.5, 0.5, 0.0, 0.15, 0.5, -0.5, 0.5])
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + Vector2(p.x * l, p.y * w).rotated(deg_to_rad(ang)))
	return out


static func _flame(c: Vector2, s: float) -> PackedVector2Array:
	var pts := _pts([0.0, 0.5, -0.32, 0.28, -0.36, -0.02, -0.18, -0.26, -0.12, -0.08, 0.0, -0.5, 0.14, -0.2, 0.22, -0.32,
		0.36, -0.02, 0.32, 0.28])
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + p * s)
	return out


static func _shield(c: Vector2, s: float) -> PackedVector2Array:
	var pts := _pts([-0.4, -0.42, 0.0, -0.5, 0.4, -0.42, 0.38, 0.05, 0.2, 0.32, 0.0, 0.48, -0.2, 0.32, -0.38, 0.05])
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + p * s)
	return out


static func _bolt(c: Vector2, s: float) -> PackedVector2Array:
	var pts := _pts([0.08, -0.5, -0.3, 0.06, -0.04, 0.06, -0.12, 0.5, 0.3, -0.1, 0.04, -0.1, 0.16, -0.5])
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + p * s)
	return out


static func _person(c: Vector2, s: float) -> Array:
	return [["circle", c.x, c.y - 0.16 * s / 0.6, 0.11 * s / 0.6],
		["poly", _xf(_pts([-0.24, 0.42, -0.2, 0.12, -0.08, 0.04, 0.08, 0.04, 0.2, 0.12, 0.24, 0.42]), 0.0, Vector2.ZERO, s / 0.6, c)]]


static func _symbol(id: String) -> Array:
	var C := Vector2(0.5, 0.5)
	match id:
		"crosshair":
			var o: Array = [["ring", 0.5, 0.5, 0.25, 0.04], ["circle", 0.5, 0.5, 0.05]]
			o.append_array(_star_lines(C, 0.14, 0.36, 4, 0.035, 0.0))
			return o
		"rail":
			var o: Array = [["poly", _xf(_pts([0.14, 0.47, 0.66, 0.44, 0.66, 0.38, 0.88, 0.5, 0.66, 0.62, 0.66, 0.56, 0.14, 0.53]), -35.0)]]
			for k in 3:
				var off := Vector2(-0.05, 0.12 + 0.07 * k).rotated(deg_to_rad(-35.0))
				o.append(["seg", 0.18 + off.x, 0.6 + off.y, 0.42 + off.x, 0.6 + off.y - 0.17, 0.018])
			return o
		"decoy":
			var o: Array = _person(Vector2(0.4, 0.55), 0.62)
			o.append(["ring", 0.66, 0.36, 0.085, 0.025])
			o.append(["arc", 0.66, 0.78, 0.2, 0.025, 200.0, 340.0])
			for k in 3:
				o.append(["seg", 0.78, 0.5 + 0.08 * k, 0.88, 0.5 + 0.08 * k, 0.015])
			return o
		"hot_round":
			return [["poly", _xf(_flame(Vector2(0.36, 0.64), 0.56), 220.0, Vector2(0.36, 0.64))], ["-poly", _bullet(Vector2(0.6, 0.4), -40.0, 0.5, 0.3)],
				["poly", _bullet(Vector2(0.6, 0.4), -40.0, 0.46, 0.22)]]
		"eye_reticle":
			var o: Array = [["ring", 0.5, 0.5, 0.3, 0.03]]
			o.append_array(_star_lines(C, 0.24, 0.4, 4, 0.03, 0.0))
			o.append(["poly", _pts([0.26, 0.5, 0.38, 0.4, 0.5, 0.37, 0.62, 0.4, 0.74, 0.5, 0.62, 0.6, 0.5, 0.63, 0.38, 0.6])])
			o.append(["-circle", 0.5, 0.5, 0.075])
			o.append(["circle", 0.5, 0.5, 0.035])
			return o
		"ice_round":
			var o: Array = [["poly", _bullet(Vector2(0.4, 0.6), -40.0, 0.5, 0.22)]]
			o.append_array(_snowflake(Vector2(0.7, 0.3), 0.19, 0.026))
			return o
		"hammer":
			return [["poly", _xf(_pts([0.24, 0.2, 0.76, 0.2, 0.76, 0.42, 0.24, 0.42]), 30.0, Vector2(0.5, 0.31))],
				["seg", 0.47, 0.37, 0.24, 0.8, 0.05], ["seg", 0.62, 0.68, 0.8, 0.62, 0.022], ["seg", 0.6, 0.78, 0.82, 0.8, 0.022]]
		"shield_bash":
			var o: Array = [["poly", _shield(Vector2(0.44, 0.52), 0.6)]]
			o.append(["-poly", _shield(Vector2(0.44, 0.52), 0.36)])
			o.append_array(_star_lines(Vector2(0.44, 0.5), 0.36, 0.46, 5, 0.03, -1.2))
			o.append(["circle", 0.44, 0.52, 0.07])
			return o
		"shockwave":
			var o: Array = [["box", 0.5, 0.8, 0.38, 0.03]]
			for k in 3:
				o.append(["arc", 0.5, 0.8, 0.14 + 0.11 * k, 0.03, 200.0, 340.0])
			o.append(["poly", _pts([0.44, 0.78, 0.44, 0.58, 0.5, 0.5, 0.56, 0.58, 0.56, 0.78])])
			return o
		"beam_plus":
			return [["seg", 0.18, 0.82, 0.56, 0.44, 0.045], ["seg", 0.18, 0.82, 0.56, 0.44, 0.01],
				["box", 0.66, 0.34, 0.2, 0.06, 0.02], ["box", 0.66, 0.34, 0.06, 0.2, 0.02]]
		"cross":
			return [["box", 0.5, 0.5, 0.32, 0.12, 0.03], ["box", 0.5, 0.5, 0.12, 0.32, 0.03]]
		"burst":
			var o: Array = [["circle", 0.5, 0.5, 0.14], ["ring", 0.5, 0.5, 0.25, 0.025]]
			o.append_array(_star_lines(C, 0.3, 0.42, 8, 0.03, 0.2))
			return o
		"field":
			return [["ring", 0.5, 0.56, 0.3, 0.03], ["arc", 0.5, 0.56, 0.38, 0.022, 200.0, 290.0], ["arc", 0.5, 0.56, 0.38, 0.022, 20.0, 110.0],
				["box", 0.5, 0.56, 0.16, 0.055, 0.02], ["box", 0.5, 0.56, 0.055, 0.16, 0.02]]
		"bolt":
			return [["poly", _bolt(C, 0.82)]]
		"shield_plus":
			return [["poly", _shield(C, 0.74)], ["-box", 0.5, 0.47, 0.17, 0.06], ["-box", 0.5, 0.47, 0.06, 0.17]]
		"suture":
			var o: Array = [["seg", 0.2, 0.8, 0.78, 0.22, 0.03], ["ring", 0.8, 0.2, 0.05, 0.018]]
			for k in 4:
				var t := 0.22 + 0.16 * k
				var m := Vector2(0.2, 0.8).lerp(Vector2(0.78, 0.22), t)
				o.append(["seg", m.x - 0.09, m.y - 0.09, m.x + 0.09, m.y + 0.09, 0.022])
			return o
		"hex_cross":
			var hex := PackedVector2Array()
			for i in 6:
				hex.append(C + Vector2(cos(TAU * i / 6.0), sin(TAU * i / 6.0)) * 0.38)
			return [["poly", hex], ["-poly", _xf(hex, 0.0, C, 0.8)], ["box", 0.5, 0.5, 0.2, 0.07, 0.02], ["box", 0.5, 0.5, 0.07, 0.2, 0.02]]
		"ring_bolt":
			return [["ring", 0.5, 0.5, 0.34, 0.035], ["poly", _bolt(C, 0.56)]]
		"skull":
			return [["circle", 0.5, 0.44, 0.27], ["box", 0.5, 0.7, 0.14, 0.1, 0.03], ["-circle", 0.4, 0.45, 0.07], ["-circle", 0.6, 0.45, 0.07],
				["-poly", _pts([0.5, 0.54, 0.46, 0.62, 0.54, 0.62])], ["-box", 0.45, 0.76, 0.012, 0.05], ["-box", 0.55, 0.76, 0.012, 0.05]]
		"bug":
			var o: Array = [["circle", 0.5, 0.58, 0.17], ["circle", 0.5, 0.34, 0.1], ["seg", 0.45, 0.26, 0.36, 0.14, 0.018], ["seg", 0.55, 0.26, 0.64, 0.14, 0.018]]
			for k in 3:
				var y := 0.48 + 0.1 * k
				o.append(["seg", 0.36, y, 0.18, y - 0.06 + 0.06 * k, 0.022])
				o.append(["seg", 0.64, y, 0.82, y - 0.06 + 0.06 * k, 0.022])
			o.append(["-seg", 0.5, 0.45, 0.5, 0.72, 0.012])
			return o
		"spores":
			var o: Array = [["circle", 0.5, 0.5, 0.14]]
			for i in 7:
				var a := TAU * i / 7.0 + 0.3
				var r := 0.3 if i % 2 == 0 else 0.36
				o.append(["circle", 0.5 + cos(a) * r, 0.5 + sin(a) * r, 0.055 if i % 2 == 0 else 0.04])
			return o
		"chain_spores":
			return [["seg", 0.26, 0.7, 0.5, 0.3, 0.025], ["seg", 0.5, 0.3, 0.74, 0.7, 0.025], ["seg", 0.26, 0.7, 0.74, 0.7, 0.025],
				["circle", 0.26, 0.7, 0.12], ["circle", 0.5, 0.3, 0.12], ["circle", 0.74, 0.7, 0.12]]
		"drop":
			return [["poly", _pts([0.5, 0.14, 0.62, 0.36, 0.72, 0.52, 0.7, 0.68, 0.6, 0.8, 0.5, 0.83, 0.4, 0.8, 0.3, 0.68, 0.28, 0.52, 0.38, 0.36])],
				["-circle", 0.43, 0.6, 0.05], ["-circle", 0.57, 0.6, 0.05], ["circle", 0.5, 0.92, 0.035]]
		"shout":
			var o: Array = [["box", 0.36, 0.42, 0.06, 0.22, 0.03], ["circle", 0.36, 0.78, 0.065]]
			for k in 3:
				o.append(["arc", 0.4, 0.5, 0.18 + 0.1 * k, 0.025, -50.0, 50.0])
			return o
		"blade":
			var o: Array = [["poly", _xf(_pts([0.5, 0.08, 0.57, 0.2, 0.56, 0.66, 0.44, 0.66, 0.43, 0.2]), 40.0, Vector2(0.5, 0.5))],
				["seg", 0.3, 0.68, 0.48, 0.84, 0.03], ["seg", 0.24, 0.8, 0.32, 0.88, 0.04]]
			for k in 3:
				o.append(["seg", 0.12, 0.3 + 0.1 * k, 0.32, 0.3 + 0.1 * k, 0.016])
			return o
		"grenade":
			return [["circle", 0.5, 0.58, 0.25], ["box", 0.5, 0.3, 0.1, 0.06, 0.02], ["seg", 0.58, 0.28, 0.74, 0.44, 0.03], ["ring", 0.4, 0.24, 0.06, 0.018],
				["-box", 0.5, 0.58, 0.25, 0.012], ["-box", 0.5, 0.58, 0.012, 0.25]]
		"snowflake":
			return _snowflake(C, 0.36, 0.035)
		"hourglass":
			return [["box", 0.5, 0.18, 0.24, 0.035, 0.01], ["box", 0.5, 0.82, 0.24, 0.035, 0.01],
				["poly", _pts([0.3, 0.22, 0.7, 0.22, 0.54, 0.5, 0.7, 0.78, 0.3, 0.78, 0.46, 0.5])], ["-poly", _pts([0.38, 0.27, 0.62, 0.27, 0.5, 0.42])],
				["-poly", _pts([0.5, 0.6, 0.6, 0.73, 0.4, 0.73])]]
		"shackle":
			return [["ring", 0.5, 0.36, 0.17, 0.045], ["box", 0.5, 0.64, 0.24, 0.17, 0.04], ["-circle", 0.5, 0.6, 0.05], ["-box", 0.5, 0.7, 0.02, 0.07]]
		"shield":
			return [["poly", _shield(C, 0.76)], ["-poly", _shield(C, 0.5)], ["poly", _shield(C, 0.36)]]
		"flame":
			return [["poly", _flame(Vector2(0.5, 0.52), 0.76)], ["-poly", _flame(Vector2(0.5, 0.66), 0.34)]]
		"person":
			return _person(Vector2(0.5, 0.56), 0.8)
		"book":
			return [["box", 0.36, 0.5, 0.16, 0.28, 0.03], ["box", 0.64, 0.5, 0.16, 0.28, 0.03], ["-box", 0.5, 0.5, 0.012, 0.3],
				["-box", 0.36, 0.4, 0.1, 0.012], ["-box", 0.36, 0.5, 0.1, 0.012], ["-box", 0.64, 0.4, 0.1, 0.012], ["-box", 0.64, 0.5, 0.1, 0.012]]
		"tree":
			return [["seg", 0.5, 0.84, 0.5, 0.5, 0.035], ["seg", 0.5, 0.56, 0.28, 0.34, 0.03], ["seg", 0.5, 0.56, 0.72, 0.34, 0.03],
				["seg", 0.5, 0.5, 0.5, 0.22, 0.03], ["circle", 0.28, 0.32, 0.09], ["circle", 0.72, 0.32, 0.09], ["circle", 0.5, 0.2, 0.09],
				["box", 0.5, 0.86, 0.16, 0.03]]
		"scroll":
			return [["box", 0.5, 0.5, 0.24, 0.3, 0.02], ["circle", 0.26, 0.2, 0.06], ["circle", 0.74, 0.8, 0.06], ["box", 0.5, 0.2, 0.26, 0.06, 0.03],
				["box", 0.5, 0.8, 0.26, 0.06, 0.03], ["-box", 0.5, 0.44, 0.035, 0.12], ["-circle", 0.5, 0.64, 0.04]]
		"journal":
			var star := PackedVector2Array()
			for i in 10:
				var r := 0.16 if i % 2 == 0 else 0.07
				var a := -PI / 2.0 + TAU * i / 10.0
				star.append(Vector2(0.53, 0.5) + Vector2(cos(a), sin(a)) * r)
			return [["box", 0.53, 0.5, 0.26, 0.34, 0.03], ["box", 0.24, 0.5, 0.04, 0.34, 0.02], ["-poly", star]]
		"map":
			return [["poly", _pts([0.14, 0.26, 0.38, 0.18, 0.62, 0.26, 0.86, 0.18, 0.86, 0.74, 0.62, 0.82, 0.38, 0.74, 0.14, 0.82])],
				["-seg", 0.38, 0.2, 0.38, 0.74, 0.012], ["-seg", 0.62, 0.28, 0.62, 0.8, 0.012], ["-circle", 0.5, 0.48, 0.05]]
		"people":
			var o: Array = _person(Vector2(0.38, 0.6), 0.6)
			o.append_array(_person(Vector2(0.64, 0.54), 0.6))
			return o
		"gear":
			var o: Array = [["circle", 0.5, 0.5, 0.26]]
			for i in 8:
				var a := TAU * i / 8.0
				o.append(["poly", _xf(_pts([0.45, 0.12, 0.55, 0.12, 0.56, 0.26, 0.44, 0.26]), rad_to_deg(a))])
			o.append(["-circle", 0.5, 0.5, 0.1])
			return o
		"trophy":
			return [["poly", _pts([0.28, 0.2, 0.72, 0.2, 0.68, 0.44, 0.58, 0.56, 0.42, 0.56, 0.32, 0.44])],
				["arc", 0.28, 0.32, 0.1, 0.035, 90.0, 270.0], ["arc", 0.72, 0.32, 0.1, 0.035, -90.0, 90.0],
				["box", 0.5, 0.64, 0.05, 0.08, 0.01], ["box", 0.5, 0.78, 0.17, 0.05, 0.02], ["-circle", 0.5, 0.34, 0.06]]
		"question":
			return [["arc", 0.5, 0.36, 0.16, 0.05, 160.0, 400.0], ["seg", 0.5, 0.52, 0.5, 0.62, 0.05], ["circle", 0.5, 0.8, 0.055]]
		"backpack":
			return [["box", 0.5, 0.56, 0.26, 0.3, 0.08], ["arc", 0.5, 0.28, 0.12, 0.03, 180.0, 360.0], ["-box", 0.5, 0.48, 0.2, 0.012],
				["box", 0.5, 0.7, 0.14, 0.09, 0.03], ["-box", 0.5, 0.66, 0.1, 0.01]]
		"bag_empty":
			return [["box", 0.5, 0.56, 0.26, 0.3, 0.08], ["-box", 0.5, 0.56, 0.21, 0.25, 0.05], ["arc", 0.5, 0.28, 0.12, 0.03, 180.0, 360.0]]
		"satchel":
			return [["box", 0.5, 0.6, 0.3, 0.22, 0.06], ["arc", 0.5, 0.42, 0.24, 0.03, 180.0, 360.0], ["poly", _pts([0.22, 0.4, 0.78, 0.4, 0.72, 0.6, 0.28, 0.6])],
				["-poly", _pts([0.26, 0.44, 0.74, 0.44, 0.69, 0.56, 0.31, 0.56])], ["box", 0.5, 0.58, 0.05, 0.05, 0.01]]
		"frame_pack":
			return [["box", 0.5, 0.52, 0.22, 0.32, 0.05], ["seg", 0.24, 0.16, 0.24, 0.9, 0.03], ["seg", 0.76, 0.16, 0.76, 0.9, 0.03],
				["seg", 0.24, 0.2, 0.76, 0.2, 0.025], ["-box", 0.5, 0.4, 0.16, 0.012], ["-box", 0.5, 0.6, 0.16, 0.012]]
		"datapad":
			return [["box", 0.5, 0.5, 0.26, 0.34, 0.05], ["-box", 0.5, 0.44, 0.19, 0.22, 0.02], ["box", 0.5, 0.36, 0.13, 0.025],
				["box", 0.46, 0.46, 0.09, 0.025], ["box", 0.5, 0.56, 0.13, 0.025], ["circle", 0.5, 0.76, 0.04]]
		"note":
			return [["circle", 0.36, 0.72, 0.1], ["circle", 0.68, 0.64, 0.1], ["seg", 0.45, 0.72, 0.45, 0.26, 0.03], ["seg", 0.77, 0.64, 0.77, 0.18, 0.03],
				["poly", _pts([0.42, 0.22, 0.8, 0.12, 0.8, 0.24, 0.42, 0.34])]]
		"crate":
			return [["box", 0.5, 0.56, 0.32, 0.28, 0.03], ["-box", 0.5, 0.56, 0.26, 0.22], ["seg", 0.24, 0.34, 0.76, 0.78, 0.035],
				["seg", 0.24, 0.78, 0.76, 0.34, 0.035], ["box", 0.5, 0.26, 0.34, 0.05, 0.02]]
		"pin":
			return [["circle", 0.5, 0.38, 0.22], ["poly", _pts([0.32, 0.5, 0.68, 0.5, 0.5, 0.88])], ["-circle", 0.5, 0.38, 0.09]]
		"egg":
			return [["poly", _pts([0.5, 0.14, 0.62, 0.2, 0.71, 0.34, 0.75, 0.52, 0.72, 0.7, 0.62, 0.82, 0.5, 0.86, 0.38, 0.82, 0.28, 0.7, 0.25, 0.52, 0.29, 0.34, 0.38, 0.2])],
				["-poly", _pts([0.3, 0.5, 0.38, 0.44, 0.46, 0.52, 0.54, 0.44, 0.62, 0.52, 0.7, 0.44, 0.72, 0.5, 0.62, 0.58, 0.54, 0.5, 0.46, 0.58, 0.38, 0.5, 0.3, 0.56])]]
		"gather_hand":                                       # an open hand reaching down to pick something up
			return [["box", 0.5, 0.66, 0.17, 0.16, 0.07], ["seg", 0.37, 0.52, 0.35, 0.16, 0.048], ["seg", 0.47, 0.5, 0.47, 0.08, 0.048],
				["seg", 0.57, 0.5, 0.59, 0.11, 0.048], ["seg", 0.66, 0.56, 0.71, 0.24, 0.045], ["seg", 0.34, 0.7, 0.16, 0.52, 0.05]]
		# ---- Angling: the catches, the log's rod, Tamsin's dishes
		"fish":
			return [["poly", _pts([0.14, 0.5, 0.24, 0.38, 0.4, 0.3, 0.58, 0.3, 0.7, 0.38, 0.76, 0.5, 0.7, 0.62, 0.58, 0.7, 0.4, 0.7, 0.24, 0.62])],
				["poly", _pts([0.72, 0.5, 0.9, 0.32, 0.88, 0.68])], ["-circle", 0.3, 0.46, 0.035], ["-arc", 0.42, 0.5, 0.12, 0.012, 300.0, 420.0]]
		"eel":
			return [["arc", 0.38, 0.42, 0.18, 0.06, 150.0, 330.0], ["arc", 0.62, 0.58, 0.18, 0.06, -30.0, 150.0], ["circle", 0.2, 0.36, 0.08],
				["poly", _pts([0.76, 0.66, 0.9, 0.58, 0.88, 0.76])], ["-circle", 0.18, 0.33, 0.025]]
		"shrimp":
			var o: Array = [["arc", 0.5, 0.5, 0.22, 0.075, 200.0, 470.0], ["circle", 0.3, 0.38, 0.07]]
			for k in 4:
				o.append(["seg", 0.42 + 0.08 * k, 0.7, 0.4 + 0.08 * k, 0.84, 0.018])
			o.append(["seg", 0.26, 0.32, 0.12, 0.14, 0.015])
			o.append(["seg", 0.3, 0.3, 0.28, 0.1, 0.015])
			o.append(["-circle", 0.29, 0.36, 0.02])
			return o
		"boot":
			return [["poly", _pts([0.3, 0.16, 0.56, 0.16, 0.56, 0.56, 0.84, 0.66, 0.86, 0.82, 0.24, 0.82, 0.26, 0.5])],
				["-seg", 0.3, 0.3, 0.52, 0.3, 0.015], ["-seg", 0.3, 0.4, 0.52, 0.4, 0.015], ["-box", 0.55, 0.78, 0.3, 0.012]]
		"scrap":
			return [["poly", _pts([0.16, 0.42, 0.34, 0.2, 0.5, 0.3, 0.7, 0.16, 0.86, 0.44, 0.74, 0.58, 0.82, 0.8, 0.52, 0.72, 0.3, 0.86, 0.22, 0.62])],
				["-circle", 0.5, 0.5, 0.09], ["circle", 0.5, 0.5, 0.05], ["-seg", 0.28, 0.4, 0.4, 0.52, 0.015]]
		"chip":
			var o: Array = [["box", 0.5, 0.5, 0.24, 0.24, 0.04], ["-box", 0.5, 0.5, 0.13, 0.13, 0.02], ["box", 0.5, 0.5, 0.08, 0.08, 0.01]]
			for k in 4:
				var t := 0.32 + 0.12 * k
				o.append(["seg", t, 0.12, t, 0.24, 0.02])
				o.append(["seg", t, 0.76, t, 0.88, 0.02])
				o.append(["seg", 0.12, t, 0.24, t, 0.02])
				o.append(["seg", 0.76, t, 0.88, t, 0.02])
			return o
		"vial":
			return [["box", 0.5, 0.56, 0.14, 0.3, 0.12], ["box", 0.5, 0.2, 0.17, 0.06, 0.02], ["-box", 0.5, 0.4, 0.1, 0.1, 0.02],
				["circle", 0.46, 0.66, 0.035], ["circle", 0.55, 0.56, 0.025]]
		"slug":
			return [["poly", _pts([0.12, 0.74, 0.26, 0.56, 0.5, 0.48, 0.7, 0.44, 0.82, 0.5, 0.86, 0.64, 0.8, 0.74])],
				["seg", 0.72, 0.46, 0.66, 0.24, 0.02], ["seg", 0.8, 0.48, 0.86, 0.26, 0.02], ["circle", 0.66, 0.24, 0.035], ["circle", 0.86, 0.26, 0.035],
				["-seg", 0.3, 0.66, 0.66, 0.6, 0.012]]
		"jelly":
			var o: Array = [["arc", 0.5, 0.5, 0.2, 0.12, 180.0, 360.0], ["box", 0.5, 0.48, 0.32, 0.03]]
			for k in 5:
				var x := 0.26 + 0.12 * k
				o.append(["arc", x + 0.04, 0.6, 0.04, 0.015, 90.0, 270.0])
				o.append(["arc", x - 0.0, 0.72, 0.04, 0.015, -90.0, 90.0])
			return o
		"leech":
			var o: Array = [["arc", 0.5, 0.62, 0.28, 0.085, 200.0, 340.0], ["circle", 0.25, 0.68, 0.07], ["circle", 0.77, 0.7, 0.06]]
			for a in [230.0, 255.0, 280.0, 305.0]:
				var d := Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a)))
				o.append(["-seg", 0.5 + d.x * 0.2, 0.62 + d.y * 0.2, 0.5 + d.x * 0.36, 0.62 + d.y * 0.36, 0.012])
			o.append(["-circle", 0.25, 0.68, 0.03])
			return o
		"angler":
			return [["poly", _pts([0.14, 0.58, 0.26, 0.42, 0.46, 0.36, 0.64, 0.42, 0.74, 0.56, 0.64, 0.7, 0.44, 0.76, 0.24, 0.72])],
				["poly", _pts([0.72, 0.56, 0.9, 0.4, 0.9, 0.74])], ["-poly", _pts([0.14, 0.6, 0.34, 0.56, 0.18, 0.68])],
				["arc", 0.34, 0.3, 0.12, 0.018, 170.0, 300.0], ["circle", 0.22, 0.24, 0.05], ["-circle", 0.36, 0.48, 0.03]]
		"wraith":
			var o: Array = [["arc", 0.36, 0.44, 0.22, 0.09, 150.0, 340.0], ["arc", 0.66, 0.6, 0.18, 0.07, -20.0, 160.0], ["circle", 0.16, 0.36, 0.1],
				["poly", _pts([0.82, 0.66, 0.96, 0.52, 0.94, 0.8])], ["-circle", 0.14, 0.33, 0.03]]
			o.append_array(_star_lines(Vector2(0.78, 0.22), 0.02, 0.11, 4, 0.018, 45.0))
			return o
		"rod":
			return [["seg", 0.14, 0.86, 0.78, 0.14, 0.03], ["circle", 0.3, 0.68, 0.09], ["-circle", 0.3, 0.68, 0.04],
				["seg", 0.78, 0.14, 0.78, 0.6, 0.012], ["arc", 0.72, 0.66, 0.06, 0.018, -10.0, 190.0], ["circle", 0.66, 0.6, 0.02]]
		"dish":
			return [["arc", 0.5, 0.46, 0.3, 0.07, 10.0, 170.0], ["box", 0.5, 0.48, 0.34, 0.03], ["box", 0.5, 0.82, 0.14, 0.03],
				["arc", 0.38, 0.28, 0.06, 0.018, 90.0, 270.0], ["arc", 0.38, 0.16, 0.06, 0.018, -90.0, 90.0],
				["arc", 0.58, 0.3, 0.06, 0.018, 90.0, 270.0], ["arc", 0.58, 0.18, 0.06, 0.018, -90.0, 90.0]]
		"skewer":
			return [["seg", 0.14, 0.86, 0.86, 0.14, 0.022], ["circle", 0.36, 0.64, 0.1], ["circle", 0.52, 0.48, 0.1], ["circle", 0.68, 0.32, 0.09],
				["-seg", 0.3, 0.62, 0.42, 0.58, 0.012], ["-seg", 0.46, 0.46, 0.58, 0.42, 0.012]]
		# ---- the general kit (levels 2-36)
		"battle_cry":
			var o: Array = _person(Vector2(0.36, 0.56), 0.6)
			for k in 3:
				o.append(["arc", 0.46, 0.38, 0.16 + 0.1 * k, 0.026, -60.0, 20.0])
			return o
		"charge":
			return [["poly", _pts([0.38, 0.3, 0.66, 0.3, 0.66, 0.18, 0.9, 0.5, 0.66, 0.82, 0.66, 0.7, 0.38, 0.7])],
				["seg", 0.08, 0.36, 0.28, 0.36, 0.03], ["seg", 0.04, 0.5, 0.3, 0.5, 0.03], ["seg", 0.08, 0.64, 0.28, 0.64, 0.03]]
		"claws":
			var o: Array = []
			for k in 3:
				var x := 0.28 + 0.17 * k
				o.append(["poly", _pts([x, 0.16, x + 0.07, 0.18, x + 0.02, 0.84, x - 0.04, 0.82])])
			o.append(["circle", 0.36, 0.9, 0.035])
			o.append(["circle", 0.6, 0.92, 0.03])
			return o
		"hobble":
			return [["poly", _pts([0.4, 0.1, 0.56, 0.1, 0.56, 0.58, 0.62, 0.64, 0.82, 0.68, 0.86, 0.84, 0.36, 0.84, 0.36, 0.6])],
				["-seg", 0.12, 0.62, 0.9, 0.28, 0.04], ["seg", 0.12, 0.62, 0.9, 0.28, 0.018],
				["ring", 0.28, 0.42, 0.06, 0.02], ["ring", 0.18, 0.5, 0.06, 0.02]]
		"disrupt":
			return [["arc", 0.5, 0.5, 0.3, 0.05, 30.0, 150.0], ["arc", 0.5, 0.5, 0.3, 0.05, 210.0, 330.0],
				["seg", 0.32, 0.32, 0.68, 0.68, 0.045], ["seg", 0.68, 0.32, 0.32, 0.68, 0.045]]
		"second_wind":
			return [["circle", 0.39, 0.46, 0.14], ["circle", 0.61, 0.46, 0.14], ["poly", _pts([0.26, 0.5, 0.74, 0.5, 0.5, 0.82])],
				["arc", 0.5, 0.5, 0.4, 0.028, 200.0, 300.0], ["poly", _xf(_pts([0.0, -0.07, 0.11, 0.0, 0.0, 0.07]), 30.0, Vector2.ZERO, 1.0, Vector2(0.72, 0.16))]]
		"roar":
			var o: Array = [["poly", _pts([0.22, 0.3, 0.6, 0.38, 0.6, 0.62, 0.22, 0.7, 0.34, 0.5])], ["-poly", _pts([0.3, 0.38, 0.52, 0.44, 0.52, 0.56, 0.3, 0.62, 0.38, 0.5])]]
			for k in 3:
				o.append(["arc", 0.56, 0.5, 0.14 + 0.1 * k, 0.026, -45.0, 45.0])
			return o
		"counter":
			return [["arc", 0.5, 0.5, 0.28, 0.045, 200.0, 340.0], ["poly", _pts([0.76, 0.34, 0.86, 0.56, 0.64, 0.5])],
				["arc", 0.5, 0.5, 0.28, 0.045, 20.0, 160.0], ["poly", _pts([0.24, 0.66, 0.14, 0.44, 0.36, 0.5])], ["circle", 0.5, 0.5, 0.07]]
		"grit":
			return [["box", 0.5, 0.52, 0.34, 0.2, 0.1], ["-box", 0.5, 0.52, 0.28, 0.14, 0.07],
				["poly", _pts([0.24, 0.5, 0.33, 0.42, 0.42, 0.56, 0.5, 0.42, 0.58, 0.56, 0.67, 0.42, 0.76, 0.5, 0.76, 0.56, 0.67, 0.48, 0.58, 0.62, 0.5, 0.48, 0.42, 0.62, 0.33, 0.48, 0.24, 0.56])],
				["seg", 0.3, 0.2, 0.42, 0.28, 0.03], ["seg", 0.7, 0.2, 0.58, 0.28, 0.03]]
		"cleave":
			return [["poly", _pts([0.1, 0.62, 0.2, 0.4, 0.36, 0.26, 0.5, 0.22, 0.64, 0.26, 0.8, 0.4, 0.9, 0.62, 0.76, 0.48, 0.62, 0.4, 0.5, 0.38, 0.38, 0.4, 0.24, 0.48])],
				["seg", 0.5, 0.36, 0.5, 0.9, 0.035], ["poly", _pts([0.5, 0.3, 0.72, 0.36, 0.7, 0.56, 0.5, 0.5])]]
		"rally":
			var o: Array = _person(Vector2(0.5, 0.6), 0.5)
			o.append_array(_person(Vector2(0.24, 0.66), 0.38))
			o.append_array(_person(Vector2(0.76, 0.66), 0.38))
			o.append(["poly", _pts([0.5, 0.06, 0.62, 0.2, 0.38, 0.2])])
			return o
		"broken_chain":
			return [["ring", 0.3, 0.62, 0.13, 0.04], ["ring", 0.7, 0.38, 0.13, 0.04], ["-box", 0.42, 0.56, 0.05, 0.05], ["-box", 0.58, 0.44, 0.05, 0.05]] \
				+ _star_lines(C, 0.06, 0.16, 4, 0.025, PI / 4.0)
		"hurl":
			return [["poly", _pts([0.56, 0.24, 0.76, 0.2, 0.86, 0.38, 0.8, 0.58, 0.6, 0.6, 0.5, 0.42])],
				["seg", 0.12, 0.6, 0.42, 0.48, 0.028], ["seg", 0.16, 0.76, 0.46, 0.6, 0.028], ["seg", 0.3, 0.86, 0.54, 0.7, 0.028]]
		"toxin_dart":
			return [["poly", _bullet(Vector2(0.44, 0.56), -40.0, 0.62, 0.12)], ["seg", 0.18, 0.86, 0.3, 0.72, 0.03],
				["poly", _pts([0.74, 0.12, 0.8, 0.24, 0.84, 0.32, 0.8, 0.4, 0.74, 0.42, 0.68, 0.4, 0.64, 0.32, 0.68, 0.24])]]
		"hex_ward":
			var hex := PackedVector2Array()
			for i in 6:
				hex.append(C + Vector2(cos(TAU * i / 6.0 + PI / 6.0), sin(TAU * i / 6.0 + PI / 6.0)) * 0.38)
			var o: Array = [["poly", hex], ["-poly", _xf(hex, 0.0, C, 0.82)]]
			for i in 6:
				var a := TAU * i / 6.0
				o.append(["circle", 0.5 + cos(a) * 0.17, 0.5 + sin(a) * 0.17, 0.045])
			o.append(["circle", 0.5, 0.5, 0.05])
			return o
		"neural_up":
			return [["circle", 0.4, 0.52, 0.17], ["circle", 0.6, 0.52, 0.17], ["-seg", 0.5, 0.36, 0.5, 0.7, 0.015],
				["-arc", 0.4, 0.52, 0.08, 0.012, 180.0, 360.0], ["-arc", 0.6, 0.52, 0.08, 0.012, 0.0, 180.0],
				["poly", _pts([0.5, 0.06, 0.62, 0.22, 0.38, 0.22])]]
		"mask":
			return [["poly", _pts([0.12, 0.4, 0.3, 0.32, 0.5, 0.38, 0.7, 0.32, 0.88, 0.4, 0.82, 0.62, 0.62, 0.68, 0.5, 0.58, 0.38, 0.68, 0.18, 0.62])],
				["-poly", _pts([0.24, 0.46, 0.32, 0.42, 0.42, 0.46, 0.38, 0.54, 0.28, 0.54])], ["-poly", _pts([0.76, 0.46, 0.68, 0.42, 0.58, 0.46, 0.62, 0.54, 0.72, 0.54])]]
		"jolt":
			return [["circle", 0.42, 0.42, 0.2], ["poly", _pts([0.3, 0.56, 0.54, 0.56, 0.5, 0.86, 0.34, 0.86])], ["-circle", 0.42, 0.42, 0.12],
				["poly", _bolt(Vector2(0.72, 0.36), 0.5)]]
		"purge":
			return [["poly", _pts([0.38, 0.14, 0.62, 0.14, 0.62, 0.22, 0.58, 0.22, 0.58, 0.44, 0.76, 0.8, 0.24, 0.8, 0.42, 0.44, 0.42, 0.22, 0.38, 0.22])],
				["-poly", _pts([0.47, 0.26, 0.53, 0.26, 0.53, 0.46, 0.66, 0.72, 0.34, 0.72, 0.47, 0.46])],
				["box", 0.5, 0.6, 0.1, 0.03], ["box", 0.5, 0.6, 0.03, 0.1]]
		"sleep":
			return [["circle", 0.42, 0.56, 0.26], ["-circle", 0.54, 0.46, 0.22],
				["seg", 0.62, 0.14, 0.76, 0.14, 0.022], ["seg", 0.76, 0.14, 0.62, 0.28, 0.022], ["seg", 0.62, 0.28, 0.76, 0.28, 0.022],
				["seg", 0.78, 0.34, 0.86, 0.34, 0.016], ["seg", 0.86, 0.34, 0.78, 0.42, 0.016], ["seg", 0.78, 0.42, 0.86, 0.42, 0.016]]
		"spike":
			return [["ring", 0.42, 0.58, 0.2, 0.035], ["poly", _xf(_pts([0.5, 0.06, 0.58, 0.5, 0.5, 0.94, 0.42, 0.5]), 40.0)], ["circle", 0.42, 0.58, 0.05]]
		"ecg_heart":
			return [["circle", 0.36, 0.4, 0.17], ["circle", 0.64, 0.4, 0.17], ["poly", _pts([0.2, 0.46, 0.8, 0.46, 0.5, 0.86])],
				["-poly", _pts([0.12, 0.5, 0.34, 0.5, 0.4, 0.36, 0.48, 0.66, 0.56, 0.42, 0.6, 0.5, 0.88, 0.5, 0.88, 0.55, 0.63, 0.55, 0.56, 0.62, 0.48, 0.8, 0.4, 0.5, 0.37, 0.55, 0.12, 0.55])]]
		"swarm":
			var o: Array = []
			for i in 14:
				var a := TAU * i / 14.0 * 2.3
				var r := 0.12 + 0.025 * i
				o.append(["circle", 0.5 + cos(a) * r, 0.5 + sin(a) * r, 0.05 - 0.0018 * i])
			return o
		"ration":
			return [["box", 0.5, 0.54, 0.32, 0.22, 0.04], ["-box", 0.5, 0.54, 0.26, 0.16, 0.02], ["box", 0.36, 0.54, 0.03, 0.22], ["box", 0.64, 0.54, 0.03, 0.22],
				["box", 0.5, 0.54, 0.32, 0.03], ["poly", _pts([0.3, 0.32, 0.4, 0.2, 0.6, 0.2, 0.7, 0.32])]]
		"alarm":
			var oct := PackedVector2Array()
			for i in 8:
				oct.append(C + Vector2(cos(TAU * i / 8.0 + PI / 8.0), sin(TAU * i / 8.0 + PI / 8.0)) * 0.38)
			return [["poly", oct], ["-poly", _xf(oct, 0.0, C, 0.8)], ["box", 0.5, 0.42, 0.045, 0.16, 0.02], ["circle", 0.5, 0.7, 0.05]]
		"multi_cross":
			return [["box", 0.5, 0.36, 0.16, 0.055, 0.02], ["box", 0.5, 0.36, 0.055, 0.16, 0.02],
				["box", 0.26, 0.66, 0.13, 0.045, 0.02], ["box", 0.26, 0.66, 0.045, 0.13, 0.02],
				["box", 0.74, 0.66, 0.13, 0.045, 0.02], ["box", 0.74, 0.66, 0.045, 0.13, 0.02]]
		"overflow":
			return [["poly", _pts([0.22, 0.4, 0.78, 0.4, 0.7, 0.86, 0.3, 0.86])], ["-poly", _pts([0.28, 0.46, 0.72, 0.46, 0.65, 0.8, 0.35, 0.8])],
				["arc", 0.38, 0.4, 0.08, 0.03, 180.0, 360.0], ["arc", 0.54, 0.4, 0.08, 0.03, 180.0, 360.0], ["arc", 0.7, 0.4, 0.08, 0.03, 180.0, 300.0],
				["poly", _pts([0.5, 0.06, 0.6, 0.2, 0.4, 0.2])], ["box", 0.5, 0.63, 0.15, 0.1]]
		"knife":
			return [["poly", _xf(_pts([0.5, 0.06, 0.58, 0.16, 0.6, 0.56, 0.44, 0.56, 0.44, 0.2]), 35.0)],
				["seg", 0.3, 0.66, 0.54, 0.82, 0.03], ["seg", 0.28, 0.82, 0.38, 0.92, 0.05]]
		"paint_mark":
			return [["poly", _pts([0.5, 0.1, 0.9, 0.5, 0.5, 0.9, 0.1, 0.5])], ["-poly", _pts([0.5, 0.2, 0.8, 0.5, 0.5, 0.8, 0.2, 0.5])],
				["circle", 0.5, 0.5, 0.11], ["-circle", 0.5, 0.5, 0.05]]
		"antenna":
			var o: Array = [["seg", 0.5, 0.44, 0.5, 0.9, 0.035], ["seg", 0.34, 0.9, 0.66, 0.9, 0.03], ["circle", 0.5, 0.4, 0.07]]
			for k in 2:
				o.append(["arc", 0.5, 0.4, 0.17 + 0.12 * k, 0.03, 220.0, 320.0])
			return o
		"disruptor":
			return [["poly", _bullet(Vector2(0.38, 0.5), 0.0, 0.5, 0.22)],
				["poly", _pts([0.66, 0.28, 0.8, 0.42, 0.7, 0.48, 0.86, 0.66, 0.68, 0.54, 0.76, 0.48])]]
		"back_arrow":
			return [["arc", 0.56, 0.52, 0.26, 0.05, 160.0, 360.0], ["poly", _pts([0.16, 0.42, 0.42, 0.42, 0.29, 0.66])],
				["seg", 0.62, 0.84, 0.86, 0.84, 0.025], ["seg", 0.58, 0.9, 0.78, 0.9, 0.02]]
		"flashbang":
			var star := PackedVector2Array()
			for i in 16:
				var r := 0.42 if i % 2 == 0 else 0.22
				var a := -PI / 2.0 + TAU * i / 16.0
				star.append(C + Vector2(cos(a), sin(a)) * r)
			return [["poly", star], ["-circle", 0.5, 0.5, 0.17], ["circle", 0.5, 0.5, 0.11]]
		"scatter":
			var o: Array = [["poly", _pts([0.12, 0.44, 0.3, 0.44, 0.3, 0.56, 0.12, 0.56])]]
			for i in 7:
				var a := deg_to_rad(-30.0 + 10.0 * i)
				var r := 0.42 + 0.06 * (i % 2)
				o.append(["circle", 0.3 + cos(a) * r, 0.5 + sin(a) * r, 0.045])
			o.append(["seg", 0.34, 0.5, 0.56, 0.38, 0.016])
			o.append(["seg", 0.34, 0.5, 0.56, 0.62, 0.016])
			return o
		"eye_slash":
			return [["poly", _pts([0.12, 0.5, 0.3, 0.34, 0.5, 0.28, 0.7, 0.34, 0.88, 0.5, 0.7, 0.66, 0.5, 0.72, 0.3, 0.66])],
				["-poly", _pts([0.2, 0.5, 0.34, 0.39, 0.5, 0.35, 0.66, 0.39, 0.8, 0.5, 0.66, 0.61, 0.5, 0.65, 0.34, 0.61])],
				["circle", 0.5, 0.5, 0.1], ["seg", 0.18, 0.84, 0.82, 0.16, 0.035]]
		"bear_trap":
			var o: Array = [["arc", 0.5, 0.62, 0.3, 0.04, 180.0, 360.0], ["box", 0.5, 0.66, 0.36, 0.035, 0.01], ["circle", 0.5, 0.66, 0.06]]
			for i in 5:
				var x := 0.28 + 0.11 * i
				o.append(["poly", _pts([x - 0.035, 0.6, x + 0.035, 0.6, x, 0.46])])
			o.append(["seg", 0.5, 0.72, 0.5, 0.9, 0.025])
			return o
		"volley":
			var o: Array = []
			for i in 3:
				var c := Vector2(0.3 + 0.2 * i, 0.36 + 0.14 * (i % 2))
				o.append(["poly", _bullet(c, 55.0, 0.24, 0.1)])
				o.append(["seg", c.x - 0.2, c.y - 0.28, c.x - 0.1, c.y - 0.14, 0.014])
			o.append(["box", 0.5, 0.86, 0.38, 0.025])
			o.append(["arc", 0.5, 0.86, 0.16, 0.02, 200.0, 340.0])
			return o
		"syringe":
			return [["poly", _xf(_pts([0.4, 0.3, 0.6, 0.3, 0.6, 0.72, 0.4, 0.72]), 45.0)], ["-poly", _xf(_pts([0.45, 0.42, 0.55, 0.42, 0.55, 0.66, 0.45, 0.66]), 45.0)],
				["seg", 0.64, 0.36, 0.84, 0.16, 0.018], ["seg", 0.28, 0.58, 0.42, 0.72, 0.03], ["seg", 0.3, 0.7, 0.18, 0.82, 0.04]]
		"watchtower":
			var o: Array = [["ring", 0.5, 0.42, 0.24, 0.03], ["circle", 0.5, 0.42, 0.05]]
			o.append_array(_star_lines(Vector2(0.5, 0.42), 0.16, 0.32, 4, 0.025, 0.0))
			o.append(["poly", _pts([0.1, 0.9, 0.3, 0.72, 0.42, 0.8, 0.58, 0.66, 0.9, 0.9])])
			return o
		"venom_drop":
			return [["poly", _pts([0.5, 0.12, 0.64, 0.36, 0.72, 0.54, 0.68, 0.7, 0.58, 0.8, 0.5, 0.82, 0.42, 0.8, 0.32, 0.7, 0.28, 0.54, 0.36, 0.36])],
				["-circle", 0.44, 0.56, 0.05], ["-circle", 0.56, 0.56, 0.05], ["-box", 0.5, 0.7, 0.07, 0.015]]
		# ---- spec abilities (talent port)
		"shield_wall":
			var o: Array = []
			for k in 3:
				var c := Vector2(0.26 + 0.24 * k, 0.52 + (0.0 if k == 1 else 0.05))
				o.append(["poly", _shield(c, 0.4)])
				o.append(["-poly", _shield(c, 0.24)])
			return o
		"magnet":
			return [["arc", 0.5, 0.46, 0.22, 0.07, 180.0, 360.0], ["box", 0.28, 0.62, 0.07, 0.16], ["box", 0.72, 0.62, 0.07, 0.16],
				["-box", 0.28, 0.72, 0.075, 0.03], ["-box", 0.72, 0.72, 0.075, 0.03], ["seg", 0.42, 0.88, 0.58, 0.88, 0.02], ["seg", 0.5, 0.82, 0.5, 0.94, 0.02]]
		"tower_shield":
			return [["box", 0.5, 0.5, 0.27, 0.36, 0.06], ["-box", 0.5, 0.5, 0.21, 0.3, 0.04], ["box", 0.5, 0.5, 0.05, 0.3], ["box", 0.5, 0.42, 0.21, 0.04],
				["circle", 0.5, 0.42, 0.07]]
		"banner":
			return [["seg", 0.3, 0.12, 0.3, 0.9, 0.03], ["circle", 0.3, 0.1, 0.04],
				["poly", _pts([0.33, 0.18, 0.8, 0.18, 0.7, 0.34, 0.8, 0.5, 0.33, 0.5])], ["-circle", 0.53, 0.34, 0.06]]
		"fortress":
			return [["poly", _pts([0.16, 0.86, 0.16, 0.3, 0.26, 0.3, 0.26, 0.4, 0.36, 0.4, 0.36, 0.3, 0.46, 0.3, 0.46, 0.4, 0.54, 0.4, 0.54, 0.3,
				0.64, 0.3, 0.64, 0.4, 0.74, 0.4, 0.74, 0.3, 0.84, 0.3, 0.84, 0.86])], ["-box", 0.5, 0.74, 0.09, 0.13, 0.08], ["-box", 0.3, 0.56, 0.03, 0.06], ["-box", 0.7, 0.56, 0.03, 0.06]]
		"whirl":
			var o: Array = [["circle", 0.5, 0.5, 0.07]]
			for k in 3:
				var a0 := 120.0 * k
				o.append(["arc", 0.5, 0.5, 0.28, 0.035, a0, a0 + 80.0])
				var tip := Vector2(0.5, 0.5) + Vector2(cos(deg_to_rad(a0 + 88.0)), sin(deg_to_rad(a0 + 88.0))) * 0.28
				o.append(["poly", _xf(_pts([0.0, -0.09, 0.14, 0.0, 0.0, 0.09]), a0 + 178.0, Vector2.ZERO, 1.0, tip)])
			return o
		"axe":
			return [["seg", 0.3, 0.86, 0.62, 0.2, 0.035], ["poly", _pts([0.5, 0.2, 0.84, 0.14, 0.82, 0.5, 0.6, 0.4])], ["-circle", 0.67, 0.31, 0.03]]
		"blades_ring":
			var o: Array = [["circle", 0.5, 0.5, 0.08]]
			for k in 4:
				o.append(["poly", _xf(_pts([0.5, 0.08, 0.56, 0.18, 0.54, 0.4, 0.46, 0.4, 0.44, 0.18]), 90.0 * k + 20.0)])
			return o
		"phase_blade":
			var bl := _pts([0.5, 0.08, 0.57, 0.2, 0.56, 0.66, 0.44, 0.66, 0.43, 0.2])
			return [["poly", _xf(bl, 40.0, Vector2(0.5, 0.5), 0.8, Vector2(-0.12, 0.04))], ["-poly", _xf(bl, 40.0, Vector2(0.5, 0.5), 0.6, Vector2(-0.12, 0.04))],
				["poly", _xf(bl, 40.0, Vector2(0.5, 0.5), 0.8, Vector2(0.1, -0.02))], ["seg", 0.42, 0.72, 0.56, 0.84, 0.03]]
		"rising_blade":
			return [["poly", _pts([0.5, 0.08, 0.57, 0.2, 0.56, 0.62, 0.44, 0.62, 0.43, 0.2])], ["box", 0.5, 0.66, 0.16, 0.03, 0.01], ["box", 0.5, 0.78, 0.035, 0.1],
				["seg", 0.14, 0.52, 0.26, 0.4, 0.025], ["seg", 0.26, 0.4, 0.38, 0.52, 0.025], ["seg", 0.62, 0.52, 0.74, 0.4, 0.025], ["seg", 0.74, 0.4, 0.86, 0.52, 0.025]]
		"scope_round":
			var o: Array = [["ring", 0.5, 0.5, 0.32, 0.035]]
			o.append_array(_star_lines(C, 0.2, 0.44, 4, 0.025, 0.0))
			o.append(["poly", _bullet(C, -90.0, 0.3, 0.13)])
			return o
		"pierce":
			return [["ring", 0.36, 0.56, 0.12, 0.03], ["ring", 0.62, 0.42, 0.12, 0.03],
				["poly", _xf(_pts([0.08, 0.47, 0.7, 0.47, 0.7, 0.4, 0.92, 0.5, 0.7, 0.6, 0.7, 0.53, 0.08, 0.53]), -28.0)]]
		"skull_reticle":
			var o: Array = [["ring", 0.5, 0.5, 0.36, 0.03]]
			o.append_array(_star_lines(C, 0.3, 0.44, 4, 0.03, 0.0))
			o.append_array([["circle", 0.5, 0.46, 0.17], ["box", 0.5, 0.62, 0.09, 0.06, 0.02], ["-circle", 0.44, 0.47, 0.045], ["-circle", 0.56, 0.47, 0.045]])
			return o
		"star_reticle":
			var star := PackedVector2Array()
			for i in 8:
				var r := 0.3 if i % 2 == 0 else 0.09
				var a := -PI / 2.0 + TAU * i / 8.0
				star.append(C + Vector2(cos(a), sin(a)) * r)
			return [["ring", 0.5, 0.5, 0.36, 0.03], ["poly", star]]
		"web":
			var o: Array = _star_lines(C, 0.0, 0.4, 8, 0.018, 0.0)
			for k in 3:
				o.append(["ring", 0.5, 0.5, 0.12 + 0.11 * k, 0.016])
			o.append(["circle", 0.5, 0.5, 0.07])
			return o
		"emp":
			return [["poly", _bolt(C, 0.5)], ["arc", 0.5, 0.5, 0.3, 0.03, 200.0, 340.0], ["arc", 0.5, 0.5, 0.3, 0.03, 20.0, 160.0],
				["arc", 0.5, 0.5, 0.4, 0.025, 215.0, 325.0], ["arc", 0.5, 0.5, 0.4, 0.025, 35.0, 145.0]]
		"ice_block":
			var o: Array = [["box", 0.5, 0.5, 0.34, 0.34, 0.06], ["-box", 0.5, 0.5, 0.28, 0.28, 0.04]]
			o.append_array(_snowflake(C, 0.22, 0.03))
			return o
		"zero_burst":
			var o: Array = _snowflake(C, 0.26, 0.032)
			o.append_array(_star_lines(C, 0.33, 0.44, 12, 0.02, 0.13))
			return o
		"flower":
			var o: Array = []
			for i in 6:
				var a := TAU * i / 6.0
				o.append(["circle", 0.5 + cos(a) * 0.2, 0.46 + sin(a) * 0.2, 0.12])
			o.append(["-circle", 0.5, 0.46, 0.11])
			o.append(["circle", 0.5, 0.46, 0.07])
			o.append(["seg", 0.5, 0.7, 0.5, 0.92, 0.025])
			return o
		"wings_cross":
			var o: Array = [["box", 0.5, 0.52, 0.16, 0.055, 0.02], ["box", 0.5, 0.52, 0.055, 0.16, 0.02]]
			for k in 3:
				o.append(["arc", 0.5, 0.52, 0.24 + 0.07 * k, 0.022, 190.0, 250.0])
				o.append(["arc", 0.5, 0.52, 0.24 + 0.07 * k, 0.022, 290.0, 350.0])
			return o
		# ---- talent passives
		"plating":
			return [["box", 0.5, 0.3, 0.3, 0.08, 0.03], ["box", 0.5, 0.5, 0.3, 0.08, 0.03], ["box", 0.5, 0.7, 0.3, 0.08, 0.03],
				["-circle", 0.28, 0.3, 0.025], ["-circle", 0.72, 0.3, 0.025], ["-circle", 0.28, 0.5, 0.025], ["-circle", 0.72, 0.5, 0.025],
				["-circle", 0.28, 0.7, 0.025], ["-circle", 0.72, 0.7, 0.025]]
		"threat":
			return [["poly", _pts([0.5, 0.12, 0.88, 0.82, 0.12, 0.82])], ["-poly", _pts([0.5, 0.24, 0.78, 0.76, 0.22, 0.76])],
				["box", 0.5, 0.5, 0.04, 0.14, 0.02], ["circle", 0.5, 0.7, 0.04]]
		"heart":
			return [["circle", 0.37, 0.4, 0.16], ["circle", 0.63, 0.4, 0.16], ["poly", _pts([0.22, 0.46, 0.78, 0.46, 0.5, 0.84])]]
		"last_stand":
			return [["poly", _shield(C, 0.76)], ["-poly", _shield(C, 0.56)], ["box", 0.5, 0.42, 0.045, 0.14, 0.02], ["circle", 0.5, 0.66, 0.05]]
		"kinetic":
			var o: Array = [["circle", 0.5, 0.5, 0.12]]
			for i in 4:
				var a := TAU * i / 4.0 + PI / 4.0
				var d := Vector2(cos(a), sin(a))
				o.append(["seg", 0.5 + d.x * 0.42, 0.5 + d.y * 0.42, 0.5 + d.x * 0.24, 0.5 + d.y * 0.24, 0.03])
				o.append(["poly", _xf(_pts([0.0, -0.08, 0.1, 0.0, 0.0, 0.08]), rad_to_deg(a) + 180.0, Vector2.ZERO, 1.0, C + d * 0.22)])
			return o
		"crit_star":
			var star := PackedVector2Array()
			for i in 16:
				var r := 0.4 if i % 2 == 0 else 0.17
				var a := -PI / 2.0 + TAU * i / 16.0
				star.append(C + Vector2(cos(a), sin(a)) * r)
			return [["poly", star], ["-circle", 0.5, 0.5, 0.07]]
		"chevrons":
			var o: Array = []
			for k in 3:
				var x := 0.24 + 0.2 * k
				o.append(["seg", x, 0.26, x + 0.16, 0.5, 0.045])
				o.append(["seg", x + 0.16, 0.5, x, 0.74, 0.045])
			return o
		"velocity":
			return [["poly", _bullet(Vector2(0.6, 0.5), 0.0, 0.42, 0.2)], ["seg", 0.12, 0.36, 0.32, 0.36, 0.02], ["seg", 0.08, 0.5, 0.34, 0.5, 0.02],
				["seg", 0.12, 0.64, 0.32, 0.64, 0.02]]
		"mark":
			return [["ring", 0.5, 0.5, 0.34, 0.035], ["ring", 0.5, 0.5, 0.2, 0.035], ["circle", 0.5, 0.5, 0.07],
				["poly", _pts([0.5, 0.02, 0.58, 0.14, 0.42, 0.14])], ["poly", _pts([0.5, 0.98, 0.58, 0.86, 0.42, 0.86])]]
		"battery":
			return [["box", 0.5, 0.54, 0.2, 0.32, 0.04], ["box", 0.5, 0.19, 0.08, 0.04, 0.01], ["-box", 0.5, 0.54, 0.15, 0.27, 0.02],
				["box", 0.5, 0.7, 0.11, 0.07, 0.01], ["box", 0.5, 0.53, 0.11, 0.07, 0.01]]
		"clock":
			var o: Array = [["ring", 0.5, 0.5, 0.34, 0.04], ["seg", 0.5, 0.5, 0.5, 0.28, 0.03], ["seg", 0.5, 0.5, 0.66, 0.58, 0.03], ["circle", 0.5, 0.5, 0.04]]
			o.append_array(_star_lines(C, 0.24, 0.29, 12, 0.012, 0.0))
			return o
	push_error("build_icons: no symbol %s" % id)
	return [["circle", 0.5, 0.5, 0.2]]
