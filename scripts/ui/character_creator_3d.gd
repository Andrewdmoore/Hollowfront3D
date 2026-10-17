extends Node3D
## The character creator (res://scenes/ui/character_creator_3d.tscn, frontier HUD style): the character turns on a
## pedestal in a dim station bay -- drag to rotate it, scroll to zoom in on the face. Left panel, three tabs (prev /
## next through the "player" parts only: CharacterParts; colour swatches with a custom picker):
##   BODY    body type, height and build sliders (gentle bone scaling), muscle and body fat (the body's shape keys,
##           which the gear shares), skin tone, eye colour, and the starter outfit
##           colours (primary / secondary: they tint the class's starter set, which the preview wears)
##   HEAD    face type, hair (or bald), facial hair (Frame A), brows, scar, eyewear, face paint, piercing (no hats or
##           helmets: those are Headgear items, found and equipped in the game);
##           hair / facial hair / brow colours (facial hair and brows match the hair unless given their own). Opening it
##           zooms in on the face.
## No clothing choices: clothing is gear (WoW-style). A new character wears the base layer (undersuit, basic boots) and
## starts in its class's recruit set (data/classes.json starter_outfit), equipped in game.
## Right panel: name (letters only), class (Operator / Soldier / Corpsman: its starter weapon in the hand, the
## Corpsman's wrist bracer, its base kit), Randomize, Back, Create. The preview plays Idle, and the class's combat idle
## for a moment when the class changes. Create saves the character (CharacterStore) and returns to character select.
## Tests drive it through the same calls the buttons use: set_body(), cycle_part(), set_color(), set_slider(),
## show_tab(), set_char_name(), set_class(), randomize_look(), create().

signal created(record: Dictionary)

const SELECT_SCENE := "res://scenes/ui/character_select.tscn"
const CLASSES := ["operator", "soldier", "corpsman"]
const TABS := {"body": "BODY", "head": "HEAD"}
## The body sliders (CharacterAppearance fields, -1..1) and their labels
const SLIDERS := {"height": "Height", "build": "Build", "muscle": "Muscle", "body_fat": "Body Fat"}
## tab -> its part slots and colour keys
const TAB_SLOTS := {"body": [], "head": ["head", "hair", "facial_hair", "brows", "scar", "eyewear", "face_paint", "piercing"]}
const TAB_COLORS := {"body": ["skin_tone", "eye_color", "outfit_primary", "outfit_secondary"],
	"head": ["hair_color", "facial_hair_color", "brow_color"]}
const COLOR_KEYS := {"skin_tone": "Skin", "eye_color": "Eyes", "hair_color": "Hair", "facial_hair_color": "Facial hair",
	"brow_color": "Brows", "outfit_primary": "Starter outfit: primary", "outfit_secondary": "Starter outfit: secondary"}
const SLOT_LABELS := {"head": "Face", "hair": "Hair", "facial_hair": "Facial hair", "brows": "Brows", "scar": "Scar",
	"eyewear": "Eyewear", "face_paint": "Face paint", "piercing": "Piercing", "headwear": "Headwear", "torso": "Torso",
	"legs": "Legs", "feet": "Feet", "back": "Back"}
const ZOOM_MIN := 1.15
const ZOOM_MAX := 4.2

var appearance := CharacterAppearance.default_for("masculine")
var char_name := ""
var class_id := "operator"
var model: Node3D
## After create(): the new character's record.
var record: Dictionary = {}

var _holder: Node3D
var _anim: AnimationPlayer
var _cam: Camera3D
var _zoom := 3.6
var _dragging := false
var _combat_idle_left := 0.0
var _rng := RandomNumberGenerator.new()
var tab := "body"
# UI
var _ui: Control
var _part_labels := {}
var _part_rows := {}
var _tab_boxes := {}
var _tab_buttons := {}
var _sliders := {}
var _body_buttons := {}
var _class_buttons := {}
var _class_info: Label
var _name_edit: LineEdit
var _name_error: Label


func _ready() -> void:
	_rng.seed = randi()                 # (from the global RNG: random in game, repeatable when a check seeds it)
	_build_stage()
	_build_ui()
	_rebuild_model()
	_refresh_ui()


