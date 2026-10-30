extends SceneTree
## Hand close-ups (windowed): both frames, built as the game builds them, by day by the station
## gate, the camera close on the right hand:
##   relaxed_<bare|gloved>_<back|front|below>  Idle, no held item (the ragged gloves for "gloved")
##   <gear_id>_<clip>                         a weapon in hand in its stance / attack poses: the pistol and the sidearm
##                                            (Idle_Gun, Gun_Shoot), the injector (Idle_Gun), the baton and the rebar cosh
##                                            (Idle_Sword, Sword_Slash), seen from the thumb side and from the front
## Run: godot --path . --resolution 1920x1080 -s res://tools/hand_shots.gd -- <shot_dir> <tag>
## Writes <shot_dir>/<tag>_<shot>_a.png (Frame A) and _b.png (Frame B) (default res://assets/renders/characters/hands,
## tag "shot").

const SPOT := Vector3(52.0, 0.0, 9.0)
const GLOVES := "taped_scrap_gloves"
## [gear id, clip, moment]
const HOLDS := [["scrap_pistol", "Idle_Gun", 0.3], ["scrap_pistol", "Gun_Shoot", 0.1], ["taped_sidearm", "Idle_Gun", 0.3],
	["scrap_injector", "Idle_Gun", 0.3], ["scrap_baton", "Idle_Sword", 0.3], ["scrap_baton", "Sword_Slash", 0.45],
	["rebar_cosh", "Idle_Sword", 0.3]]

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "hand_shots"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/characters/hands", a[1] if a.size() > 1 else "shot")


func _run(dir: String, tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var player: Node3D = scene.get_node("TestPlayer3D")
	player.visible = false
	player.global_position += Vector3(0, 0, -30)
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(14.0)
	for ui in scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	for n in scene.get_node("Enemies").get_children():
		n.queue_free()
	var space := scene.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(SPOT + Vector3.UP * 30, SPOT + Vector3.DOWN * 30, 1))
	var ground: Vector3 = hit.position if not hit.is_empty() else SPOT
	var cam := Camera3D.new()
	cam.fov = 22.0                                         # (the right hand ~1.2 m away, the image's middle quarter kept)
	scene.add_child(cam)
	cam.current = true
	# (where the camera sits round the hand, in the character's frame: x its left, y up, z its front)
	for gloved in [false, true]:
		for view: Array in [["back", Vector3(-0.55, 0.05, 0.0)], ["front", Vector3(-0.2, 0.0, 0.55)], ["below", Vector3(-0.35, -0.35, 0.3)]]:
			await _shot(scene, cam, sun, ground, dir.path_join("%s_relaxed_%s_%s.png" % [tag, "gloved" if gloved else "bare", view[0]]),
				gloved, "", "Idle", 0.3, view[1])
	for h: Array in HOLDS:
		for view: Array in [["thumb", Vector3(-0.5, 0.1, 0.25)], ["front", Vector3(-0.15, -0.1, 0.55)]]:
			await _shot(scene, cam, sun, ground, dir.path_join("%s_%s_%s_%s.png" % [tag, h[0], String(h[1]).to_lower(), view[0]]),
				false, h[0], h[1], h[2], view[1])
	QuestLog.instance().reset()
	quit()


func _shot(scene: Node3D, cam: Camera3D, sun: DayNightCycle, ground: Vector3, path: String, gloved: bool, held: String,
		clip: String, moment: float, eye: Vector3) -> void:
	var models := []
	var hands := []
	for i in 2:
		var pivot := Node3D.new()
		scene.add_child(pivot)
		var m := CharacterBuilder.build(CharacterAppearance.default_for(["masculine", "feminine"][i]))
		m.name = "Model"
		pivot.add_child(m)
		if gloved:
			var it := Item.new()
			it.gear_id = GLOVES
			it.slot_type = String(GearCatalog.item(GLOVES).get("slot", ""))
			CharacterGear.apply(m, {it.slot_type: it})
		if held != "":
			GearCatalog.attach(m, held, "field_tested")
		pivot.global_position = ground + Vector3((0.5 - i) * 1.4, 0, 0)
		pivot.rotation.y = PI                                  # (the model faces its pivot's -Z: turned to the camera)
		var ap := AnimationPlayer.new()
		m.add_child(ap)
		ap.root_node = ap.get_path_to(m)
		ap.add_animation_library(&"", CharacterCatalog.animation_library())
		ap.play(StringName(clip))
		ap.seek(ap.current_animation_length * moment, true)
		ap.pause()
		var posture := PostureModifier.of(m)
		if posture and held != "":
			posture.influence = PostureModifier.COMBAT
		models.append(pivot)
		var sk := m.get_node("%GeneralSkeleton") as Skeleton3D
		hands.append([sk, sk.find_bone("RightHand"), sk.find_bone("RightMiddleProximal")])
	for i in 6:
		await process_frame
	for k in 2:                                            # (each frame's right hand in turn: _a Frame A, _b Frame B)
		var sk: Skeleton3D = hands[k][0]
		var hand: Vector3 = (sk.global_transform * sk.get_bone_global_pose(hands[k][1])).origin
		var knuckle: Vector3 = (sk.global_transform * sk.get_bone_global_pose(hands[k][2])).origin
		var aim := hand.lerp(knuckle, 0.6)
		var basis: Basis = (models[k] as Node3D).global_transform.basis
		cam.global_position = aim + basis * Vector3(eye.x, eye.y, -eye.z) * 2.2
		cam.look_at(aim)
		for i in 8:
			await process_frame
		sun.refresh()
		for i in 4:
			await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		var w := img.get_width()
		var h := img.get_height()
		var out := img.get_region(Rect2i(w / 4, h / 4, w / 2, h / 2))
		var file := path.get_basename() + ("_a" if k == 0 else "_b") + ".png"
		out.save_png(file)
		print("[hands] ", file)
	for p in models:
		p.queue_free()
	await process_frame
