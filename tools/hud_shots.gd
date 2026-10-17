extends SceneTree
## HUD screenshots for review: the station (tracker, minimap, XP bar), combat with a target (target frame, cooldown
## sweep, out-of-range tint, auto-attack on: pulsing Attack slot and swing timer, XP bar hover text) and an open dialogue. Uses its own save file (deleted afterwards).
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/hud_shots.gd -- <shot_dir> [suffix]
## Writes <shot_dir>/hud_station<suffix>.png, hud_combat<suffix>.png, hud_dialogue<suffix>.png.

const SAVE := "user://test_runs/hud_shots/save.json"

var _scene: Node3D
var _player: Node3D


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "hud_shots"):
		return
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else "user://", args[1] if args.size() > 1 else "")


func _run(dir: String, suffix: String) -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	var ql := QuestLog.instance()
	ql.reset()
	_player = _scene.get_node("TestPlayer3D")
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(15.0)
	for q in ["welcome_to_ashfall", "lost_cargo", "spare_parts"]:
		ql.accept_quest(q)
	for i in 2:
		ql.record_kill("sentry_drone")
	ql.xp = 560.0                 # level 2, 160 / 900
	ql.credits = 50
	ql.stats_changed.emit()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# ---- station: the gate spawn, looking into the station
	await _frames(120)
	await _shot(dir.path_join("hud_station%s.png" % suffix))

	# ---- dialogue: Mira's lines through the dialogue box's real entry point (the interaction signal)
	var mira: Node3D = (_scene.get_node("Npcs") as NpcSpawner).spawned["NPC_Mira"]
	Interaction.instance().npc_interacted.emit(mira)
	await _frames(30)
	await _shot(dir.path_join("hud_dialogue%s.png" % suffix))
	Interaction.instance().force_close.emit()
	await _frames(10)

	# ---- combat: north camp, nearest drone targeted, damaged, auto-attack on, Rail Shot on cooldown, XP bar hovered
	var drones := get_nodes_in_group(&"enemies").filter(func(e: Node) -> bool: return e is EnemyDrone and not e.ground)
	var stand := Vector3(66, 0, 6)
	var target: EnemyDrone = null
	for d: EnemyDrone in drones:
		if target == null or d.global_position.distance_to(stand) < target.global_position.distance_to(stand):
			target = d
	var back := target.global_position           # beyond the camp, looking back past it towards the station
	back.y = 0.0
	_place(target.global_position + back.normalized() * 45.0, target.global_position)    # just out of Rail Shot range (41.7 m)
	Targeting.instance().select_target(target)
	target.health = target.max_health * 0.55
	_player.health = _player.max_health * 0.72
	var hud := _scene.get_node("CombatHud")
	await _frames(20)
	_player.abilities.set_cooldown(_player.abilities.slots[1], _player.abilities.slots[1].cooldown * 0.6)     # Rail Shot
	_player.abilities.start_auto_attack()
	_player.abilities._auto_attack_timer = 1.1
	hud._xp_bar._set_hover(true)
	await _frames(3)
	await _shot(dir.path_join("hud_combat%s.png" % suffix))
	print("[hud] target frame: ", hud.target_frame_text(), " | xp: ", hud.xp_text())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	quit()


## Puts the player at `pos` (dropped onto the ground) with the camera looking towards `look`.
func _place(pos: Vector3, look: Vector3) -> void:
	var space := _scene.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 30.0, 1, [_player.get_rid()]))
	_player.global_position = (hit.position if hit else pos) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
	var d := look - _player.global_position
	var pivot := _player.get_node("CameraPivot") as Node3D
	pivot.global_rotation.y = atan2(-d.x, -d.z)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(path: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("[shot] ", path)
