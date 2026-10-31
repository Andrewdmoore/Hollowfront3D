extends SceneTree
## The Underdeep's fights as the game shows them (outpost_test.tscn with its HUD: the boss bar, the raid warnings,
## the telegraphs filling on the floor, the nameplates, the chat's emotes), to assets/renders/underdeep/:
##   loading.png             the loading screen on the way in
##   elites.png              a pack with its elite (the silver ELITE tag and bar trim)
##   warden_sweep.png        Containment Warden K-7: the Quarantine Sweep's beam turning round the hall
##   warden_lockdown.png     ...its Lockdown Field: the marked zones filling
##   warden_purge.png        ...Purge Protocol below 30%: the vent grid, red to vent, green safe
##   matron_eggs.png         The Brood Matron: her egg sacs called to hatch, the rings filling
##   matron_spray.png        ...Acid Spray: the cone in front of her
##   maw_roar.png            The Maw: "The Maw inhales deeply..." -- the room-wide warning, the safe spots behind pillars
##   maw_charge.png          ...a Charge: the line marked through its target
##   maw_collapse.png        ...below 50%: the ceiling coming down, falling rocks' growing shadows, acid pools
##   guide_shutter.png       the quarantine shutter, sealed: what opens it over it, the tracker's dungeon objectives
##   guide_map.png           the map window inside: the floor plan, the route, the bosses, the sealed door
##   guide_unsealed.png      K-7 dead: the shutter turning green and dropping, UNSEALED
##   grenade_slope.png       a Torchman's grenade ring on a ramp: on the floor, following the slope, not on you
## The player is kept standing (so every mechanic can be framed); the camera is the shot's own, the HUD the game's.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/underdeep_boss_shots.gd

const OUT := "res://assets/renders/underdeep"
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D
var _player: Node3D
var _ud: Underdeep
var _cam: Camera3D


func _initialize() -> void:
	if not TestEnv.start(self, "underdeep_boss_shots"):
		return
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	QuestLog.instance().reset()
	QuestLog.instance().grant(PlayerStats.xp_for_level(13), 0)
	_player = _scene.get_node("TestPlayer3D")
	var portal := _scene.find_child("UnderdeepPortal", true, false) as DungeonPortal
	_player.global_position = portal.global_position + (-portal.global_basis.z) * 1.2
	await _frames(10)
	portal.interact()
	await _frames(30)
	await _shot("loading")
	for i in 900:
		await physics_frame
		_ud = get_first_node_in_group(&"underdeep") as Underdeep
		if _ud and _ud.inside and get_first_node_in_group(&"loading_screen") == null:
			break
	await _frames(90)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_ud.add_child(_cam)
	# an elite's pack
	var mother := _first("ud_spitter_mother")
	_player.global_position = _toward(mother.global_position, _ud.marker("DungeonEntrance").global_position, 12.0)
	_fortify()
	await _frames(5)
	(mother as EnemyDrone).take_damage(40.0, false, _player)
	await _frames(40)
	_frame(mother.global_position, 9.0, 4.5)
	await _shot("elites")
	_clear_all_trash()
	await _frames(10)
	await _guide()
	await _warden()
	await _matron()
	await _maw()
	print("[boss shots] done -> ", OUT)
	quit()


