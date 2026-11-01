class_name ShuttleCabin
extends Node3D
## The Ashfall shuttle's passenger cabin (the intro cinematic; built in code, flat-shaded like the rest): a narrow hold
## along local X (8 m long, 2.6 m wide, 2.2 m high), bench seats down both walls, grab rails and a cargo net, a dim
## red cabin light and an amber strip, the cockpit door at +X, and a window in the -Z wall showing what's outside
## (the cabin flies through the real world: whatever lies off its -Z side). Seated on the benches: a few silent
## volunteers in ragged scrap gear and -- among them -- the player's own character in their starter outfit.
## The window: a clean gap in the wall (nothing overlapping it: no rib or bench pad across it) with one faintly tinted
## pane set in the gap itself -- no face of it shares a plane with the wall's, so nothing z-fights.
## Camera spots for filming: aisle_view (down the cabin), window_view (at the window, looking out).

const LENGTH := 8.0
const WIDTH := 2.6
const HEIGHT := 2.2
const SEAT_HEIGHT := 0.46
## Bench seats: [x along the cabin, side (+1: the +Z wall, facing -Z; -1: the -Z wall, facing +Z)].
const SEATS := [[-2.8, 1], [-1.9, 1], [-1.0, 1], [0.2, 1], [1.4, 1], [2.4, 1], [-2.4, -1], [-1.3, -1], [-0.3, -1], [3.0, -1]]
## Which seat is the player's (the rest: volunteers where VOLUNTEER_SEATS says).
const PLAYER_SEAT := 3
const VOLUNTEER_SEATS := [0, 2, 5, 6, 9]          # (none on the window's bench under the glass: the view stays clear)
## The window in the -Z wall: x range and y range (m).
const WINDOW_X := Vector2(-0.8, 1.6)
const WINDOW_Y := Vector2(1.0, 1.7)

var player_model: Node3D
var volunteers: Array[Node3D] = []
var window_view: Transform3D
var aisle_view: Transform3D
var _mats := {}


## Builds it: `app` / `class_id` the player's character (null: the default look).
func build(app: CharacterAppearance, class_id: String) -> void:
	_shell()
	for i in VOLUNTEER_SEATS.size():
		volunteers.append(_seat(SEATS[VOLUNTEER_SEATS[i]], _volunteer(i)))
	player_model = _seat(SEATS[PLAYER_SEAT], _player_figure(app, class_id))
	player_model.name = "PlayerFigure"
	aisle_view = Transform3D(Basis.IDENTITY, Vector3(-3.7, 1.75, 0.15)).looking_at(Vector3(1.0, 0.95, 0.0), Vector3.UP)
	window_view = Transform3D(Basis.IDENTITY, Vector3(0.4, 1.38, 0.35)).looking_at(Vector3(0.4, 1.22, -6.0), Vector3.UP)
	var light := OmniLight3D.new()                           # the one cabin light: dim red
	light.name = "CabinLight"
	light.light_color = Color(1.0, 0.42, 0.32)
	light.light_energy = 1.3
	light.omni_range = 7.0
	light.shadow_enabled = false
	light.position = Vector3(0.0, HEIGHT - 0.2, 0.0)
	add_child(light)


func _mat(c: Color, emit := 0.0) -> StandardMaterial3D:
	var k := "%s_%f" % [c.to_html(), emit]
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		if emit > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = emit
		_mats[k] = m
	return _mats[k]


func _box(c: Vector3, s: Vector3, m: StandardMaterial3D, name_ := "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = s
	mi.mesh = b
	mi.material_override = m
	mi.position = c
	if name_ != "":
		mi.name = name_
	# the hull keeps the sun out (else it shines through the walls and throws the passengers' shadows onto the far
	# wall); only the window lets it in
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if m.emission_enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mi)
	return mi


