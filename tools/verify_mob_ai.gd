extends SceneTree
## Mob AI check (headless): godot --headless --path . -s res://tools/verify_mob_ai.gd
## In an empty arena on the dunes west of the station (the camps cleared; see tools/mob_ai_clips.gd for the same
## fights on camera). Covers the WoW-style AI in scripts/combat/enemy_drone.gd / cinder_rat.gd:
##   spread    1 / 3 / 5 melee mobs pulled from one side take their own slots round the player: no two bodies
##             overlap, all in reach and facing, standing still once there (no jitter, no spinning), the player never
##             pushed; a 4-mob mixed pack too
##   timing    every blow lands on its clip's impact frame (clip position at the hit = attack_impact x length), the
##             Attack clip never outlasts the swing timer, swings start only facing the target, drones wind up
##   ranged    Gun Drones / Gunners / a Spitter hold spots in their band with line of sight, apart from each other;
##             shots leave from the muzzle; drones strafe a little
##   casting   the Torchman's Fire Grenade cast shows over it and in the target frame; an interrupt (Disrupt's
##             `interrupts`) or a freeze stops it (no grenade), it tries again after the lockout
##   aggro     none through a wall (line of sight), the radius scales with the level gap (gray mobs: 30%), social
##             aggro pulls idle neighbours that can see it (not through a wall), threat switches at 110% / 130%
##   evade     past the leash or with the target out of reach: threat wiped, full health, immune, home, idle; a mob
##             wedged on the way home is put back
##   behaviours a fleeing Rat runs to an idle Rat and pulls it in; the Brood and beasts never flee
##   death     the corpse doesn't slide (its body stays put while Death plays) and stays lootable; respawn timers
##             come from the type unless the spawn point sets one

const SPOT := Vector3(-60, 0, -30)        # open dunes on the navmesh, 20 m off the station's north-west corner
const TICK := 1.0 / 60.0

var _ok := true
var _scene: Node3D
var _player
var _enemies: Node
var _struck: Array = []          # [mob, target, info, player health drop that frame]
var _hp_before := 0.0

const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_mob_ai"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	QuestLog.instance().reset()
	_player = _scene.get_node("TestPlayer3D")
	_enemies = _scene.get_node("Enemies")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	for camp in get_nodes_in_group(&"enemy_camp"):
		camp.queue_free()
	for e in get_nodes_in_group(&"enemies"):
		e.queue_free()
	var map := _scene.get_world_3d().navigation_map
	while NavigationServer3D.map_get_iteration_id(map) == 0:
		await physics_frame
	_player.max_health = 1e7
	_player.health = 1e7
	physics_frame.connect(func() -> void: _hp_before = _player.health)

	await _spread()
	await _timing()
	await _ranged()
	await _casting()
	await _aggro()
	await _evade()
	await _behaviours()
	await _death()
	print("[mob_ai] all ok: ", _ok)
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ spread round the player

func _spread() -> void:
	print("[mob_ai] ---- melee mobs spread round the player")
	for n in [1, 3, 5]:
		await _ring_fight("skitter", n)
	await _ring_fight("cinder_scavenger", 3)
	await _ring_fight("mixed", 4)