# ------------------------------------------------------------------ API (buttons and tests)

func set_body(body: String) -> void:
	if body == appearance.body_type or not CharacterParts.body_types().has(body):
		return
	var keep := appearance
	appearance = CharacterAppearance.default_for(body)
	for k in COLOR_KEYS:
		appearance.set(k, keep.get(k))
	for k in SLIDERS:
		appearance.set(k, keep.get(k))
	_rebuild_model()
	_refresh_ui()


## The "player" options of `slot` for the current body type (and face): optional slots start with "" (none / bald).
func options(slot: String) -> Array:
	var opts: Array = CharacterParts.parts_for(appearance.body_type, slot, ["player"], appearance.head if slot in CharacterParts.FACE_SLOTS else "")
	if not slot in CharacterParts.REQUIRED_SLOTS and not opts.is_empty():
		opts = [""] + opts
	return opts


## The next (dir 1) / previous (-1) option for `slot`. A new face refits the face-fitted pieces (beards, brows, ...).
func cycle_part(slot: String, dir: int) -> void:
	var opts := options(slot)
	if opts.is_empty():
		return
	var i := opts.find(String(appearance.get(slot)))
	var id := String(opts[posmod(i + dir, opts.size())])
	if slot == "head":
		appearance.set_face(id)
	else:
		appearance.set(slot, id)
	CharacterBuilder.set_appearance(model, appearance)
	_refresh_ui()


## "height" / "build" / "muscle" / "body_fat": -1..1.
func set_slider(key: String, v: float) -> void:
	if not key in SLIDERS:
		return
	appearance.set(key, clampf(v, -1.0, 1.0))
	CharacterBuilder.apply_colors(model)
	if _sliders.has(key) and not is_equal_approx(_sliders[key].value, v):
		_sliders[key].set_value_no_signal(v)


## Shows a tab of the left panel ("body" / "head"); the head tab zooms in on the face.
func show_tab(id: String) -> void:
	if not TABS.has(id):
		return
	var was := tab
	tab = id
	if id == "head":
		set_zoom(ZOOM_MIN + 0.45)
	elif was == "head":
		set_zoom(3.6)
	_refresh_ui()


## A colour for any CharacterAppearance.COLOR_FIELDS key (alpha 0 = the part's own colours; facial hair / brows: the
## hair colour).
func set_color(key: String, c: Color) -> void:
	appearance.set(key, c)
	CharacterBuilder.apply_colors(model)
	_refresh_ui()


func set_char_name(n: String) -> void:
	char_name = n
	if _name_edit and _name_edit.text != n:
		_name_edit.text = n
	_refresh_ui()


func set_class(id: String) -> void:
	if not CLASSES.has(id):
		return
	class_id = id
	_dress_for_class()
	_play_combat_idle()
	_refresh_ui()


func randomize_look() -> void:
	appearance = CharacterAppearance.random(_rng, ["player"])
	_rebuild_model()
	_refresh_ui()


## Saves the character; on success returns its record and goes back to character select (unless `stay`).
func create(stay := false) -> Dictionary:
	record = CharacterStore.create(char_name, class_id, appearance)
	if record.has("error"):
		_name_error.text = String(record.error)
		return record
	created.emit(record)
	CharacterStore.last_created = String(record.id)
	if not stay:
		get_tree().change_scene_to_file(SELECT_SCENE)
	return record


## Why Create is refused now ("" = it isn't).
func problem() -> String:
	var p := CharacterStore.name_problem(char_name)
	if p == "" and not appearance.is_valid(["player"]):
		p = "That look isn't available to players."
	return p


# ------------------------------------------------------------------ preview

func _rebuild_model() -> void:
	if model and is_instance_valid(model):
		_holder.remove_child(model)
		model.queue_free()
	model = CharacterBuilder.build(appearance)
	_holder.add_child(model)
	_anim.root_node = _anim.get_path_to(model)
	_anim.play(&"Idle")
	_dress_for_class()