func _shell() -> void:
	var hull := _mat(Color(0.20, 0.21, 0.23))
	var dark := _mat(Color(0.10, 0.105, 0.115))
	var rust := _mat(Color(0.36, 0.22, 0.12))
	var bench := _mat(Color(0.30, 0.25, 0.19))
	var hx := LENGTH * 0.5
	var hz := WIDTH * 0.5
	_box(Vector3(0, -0.05, 0), Vector3(LENGTH, 0.1, WIDTH), dark, "Floor")
	_box(Vector3(0, HEIGHT + 0.05, 0), Vector3(LENGTH, 0.1, WIDTH), hull, "Ceiling")
	_box(Vector3(-hx - 0.05, HEIGHT * 0.5, 0), Vector3(0.1, HEIGHT, WIDTH), hull, "AftWall")
	_box(Vector3(hx + 0.05, HEIGHT * 0.5, 0), Vector3(0.1, HEIGHT, WIDTH), hull, "CockpitWall")
	_box(Vector3(hx - 0.02, 1.0, 0), Vector3(0.06, 1.9, 0.9), rust, "CockpitDoor")
	_box(Vector3(hx - 0.06, 1.55, 0.3), Vector3(0.04, 0.16, 0.16), _mat(Color(1.0, 0.3, 0.15), 3.0), "DoorLamp")
	_box(Vector3(0, HEIGHT * 0.5, hz + 0.05), Vector3(LENGTH, HEIGHT, 0.1), hull, "WallPort")
	# the -Z wall, with the window cut out of it
	var wx0 := WINDOW_X.x
	var wx1 := WINDOW_X.y
	_box(Vector3((-hx + wx0) * 0.5, HEIGHT * 0.5, -hz - 0.05), Vector3(wx0 + hx, HEIGHT, 0.1), hull, "WallStarboardAft")
	_box(Vector3((hx + wx1) * 0.5, HEIGHT * 0.5, -hz - 0.05), Vector3(hx - wx1, HEIGHT, 0.1), hull, "WallStarboardFore")
	_box(Vector3((wx0 + wx1) * 0.5, WINDOW_Y.x * 0.5, -hz - 0.05), Vector3(wx1 - wx0, WINDOW_Y.x, 0.1), hull, "WallUnderWindow")
	_box(Vector3((wx0 + wx1) * 0.5, (HEIGHT + WINDOW_Y.y) * 0.5, -hz - 0.05), Vector3(wx1 - wx0, HEIGHT - WINDOW_Y.y, 0.1), hull, "WallOverWindow")
	var glass := StandardMaterial3D.new()                       # the pane, in the gap itself (the wall's middle plane)
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.albedo_color = Color(0.85, 0.62, 0.45, 0.07)
	var pane := MeshInstance3D.new()
	pane.name = "WindowGlass"
	var q := QuadMesh.new()
	q.size = Vector2(wx1 - wx0, WINDOW_Y.y - WINDOW_Y.x)
	pane.mesh = q
	pane.material_override = glass
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.position = Vector3((wx0 + wx1) * 0.5, (WINDOW_Y.x + WINDOW_Y.y) * 0.5, -hz - 0.05)
	add_child(pane)
	var frame := _mat(Color(0.42, 0.43, 0.45))
	for y in [WINDOW_Y.x, WINDOW_Y.y]:
		_box(Vector3((wx0 + wx1) * 0.5, y, -hz + 0.02), Vector3(wx1 - wx0 + 0.12, 0.06, 0.08), frame)
	for x in [wx0, wx1, (wx0 + wx1) * 0.5]:
		_box(Vector3(x, (WINDOW_Y.x + WINDOW_Y.y) * 0.5, -hz + 0.02), Vector3(0.06, WINDOW_Y.y - WINDOW_Y.x + 0.06, 0.08), frame)
	# benches, rails, the strip light, a cargo net, ribs
	for side in [1, -1]:
		var z: float = (hz - 0.28) * side
		_box(Vector3(0, SEAT_HEIGHT - 0.04, z), Vector3(LENGTH - 0.6, 0.08, 0.5), bench, "Bench")
		_box(Vector3(0, SEAT_HEIGHT * 0.5, z + 0.12 * side), Vector3(LENGTH - 0.6, SEAT_HEIGHT - 0.08, 0.06), dark)
		_box(Vector3(0, 0.8, (hz - 0.04) * side), Vector3(LENGTH - 0.6, 0.36, 0.04), bench)           # back pad (under the sill)
		_box(Vector3(0, HEIGHT - 0.25, (hz - 0.35) * side), Vector3(LENGTH - 0.4, 0.04, 0.04), frame)  # grab rail
	_box(Vector3(0, HEIGHT - 0.02, 0), Vector3(LENGTH - 1.0, 0.03, 0.08), _mat(Color(1.0, 0.62, 0.25), 2.2), "StripLight")
	for i in 7:
		var x := -hx + 0.6 + i * (LENGTH - 1.2) / 6.0
		for side in [1, -1]:
			if side < 0 and x > WINDOW_X.x - 0.2 and x < WINDOW_X.y + 0.2:
				continue                                                                         # (not across the window)
			_box(Vector3(x, HEIGHT * 0.5, (hz - 0.06) * side), Vector3(0.12, HEIGHT, 0.06), dark)    # ribs
	_box(Vector3(-hx + 0.35, 1.1, 0), Vector3(0.5, 1.6, 1.6), _mat(Color(0.24, 0.20, 0.14)), "CargoNet")
	for i in 3:
		_box(Vector3(-hx + 0.45, 0.35 + i * 0.35, 0.3 - i * 0.25), Vector3(0.5, 0.32, 0.45), rust)       # crates


