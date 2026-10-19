extends SceneTree
## Close-ups of the hip / pelvis transition (windowed): both frames side by side (Frame A on the right), by day by the
## station gate, built as the game builds them:
##   <outfit>_<front|side|back>   Idle, framed on the hips: bare, and each class's starter outfit (data/classes.json
##                                starter_outfit: recruit fatigues, recon rags, field scrubs)
##   pose_<walk|run|sit>_<outfit> the hips mid-stride / seated (bare and the recruit fatigues), from the side
## Run: godot --path . --resolution 1920x1080 -s res://tools/hip_shots.gd -- <shot_dir> <tag>
## Writes <shot_dir>/<tag>_<shot>.png (tag: "before" / "after").

const SPOT := Vector3(52.0, 0.0, 9.0)
const OUTFITS := {
	"bare": [],
	"recruit": ["recruit_fatigue_jacket", "recruit_fatigue_trousers", "recruit_boots"],
	"recon": ["recon_rags_jacket", "recon_rags_trousers", "recon_rags_wraps"],
	"scrubs": ["field_scrubs_smock", "field_scrubs_cargo_pants", "field_scrubs_boots"],
}
const VIEWS := {"front": 0.0, "side": 90.0, "back": 180.0}
## [name, clip, moment, outfit]
const POSES := [["walk", "Walk", 0.25, "bare"], ["run", "Run", 0.3, "bare"], ["sit", "@sit", 0.3, "bare"],
	["walk", "Walk", 0.25, "recruit"], ["run", "Run", 0.3, "recruit"], ["sit", "@sit", 0.3, "recruit"]]

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "hip_shots"):
		return
	var a := OS.get_cmdline_user_args()
	_run(a[0] if a.size() > 0 else "res://assets/renders/characters/hips", a[1] if a.size() > 1 else "shot")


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
	cam.fov = 30.0
	scene.add_child(cam)
	cam.current = true
	for outfit: String in OUTFITS:
		for view: String in VIEWS:
			await _shot(scene, cam, sun, ground, dir.path_join("%s_%s_%s.png" % [tag, outfit, view]), outfit, "Idle", 0.3, float(VIEWS[view]))
	for p: Array in POSES:
		await _shot(scene, cam, sun, ground, dir.path_join("%s_pose_%s_%s.png" % [tag, p[0], p[3]]), p[3], p[1], p[2], 90.0)
	QuestLog.instance().reset()
	quit()


func _shot(scene: Node3D, cam: Camera3D, sun: DayNightCycle, ground: Vector3, path: String, outfit: String, clip: String,
		moment: float, turn: float) -> void:
	var models := []
	var sitting := clip == "@sit"
	for i in 2:
		var pivot := Node3D.new()
		scene.add_child(pivot)
		var m := CharacterBuilder.build(CharacterAppearance.default_for(["masculine", "feminine"][i]))
		m.name = "Model"
		pivot.add_child(m)
		var worn := {}
		for id: String in OUTFITS[outfit]:
			var it := Item.new()
			it.gear_id = id
			it.slot_type = String(GearCatalog.item(id).get("slot", ""))
			worn[it.slot_type] = it
		if not worn.is_empty():
			CharacterGear.apply(m, worn)
		pivot.global_position = ground + Vector3((0.5 - i) * 0.85, 0, 0)
		pivot.rotation.y = PI + deg_to_rad(-turn)            # (the model faces its pivot's -Z: turned to the camera)
		var ap := AnimationPlayer.new()
		m.add_child(ap)
		ap.root_node = ap.get_path_to(m)
		ap.add_animation_library(&"", CharacterCatalog.animation_library())
		ap.play(&"Idle" if sitting else StringName(clip))
		ap.seek(ap.current_animation_length * moment, true)
		ap.pause()
		if sitting:
			var seat := Node3D.new()                          # a seat 0.5 m up under the hips, facing the pivot's way
			pivot.add_child(seat)
			seat.position = Vector3(0, 0.5, 0)
			var sit := SitPoseModifier.new()
			sit.anchor = seat
			(m.get_node("%GeneralSkeleton") as Skeleton3D).add_child(sit)
		models.append(pivot)
	var aim := ground + Vector3.UP * (0.62 if sitting else 0.95)
	cam.global_position = aim + Vector3(0, 0.1, 2.6)
	cam.look_at(aim)
	for i in 20:
		await process_frame
	sun.refresh()
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[hips] ", path)
	for m in models:
		m.queue_free()
	await process_frame
