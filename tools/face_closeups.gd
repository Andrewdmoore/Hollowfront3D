extends SceneTree
## Face close-ups (windowed): godot --path . --resolution 1280x720 -s res://tools/face_closeups.gd -- <out_dir> [<tag>]
## Every face type of both frames (Frame A: Standard, Rugged, Lean; Frame B: Standard, Sharp, Soft) with three hairstyles
## (the frame's classic default, Short Crop, Bob), front, three-quarter and side, lit by the creator stage's lights (a
## key spot, a cyan rim and a warm fill from behind) against a bright cyan backdrop, so any gap between head pieces
## shows:
## <out_dir>/<face>_<hair>_<view>[_<tag>].png and a sheet per face type (<face>_sheet[_<tag>].png).
## Default out_dir: res://assets/renders/creator/face_fix.

const OUT := "res://assets/renders/creator/face_fix"
const SIZE := Vector2i(420, 480)
const HAIRS := {"masculine": ["m_hair_pack_adventurer", "m_hair_short_crop", "m_hair_bob"],
	"feminine": ["f_hair_pack_casual", "f_hair_short_crop", "f_hair_bob"]}
## (with -- <dir> <tag> <hair ids...>: those hairstyles instead, on every face type of their frame)
## view -> the model's turn about Y (it faces -Z; the camera stands at +Z)
const VIEWS := {"front": PI, "three_quarter": PI - 0.7, "side": PI * 0.5}

## Sandboxed (never the player's saves), a fixed clock and a seeded RNG (tools/test_env.gd)
const TestEnv := preload("res://tools/test_env.gd")

var _vp: SubViewport
var _holder: Node3D
var _cam: Camera3D


func _initialize() -> void:
	if not TestEnv.start(self, "face_closeups", ""):
		return
	var a := OS.get_cmdline_user_args()
	var hairs := HAIRS.duplicate(true)
	if a.size() > 2:
		hairs = {}
		for id: String in a.slice(2):
			hairs.get_or_add(String(CharacterParts.part(id).body), []).append(id)
	_run.call_deferred(a[0] if a.size() > 0 else OUT, a[1] if a.size() > 1 else "", hairs)


## The player face types of `body` (part ids).
static func faces(body: String) -> Array:
	var out := []
	for id: String in CharacterParts.data().parts:
		var p := CharacterParts.part(id)
		if p.body == body and p.slot == "head" and p.get("class") == "player":
			out.append(id)
	out.sort()
	return out


func _run(out_dir: String, tag: String, hairs: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	_stage()
	var suffix := ("_" + tag) if tag != "" else ""
	for body: String in hairs:
		for face: String in faces(body):
			var shots: Array[Image] = []
			for hair: String in hairs[body]:
				var app := CharacterAppearance.default_for(body)
				app.head = face
				app.hair = hair
				var model := CharacterBuilder.build(app)
				_holder.add_child(model)
				var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
				var head := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin
				for view: String in VIEWS:
					_holder.rotation.y = VIEWS[view]
					var at := _holder.global_transform * head + Vector3(0, 0.09, 0)
					_cam.look_at_from_position(at + Vector3(0, 0.02, 0.8), at)
					for i in 4:
						await process_frame
					await RenderingServer.frame_post_draw
					var img := _vp.get_texture().get_image()
					img.save_png(out_dir.path_join("%s_%s_%s%s.png" % [face, hair.trim_prefix(face.left(2) + "hair_"), view, suffix]))
					shots.append(img)
				model.free()
				_holder.rotation.y = 0.0
			_sheet(shots, VIEWS.size()).save_png(out_dir.path_join("%s_sheet%s.png" % [face, suffix]))
			print("[face_closeups] ", face)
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
	env.background_color = Color(0.45, 0.85, 0.95)              # (bright cyan: a leak through the head shows)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.66)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	# the creator stage's lights (character_creator_3d.gd): a key spot from above in front, a cyan rim and a warm fill
	# from behind, all casting shadows
	var spot := SpotLight3D.new()
	spot.position = Vector3(0.6, 4.2, 2.2)
	spot.light_energy = 6.0
	spot.spot_range = 9.0
	spot.spot_angle = 32.0
	spot.shadow_enabled = true
	spot.shadow_normal_bias = 3.0
	spot.shadow_bias = 0.06
	_vp.add_child(spot)
	spot.look_at(Vector3(0, 1.0, 0))
	for l in [[Vector3(-1.6, 2.2, -1.4), Color(0.4, 0.75, 1.0), 2.2, 5.0], [Vector3(1.8, 1.0, -1.2), Color(1.0, 0.6, 0.25), 1.4, 4.0]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_color = l[1]
		o.light_energy = l[2]
		o.omni_range = l[3]
		o.shadow_enabled = true
		o.shadow_normal_bias = 2.0
		_vp.add_child(o)
	_holder = Node3D.new()
	_vp.add_child(_holder)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	_vp.add_child(_cam)


## The shots in rows of `cols` (one row per hairstyle).
func _sheet(shots: Array[Image], cols: int) -> Image:
	var rows := ceili(float(shots.size()) / cols)
	var sheet := Image.create(cols * SIZE.x, rows * SIZE.y, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var s := shots[i].duplicate() as Image
		s.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(s, Rect2i(Vector2i.ZERO, SIZE), Vector2i((i % cols) * SIZE.x, (i / cols) * SIZE.y))
	return sheet