## `n` melee mobs of `type` ("mixed": 2 Scavengers + 2 Skitters) bunched 10 m off, pulled onto the player.
func _ring_fight(type: String, n: int) -> void:
	_place_player(SPOT)
	var p0: Vector3 = _player.global_position
	var mobs: Array[EnemyDrone] = []
	for i in n:
		var t: String = type if type != "mixed" else ["cinder_scavenger", "skitter"][i % 2]
		mobs.append(await _spawn(t, p0 + Vector3(-0.6 + 0.3 * i, 0, -10.0 - 0.2 * i)))
	for m in mobs:
		m._enter_aggro(_player, false)
	var approach_gap := INF                 # on the way in (after a second to fan out of the bunch they were spawned in)
	for f in 420:
		await physics_frame
		if f < 60:
			continue
		for i in mobs.size():
			for j in range(i + 1, mobs.size()):
				approach_gap = minf(approach_gap, _flat(mobs[i].global_position, mobs[j].global_position) - mobs[i].body_radius() - mobs[j].body_radius())
	# watch 2 s once settled
	var min_gap := INF
	var worst_reach := 0.0
	var moved := 0.0
	var turned := 0.0
	var facing := true
	var start := {}
	var yaw0 := {}
	for m in mobs:
		start[m] = m.global_position
		yaw0[m] = m.rotation.y
	var swings := 0
	var bad_start := 0
	var was := {}
	for f in 120:
		await physics_frame
		for i in mobs.size():
			var a := mobs[i]
			worst_reach = maxf(worst_reach, _flat(a.global_position, _player.global_position) - (a.attack_range + 0.1))
			if a._winding and not was.get(a, false):
				swings += 1
				if not a.is_facing(_player):
					bad_start += 1
			was[a] = a._winding
			for j in range(i + 1, mobs.size()):
				var b := mobs[j]
				min_gap = minf(min_gap, _flat(a.global_position, b.global_position) - a.body_radius() - b.body_radius())
	for m in mobs:
		moved = maxf(moved, _flat(m.global_position, start[m]))
		turned = maxf(turned, absf(angle_difference(float(yaw0[m]), m.rotation.y)))
		facing = facing and m.is_facing(_player)
	var pushed := _flat(_player.global_position, p0)
	var label := "%d %s" % [n, type.replace("cinder_", "")]
	_check(n == 1 or min_gap >= 0.0, "%s: no two bodies overlap (closest gap %.2f m)" % [label, min_gap if n > 1 else 0.0])
	_check(n == 1 or approach_gap > -0.1, "%s: no stacking on the way in either, at most brushing past (closest %.2f m)" % [label, approach_gap if n > 1 else 0.0])
	_check(worst_reach <= 0.0, "%s: every one in reach of the player (worst %.2f m over)" % [label, maxf(worst_reach, 0.0)])
	_check(moved < 0.25 and turned < 0.35 and facing, "%s: settled in their slots, facing the player, no jitter or spin (moved %.2f m, turned %.0f deg in 2 s)" % [
		label, moved, rad_to_deg(turned)])
	_check(pushed < 0.05, "%s: the player isn't pushed (%.2f m)" % [label, pushed])
	_check(swings > 0 and bad_start == 0, "%s: %d swings, every one started facing the target" % [label, swings])
	if n >= 3:
		var angles: Array[float] = []
		for m in mobs:
			angles.append(atan2(m.global_position.x - p0.x, m.global_position.z - p0.z))
		angles.sort()
		var widest := 0.0
		for i in angles.size():
			var gap := wrapf(angles[(i + 1) % angles.size()] - angles[i], 0.0, TAU) if i < angles.size() - 1 else angles[0] + TAU - angles[i]
			widest = maxf(widest, gap)
		_check(TAU - widest > deg_to_rad(40.0 * (n - 1)), "%s: they spread round the player (%.0f deg of the circle used)" % [label, rad_to_deg(TAU - widest)])
	await _clear(mobs)


# ------------------------------------------------------------------ impact frames

func _timing() -> void:
	print("[mob_ai] ---- damage on the impact frame")
	await _timing_round(["skitter", "cinder_scavenger", "cinder_bruiser"])
	await _timing_round(["ravager", "carapace", "sentry_drone"])
	# the measured impact frames match the clips: the striking bone is furthest forward there
	var measured := await _measure_impacts(["skitter", "ravager", "carapace", "lurker", "rust_widow", "ashback"])
	for t: String in measured:
		var want := float(EnemyTypes.get_enemy_data(t).get("attack_impact", -1.0))
		_check(absf(measured[t] - want) <= 0.05, "%s: data attack_impact %.2f matches the clip (striking bone furthest forward at %.2f)" % [t, want, measured[t]])
	# facing: one right behind the player's line, facing away, swing timer up -- turns first, then swings
	_place_player(SPOT)
	var p0: Vector3 = _player.global_position
	var m := await _spawn("skitter", p0 + Vector3(0, 0, 1.0))
	m._enter_aggro(_player, false)
	m.rotation.y = PI                  # (-Z forward turned round: facing away from the player)
	m._swing_cd = 0.0
	var started_facing := true
	var first := -1
	for f in 180:
		await physics_frame
		if m._winding and first < 0:
			first = f
			started_facing = m.is_facing(_player)
	_check(first > 3 and started_facing, "a mob facing away turns first (%d ticks), then swings facing the target" % first)
	await _clear([m])


