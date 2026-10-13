extends SceneTree
## Temporary preview: characters side by side with labels. Nothing is saved except the screenshot.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/character_lineup.gd
##   -> every glTF from the pack, playing its own Idle (assets/renders/character_lineup.png)
## Add "-- catalog [Clip]" to show every [model.*] in data/npc_roster.cfg built through CharacterCatalog and
## playing one clip from the shared humanoid library (assets/renders/character_lineup_retargeted.png).

const DIR := "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/Individual Characters/glTF"
const OUT := "res://assets/renders/character_lineup.png"
const OUT_CATALOG := "res://assets/renders/character_lineup_retargeted.png"
const SPACING := 1.35


func _initialize() -> void:
	var stage := Node3D.new()
	root.add_child(stage)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.13, 0.12, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.7)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	stage.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.5
	rim.light_color = Color(0.6, 0.8, 1.0)
	stage.add_child(rim)

	var args := OS.get_cmdline_user_args()
	var catalog := args.size() > 0 and args[0] == "catalog"
	var clip: String = args[1] if args.size() > 1 else "Idle"
	var files := Array(DirAccess.get_files_at(DIR)).filter(func(f): return f.get_extension() == "gltf")
	if catalog:
		files = Array(CharacterCatalog.config().get_sections()).filter(func(sct): return sct.begins_with("model.")).map(
				func(sct): return sct.trim_prefix("model."))
	files.sort()
	var n := files.size()
	var lib := CharacterCatalog.animation_library()
	var front := ceili(n / 2.0)                  # front row 6, back row 5 (shifted half a slot)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(front * SPACING + 3.0, 6.0)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.32, 0.3, 0.29)
	plane.material = fm
	floor_mi.mesh = plane
	floor_mi.position.z = -1.0
	stage.add_child(floor_mi)
	var riser := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(front * SPACING + 1.0, 0.9, 1.4)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.25, 0.24, 0.24)
	rb.material = rm
	riser.mesh = rb
	riser.position = Vector3(0, 0.45, -1.7)
	stage.add_child(riser)

	for i in n:
		var f: String = files[i]
		var row := 0 if i < front else 1
		var k := i if row == 0 else i - front
		var count := front if row == 0 else n - front
		var pos := Vector3((k - (count - 1) * 0.5) * SPACING, 0.9 * row, -1.7 * row)   # back row on a riser
		var ch: Node3D
		var ap: AnimationPlayer
		if catalog:
			var holder := Node3D.new()      # catalog models face -Z; turn them to the camera
			holder.rotation.y = PI
			ch = holder
			var model := CharacterCatalog.instantiate_model(f)
			holder.add_child(model)
			ap = AnimationPlayer.new()
			model.add_child(ap)
			ap.root_node = NodePath("..")
			ap.add_animation_library(&"", lib)
		else:
			ch = (load(DIR + "/" + f) as PackedScene).instantiate() as Node3D
			ap = _find_player(ch)
		ch.position = pos
		stage.add_child(ch)
		if ap and ap.has_animation(clip):
			ap.play(clip)
			ap.seek(i * 0.13, true)     # de-sync a little
		var label := Label3D.new()
		label.text = "%d  %s" % [i + 1, f.get_basename().replace("_", " ").capitalize() if catalog else f.get_basename().replace("_", " ")]
		label.position = pos + (Vector3(0, 2.1, 0) if row == 1 else Vector3(0, -0.12, 0.55))
		label.font_size = 40
		label.outline_size = 10
		label.pixel_size = 0.0035
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		stage.add_child(label)

	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.position = Vector3(0, 1.9, 10.2)
	stage.add_child(cam)
	cam.basis = Basis.looking_at(Vector3(0, 1.25, -0.8) - cam.position)
	cam.current = true

	for k in 40:
		await process_frame
	var img := root.get_texture().get_image()
	var out := OUT_CATALOG if catalog else OUT
	var err := img.save_png(ProjectSettings.globalize_path(out))
	print("[lineup] %d characters (%s, clip %s), saved %s (%dx%d) err=%d" % [n, "catalog" if catalog else "pack glTF", clip, out, img.get_width(), img.get_height(), err])
	quit()


func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_player(c)
		if r:
			return r
	return null