func _warden() -> void:
	var f := _ud.encounters["warden"] as WardenK7Fight
	var c := f.arena_center
	_player.global_position = c + Vector3(0.0, 0.2, 7.0)
	_fortify()
	await _frames(20)
	f.boss.take_damage(1.0, false, _player)
	await _frames(5)
	_hold(f, ["_sweep_cd", "_lock_cd", "_drone_cd", "_purge_cd"])
	f.boss.health = f.boss.max_health * 0.72
	f.set("_sweep_cd", 0.0)
	await _frames(int((WardenK7Fight.SWEEP_WIND + 1.4) * 60))
	_frame_from(c + Vector3(-9.0, 7.0, 10.0), f.boss.global_position)
	await _shot("warden_sweep")
	await _frames(int(WardenK7Fight.SWEEP_TIME * 60))
	_fortify()
	f.set("_lock_cd", 0.0)
	await _frames(int(WardenK7Fight.LOCK_WIND * 0.6 * 60))
	_frame_from(c + Vector3(8.0, 10.0, 11.0), c)
	await _shot("warden_lockdown")
	await _frames(60 * 6)
	_fortify()
	f.boss.health = f.boss.max_health * 0.28
	await _frames(5)
	f.set("_purge_cd", 0.0)
	await _frames(int(WardenK7Fight.PURGE_WIND * 0.55 * 60))
	_frame_from(c + Vector3(0.0, 15.0, 13.0), c)
	await _shot("warden_purge")
	_hold(f, ["_sweep_cd", "_lock_cd", "_drone_cd", "_purge_cd"])
	await _frames(200)
	f.boss.take_damage(f.boss.health + 10.0, false, _player)
	var sh := _ud.shutter
	_player.global_position = _toward(sh.global_position, sh.global_position + sh.global_basis.z, 5.0) + Vector3.UP * 0.2
	await _frames(48)
	_frame_from(sh.global_position + sh.global_basis.z * 9.0 + Vector3.UP * 3.5, sh.global_position + Vector3.UP * 1.0)
	await _shot("guide_unsealed")
	await _frames(30)
	_fortify()


func _guide() -> void:
	var sh := _ud.shutter
	_player.global_position = _toward(sh.global_position, sh.global_position + sh.global_basis.z, 5.0) + Vector3.UP * 0.2
	await _frames(30)
	_frame_from(sh.global_position + sh.global_basis.z * 9.0 + Vector3.UP * 3.5, sh.global_position + Vector3.UP * 1.0)
	await _shot("guide_shutter")
	var zm := _scene.get_node("ZoneMap") as ZoneMap
	zm.toggle()
	await _frames(5)
	await _shot("guide_map")
	zm.close()
	# a grenade on the steepest bit of the route
	var main: PackedVector3Array = _ud.route.get("main", PackedVector3Array())
	var best := 0
	var drop := 0.0
	for i in range(1, main.size() - 1):
		var flat := Vector2(main[i + 1].x - main[i - 1].x, main[i + 1].z - main[i - 1].z).length()
		var dy := absf(main[i + 1].y - main[i - 1].y) / maxf(flat, 0.5)
		if flat > 1.5 and dy > drop:
			drop = dy
			best = i
	var at := main[best]
	_player.global_position = at + Vector3.UP * 0.3
	await _frames(20)
	var fwd := (main[mini(best + 1, main.size() - 1)] - main[maxi(best - 1, 0)])
	fwd.y = 0.0
	FireGrenade.throw(_ud, _player.global_position + fwd.normalized() * 6.0 + Vector3.UP * 2.0, _player.global_position, 3.2, 3.0, 1.0,
		"Cinder Rat Torchman", null, Color(1.0, 0.45, 0.1))
	await _frames(70)
	var side := fwd.normalized().cross(Vector3.UP)
	_frame_from(_player.global_position + side * 6.5 + Vector3.UP * 3.0 - fwd.normalized() * 2.0, _player.global_position)
	await _shot("grenade_slope")
	await _frames(120)


func _matron() -> void:
	var f := _ud.encounters["matron"] as BroodMatronFight
	var c := f.arena_center
	var door := _ud.marker("ArenaDoor_Matron").global_position
	_player.global_position = _toward(c, door, 7.0) + Vector3.UP * 0.2
	_fortify()
	await _frames(20)
	f.boss.take_damage(1.0, false, _player)
	await _frames(5)
	_hold(f, ["_sac_cd", "_spray_cd", "_tunnel_cd"])
	f.boss.health = f.boss.max_health * 0.81
	f.set("_sac_cd", 0.0)
	await _frames(60 * 4)
	var sac := f.intact_sacs()[0].global_position if not f.intact_sacs().is_empty() else c
	_frame_from(_toward(c, door, 6.0) + Vector3.UP * 9.0 + (sac - c).normalized() * -4.0, (c + sac) * 0.5)
	await _shot("matron_eggs")
	for s in f.intact_sacs():
		s.take_damage(99999.0, false, _player)
	await _frames(20)
	_fortify()
	f.set("_spray_cd", 0.0)
	await _frames(int(BroodMatronFight.SPRAY_WIND * 0.6 * 60))
	var side := (f.boss.global_position - _player.global_position).cross(Vector3.UP).normalized()
	_frame_from(_player.global_position + side * 9.0 + Vector3.UP * 7.0, (f.boss.global_position + _player.global_position) * 0.5)
	await _shot("matron_spray")
	_hold(f, ["_sac_cd", "_spray_cd", "_tunnel_cd"])
	await _frames(60)
	f.boss.take_damage(f.boss.health + 10.0, false, _player)
	for e in _ud.mobs():
		if e.enemy_type == "ud_skitter_hatchling":
			e.take_damage(99999.0, false, _player)
	await _frames(30)
	_fortify()