func _timing_round(types: Array) -> void:
	_place_player(SPOT)
	var p0: Vector3 = _player.global_position
	var mobs: Array[EnemyDrone] = []
	for i in types.size():
		var ang := TAU * i / types.size()
		mobs.append(await _spawn(types[i], p0 + Vector3(sin(ang), 0, cos(ang)) * 4.0))
	_struck.clear()
	for m in mobs:
		m.struck.connect(func(t: Node, info: Dictionary) -> void: _struck.append([m, t, info, _hp_before - _player.health]))
		m._enter_aggro(_player, false)
	await _wait(9.0)
	for m in mobs:
		var hits := _struck.filter(func(s: Array) -> bool: return s[0] == m)
		var name: String = m.enemy_type
		if hits.is_empty():
			_check(false, "%s: no blow landed in 9 s" % name)
			continue
		if m._anim and m._anim.has_animation("Attack"):
			var length := m._anim.get_animation("Attack").length
			var speed := length / m.attack_duration()
			var worst := 0.0
			for s: Array in hits:
				worst = maxf(worst, absf(float(s[2].clip) - float(s[2].impact)))
			var dmg := hits.all(func(s: Array) -> bool: return float(s[3]) > 0.0)
			_check(worst <= speed * TICK * 1.5 + 0.001 and dmg,
				"%s: %d blows, each landed at clip %.2f s = its impact frame (%.0f%% of %.2f s; worst %.3f s off), damage in that frame" % [
					name, hits.size(), float(hits[0][2].impact), m.attack_impact * 100.0, length, worst])
			_check(m.attack_duration() <= m.attack_interval * EnemyDrone.SWING_SHARE + 0.001 and float(hits[0][2].windup) > 0.1,
				"%s: the Attack clip plays %.2f s of its %.2f s swing timer; the wind-up %.2f s" % [name, m.attack_duration(), m.attack_interval, float(hits[0][2].windup)])
		else:
			_check(absf(float(hits[0][2].windup) - EnemyDrone.DRONE_WINDUP) < 0.05 and float(hits[0][3]) > 0.0,
				"%s: winds up %.2f s (charge + ram), damage on the hit" % [name, float(hits[0][2].windup)])
	await _clear(mobs)


## For each type: the fraction of its Attack clip where the bone with the biggest forward swing is furthest forward.
func _measure_impacts(types: Array) -> Dictionary:
	var out := {}
	for t: String in types:
		var model := (load(String(EnemyTypes.get_enemy_data(t).scene)) as PackedScene).instantiate() as Node3D
		_scene.add_child(model)
		model.global_position = SPOT + Vector3(0, -50, 0)
		await physics_frame
		var anim := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var length := anim.get_animation("Attack").length
		anim.play("Attack")
		var zs := {}
		var n := 60
		for i in n + 1:
			anim.seek(length * i / n, true)
			for b in sk.get_bone_count():
				if not zs.has(b):
					zs[b] = []
				(zs[b] as Array).append(sk.get_bone_global_pose(b).origin.z)
		var best := -1
		var best_range := 0.0
		for b in zs:
			var r: float = (zs[b] as Array).max() - (zs[b] as Array).min()
			if r > best_range:
				best_range = r
				best = b
		out[t] = float((zs[best] as Array).find((zs[best] as Array).min())) / n
		model.queue_free()
	return out


# ------------------------------------------------------------------ ranged

