extends SceneTree
## Containment Warden K-7's door (BossEncounter's doors, ArenaSeal) in the game (outpost_test -> the Underdeep), solo
## and with an AI party (/party). Every physics frame, for every door in the instance: its collision is on exactly
## when it's closed, and a closed door shows its whole wall (the monitor; any mismatch fails). Cases:
##   before      walking the corridor and standing in the doorway: K-7 doesn't notice you, the door stays open; the
##               quarantine shutter further on stays shut
##   pull        walking into the hall: K-7 notices you, the door seals behind you -- once, no flicker; it blocks
##               (you can't walk out)
##   leave       out of the hall mid-fight (a leap past the door): you're out of the fight, it ends, the door opens
##   die         dying inside: the fight resets, the door opens, you're back at the entrance
##   doorway     a pull from the doorway (a shot): the fight starts, the door waits -- it doesn't shut on you -- and
##               seals when you step in
##   corridor    a pull from down the corridor: the door stays open while you're outside, seals when you come in
##   party       with /party: the companions following you through the corridor and doorway don't pull K-7; a
##               companion pulling it early (from inside) starts the fight and the door waits for the rest of you;
##               everyone ends up inside before it seals (nobody shut out); a wipe opens it
##   win         K-7 dies: the door opens, the shutter down the corridor opens, both stop blocking
## Run: godot --headless --path . -s res://tools/verify_arena_doors.gd

const TestEnv := preload("res://tools/test_env.gd")
const LEVEL := 13

var _ok := true
var _scene: Node3D
var _player: Node3D
var _ud: Underdeep
var _f: WardenK7Fight
var _door: ArenaSeal
## Mismatches the monitor saw: "door: what".
var _mismatch: Array[String] = []
var _monitor := false


func _initialize() -> void:
	if not TestEnv.start(self, "verify_arena_doors"):
		return
	physics_frame.connect(_watch)
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	QuestLog.instance().reset()
	QuestLog.instance().grant(PlayerStats.xp_for_level(LEVEL), 0)
	_player = _scene.get_node("TestPlayer3D")
	await _enter()
	if _ud == null:
		_check(false, "into the Underdeep")
		quit(1)
		return
	_monitor = true
	print("[doors] ---- solo")
	await _before()
	await _pull_and_block()
	await _leave()
	await _die()
	await _doorway_pull()
	await _corridor_pull()
	print("[doors] ---- with /party")
	await _party()
	await _win()
	_check(_mismatch.is_empty(), "every frame, every door's collision matched its look (closed = blocking, whole wall shown)%s" % (
		"" if _mismatch.is_empty() else ": " + ", ".join(_mismatch.slice(0, 6))))
	Chat.instance().submit("/party dismiss")
	print("[doors] all ok: ", _ok)
	quit(0 if _ok else 1)


## The monitor: collision and visuals agree, every frame.
func _watch() -> void:
	if not _monitor or _ud == null or not is_instance_valid(_ud):
		return
	for s in _ud.find_children("*", "ArenaSeal", true, false):
		var seal := s as ArenaSeal
		var bad := ""
		if seal.blocking() != seal.closed:
			bad = "collision %s while %s" % ["on" if seal.blocking() else "off", "closed" if seal.closed else "open"]
		elif seal.closed and not seal.wall_shown():
			bad = "closed and blocking with no wall shown"
		if bad != "" and _mismatch.size() < 20:
			_mismatch.append("%s: %s" % [seal.name, bad])


func _enter() -> void:
	var portal := _scene.find_child("UnderdeepPortal", true, false) as DungeonPortal
	_player.global_position = portal.global_position + (-portal.global_basis.z) * 1.2 + Vector3.UP * 0.2
	await _frames(10)
	portal.interact()
	for i in 900:
		await physics_frame
		_ud = get_first_node_in_group(&"underdeep") as Underdeep
		if _ud and _ud.is_prepared and _ud.inside and get_first_node_in_group(&"loading_screen") == null:
			break
	if _ud == null or not _ud.inside:
		_ud = null
		return
	await _frames(30)
	_f = _ud.encounters["warden"] as WardenK7Fight
	_door = _f.seals[0]
	for e in _ud.mobs():                                 # the packs before K-7 are for other checks
		if e.get_parent() and String(e.get_parent().name).begins_with("Pack_"):
			e.immune = false
			e.take_damage(999999.0, false, _player)
	await _frames(10)


