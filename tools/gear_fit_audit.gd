extends SceneTree
## Fit audit renders (windowed): godot --path . --resolution 1280x720 -s res://tools/gear_fit_audit.gd [-- <out_dir>]
## Every starter set (Recruit Fatigues, Field Scrubs, Recon Rags) and the ragged line, worn whole on both frames in
## Idle, from the front, the side, the back and three-quarters: <out_dir>/<frame>_<set>_<view>.png (default
## res://assets/renders/gear/fit_audit), plus one sheet per frame (<frame>_sheet.png). verify_gear_fit.gd is the
## matching ray check; these are for looking at.

const OUT := "res://assets/renders/gear/fit_audit"
const SIZE := Vector2i(600, 900)
## view -> the model's turn about Y (it faces -Z; the camera looks at it from +Z... so PI = front)
const VIEWS := {"front": PI, "side": PI * 0.5, "back": 0.0, "three_quarter": PI * 0.75}
const RAGGED := {"chestplate": "scrap_plate_vest", "legs": "taped_leg_guards", "boots": "scrap_sole_boots",
	"gloves": "taped_scrap_gloves", "shoulders": "scrap_pauldrons", "headgear": "dented_scrap_helmet"}
const FRAMES := {"masculine": "frame_a", "feminine": "frame_b"}

## Sandboxed (never the player's saves), a fixed clock and a seeded RNG (tools/test_env.gd)
const TestEnv := preload("res://tools/test_env.gd")

var _vp: SubViewport
var _holder: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "gear_fit_audit", ""):
		return
	var a := OS.get_cmdline_user_args()
	_run.call_deferred(a[0] if a.size() > 0 else OUT)


## set name -> {slot: Item}: the three starter sets and the ragged line.
static func sets() -> Dictionary:
	var out := {}
	for cls in ["soldier", "corpsman", "operator"]:
		var gear := {}
		for it in PlayerStats.starter_outfit(cls):
			gear[it.slot_type] = it
		out[{"soldier": "recruit_fatigues", "corpsman": "field_scrubs", "operator": "recon_rags"}[cls]] = gear
	var ragged := {}
	for slot in RAGGED:
		ragged[slot] = Item.from_dict({"item_name": RAGGED[slot], "gear_id": RAGGED[slot], "slot_type": slot})
	out["ragged"] = ragged
	return out


func _run(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	_stage()
	for body: String in FRAMES:
		var shots: Array[Image] = []
		for set_name: String in sets():
			var model := CharacterBuilder.build(CharacterAppearance.default_for(body))
			CharacterGear.apply(model, sets()[set_name])
			_holder.add_child(model)
			var ap := AnimationPlayer.new()
			_holder.add_child(ap)
			ap.root_node = ap.get_path_to(model)
			ap.add_animation_library(&"", CharacterCatalog.animation_library())
			ap.play(&"Idle")
			ap.seek(0.6, true)
			ap.pause()
			for view: String in VIEWS:
				_holder.rotation.y = VIEWS[view]
				for i in 4:
					await process_frame
				await RenderingServer.frame_post_draw
				var img := _vp.get_texture().get_image()
				var path := out_dir.path_join("%s_%s_%s.png" % [FRAMES[body], set_name, view])
				img.save_png(path)
				shots.append(img)
				print("[fit_audit] ", path)
			model.free()
			ap.free()
		_sheet(shots, VIEWS.size()).save_png(out_dir.path_join("%s_sheet.png" % FRAMES[body]))
	quit()


func _stage() -> void:
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.13, 0.14, 0.15)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 25, 0)
	key.light_energy = 1.2
	_vp.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20, 200, 0)
	fill.light_energy = 0.5
	_vp.add_child(fill)
	_holder = Node3D.new()
	_vp.add_child(_holder)
	var cam := Camera3D.new()
	cam.fov = 26.0
	_vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.0, 4.4), Vector3(0, 0.92, 0))


## The shots in rows of `cols` (one row per set).
func _sheet(shots: Array[Image], cols: int) -> Image:
	var w := SIZE.x / 2
	var h := SIZE.y / 2
	var rows := ceili(float(shots.size()) / cols)
	var sheet := Image.create(cols * w, rows * h, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var s := shots[i].duplicate() as Image
		s.convert(Image.FORMAT_RGBA8)
		s.resize(w, h, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(s, Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	return sheet