func _ranged() -> void:
	print("[mob_ai] ---- ranged mobs")
	seed(TestEnv.SEED)                  # (this section on its own seed: not on how many rolls the earlier fights' loot took)
	_place_player(SPOT)
	var p0: Vector3 = _player.global_position
	var types := ["gun_drone", "gun_drone", "cinder_gunner", "cinder_gunner", "spitter"]
	var mobs: Array[EnemyDrone] = []
	for i in types.size():
		mobs.append(await _spawn(types[i], p0 + Vector3(-2.0 + i, 0, -22.0)))
	_struck.clear()
	for m in mobs:
		m.struck.connect(func(t: Node, info: Dictionary) -> void: _struck.append([m, t, info, _hp_before - _player.health]))
		m._enter_aggro(_player, false)
	await _wait(8.0)
	var min_gap := INF
	var out_band := 0
	var no_los := 0
	var drift := {}
	for m in mobs:
		drift[m] = [m.global_position, 0.0]
	for f in 300:
		await physics_frame
		for i in mobs.size():
			var a := mobs[i]
			var d := _flat(a.global_position, p0)
			if d > a.attack_range or d < a.preferred_range * EnemyDrone.BAND_NEAR - 0.5:
				out_band += 1
			if a._winding and not a.has_line_of_fire(a.global_position, _player):
				no_los += 1
			drift[a][1] = maxf(drift[a][1], _flat(a.global_position, drift[a][0]))
			for j in range(i + 1, mobs.size()):
				min_gap = minf(min_gap, _flat(a.global_position, mobs[j].global_position) - a.body_radius() - mobs[j].body_radius())
	_check(out_band == 0 and no_los == 0, "they hold spots in range (%d frames out of band) and shoot only with line of sight (%d without)" % [out_band, no_los])
	_check(min_gap >= 0.5, "ranged mobs keep apart (closest %.2f m between bodies)" % min_gap)
	var shooters := {}
	for s: Array in _struck:
		shooters[s[0]] = true
	_check(shooters.size() == mobs.size(), "all %d shoot (%d shots in 13 s)" % [mobs.size(), _struck.size()])
	var gunner := mobs[2] as CinderRat
	var muzzle := GearCatalog.muzzle(gunner._weapon) if gunner._weapon else null
	_check(muzzle != null and gunner.muzzle_point().distance_to(muzzle.global_position) < 0.01, "a Gunner's shots leave from its pistol's muzzle socket")
	_check(not mobs[0]._aim.is_empty() and mobs[0].muzzle_point().distance_to((mobs[0]._aim.back() as Node3D).global_position) < 0.5,
		"a Gun Drone's from its gun muzzles")
	var sp := mobs[4]
	var head := sp._skeleton.global_transform * sp._skeleton.get_bone_global_pose(sp._muzzle_bone).origin if sp._muzzle_bone >= 0 else Vector3.INF
	_check(sp._muzzle_bone >= 0 and sp.muzzle_point().distance_to(head) < 0.4, "a Spitter's from its head")
	var strafe: float = drift[mobs[0]][1]
	_check(strafe > 0.15 and strafe < 1.2, "a Gun Drone holding its spot strafes a little (%.2f m)" % strafe)
	await _clear(mobs)


# ------------------------------------------------------------------ casting