# ------------------------------------------------------------------ places

## A spot `d` metres from K-7's door, on the room side (d > 0) or the corridor side (d < 0), on the floor.
func _spot(d: float) -> Vector3:
	var room := signf(_door.to_local(_f.arena_center).z)
	var p := _door.global_position + _door.global_basis.z.normalized() * room * d
	var q := NavigationServer3D.map_get_closest_point(_ud.nav_map(), p)
	return q if q != Vector3.ZERO and q.distance_to(p) < 2.0 else p


func _put(p: Vector3) -> void:
	_player.global_position = p + Vector3.UP * 0.15
	_player.set("velocity", Vector3.ZERO)


## Walks the player along `points` (teleporting in short steps, a frame apart: as walking does to the AI's checks).
func _walk(points: Array, step := 0.35) -> void:
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var n := maxi(int(a.distance_to(b) / step), 1)
		for k in n + 1:
			_put(a.lerp(b, float(k) / n))
			await physics_frame


## Back to a fresh K-7: the player out in the corridor, K-7 home and idle.
func _reset_k7() -> void:
	_put(_spot(-8.0))
	_fortify()
	for i in 60 * 30:
		await physics_frame
		if _f.stage == BossEncounter.Stage.WAITING and _f.boss.state == EnemyDrone.State.IDLE and not _door.closed:
			break
	await _frames(20)


# ------------------------------------------------------------------ solo cases

func _before() -> void:
	var changes := _f.seal_changes
	await _walk([_spot(-10.0), _spot(-2.0), _spot(0.0)])
	await _frames(60 * 3)                        # loitering in the doorway
	await _walk([_spot(0.0), _spot(-1.0), _spot(0.3), _spot(-3.0)])
	await _frames(30)
	_check(_f.stage == BossEncounter.Stage.WAITING and not _door.closed and not _door.blocking() and _f.seal_changes == changes
		and _ud.shutter.closed and _ud.shutter.blocking(),
		"walking the corridor and loitering in the doorway: K-7 doesn't notice you, its door stays open (no change); the shutter down the corridor stays shut")


func _pull_and_block() -> void:
	var changes := _f.seal_changes
	await _walk([_spot(-2.0), _spot(2.0), _spot(7.0), _spot(11.0)])
	var pulled := false
	for i in 60 * 6:
		await physics_frame
		_fortify()
		if _f.stage == BossEncounter.Stage.FIGHTING and _door.closed:
			pulled = true
			break
	await _frames(60 * 2)
	var shut_once := _f.seal_changes == changes + 1
	# walk out: the door is in the way (a move test from just inside, straight through it)
	var from := _player.global_transform
	from.origin = _spot(1.2) + Vector3.UP * 0.15
	var through := (_spot(-2.0) - _spot(1.2))
	var blocked: bool = (_player as CharacterBody3D).test_move(from, through)
	_check(pulled and shut_once and blocked and _door.blocking() and _f.inside(_player.global_position),
		"walking into the hall: K-7 notices you, its door seals behind you -- once (%d change), no flicker -- and you can't walk out through it" % (_f.seal_changes - changes))


func _leave() -> void:
	_put(_spot(-3.0))                            # a leap past the door
	var ended := false
	for i in 60 * 3:
		await physics_frame
		_fortify()
		if _f.stage == BossEncounter.Stage.WAITING:
			ended = true
			break
	await _frames(10)
	_check(ended and not _door.closed and not _door.blocking(),
		"out of the hall mid-fight (past the door): you're out of the fight, it resets, the door opens -- nobody shut out with the boss still on")
	await _reset_k7()