## A seat anchor (the seat surface, facing across the aisle) with `model` sat on it.
func _seat(seat: Array, model: Node3D) -> Node3D:
	var side := int(seat[1])
	var anchor := Node3D.new()
	anchor.name = "Seat_%d" % get_children().size()
	anchor.position = Vector3(float(seat[0]), SEAT_HEIGHT, (WIDTH * 0.5 - 0.3) * side)
	anchor.rotation.y = 0.0 if side > 0 else PI                   # facing -Z / +Z: across the aisle
	add_child(anchor)
	anchor.add_child(model)
	var anim := AnimationPlayer.new()
	model.add_child(anim)
	anim.root_node = NodePath("..")
	anim.add_animation_library(&"", CharacterCatalog.animation_library())
	if anim.has_animation(&"Idle"):
		anim.play(&"Idle")
		anim.seek(randf() * 2.0, true)
	var sk := model.get_node_or_null("%GeneralSkeleton") as Skeleton3D
	if sk:
		var posture := PostureModifier.of(model)
		if posture:
			posture.set_target(0.85)                                    # a long ride: slumped a little
		var sit := SitPoseModifier.new()
		sit.name = "SitPose"
		sit.anchor = anchor
		sk.add_child(sit)
	return model


func _player_figure(app: CharacterAppearance, class_id: String) -> Node3D:
	var look := app if app else CharacterAppearance.default_for("masculine")
	var m := CharacterBuilder.build(look)
	if class_id != "":
		var outfit := {}
		for it in PlayerStats.starter_outfit(class_id):
			outfit[it.slot_type] = it
		CharacterGear.apply(m, outfit)
	return m


## A volunteer: a random look in a few pieces of the ragged scrap line (the family the frontier's poor wear).
func _volunteer(i: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + i * 37
	var body := "masculine" if rng.randf() < 0.6 else "feminine"
	var app := CharacterAppearance.default_for(body)
	app.head = _pick(rng, CharacterParts.parts_for(body, "head"))
	app.hair = "" if rng.randf() < 0.3 else _pick(rng, CharacterParts.parts_for(body, "hair"))
	app.brows = _pick(rng, CharacterParts.parts_for(body, "brows", ["player"], app.head))
	if body == "masculine" and rng.randf() < 0.5:
		app.facial_hair = _pick(rng, CharacterParts.parts_for(body, "facial_hair", ["player"], app.head))
	app.skin_tone = CharacterAppearance.SKIN_TONES[rng.randi() % CharacterAppearance.SKIN_TONES.size()]
	app.hair_color = CharacterAppearance.HAIR_COLORS[rng.randi() % 6]
	var m := CharacterBuilder.build(app)
	var fam: Dictionary = GearCatalog.data().get("families", {}).get("scrap", {})
	var worn := {}
	for slot: String in fam.get("armor", {}):
		if slot == "headgear" and rng.randf() < 0.6:
			continue
		if rng.randf() < 0.75:
			var it := Item.new()
			it.gear_id = String(fam.armor[slot])
			it.slot_type = String(GearCatalog.item(it.gear_id).get("slot", slot))
			it.rarity = Item.Rarity.STANDARD_ISSUE
			worn[it.slot_type] = it
	CharacterGear.apply(m, worn)
	m.name = "Volunteer_%d" % i
	return m


static func _pick(rng: RandomNumberGenerator, ids: Array) -> String:
	return String(ids[rng.randi() % ids.size()]) if not ids.is_empty() else ""
