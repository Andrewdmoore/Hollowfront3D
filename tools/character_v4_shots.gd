extends SceneTree
## In-game character shots for the v4 stance / proportions pass (windowed): both frames side by side (Frame A on the
## right), built exactly as the game builds them, by day by the station gate:
##   idle_front / idle_side / idle_3q   Idle (the Mixamo stand), the ragged line worn
##   bare_front                         Idle, the default looks (base layer)
##   combat_idle                        Idle_Gun with the taped sidearm in hand (the in-combat idle)
##   walk / run                         from the side, mid-stride
##   cast                               the cast clip the Corpsman plays (Cast_Channel, else Interact)
##   dance                              /dance (the social library's first Dance_*)
## Run: godot --path . --resolution 1920x1080 -s res://tools/character_v4_shots.gd -- <shot_dir> [<tag>]
## Writes <shot_dir>/<tag>_<shot>.png.

const SPOT := Vector3(52.0, 0.0, 9.0)
const RAGGED := ["scrap_plate_vest", "taped_leg_guards", "scrap_sole_boots", "taped_scrap_gloves", "scrap_pauldrons", "dented_scrap_helmet"]
## [name, clip, moment (0..1 through it), turn from facing the camera (deg), geared, held weapon]
const SHOTS := [
	["idle_front", "Idle", 0.3, 0.0, true, ""], ["idle_side", "Idle", 0.3, 90.0, true, ""], ["idle_3q", "Idle", 0.3, 40.0, true, ""],
	["bare_front", "Idle", 0.3, 0.0, false, ""], ["combat_idle", "Idle_Gun", 0.3, 35.0, true, "taped_sidearm"],
	["walk", "Walk", 0.25, 90.0, true, ""], ["run", "Run", 0.25, 90.0, true, ""], ["cast", "@cast", 0.45, 35.0, true, ""],
	["dance", "@dance", 0.35, 25.0, true, ""],
]

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "character_v4_shots"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/characters/v4", a[1] if a.size() > 1 else "v4")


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
	cam.fov = 38.0
	scene.add_child(cam)
	cam.current = true
	var lib := CharacterCatalog.animation_library()
	var social: AnimationLibrary = load("res://assets/animations/social.res") if ResourceLoader.exists("res://assets/animations/social.res") else null
	var cast := "Cast_Channel" if lib.has_animation("Cast_Channel") else "Interact"
	var dance := ""
	if social:
		var names := social.get_animation_list()
		names.sort()
		for nm in names:
			if String(nm).begins_with("Dance"):
				dance = "social/" + String(nm)
				break
	for s: Array in SHOTS:
		var clip := String(s[1]).replace("@cast", cast).replace("@dance", dance if dance != "" else "Idle")
		var models := []
		for i in 2:
			var pivot := Node3D.new()
			scene.add_child(pivot)
			var m := CharacterBuilder.build(CharacterAppearance.default_for(["masculine", "feminine"][i]))
			m.name = "Model"
			pivot.add_child(m)
			if s[4]:
				var worn := {}
				for id in RAGGED:
					var it := Item.new()
					it.gear_id = id
					it.slot_type = String(GearCatalog.item(id).get("slot", ""))
					it.rarity = Item.Rarity.FIELD_TESTED
					worn[it.slot_type] = it
				CharacterGear.apply(m, worn)
			if String(s[5]) != "":
				GearCatalog.attach(m, String(s[5]), "field_tested")
			pivot.global_position = ground + Vector3((0.5 - i) * 1.0, 0, 0)
			pivot.rotation.y = PI + deg_to_rad(-float(s[3]))       # (the model faces its pivot's -Z: turned to the camera)
			var ap := AnimationPlayer.new()
			m.add_child(ap)
			ap.root_node = ap.get_path_to(m)
			ap.add_animation_library(&"", lib)
			if social:
				ap.add_animation_library(&"social", social)
			ap.play(StringName(clip))
			ap.seek(ap.current_animation_length * float(s[2]), true)
			ap.pause()
			var posture := PostureModifier.of(m)
			if posture:
				posture.influence = PostureModifier.COMBAT if clip == "Idle_Gun" else PostureModifier.POSED if clip == cast or clip == dance else 1.0
				posture.target = posture.influence
			models.append(pivot)
		var aim := ground + Vector3.UP * 0.95
		cam.global_position = aim + Vector3(0, 0.25, 4.4)
		cam.look_at(aim)
		for i in 20:
			await process_frame
		sun.refresh()
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := dir.path_join("%s_%s.png" % [tag, s[0]])
		root.get_texture().get_image().save_png(path)
		print("[v4] %s (%s)" % [path, clip])
		for m in models:
			m.queue_free()
		await process_frame
	QuestLog.instance().reset()
	quit()