## The class's starter weapon in the hand (gear model or held prop) and its cast emitter (the Corpsman's bracer).
func _dress_for_class() -> void:
	for old in model.find_children("Held_*", "", true, false) + model.find_children("CastEmitter", "", true, false):
		old.get_parent().remove_child(old)
		old.queue_free()
	for g in model.find_children("HandGrip_*", "", true, false):
		g.queue_free()
	var data: Dictionary = PlayerStats.class_table().get(class_id, {})
	var outfit := {}                         # the class's starter set, tinted by the starter outfit colours
	for it in PlayerStats.starter_outfit(class_id):
		outfit[it.slot_type] = it
	CharacterGear.apply(model, outfit)
	var sw: Dictionary = data.get("starter_weapon", {})
	var gid := String(sw.get("gear_id", ""))
	if GearCatalog.has_model(gid):
		GearCatalog.attach(model, gid, "standard_issue")
	elif GearCatalog.has(gid) and GearCatalog.item(gid).has("held_prop"):
		CharacterCatalog.attach_held_item(model, String(GearCatalog.item(gid).held_prop))
	var emitter: Dictionary = data.get("cast_emitter", {})
	if not emitter.is_empty():
		GearCatalog.attach_prop(model, emitter, "CastEmitter")


func _play_combat_idle() -> void:
	var clip := StringName(PlayerStats.class_table().get(class_id, {}).get("idle_combat", "Idle_Gun"))
	if _anim.has_animation(clip):
		_anim.play(clip, 0.25)
		_combat_idle_left = 2.5


func _process(delta: float) -> void:
	if _combat_idle_left > 0.0:
		_combat_idle_left -= delta
		if _combat_idle_left <= 0.0:
			_anim.play(&"Idle", 0.4)
	# zoom: the camera closes in on the face
	var t := inverse_lerp(ZOOM_MAX, ZOOM_MIN, _zoom)
	var target := Vector3(0, lerpf(1.18, 1.83, t), 0)
	var want := target + Vector3(0, lerpf(0.15, 0.02, t), _zoom)
	_cam.position = _cam.position.lerp(want, minf(delta * 8.0, 1.0))
	_cam.look_at(target)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = event.pressed
			MOUSE_BUTTON_WHEEL_UP:
				_zoom = clampf(_zoom - 0.25, ZOOM_MIN, ZOOM_MAX)
			MOUSE_BUTTON_WHEEL_DOWN:
				_zoom = clampf(_zoom + 0.25, ZOOM_MIN, ZOOM_MAX)
	elif event is InputEventMouseMotion and _dragging:
		_holder.rotate_y(event.relative.x * 0.01)


## The camera's distance (tests / screenshots: 1.15 = face, 4.2 = whole body).
func set_zoom(z: float) -> void:
	_zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)


# ------------------------------------------------------------------ the bay