func _casting() -> void:
	print("[mob_ai] ---- casts and interrupts")
	_place_player(SPOT)
	var p0: Vector3 = _player.global_position
	var torch := await _spawn("cinder_torchman", p0 + Vector3(0, 0, -9.0)) as CinderRat
	Targeting.instance().select_target(torch)
	torch._enter_aggro(_player, false)
	var hud = _scene.get_node("CombatHud")
	var cast_seen := false
	var hud_text := ""
	for f in 600:
		await physics_frame
		if torch.is_casting() and torch._cast_elapsed > 0.3:
			cast_seen = true
			await process_frame
			hud_text = hud.target_cast_text()
			break
	_check(cast_seen and torch._cast_label.visible and torch._cast_label.text == "Fire Grenade" and hud_text == "Fire Grenade",
		"the Torchman casts Fire Grenade: bar over its head and in the target frame ('%s')" % hud_text)
	var bash_def: Dictionary = {}
	var classes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/classes.json"))
	for a in (classes.get("classes", classes) as Dictionary).soldier.abilities:
		if a.ability_name == "Disrupt":
			bash_def = a
	var bash := Ability.from_dict(bash_def)
	var hp0 := torch.health
	_player.abilities._use_damage(bash, torch)
	await process_frame
	_check(bash.interrupts and not torch.is_casting() and torch.health < hp0 and hud.target_cast_text().ends_with("INTERRUPTED"),
		"Disrupt interrupts it (%.0f damage; frame: '%s')" % [hp0 - torch.health, hud.target_cast_text()])
	for f in 150:
		await physics_frame
	_check(get_nodes_in_group(&"enemy_aoe").is_empty() and not torch.is_casting(), "no grenade from the interrupted cast, locked out for %.0f s" % EnemyDrone.INTERRUPT_LOCKOUT)
	var recast := false
	for f in 400:
		await physics_frame
		if torch.is_casting():
			recast = true
			break
	torch.apply_freeze(1.0)
	_check(recast and not torch.is_casting(), "it casts again after the lockout; a freeze stops that one too")
	var thrown := false
	for f in 900:
		await physics_frame
		if not get_nodes_in_group(&"enemy_aoe").is_empty():
			thrown = true
			break
	_check(thrown, "an uninterrupted cast throws the grenade")
	Targeting.instance().clear_target()
	await _clear([torch])
	for g in get_nodes_in_group(&"enemy_aoe"):
		g.queue_free()


# ------------------------------------------------------------------ aggro

func _aggro() -> void:
	print("[mob_ai] ---- aggro: line of sight, level, social, threat")
	_place_player(SPOT)
	var p0: Vector3 = _player.global_position
	var wall := _wall(p0 + Vector3(0, 0, -4.0), Vector3(16, 5, 0.6))
	await physics_frame
	var sk := await _spawn("skitter", p0 + Vector3(0, 0, -8.0))
	_pin(sk)
	await _wait(2.0)
	_check(sk.state == EnemyDrone.State.IDLE, "a Skitter 8 m away (aggro %.1f m) behind a wall stays idle" % sk.aggro_range(_player))
	wall.queue_free()
	await _wait(1.0)
	_check(sk.state == EnemyDrone.State.AGGRO, "wall gone: it aggros")
	await _clear([sk])
	# level scaling
	var lvl0: int = _player.stats.level
	var probe := await _spawn("skitter", p0 + Vector3(0, 0, -40.0))
	var even := probe.aggro_range(_player)
	_player.stats.level = probe.level + 3
	var above := probe.aggro_range(_player)
	_player.stats.level = probe.level - 3
	var below := probe.aggro_range(_player)
	_player.stats.level = probe.level + 12
	var gray := probe.aggro_range(_player)
	_check(above < even and below > even and absf(gray - probe.aggro_radius * EnemyDrone.AGGRO_MIN) < 0.01,
		"aggro radius by level gap: even %.1f m, player 3 above %.1f m, 3 below %.1f m, gray %.1f m" % [even, above, below, gray])
	probe.global_position = p0 + Vector3(0, 0, -(gray + 2.0))
	probe.spawn_position = probe.global_position
	_pin(probe)
	await _wait(1.5)
	_check(probe.state == EnemyDrone.State.IDLE, "a gray Skitter %.1f m off ignores the player" % (gray + 2.0))
	_player.stats.level = lvl0
	await _wait(1.0)
	_check(probe.state == EnemyDrone.State.AGGRO, "at an even level the same distance pulls it")
	await _clear([probe])
	# social aggro: an idle neighbour that can see the pulled one joins, one behind a wall doesn't
	_place_player(SPOT + Vector3(0, 0, 18))
	var a := await _spawn("skitter", SPOT + Vector3(0, 0, -6))
	var b := await _spawn("skitter", SPOT + Vector3(5, 0, -6))
	var c := await _spawn("skitter", SPOT + Vector3(-5, 0, -6))
	var w := _wall(SPOT + Vector3(-2.5, 0, -6), Vector3(0.6, 5, 6))
	for m in [a, b, c]:
		_pin(m)
	await _wait(0.5)
	a.take_damage(1.0, false, _player)
	await physics_frame
	_check(a.state == EnemyDrone.State.AGGRO and b.state == EnemyDrone.State.AGGRO and c.state == EnemyDrone.State.IDLE,
		"social aggro: the neighbour in sight joins, the one behind a wall doesn't (%s)" % [[a, b, c].map(func(m: EnemyDrone) -> String: return EnemyDrone.State.keys()[m.state])])
	w.queue_free()
	await _clear([a, b, c])
	# threat: the target only changes past 110% (in melee) / 130%
	_place_player(SPOT)
	var t := await _spawn("skitter", p0 + Vector3(0, 0, -3))
	t._enter_aggro(_player, false)
	t.threat_table[_player.get_instance_id()] = 100.0
	var other := Node3D.new()
	other.name = "ThreatDummy"
	_scene.add_child(other)
	other.global_position = p0 + Vector3(0, 0, -10)
	await physics_frame
	t._get_attack_target()
	t.threat_table[other.get_instance_id()] = 125.0
	var kept: bool = t._get_attack_target() == _player
	t.threat_table[other.get_instance_id()] = 135.0
	var switched: bool = t._get_attack_target() == other
	_check(kept and switched, "threat: 125%% of the target's threat at range doesn't pull it off, 135%% does")
	other.queue_free()
	await _clear([t])


