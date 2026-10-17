extends SceneTree
## In-game shots of the bare v2 base bodies (windowed): both frames' default looks side by side (Frame A on the left)
## in the outpost test scene under the game's own day / night lighting, by daylight (14:00) and dusk (18:30):
##   front / side / back   from the game camera's distance (4 m, 70 deg field of view), Idle
##   torso                 a close-up of both torsos, Idle
##   neck_a / neck_b       a close-up of each frame's neck and shoulders from the side, Idle
##   walk / run            both frames from the side mid-stride (the boxers' hem, the thighs)
## Run: godot --path . --resolution 1920x1080 -s res://tools/base_body_ingame.gd -- <shot_dir> <tag>
## Writes <shot_dir>/<tag>_<day|dusk>_<shot>.png (tag: "before" / "after" a change).

const SPOT := Vector3(61.0, 0.0, 16.0)
const TIMES := {"day": 14.0, "dusk": 18.3}
## [name, clip, time (s), view: front / side / back / three-quarter, distance (m), fov, aim height (m), which frames]
const SHOTS := [
	["front", "Idle", 0.6, "front", 4.0, 70.0, 1.0, ["masculine", "feminine"]],
	["side", "Idle", 0.6, "side", 4.0, 70.0, 1.0, ["masculine", "feminine"]],
	["back", "Idle", 0.6, "back", 4.0, 70.0, 1.0, ["masculine", "feminine"]],
	["torso", "Idle", 0.6, "front", 2.2, 40.0, 1.3, ["masculine", "feminine"]],
	["neck_a", "Idle", 0.6, "side", 1.3, 30.0, 1.5, ["masculine"]],
	["neck_b", "Idle", 0.6, "side", 1.3, 30.0, 1.5, ["feminine"]],
	["walk", "Walk", 0.3, "side", 3.0, 50.0, 0.8, ["masculine", "feminine"]],
	["run", "Run", 0.2, "side", 3.0, 50.0, 0.8, ["masculine", "feminine"]],
]


## The flattest open patch near SPOT (the ground within 5 m level to 12 cm, nothing standing over it): the cameras
## all round the models need a clear view.
func _flat_spot(space: PhysicsDirectSpaceState3D, player: Node3D) -> Vector3:
	var best := SPOT
	var best_range := INF
	var height := func(p: Vector3) -> Variant:
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 40.0, p + Vector3.DOWN * 40.0, 0xFFFFFFFF, [player.get_rid()]))
		return null if h.is_empty() else (h.position as Vector3)
	for gx in range(-12, 13):
		for gz in range(-12, 13):
			var c := SPOT + Vector3(gx * 5.0, 0, gz * 5.0)
			var lo := INF
			var hi := -INF
			var ok := true
			for dx in [-5.0, -2.5, 0.0, 2.5, 5.0]:
				for dz in [-5.0, -2.5, 0.0, 2.5, 5.0]:
					var h: Variant = height.call(c + Vector3(dx, 0, dz))
					if h == null:
						ok = false
						continue
					lo = minf(lo, (h as Vector3).y)
					hi = maxf(hi, (h as Vector3).y)
			if ok and hi - lo < best_range:
				best_range = hi - lo
				var ch: Vector3 = height.call(c)
				best = ch
	print("[ingame] spot %s (level to %.2f m)" % [best, best_range])
	return best


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "base_body_ingame"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/gear/base_body_v2_ingame", a[1] if a.size() > 1 else "shot")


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
	var sun: DayNightCycle = scene.get_node("Sun")
	sun.paused = true
	for ui in scene.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	var space := scene.get_world_3d().direct_space_state
	var ground := _flat_spot(space, player)
	var cam := Camera3D.new()
	cam.far = 1500.0
	scene.add_child(cam)
	cam.current = true
	for t: String in TIMES:
		sun.set_hour(TIMES[t])
		for s: Array in SHOTS:
			var view := String(s[3])
			# the camera looks along -dir at the models; they stand side by side across its view
			var dir_v: Vector3 = {"front": Vector3(0, 0, -1), "back": Vector3(0, 0, 1), "side": Vector3(-1, 0, 0)}[view]
			var right := Vector3.UP.cross(dir_v).normalized()
			var bodies: Array = s[7]
			var models := []
			for i in bodies.size():
				var m := CharacterBuilder.build(CharacterAppearance.default_for(String(bodies[i])))
				scene.add_child(m)
				var off := (float(i) - (bodies.size() - 1) * 0.5) * 0.8
				m.global_position = ground - right * off
				var ap := AnimationPlayer.new()
				m.add_child(ap)
				ap.root_node = ap.get_path_to(m)
				ap.add_animation_library(&"", CharacterCatalog.animation_library())
				ap.play(StringName(s[1]))
				ap.seek(float(s[2]), true)
				ap.pause()
				models.append(m)
			var aim := ground + Vector3.UP * float(s[6])
			cam.fov = float(s[5])
			cam.global_position = aim + dir_v * float(s[4]) + Vector3.UP * (0.6 if float(s[4]) > 3.5 else 0.1)
			cam.look_at(aim)
			for i in 30:
				await process_frame
			if String(s[0]).begins_with("neck"):        # (a true profile of the neck, whatever way the idle turns it)
				var sk := (models[0] as Node3D).get_node("%GeneralSkeleton") as Skeleton3D
				var nb := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Neck"))
				var side := -(nb.basis.x.normalized())
				side.y = 0.0
				cam.global_position = nb.origin + side.normalized() * float(s[4]) + Vector3.UP * 0.02
				cam.look_at(nb.origin + Vector3.UP * 0.04)
				for i in 5:
					await process_frame
			sun.refresh()
			for i in 3:
				await RenderingServer.frame_post_draw
			var path := dir.path_join("%s_%s_%s.png" % [tag, t, s[0]])
			root.get_texture().get_image().save_png(path)
			print("[ingame] ", path)
			for m in models:
				m.queue_free()
			await process_frame
	QuestLog.instance().reset()
	quit()
