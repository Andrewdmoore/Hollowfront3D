extends SceneTree
## In-game shots of the v2 bodies' arms and hands (windowed), in the outpost test scene by daylight: both frames side by
## side (Frame A on the left), bare and in the Recruit Fatigues (short sleeves) and the Field Scrubs smock (long):
##   side / front / three_quarter   Idle, 3 m (the arms, the sleeves, the relaxed hands)
##   arm_a / arm_b                  a close-up of each frame's right arm and sleeve from the side, Idle
##   hand_a / hand_b                a close-up of each frame's free (right) hand from the side, Idle
##   walk / run / gun / slash       the sleeves and hands through Walk, Run, Gun_Shoot (a pistol in the fist) and
##                                  Sword_Slash (the baton), from the side
## Run: godot --path . --resolution 1920x1080 -s res://tools/base_body_arms.gd -- <shot_dir> <tag>
## Writes <shot_dir>/<tag>_<bare|recruit|scrubs>_<shot>.png.

const SPOT := Vector3(1.0, 0.0, 11.0)          # (a flat open patch by the clinic: tools/base_body_ingame.gd finds it)
const OUTFITS := {"bare": "", "recruit": "soldier", "scrubs": "corpsman"}
## [name, clip, time (s), view, distance (m), fov, aim height (m) or a bone of the one frame shown, held item]
const SHOTS := [
	["side", "Idle", 0.6, "side", 3.0, 45.0, 1.05, ""],
	["front", "Idle", 0.6, "front", 3.0, 45.0, 1.05, ""],
	["three_quarter", "Idle", 0.6, "three_quarter", 3.0, 45.0, 1.05, ""],
	["arm_a", "Idle", 0.6, "side", 1.2, 32.0, "RightLowerArm", ""],
	["arm_b", "Idle", 0.6, "side", 1.2, 32.0, "RightLowerArm", ""],
	["hand_a", "Idle", 0.6, "side", 0.7, 30.0, "RightHand", ""],
	["hand_b", "Idle", 0.6, "side", 0.7, 30.0, "RightHand", ""],
	["walk", "Walk", 0.3, "side", 2.6, 45.0, 1.0, ""],
	["run", "Run", 0.2, "side", 2.6, 45.0, 1.0, ""],
	["gun", "Gun_Shoot", 0.3, "side", 2.6, 45.0, 1.2, "scrap_pistol"],
	["slash", "Sword_Slash", 0.4, "side", 2.6, 45.0, 1.2, "scrap_baton"],
]


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "base_body_arms"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/gear/base_body_v2_arms", a[1] if a.size() > 1 else "shot")


func _run(dir: String, tag: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var player: Node3D = scene.get_node("TestPlayer3D")
	player.visible = false
	player.global_position = SPOT + Vector3(0, 0, 30)
	for ui in scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(14.0)
	var space := scene.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(SPOT + Vector3.UP * 20.0, SPOT + Vector3.DOWN * 20.0, 0xFFFFFFFF, [player.get_rid()]))
	var ground: Vector3 = hit.position if not hit.is_empty() else SPOT
	var cam := Camera3D.new()
	cam.far = 1500.0
	scene.add_child(cam)
	cam.current = true
	for outfit: String in OUTFITS:
		for s: Array in SHOTS:
			var view := String(s[3])
			var dir_v: Vector3 = {"front": Vector3(0, 0, -1), "side": Vector3(-1, 0, 0),
				"three_quarter": Vector3(-0.6, 0, -0.8)}[view]
			var right := Vector3.UP.cross(dir_v).normalized()
			var models := []
			var bodies: Array = ["masculine", "feminine"]
			if String(s[0]).ends_with("_a"):
				bodies = ["masculine"]
			elif String(s[0]).ends_with("_b"):
				bodies = ["feminine"]
			for i in bodies.size():
				var body: String = bodies[i]
				var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
				scene.add_child(m)
				m.global_position = ground - right * ((float(i) - (bodies.size() - 1) * 0.5) * 0.9)
				if OUTFITS[outfit] != "":
					var gear := {}
					for it in PlayerStats.starter_outfit(OUTFITS[outfit]):
						gear[it.slot_type] = it
					CharacterGear.apply(m, gear)
				if String(s[7]) != "":
					GearCatalog.attach(m, String(s[7]), "standard_issue")
				var ap := AnimationPlayer.new()
				m.add_child(ap)
				ap.root_node = ap.get_path_to(m)
				ap.add_animation_library(&"", CharacterCatalog.animation_library())
				ap.play(StringName(s[1]))
				ap.seek(float(s[2]), true)
				ap.pause()
				models.append(m)
			var aim := ground + Vector3.UP * (float(s[6]) if not s[6] is String else 1.0)
			cam.fov = float(s[5])
			cam.global_position = aim + dir_v * float(s[4]) + Vector3.UP * 0.15
			cam.look_at(aim)
			for i in 30:
				await process_frame
			if s[6] is String:                      # (close on a bone, from the model's right side)
				var m0: Node3D = models[0]
				var sk := m0.get_node("%GeneralSkeleton") as Skeleton3D
				var at := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(String(s[6]))).origin
				var right_side := -m0.global_basis.x.normalized()
				cam.global_position = at + right_side * float(s[4]) + Vector3.UP * 0.05
				cam.look_at(at)
				for i in 5:
					await process_frame
			sun.refresh()
			for i in 3:
				await RenderingServer.frame_post_draw
			var path := dir.path_join("%s_%s_%s.png" % [tag, outfit, s[0]])
			root.get_texture().get_image().save_png(path)
			print("[arms] ", path)
			for m in models:
				m.queue_free()
			await process_frame
	QuestLog.instance().reset()
	quit()