# ------------------------------------------------------------------ evade

func _evade() -> void:
	print("[mob_ai] ---- leash, evade, reset")
	_place_player(SPOT)
	var p0: Vector3 = _player.global_position
	var m := await _spawn("carapace", p0 + Vector3(0, 0, -6))      # (a slow one: time to watch it walk home)
	var home := m.spawn_position
	m._enter_aggro(_player, false)
	m.take_damage(30.0, false, _player)
	_place_player(home + Vector3(m.leash_range - 4.0, 0, 0))    # it follows the player out...
	for f in 900:
		await physics_frame
		if _flat(m.global_position, home) > 14.0:
			break
	_place_player(home + Vector3(m.leash_range + 6.0, 0, 0))    # ...who then runs past the leash
	var evading := false
	for f in 240:
		await physics_frame
		if m.is_evading():
			evading = true
			break
	_check(evading and m.threat_table.is_empty() and is_equal_approx(m.health, m.max_health), "past the leash it evades: threat wiped, full health")
	var hp := m.health
	m.take_damage(50.0, false, _player)
	_check(is_equal_approx(m.health, hp) and m.is_evading(), "immune while evading")
	var mid := (m.global_position + home) * 0.5
	_place_player(mid + Vector3(3, 0, 0))
	await _wait(1.0)
	_check(m.is_evading() and _flat(m.global_position, _player.global_position) < m.aggro_range(_player),
		"doesn't re-aggro on the way home, even passing the player (%.1f m)" % _flat(m.global_position, _player.global_position))
	_place_player(home + Vector3(m.aggro_radius * 3.0, 0, 0))
	var idle := false
	for f in 900:
		await physics_frame
		if m.state == EnemyDrone.State.IDLE:
			idle = true
			break
	_check(idle and _flat(m.global_position, home) < 2.0, "back home it's idle again (%.1f m from its spawn)" % _flat(m.global_position, home))
	await _clear([m])
	# unreachable: the player on a block the navmesh doesn't know
	_place_player(SPOT)
	var block := _wall(p0 + Vector3(0, 0, 0), Vector3(3, 4, 3))
	await physics_frame
	await physics_frame
	_place_player(p0 + Vector3(0, 6, 0))
	await _wait(0.5)
	var u := await _spawn("skitter", p0 + Vector3(0, 0, -9))
	u._enter_aggro(_player, false)
	var went := false
	for f in 600:
		await physics_frame
		if u.is_evading():
			went = true
			break
	_check(went and _player.health > 1e7 - 1.0, "a player it can't reach (on a block): it evades instead of hitting from below (%s, path gap %.1f, stuck %d, %.0f damage)" % [
		EnemyDrone.State.keys()[u.state], u._path_gap, u.stuck_checks(), 1e7 - _player.health])
	block.queue_free()
	await _clear([u])
	# wedged on the way home: put back at its spawn
	_place_player(SPOT + Vector3(30, 0, 0))
	var s := await _spawn("skitter", SPOT)
	s.spawn_position = SPOT + Vector3(0, 0, -12)
	var cage := [_wall(SPOT + Vector3(0, 0, -1.6), Vector3(4, 3, 0.4)), _wall(SPOT + Vector3(0, 0, 1.6), Vector3(4, 3, 0.4)),
		_wall(SPOT + Vector3(-1.6, 0, 0), Vector3(0.4, 3, 4)), _wall(SPOT + Vector3(1.6, 0, 0), Vector3(0.4, 3, 4))]
	await physics_frame
	s._enter_returning()
	var back := false
	for f in 600:
		await physics_frame
		if s.state == EnemyDrone.State.IDLE:
			back = true
			break
	_check(back and _flat(s.global_position, s.spawn_position) < 1.0, "a mob wedged on its way home is put back at its spawn")
	for wl in cage:
		wl.queue_free()
	await _clear([s])