func _die() -> void:
	await _walk([_spot(-2.0), _spot(4.0), _spot(9.0)])
	for i in 60 * 6:
		await physics_frame
		if _f.stage == BossEncounter.Stage.FIGHTING and _door.closed:
			break
	var sealed := _door.closed
	_player.set("max_health", 100.0)
	_player.call("take_damage", 999999.0, "Test", null, "energy")
	var opened := false
	for i in 60 * 3:
		await physics_frame
		if not _door.closed and _f.stage == BossEncounter.Stage.WAITING:
			opened = true
			break
	await _frames(60)
	GhostRun.release(self)                        # (since the MMO systems: release, then the med-station's medic)
	await _frames(5)
	GhostRun.res_by_medic(self)
	await _frames(5)
	var at_entrance: bool = _player.global_position.distance_to(_ud.marker("DungeonEntrance").global_position) < 3.0
	_check(sealed and opened and not _door.blocking() and at_entrance and not bool(_player.call("is_dead")),
		"dying inside: the fight resets, the door opens at once, you're back at the dungeon's entrance")
	await _reset_k7()


func _doorway_pull() -> void:
	var changes := _f.seal_changes
	_put(_spot(0.0))
	await _frames(10)
	_f.boss.take_damage(5.0, false, _player)       # a shot from the doorway
	await _frames(60)
	var waiting := _f.stage == BossEncounter.Stage.FIGHTING and not _door.closed and not _door.blocking()
	await _walk([_spot(0.0), _spot(3.0)])
	await _frames(20)
	_check(waiting and _door.closed and _f.seal_changes == changes + 1,
		"a pull from the doorway: the fight starts but the door doesn't shut on you; it seals once you step in")
	_put(_spot(-3.0))
	await _reset_k7()


func _corridor_pull() -> void:
	var changes := _f.seal_changes
	_put(_spot(-6.0))
	await _frames(10)
	_f.boss.take_damage(5.0, false, _player)
	var open_while_out := true
	for i in 60 * 2:
		await physics_frame
		_fortify()
		open_while_out = open_while_out and not _door.closed
	await _walk([_spot(-6.0), _spot(-1.0), _spot(4.0)])
	await _frames(20)
	for i in 60 * 8:                               # K-7 followed you out: it has to come back in too
		if _door.closed:
			break
		await physics_frame
		_fortify()
	_check(open_while_out and _door.closed and _f.seal_changes == changes + 1 and _f.inside(_f.boss.global_position),
		"a pull from down the corridor: the door stays open while you're outside (K-7 comes out after you), seals once you and K-7 are both in%s" % ("" if _door.closed else _state()))
	_put(_spot(-3.0))
	await _reset_k7()


# ------------------------------------------------------------------ with the party