func _build_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.035, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.42)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.1, 0.12, 0.15)
	env.fog_density = 0.035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var metal := _mat(Color(0.12, 0.13, 0.14), 0.75, 0.5)
	var dark := _mat(Color(0.06, 0.065, 0.07), 0.9, 0.3)
	var amber := _mat(Color(1.0, 0.6, 0.2), 0.4, 0.0, 3.0)
	var cyan := _mat(Color(0.35, 0.85, 1.0), 0.4, 0.0, 2.5)
	_box(Vector3(0, -0.05, -1), Vector3(16, 0.1, 14), dark)                       # deck
	for i in range(-3, 4):                                                       # back wall panels with light strips
		_box(Vector3(i * 1.9, 2.2, -4.2), Vector3(1.8, 4.4, 0.25), metal)
		_box(Vector3(i * 1.9, 2.9, -4.05), Vector3(1.2, 0.05, 0.05), amber)
		_box(Vector3(i * 1.9, 0.35, -4.05), Vector3(1.5, 0.04, 0.04), cyan if i % 2 == 0 else amber)
	for x in [-4.2, 4.2]:                                                         # pipes / columns
		var c := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.18
		cm.height = 4.5
		cm.material = metal
		c.mesh = cm
		c.position = Vector3(x, 2.25, -2.6)
		add_child(c)
	var ped := MeshInstance3D.new()                                               # pedestal
	var pm := CylinderMesh.new()
	pm.top_radius = 0.75
	pm.bottom_radius = 0.85
	pm.height = 0.22
	pm.radial_segments = 24
	pm.material = metal
	ped.mesh = pm
	ped.position.y = 0.11
	add_child(ped)
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.78
	rm.outer_radius = 0.82
	rm.rings = 32
	rm.material = cyan
	ring.mesh = rm
	ring.position.y = 0.2
	add_child(ring)
	var spot := SpotLight3D.new()
	spot.position = Vector3(0.6, 4.2, 2.2)
	spot.light_energy = 6.0
	spot.spot_range = 9.0
	spot.spot_angle = 32.0
	spot.shadow_enabled = true
	spot.shadow_normal_bias = 3.0            # (no shadow acne speckling the skin)
	spot.shadow_bias = 0.06
	add_child(spot)
	spot.look_at(Vector3(0, 1.0, 0))
	var rim := OmniLight3D.new()
	rim.position = Vector3(-1.6, 2.2, -1.4)
	rim.light_color = Color(0.4, 0.75, 1.0)
	rim.light_energy = 2.2
	rim.omni_range = 5.0
	rim.shadow_enabled = true                # (the head shades the inside of the hair and the brows' edges: no cyan streaks)
	rim.shadow_normal_bias = 2.0
	add_child(rim)
	var warm := OmniLight3D.new()
	warm.position = Vector3(1.8, 1.0, -1.2)
	warm.light_color = Color(1.0, 0.6, 0.25)
	warm.light_energy = 1.4
	warm.omni_range = 4.0
	warm.shadow_enabled = true
	warm.shadow_normal_bias = 2.0
	add_child(warm)
	_holder = Node3D.new()
	_holder.name = "Turntable"
	_holder.position.y = 0.22
	_holder.rotation_degrees.y = 180.0 + 25.0           # built models face -Z: turn to the camera, a little to the side
	add_child(_holder)
	_anim = AnimationPlayer.new()
	_holder.add_child(_anim)
	_anim.add_animation_library(&"", CharacterCatalog.animation_library())
	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.position = Vector3(0, 1.3, _zoom)
	add_child(_cam)
	_cam.current = true