# ------------------------------------------------------------------ fleeing

func _behaviours() -> void:
	print("[mob_ai] ---- fleeing and calling for help; beasts never flee")
	_place_player(SPOT)
	var p0: Vector3 = _player.global_position
	var runner := await _spawn("cinder_scavenger", p0 + Vector3(0, 0, -3)) as CinderRat
	var friend := await _spawn("cinder_gunner", p0 + Vector3(26, 0, -12)) as CinderRat
	_pin(friend)
	runner.flee_chance = 1.0
	runner._enter_aggro(_player, false)
	await physics_frame
	runner.health = runner.max_health * 0.4
	runner.take_damage(runner.max_health * 0.15, false, _player)
	var d0 := _flat(runner.global_position, friend.global_position)
	var joined := false
	for f in 480:
		await physics_frame
		if friend.state == EnemyDrone.State.AGGRO:
			joined = true
			break
	_check(runner.fled and joined and friend.has_threat_on(_player),
		"a Rat at low health flees to an idle Rat (%.0f m off) and pulls it into the fight" % d0)
	await _clear([runner, friend])
	var never := true
	for t: String in EnemyTypes.table().types:
		var data := EnemyTypes.get_enemy_data(t)
		if String(data.get("category", "")) in ["brood", "wildlife"] and float(data.get("flee_chance", 0.0)) > 0.0:
			never = false
	var beast := await _spawn("ravager", p0 + Vector3(0, 0, -3))
	beast._enter_aggro(_player, false)
	beast.take_damage(beast.max_health * 0.95, false, _player)
	await _wait(1.0)
	_check(never and not beast.has_method("is_fleeing") and beast.state == EnemyDrone.State.AGGRO and _flat(beast.global_position, p0) < beast.attack_range + 0.2,
		"the Brood and wildlife never flee (a Ravager at 5%% keeps fighting)")
	await _clear([beast])


# ------------------------------------------------------------------ death, respawn