func _party() -> void:
	var probe := func() -> void:
		var t := _f.boss.current_target()
		print("[doors]     K-7 pulled by %s; party: %s" % [t.name if t else "-", ", ".join(PackedStringArray(Party.alive(self).map(func(m: Node3D) -> String:
			return "%s z%.1f in %s door %s" % [m.name, _door.to_local(m.global_position).z * signf(_door.to_local(_f.arena_center).z), _f.inside(m.global_position), _f.in_doorway(m.global_position)])))])
	_f.engaged.connect(probe)
	Chat.instance().submit("/party")
	await _frames(10)
	var party := CompanionParty.instance(self)
	if party == null:
		_check(false, "/party")
		return
	for c in party.members:
		c.teleport(_spot(-12.0) + Vector3(randf_range(-1, 1), 0.3, randf_range(-1, 1)))
	await _frames(30)
	# following you down the corridor and into the doorway
	var changes := _f.seal_changes
	await _walk([_spot(-12.0), _spot(-4.0), _spot(0.0)], 0.12)
	await _frames(60 * 4)
	var quiet := _f.stage == BossEncounter.Stage.WAITING and not _door.closed and _f.seal_changes == changes
	_check(quiet, "your companions following you down the corridor into the doorway don't pull K-7; the door stays open%s" % (
		"" if quiet else _state() + " changes before %d" % changes))
	# a companion pulls it early, from inside, while you're still in the corridor
	var tank: Companion = null
	for c in party.members:
		if c.role == "tank":
			tank = c
	_put(_spot(-6.0))
	tank.teleport(_spot(8.0) + Vector3.UP * 0.3)
	var started := false
	var shut_early := false
	for i in 60 * 3:
		await physics_frame
		_fortify()
		started = started or _f.stage == BossEncounter.Stage.FIGHTING
		shut_early = shut_early or _door.closed
	await _walk([_spot(-6.0), _spot(4.0)])
	var sealed := false
	var outside_when_sealed := 0
	for i in 60 * 15:
		await physics_frame
		_fortify()
		if _door.closed:
			sealed = true
			for m in Party.alive(self):
				if not _f.inside(m.global_position):
					outside_when_sealed += 1
			break
	_check(started and not shut_early and sealed and outside_when_sealed == 0,
		"a companion pulling K-7 early starts the fight; the door waits while you're outside, then seals with all five inside (%d left out; started %s, shut early %s, sealed %s)%s" % [outside_when_sealed, started, shut_early, sealed, "" if sealed else _state() + " " + ", ".join(PackedStringArray(Party.alive(self).map(func(m: Node3D) -> String:
			return "%s %s in %s dead %s" % [m.name, m.global_position.snapped(Vector3.ONE * 0.1), _f.inside(m.global_position), m.call("is_dead")])))])
	# a party wipe opens it
	for c in party.members:
		c.take_damage(9999999.0, "Test", null, "energy")
	_player.set("max_health", 100.0)
	_player.call("take_damage", 999999.0, "Test", null, "energy")
	var opened := false
	for i in 60 * 3:
		await physics_frame
		if not _door.closed and _f.stage == BossEncounter.Stage.WAITING:
			opened = true
			break
	_check(opened and not _door.blocking(), "the whole party down: the fight resets and the door opens")
	await _frames(60)
	GhostRun.release(self)                        # (since the MMO systems: release, then the med-station's medic)
	await _frames(5)
	GhostRun.res_by_medic(self)
	await _frames(60 * 2)
	for c in party.members:
		if c.is_dead():
			c.revive(1.0)
	await _reset_k7()


func _win() -> void:
	await _walk([_spot(-3.0), _spot(4.0), _spot(9.0)])
	for i in 60 * 10:
		await physics_frame
		_fortify()
		if _f.stage == BossEncounter.Stage.FIGHTING and _door.closed:
			break
	_f.boss.immune = false
	_f.boss.take_damage(_f.boss.health + 10.0, false, _player)
	await _frames(60 * 3)
	_check(_f.stage == BossEncounter.Stage.DEFEATED and not _door.closed and not _door.blocking() and _door.wall_gone()
		and not _ud.shutter.closed and not _ud.shutter.blocking() and _ud.shutter.wall_gone(),
		"K-7 dies: its door opens and the shutter down the corridor opens -- both gone, neither blocking")


# ------------------------------------------------------------------ helpers

## " (stage, door, changes, K-7's state and target)" for a failing check.
func _state() -> String:
	var t := _f.boss.current_target()
	return " [stage %d, door %s, %d changes, K-7 state %d on %s, %.1f m from its door, inside %s]" % [_f.stage, "shut" if _door.closed else "open",
		_f.seal_changes, _f.boss.state, t.name if t else "-", _f.boss.global_position.distance_to(_door.global_position), _f.inside(_f.boss.global_position)]


func _fortify() -> void:
	_player.set("max_health", 100000.0)
	_player.set("health", 100000.0)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(cond: bool, what: String) -> void:
	print("[doors] %s %s" % ["  ok  " if cond else "  FAIL", what])
	if not cond:
		_ok = false