func _maw() -> void:
	var f := _ud.encounters["maw"] as MawFight
	var c := f.arena_center
	var door := _ud.marker("ArenaDoor_Maw").global_position
	_player.global_position = _toward(c, door, 8.0) + Vector3.UP * 0.2
	_fortify()
	await _frames(20)
	f.boss.take_damage(1.0, false, _player)
	await _frames(5)
	_hold(f, ["_roar_cd", "_burrow_cd", "_charge_cd", "_bite_cd"])
	f.boss.health = f.boss.max_health * 0.66
	f.set("_roar_cd", 0.0)
	await _frames(int(MawFight.ROAR_WIND * 0.45 * 60))
	_frame_from(_toward(c, door, 16.0) + Vector3.UP * 11.0, c)
	await _shot("maw_roar")
	await _frames(int(MawFight.ROAR_WIND * 0.6 * 60))
	_fortify()
	f.set("_charge_cd", 0.0)
	await _frames(int(MawFight.CHARGE_WIND * 0.6 * 60))
	var side := (f.boss.global_position - _player.global_position).cross(Vector3.UP).normalized()
	_frame_from(_player.global_position + side * 12.0 + Vector3.UP * 9.0, (f.boss.global_position + _player.global_position) * 0.5)
	await _shot("maw_charge")
	await _frames(90)
	_fortify()
	f.set("_burrow_cd", 0.0)                       # an acid pool where it erupts
	await _frames(int((0.7 + MawFight.BURROW_WIND + 0.8) * 60))
	_hold(f, ["_roar_cd", "_burrow_cd", "_charge_cd", "_bite_cd"])
	f.boss.health = f.boss.max_health * 0.45
	await _frames(60 * 4)
	await _frames_until(func() -> bool: return get_nodes_in_group(&"telegraph").any(func(t: Telegraph) -> bool: return t.color == Telegraph.SHADOW and t.fraction() > 0.5), 400)
	_frame_from(_toward(_player.global_position, f.boss.global_position, -7.0) + Vector3.UP * 10.0, _player.global_position)
	await _shot("maw_collapse")


# ------------------------------------------------------------------ helpers

func _first(type: String) -> EnemyDrone:
	for e in _ud.mobs():
		if e.enemy_type == type:
			return e
	return null


func _clear_all_trash() -> void:
	for e in _ud.mobs():
		if e.get_parent() and String(e.get_parent().name).begins_with("Pack_"):
			e.immune = false
			e.take_damage(999999.0, false, _player)


func _hold(f: BossEncounter, timers: Array) -> void:
	for t in timers:
		f.set(String(t), 9999.0)


func _fortify() -> void:
	_player.set("max_health", 100000.0)
	_player.set("health", 100000.0)


## `dist` from `a` towards `b`.
static func _toward(a: Vector3, b: Vector3, dist: float) -> Vector3:
	var d := b - a
	d.y = 0.0
	return a + d.normalized() * dist


## The camera `back` metres behind the player (away from `at`) and `up` above, looking at `at`.
func _frame(at: Vector3, back: float, up: float) -> void:
	var d := _player.global_position - at
	d.y = 0.0
	_frame_from(_player.global_position + d.normalized() * back * 0.4 + Vector3.UP * up, at)


func _frame_from(from: Vector3, at: Vector3) -> void:
	_cam.global_position = from
	_cam.look_at(at + Vector3.UP * 1.0, Vector3.UP)
	_cam.make_current()


func _shot(file: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(OUT.path_join(file + ".png")))
	print("[boss shots] ", file)


func _frames_until(cond: Callable, limit: int) -> void:
	for i in limit:
		if cond.call():
			return
		await physics_frame


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