func _death() -> void:
	print("[mob_ai] ---- death and respawn")
	_place_player(SPOT)
	var p0: Vector3 = _player.global_position
	for t in ["skitter", "cinder_scavenger", "ashback"]:
		var m := await _spawn(t, p0 + Vector3(0, 0, -7))
		m._enter_aggro(_player, false)
		await _wait(0.6)                       # running at the player
		m.max_health = 100.0
		m.health = 100.0
		var sk := m._skeleton
		m.take_damage(1000.0, false, _player)
		var corpse := _scene.get_node_or_null("Corpse_%s" % m.name) as Node3D
		if corpse == null or sk == null:
			_check(false, "%s left a corpse with a skeleton" % t)
			continue
		var c0 := corpse.global_position
		# sliding = the body travelling over the ground: the feet (or the root) stay put while it falls
		var feet: Array[int] = []
		for bn in ["LeftFoot", "RightFoot"]:
			if sk.find_bone(bn) >= 0:
				feet.append(sk.find_bone(bn))
		if feet.is_empty():
			feet.append(0)
		for f in 18:                           # (past the blend out of the run)
			await physics_frame
		var f0: Array[Vector3] = []
		for b in feet:
			f0.append(sk.global_transform * sk.get_bone_global_pose(b).origin)
		var slide := 0.0
		for f in 132:
			await physics_frame
			for k in feet.size():
				slide = maxf(slide, _flat(sk.global_transform * sk.get_bone_global_pose(feet[k]).origin, f0[k]))
		var anim := corpse.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		_check(corpse.global_position.distance_to(c0) < 0.01 and slide < 0.45 and anim.assigned_animation == "Death",
			"%s: dies where it stands, plays Death, the body doesn't slide (%s moved %.2f m)" % [t, "feet" if feet[0] != 0 else "root", slide])
		await _wait(4.0)
		_check(is_instance_valid(corpse) and corpse.is_inside_tree(), "%s: the corpse is still there to loot 5 s later%s" % [t, " (in the loot group)" if corpse.is_in_group(&"loot") else ""])
		if is_instance_valid(corpse):
			corpse.queue_free()
	var delays := {}
	for t in ["sentry_drone", "skitter", "cinder_scavenger", "ashback"]:
		var spp := EnemySpawnPoint.new()
		spp.enemy_type = t
		delays[t] = spp.respawn_delay()
		spp.free()
	var own := EnemySpawnPoint.new()
	own.enemy_type = "skitter"
	own.respawn_time = 5.0
	var own_d := own.respawn_delay()
	own.free()
	_check(delays.sentry_drone == 30.0 and delays.skitter == 40.0 and delays.cinder_scavenger == 90.0 and delays.ashback == 120.0 and own_d == 5.0,
		"respawn timers per type %s; a spawn point's own setting wins (%.0f s)" % [delays, own_d])
	var camp := EnemySpawnPoint.new()
	camp.name = "MobAiCamp"
	camp.enemy_type = "mite_cluster"
	camp.respawn_time = 2.0
	camp.position = p0 + Vector3(0, 2, -20)
	_enemies.add_child(camp)
	for i in 4:
		await physics_frame
	var first: EnemyDrone = camp.drones[0]
	first.take_damage(1e6, false, _player)
	await physics_frame
	var gone: bool = camp.alive_count() == 0
	await _wait(2.5)
	_check(gone and camp.alive_count() == 1, "a camp brings its dead back after its timer")
	camp.queue_free()
	for c in get_nodes_in_group(&"loot"):
		c.queue_free()


# ------------------------------------------------------------------ helpers

func _spawn(type: String, at: Vector3) -> EnemyDrone:
	var e := EnemySpawnPoint.create_enemy(type)
	e.name = "MobAi_%s_%d" % [type, randi() % 100000]
	e.level = int(EnemyTypes.get_enemy_data(type).get("level", 1))
	e.position = _ground(at)
	_enemies.add_child(e)
	await physics_frame
	e.max_health = 1e6
	e.health = e.max_health
	return e


## Stops it wandering off its spawn point (wander target = spawn, and any new pick lands on it too: reaching the
## target picks another one inside wander_radius).
func _pin(m: EnemyDrone) -> void:
	m._wander_target = m.spawn_position
	m._wander_timer = 1e6
	m.wander_radius = 0.01
	m.velocity = Vector3.ZERO


func _clear(mobs: Array) -> void:
	for m in mobs:
		if is_instance_valid(m):
			m.queue_free()
	for c in get_nodes_in_group(&"loot"):
		c.queue_free()
	_player.health = _player.max_health
	await physics_frame
	await physics_frame


func _wall(centre: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	_scene.add_child(body)
	body.global_position = _ground(centre) + Vector3.UP * size.y * 0.5
	return body


func _ground(at: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, at.y + 40, at.z), Vector3(at.x, at.y - 40, at.z), 1)
	var skip: Array[RID] = [_player.get_rid()]
	q.exclude = skip
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else at


func _place_player(p: Vector3) -> void:
	_player.global_position = _ground(p) + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO
	_player.health = _player.max_health


func _wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await physics_frame


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _check(cond: bool, what: String) -> void:
	print("[mob_ai]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
