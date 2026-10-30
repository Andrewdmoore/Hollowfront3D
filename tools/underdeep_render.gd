extends SceneTree
## Renders The Underdeep (scenes/dungeons/underdeep.tscn) to assets/renders/underdeep/ (windowed):
##   overview.png        straight down on the whole descent (the rock shell faces inwards, so its roof isn't drawn from
##                       above), lit flat so every section reads, its sections and markers labelled
##   <shot>.png          from each Cam_UD_<Shot> camera of the .blend, as underground in the game: no sun, the cave's
##                       dim teal ambient, the dungeon's own lamps and glow, the player's light at the camera
## and prints each shot's mean brightness (dim, never black). The bare level: no packs, bosses or chests (the fights:
## tools/underdeep_boss_shots.gd).
##   godot --path . --resolution 1920x1080 -s res://tools/underdeep_render.gd [-- <out_dir>]

const OUT := "res://assets/renders/underdeep"
const TestEnv := preload("res://tools/test_env.gd")
## The game's underground look (atmosphere.gd CAVE_AMBIENT / CAVE_AMBIENT_TINT, PLAYER_LIGHT)
const AMBIENT := Color(0.36, 0.5, 0.48)
const AMBIENT_ENERGY := 0.16
const SECTIONS := {"Entry": "1  Entry: Hale's seal, the mine works", "Mine": "the mine drift", "Annex": "2  Kessler survey annex: Containment Warden K-7",
	"Galleries": "3  Resin galleries", "SideCavern": "4  Side cavern: Brood Matron", "Void": "5  The void", "Nest": "6  THE NEST: The Maw"}

var _ud: Underdeep
var _env: Environment


func _initialize() -> void:
	if not TestEnv.start(self, "underdeep_render", "", false):
		return
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else OUT
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	var we := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.0, 0.0, 0.0)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = AMBIENT
	_env.ambient_light_energy = AMBIENT_ENERGY
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_intensity = 0.6
	_env.fog_enabled = true
	_env.fog_light_color = Color(0.1, 0.16, 0.16)
	_env.fog_density = 0.004
	we.environment = _env
	world.add_child(we)
	_ud = (load(Underdeep.SCENE) as PackedScene).instantiate() as Underdeep
	_ud.populate = false
	world.add_child(_ud)
	for i in 10:
		await process_frame
	var cam := Camera3D.new()
	world.add_child(cam)
	var lamp := OmniLight3D.new()             # the player's own light underground (atmosphere.gd PLAYER_LIGHT)
	lamp.omni_range = 5.5
	lamp.light_energy = 0.75
	lamp.light_color = Color(1.0, 0.93, 0.82)
	cam.add_child(lamp)
	lamp.position = Vector3(0, -0.6, 0.6)
	cam.make_current()
	var report := PackedStringArray()
	for c in _ud.find_children("Cam_UD_*", "Camera3D", true, false):
		var shot := String(c.name).trim_prefix("Cam_UD_").to_snake_case()
		cam.global_transform = (c as Camera3D).global_transform
		cam.fov = (c as Camera3D).fov
		cam.near = 0.1
		cam.far = 300.0
		_lights_near(cam.global_position)
		var img := await _grab()
		img.save_png(ProjectSettings.globalize_path(out.path_join(shot + ".png")))
		report.append("%s %.3f" % [shot, _mean(img)])
	# the overview: straight down, lit flat
	lamp.visible = false
	for l in _ud.find_children("Light_UD_*", "OmniLight3D", true, false):
		(l as OmniLight3D).visible = true
		(l as OmniLight3D).shadow_enabled = false
	_env.ambient_light_energy = 1.4
	_env.ambient_light_color = Color(0.85, 0.85, 0.82)
	_env.fog_enabled = false
	var box := AABB()
	for mi in _ud.find_children("Terrain_Cave_Underdeep_*", "MeshInstance3D", true, false):
		var b := (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(box.size.x / (float(root.size.x) / root.size.y), box.size.z) * 1.08
	cam.global_position = Vector3(box.get_center().x, box.end.y + 60.0, box.get_center().z)
	cam.global_rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	cam.far = box.size.y + 200.0
	var labels := _labels(box)
	var img := await _grab()
	img.save_png(ProjectSettings.globalize_path(out.path_join("overview.png")))
	for l in labels:
		l.queue_free()
	print("[underdeep render] brightness: ", ", ".join(report))
	print("[underdeep render] done -> ", out)
	quit()


## Section names over each shell and the boss / entrance markers, for the overview.
func _labels(box: AABB) -> Array[Label3D]:
	var out: Array[Label3D] = []
	for mi in _ud.find_children("Terrain_Cave_Underdeep_*", "MeshInstance3D", true, false):
		var sec := String(mi.name).trim_prefix("Terrain_Cave_Underdeep_")
		var b := (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		out.append(_label(SECTIONS.get(sec, sec), Vector3(b.get_center().x, box.end.y + 5.0, b.get_center().z), 46, Color(1.0, 0.85, 0.45)))
	for m in ["DungeonEntrance", "BossArena_Warden", "BossArena_Matron", "BossArena_Maw", "DeeperPassage", "QuarantineShutter"]:
		var n := _ud.marker(m)
		if n:
			out.append(_label("* " + m, Vector3(n.global_position.x, box.end.y + 4.0, n.global_position.z + 4.0), 30, Color(0.6, 1.0, 0.9)))
	for prefix in ["TrashPack_", "Lore_", "Chest_"]:
		for n in _ud.markers(prefix):
			out.append(_label(String(n.name).replace("TrashPack_", "T").replace("Lore_", "L").replace("Chest_", "C"),
				Vector3(n.global_position.x, box.end.y + 3.0, n.global_position.z), 26,
				Color(1, 0.45, 0.4) if prefix == "TrashPack_" else (Color(0.6, 0.85, 1.0) if prefix == "Lore_" else Color(1, 0.9, 0.3))))
	return out


func _label(text: String, at: Vector3, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 12
	l.pixel_size = 0.05
	l.modulate = color
	l.no_depth_test = true
	l.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	current_scene.add_child(l)
	l.global_position = at
	return l


## The game's light budget round `p` (Underdeep._update_lights).
func _lights_near(p: Vector3) -> void:
	var ls := _ud.find_children("Light_UD_*", "OmniLight3D", true, false)
	ls.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool: return a.global_position.distance_squared_to(p) < b.global_position.distance_squared_to(p))
	for i in ls.size():
		var l: OmniLight3D = ls[i]
		l.visible = l.global_position.distance_to(p) < Underdeep.LIGHT_HIDE + l.omni_range
		l.shadow_enabled = i < Underdeep.MAX_SHADOWED


func _grab() -> Image:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


static func _mean(img: Image) -> float:
	var small := img.duplicate() as Image
	small.resize(64, 36)
	var t := 0.0
	for y in 36:
		for x in 64:
			var c := small.get_pixel(x, y)
			t += 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
	return t / (64 * 36)