func _box(pos: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = m
	mi.mesh = bm
	mi.position = pos
	add_child(mi)


func _mat(c: Color, rough: float, metal: float, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m


# ------------------------------------------------------------------ panels

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.theme = load("res://assets/ui/ui_theme.tres")
	layer.add_child(_ui)
	var title := UIKit.label("CREATE CHARACTER", 34, UIKit.AMBER, "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	title.offset_top = 22
	title.offset_left = -300
	title.offset_right = 300
	_ui.add_child(title)
	var hint := UIKit.label("drag to turn  ·  scroll to zoom", 15, UIKit.TEXT_DIM, "mono", HORIZONTAL_ALIGNMENT_CENTER)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_top = -40
	hint.offset_left = -300
	hint.offset_right = 300
	_ui.add_child(hint)

	# ---- left: appearance, in tabs
	var left := _panel(Vector2(28, 80), Vector2(440, 920), UIKit.CYAN)
	var lv := _vbox(left)
	lv.add_child(UIKit.label("APPEARANCE", 22, UIKit.CYAN, "head"))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	lv.add_child(tabs)
	for id in TABS:
		var b := _button(TABS[id], func() -> void: show_tab(id))
		b.toggle_mode = true
		b.custom_minimum_size.x = 126
		tabs.add_child(b)
		_tab_buttons[id] = b
	lv.add_child(HSeparator.new())
	for id in TABS:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		lv.add_child(box)
		_tab_boxes[id] = box
		if id == "body":
			box.add_child(UIKit.label("Body type", 16, UIKit.TEXT_DIM, "bold"))
			var bodies := HBoxContainer.new()
			bodies.add_theme_constant_override("separation", 8)
			box.add_child(bodies)
			for body in CharacterParts.body_types():
				# (a male / female symbol, its name on hover; "Frame A / B" are internal ids, never shown)
				var b := _button("", func() -> void: set_body(body))
				b.icon = UIKit.body_icon(body, 34)
				b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
				b.tooltip_text = CharacterParts.body_label(body)
				b.toggle_mode = true
				b.custom_minimum_size = Vector2(72, 48)
				bodies.add_child(b)
				_body_buttons[body] = b
			for key in SLIDERS:
				var row := HBoxContainer.new()
				row.add_theme_constant_override("separation", 8)
				box.add_child(row)
				var n := UIKit.label(SLIDERS[key], 18, UIKit.TEXT, "bold")
				n.custom_minimum_size.x = 92
				row.add_child(n)
				var sl := HSlider.new()
				sl.min_value = -1.0
				sl.max_value = 1.0
				sl.step = 0.05
				sl.custom_minimum_size = Vector2(290, 30)
				sl.focus_mode = Control.FOCUS_NONE
				sl.value_changed.connect(func(v: float) -> void: set_slider(key, v))
				row.add_child(sl)
				_sliders[key] = sl
			box.add_child(HSeparator.new())
		for slot in TAB_SLOTS[id]:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			box.add_child(row)
			_part_rows[slot] = row
			var n := UIKit.label(SLOT_LABELS[slot], 17, UIKit.TEXT, "bold")
			n.custom_minimum_size.x = 104
			row.add_child(n)
			row.add_child(_button("<", func() -> void: cycle_part(slot, -1), 40))
			var pl := UIKit.label("", 16, UIKit.AMBER, "medium", HORIZONTAL_ALIGNMENT_CENTER)
			pl.custom_minimum_size.x = 186
			pl.clip_text = true
			row.add_child(pl)
			_part_labels[slot] = pl
			row.add_child(_button(">", func() -> void: cycle_part(slot, 1), 40))
		if not TAB_SLOTS[id].is_empty():
			box.add_child(HSeparator.new())
		for key in TAB_COLORS[id]:
			box.add_child(UIKit.label(COLOR_KEYS[key], 16, UIKit.TEXT_DIM, "bold"))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			box.add_child(row)
			_part_rows[key] = row
			var swatches: Array = {"skin_tone": CharacterAppearance.SKIN_TONES, "eye_color": CharacterAppearance.EYE_COLORS}.get(key,
				CharacterAppearance.OUTFIT_COLORS if key.begins_with("outfit") else CharacterAppearance.HAIR_COLORS)
			var solid: bool = not String(key).begins_with("outfit")
			if key in ["outfit_primary", "outfit_secondary", "outfit_accent", "eye_color"]:
				row.add_child(_swatch(Color(0.5, 0.5, 0.5, 0.0), func() -> void: set_color(key, Color(1, 1, 1, 0)), "as made"))
			elif key in ["facial_hair_color", "brow_color"]:
				row.add_child(_swatch(Color(0.5, 0.5, 0.5, 0.0), func() -> void: set_color(key, Color(1, 1, 1, 0)), "match the hair", "="))
			for c: Color in swatches:
				var cc := Color(c, 1.0 if solid else 0.85)
				row.add_child(_swatch(c, func() -> void: set_color(key, cc), ""))
			var picker := ColorPickerButton.new()
			picker.custom_minimum_size = Vector2(34, 30)
			picker.edit_alpha = false
			picker.tooltip_text = "Custom colour"
			picker.color_changed.connect(func(c: Color) -> void: set_color(key, Color(c, 1.0 if solid else 0.85)))
			row.add_child(picker)

	# ---- right: identity and class
	var right := _panel(Vector2(1452, 80), Vector2(440, 920), UIKit.AMBER)
	var rv := _vbox(right)
	rv.add_child(UIKit.label("IDENTITY", 22, UIKit.AMBER, "head"))
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name (letters only)"
	_name_edit.max_length = CharacterStore.NAME_MAX
	_name_edit.add_theme_font_size_override("font_size", 22)
	_name_edit.text_changed.connect(func(t: String) -> void:
		var clean := RegEx.create_from_string("[^A-Za-z]").sub(t, "", true)
		if clean != t:
			var caret := _name_edit.caret_column
			_name_edit.text = clean
			_name_edit.caret_column = mini(caret, clean.length())
		set_char_name(clean))
	rv.add_child(_name_edit)
	_name_error = UIKit.label("", 15, UIKit.HEALTH_ENEMY, "medium")
	rv.add_child(_name_error)
	rv.add_child(HSeparator.new())
	rv.add_child(UIKit.label("CLASS", 22, UIKit.AMBER, "head"))
	var classes := HBoxContainer.new()
	classes.add_theme_constant_override("separation", 8)
	rv.add_child(classes)
	for id in CLASSES:
		var b := _button(String(PlayerStats.class_table()[id].display_name), func() -> void: set_class(id))
		b.toggle_mode = true
		b.custom_minimum_size.x = 128
		classes.add_child(b)
		_class_buttons[id] = b
	_class_info = UIKit.label("", 17, UIKit.TEXT, "medium")
	_class_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_info.custom_minimum_size = Vector2(390, 330)
	rv.add_child(_class_info)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(spacer)
	rv.add_child(_button("RANDOMIZE", randomize_look))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	rv.add_child(row)
	var back := _button("BACK", func() -> void: get_tree().change_scene_to_file(SELECT_SCENE))
	back.custom_minimum_size.x = 150
	row.add_child(back)
	var create_btn := _button("CREATE", func() -> void: create())
	create_btn.name = "Create"
	create_btn.custom_minimum_size.x = 230
	row.add_child(create_btn)


func _refresh_ui() -> void:
	if _ui == null:
		return
	for body in _body_buttons:
		_body_buttons[body].set_pressed_no_signal(body == appearance.body_type)
	for id in _tab_boxes:
		_tab_boxes[id].visible = id == tab
		_tab_buttons[id].set_pressed_no_signal(id == tab)
	for slot in _part_labels:
		var id := String(appearance.get(slot))
		_part_labels[slot].text = CharacterParts.display_name(id).trim_suffix(" " + slot.capitalize()) if id != "" \
			else String(CharacterParts.NONE_LABELS.get(slot, "None"))
		_part_rows[slot].visible = not options(slot).is_empty()
	if _part_rows.has("facial_hair_color"):
		var beards := not options("facial_hair").is_empty()
		_part_rows["facial_hair_color"].visible = beards
		_part_rows["facial_hair_color"].get_parent().get_child(_part_rows["facial_hair_color"].get_index() - 1).visible = beards
	for key in _sliders:
		_sliders[key].set_value_no_signal(float(appearance.get(key)))
	for id in _class_buttons:
		_class_buttons[id].set_pressed_no_signal(id == class_id)
	var d: Dictionary = PlayerStats.class_table()[class_id]
	var kit: Array = PlayerStats.new(class_id).class_abilities().filter(func(a: Ability) -> bool: return a.unlock_level <= 1) \
		.map(func(a: Ability) -> String: return a.ability_name)
	_class_info.text = "%s\n\nStarter weapon: %s\nResource: %s\nBase kit: %s\n\n%s" % [d.display_name,
		String(d.get("starter_weapon", {}).get("item_name", "-")), String(d.get("resource", {}).get("name", "-")), ", ".join(kit),
		{"operator": "Ranged gunner: precise shots, a decoy to split a fight.", "soldier": "Melee bruiser: Rage from blows, heavy strikes.",
			"corpsman": "Field medic: a dart injector and nanite heals from the wrist bracer."}.get(class_id, "")]
	_name_error.text = "" if char_name == "" else CharacterStore.name_problem(char_name)


func _panel(pos: Vector2, size: Vector2, accent: Color) -> Control:
	var p := Control.new()
	p.position = pos
	p.size = size
	_ui.add_child(p)
	UIKit.decorate(p, accent)
	return p


func _vbox(parent: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.position = Vector2(22, 20)
	v.size = parent.size - Vector2(44, 40)
	v.add_theme_constant_override("separation", 8)
	parent.add_child(v)
	return v


func _button(text: String, cb: Callable, width := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if width > 0.0:
		b.custom_minimum_size.x = width
	b.pressed.connect(cb)
	return b


func _swatch(c: Color, cb: Callable, tip: String, mark := "-") -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(30, 30)
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	var sb := StyleBoxFlat.new()
	sb.bg_color = c if c.a > 0.0 else Color(0.2, 0.2, 0.2)
	sb.border_color = UIKit.METAL_LIGHT
	sb.set_border_width_all(1)
	if c.a == 0.0:
		b.text = mark
	for s in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(s, sb)
	b.pressed.connect(cb)
	return b
