extends SceneTree
## The named NPCs as the game builds them (Npc3D from data/npc_roster.cfg: the look, their own garments and
## accessories, stance, the bracer), rendered (windowed):
##   godot --path . --resolution 1920x1080 -s res://tools/npc_renders.gd [-- <out_dir> [<section>,<section>...]]
##   (default assets/renders/npcs and the eight below; any roster sections can be named: the guards, Kassius ...)
##   lineup.png             all 8 side by side in their idle, three-quarter view, names over their heads
##   lineup_silhouette.png  the same as flat black shapes on a pale ground: each must read on its own
##   <npc>_turnaround.png   front, three-quarter, side and back
##   <npc>_face.png         close-ups of the face: front, three-quarter, side
## Sandboxed and seeded (tools/test_env.gd), so the idles start at the same frame every run.

const OUT := "res://assets/renders/npcs"
const NPCS := ["NPC_Mira", "NPC_Kael", "NPC_Iri", "NPC_Cyrus", "NPC_Pip", "NPC_Tamsin", "NPC_Bartender", "NPC_Vendor"]
const SPACING := 1.75
## view -> the NPC's turn about Y (it faces -Z; the camera stands at -Z looking at it)
const VIEWS := {"front": 0.0, "three_quarter": -0.6, "side": -PI * 0.5, "back": PI}

## Sandboxed (never the player's saves), a fixed clock and a seeded RNG (tools/test_env.gd)
const TestEnv := preload("res://tools/test_env.gd")

var _vp: SubViewport
var _env: Environment
var _lights: Array[Light3D] = []
var _cam: Camera3D
var _stage: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "npc_renders", ""):
		return
	var a := OS.get_cmdline_user_args()
	_run.call_deferred(a[0] if a.size() > 0 else OUT, Array(a[1].split(",")) if a.size() > 1 else NPCS)


func _run(out_dir: String, ids: Array) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	_build_stage()
	var npcs: Array[Npc3D] = []
	for i in ids.size():
		var n := Npc3D.new()
		if not n.setup(ids[i]):
			push_error("can't build %s" % ids[i])
			continue
		_stage.add_child(n)
		n.position = Vector3((i - (ids.size() - 1) * 0.5) * SPACING, 0, 0)
		n.rotation.y = PI                      # (facing the camera at +Z)
		for l in ["Hint", "QuestMarker", "Subtitle"]:
			if n.has_node("Plates/" + l):
				(n.get_node("Plates/" + l) as Node3D).visible = false
		npcs.append(n)
	await _frames(30)
	# the lineup: three-quarter from the front, names on
	_vp.size = Vector2i(2400, 1000)
	for n in npcs:
		n.get_node("Visual").rotation.y = -0.35
	_cam.fov = 20.5
	var back := 17.5 * maxf(1.0, npcs.size() / 8.0)          # (more than the eight: the camera backs off)
	_cam.look_at_from_position(Vector3(0, 1.6 * back / 17.5, back), Vector3(0, 1.08, 0))
	await _shot(out_dir.path_join("lineup.png"))
	# the silhouettes: every mesh flat black, no names, a pale ground
	for n in npcs:
		(n.get_node("Plates/Name") as Node3D).visible = false
		n.get_node("Visual").rotation.y = 0.0
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.05, 0.05, 0.06)
	for mi: MeshInstance3D in _stage.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = black
	var bg := _env.background_color
	_env.background_color = Color(0.86, 0.84, 0.8)
	for l in _lights:
		l.visible = false
	await _shot(out_dir.path_join("lineup_silhouette.png"))
	for mi: MeshInstance3D in _stage.find_children("*", "MeshInstance3D", true, false):
		mi.material_override = null
	_env.background_color = bg
	for l in _lights:
		l.visible = true
	# each one alone: a turnaround and face close-ups
	for n in npcs:
		n.visible = false
	for n in npcs:
		n.visible = true
		var x := n.position.x
		var tag := String(n.npc_id).trim_prefix("NPC_").to_lower()
		var shots: Array[Image] = []
		_vp.size = Vector2i(560, 900)
		_cam.fov = 30.0
		for view: String in VIEWS:
			n.get_node("Visual").rotation.y = VIEWS[view]
			_cam.look_at_from_position(Vector3(x, 1.2, 5.6), Vector3(x, 1.0, 0))
			shots.append(await _shot(""))
		_sheet(shots, Vector2i(560, 900)).save_png(out_dir.path_join("%s_turnaround.png" % tag))
		shots.clear()
		_vp.size = Vector2i(480, 520)
		var sk := n.get_node("Visual/Model").get_node("%GeneralSkeleton") as Skeleton3D
		for view: String in ["front", "three_quarter", "side"]:
			n.get_node("Visual").rotation.y = VIEWS[view]
			await _frames(2)
			var head := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin + Vector3(0, 0.1, 0)
			_cam.fov = 28.0
			_cam.look_at_from_position(head + Vector3(0, 0.03, 1.15), head)
			shots.append(await _shot(""))
		_sheet(shots, Vector2i(480, 520)).save_png(out_dir.path_join("%s_face.png" % tag))
		n.get_node("Visual").rotation.y = 0.0
		n.visible = false
		print("[npc_renders] ", tag)
	print("[npc_renders] -> %s" % out_dir)
	quit()


func _build_stage() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.2, 0.21, 0.24)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.72, 0.72, 0.75)
	_env.ambient_light_energy = 0.6
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = _env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 25, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	_vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.55
	rim.light_color = Color(0.6, 0.8, 1.0)
	_vp.add_child(rim)
	_lights = [sun, rim]
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 12)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.29, 0.28)
	floor_mi.material_override = fm
	_vp.add_child(floor_mi)
	_stage = Node3D.new()
	_vp.add_child(_stage)
	_cam = Camera3D.new()
	_vp.add_child(_cam)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Renders the viewport (saved to `path` if given) and returns the image.
func _shot(path: String) -> Image:
	await _frames(4)
	await RenderingServer.frame_post_draw
	var img := _vp.get_texture().get_image()
	if path != "":
		img.save_png(path)
	return img


func _sheet(shots: Array[Image], size: Vector2i) -> Image:
	var sheet := Image.create(shots.size() * size.x, size.y, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var s := shots[i].duplicate() as Image
		s.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(s, Rect2i(Vector2i.ZERO, size), Vector2i(i * size.x, 0))
	return sheet
