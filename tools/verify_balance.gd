extends SceneTree
## Difficulty check (headless): godot --headless --path . -s res://tools/verify_balance.gd [-- --report]
## Simulates real fights in the outpost (the game's own AbilitySystem, EnemyDrone AI and damage) for each class at each
## of LEVELS with its starter weapon and the class kit trained up to that level (every rank: data/classes.json, from
## the trainer), against same-level Sentry Drones spawned around it, and checks the Classic-feel targets:
##   1 drone   rotation        comfortable: wins with >= COMFORT of its health left
##   2 drones  rotation        hurts: wins, but with HURT_LOW..HURT_HIGH left
##   3 drones  rotation        dangerous: dies on its basic rotation ...
##   3 drones  full            ... and survives once it uses its cooldowns / heals / AoE
##   5 drones  full            dies even using everything
##   1 Heavy Drone (elite)     a tough single fight: wins, but takes at least TOUGH of its max health in damage on
##                             the way (healed or not: a healer tops up but still works for it) and lasts >= 2x a drone
## A bot plays: keeps a target and auto-attack, its party buff and DoTs up, uses the class's rotation abilities when
## ready (cast-bar abilities only with nothing in melee, as a player would), and in "full" mode also its cooldowns
## (when the situation calls for them). Abilities its level hasn't reached are skipped.
## Plus 1 / 2 drones at EARLY_LEVEL (a new character: the per-level scaling keeps the same feel), and the pacing rules: Classic WoW's XP
## table, kill XP (45 + 5 x level, level gap, gray = 0, elites x2), quest XP (8-12 same-level kills, more for chain
## finales), slow out-of-combat regen with its food hook, the save migration, and camp pulls.
## Prints time-to-kill and remaining health for every fight; each fight is seeded, so runs repeat.

const SAVE := "user://test_runs/verify_balance/save.json"
const SPEED := 4.0
const LEVELS := [5, 10, 13]
const LEVEL := 5                     # (the camp-pull check's drones)
const EARLY_LEVEL := 1
## Classic WoW's XP to go from level N to N + 1 (N = 1 .. 59).
const XP_TABLE := [400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700,
	19400, 21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500, 58600, 62800,
	67100, 71600, 76100, 80800, 85700, 90700, 95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500,
	153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800]
const SPOT := Vector3(38, 0, 0)           # flat ground east of the gate, clear of its pillars, parked doors and the road beacons
const TIMEOUT := 150.0          # game seconds
const COMFORT := 0.5
const HURT_LOW := 0.08
const HURT_HIGH := 0.55
const TOUGH := 0.6
## Damage the player took this fight (health lost, before any healing).
var _taken := 0.0
## Abilities the bot uses, by class: rotation (always) and cooldowns ("full" mode only). Nine bar slots: the
## unlearned ones (above the level) are skipped, so the lists may run long.
const ROTATION := {"operator": ["Tactical Uplink", "Mark Target", "Rimeshot", "Hotshot", "Rail Shot", "Combat Knife"],
	"soldier": ["Battle Cry", "Plasma Bash", "Crush", "Lacerate"], "corpsman": ["Neural Boost", "Toxin Dart", "Pulse"]}
const COOLDOWNS := {"operator": ["Target Acquired", "Sidewinder", "Flashbang", "Holo-Decoy"], "soldier": ["Shockwave", "Second Wind", "Intimidating Roar"],
	"corpsman": ["Triage", "Regen Field", "Nano Beam", "Nanite Ward", "Neural Jolt"]}
## [label, enemy type, count, mode, target]
const SCENARIOS := [
	["1 drone", "sentry_drone", 1, "rotation", "comfortable"],
	["2 drones", "sentry_drone", 2, "rotation", "hurts"],
	["3 drones", "sentry_drone", 3, "rotation", "dies"],
	["3 drones + cooldowns", "sentry_drone", 3, "full", "survives"],
	["5 drones + cooldowns", "sentry_drone", 5, "full", "dies"],
	["Heavy Drone (elite)", "heavy_drone", 1, "full", "tough"],
]

var _ok := true
var _scene: Node3D
var _player
var _ab: AbilitySystem
var _ql: QuestLog
var _results: Array = []
## Each class's time to kill one drone (the Heavy Drone must last at least twice as long).
var _single_ttk := {}


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_balance"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	Guard3D.stand_down = true             # (the east gate's guards would join the fights at SPOT: the numbers are the class's alone)
	_ql = QuestLog.instance()
	for i in 30:
		await physics_frame
	_ql.reset()
	_player = _scene.get_node("TestPlayer3D")
	_ab = _player.abilities
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	for camp in get_nodes_in_group(&"enemy_camp"):      # an empty arena: only the drones each fight spawns
		camp.queue_free()
	for e in get_nodes_in_group(&"enemies"):
		e.queue_free()
	await physics_frame
	_pacing()
	await _regen_and_camps()
	Engine.time_scale = SPEED
	var n := 0
	var only: String = ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	for lvl: int in LEVELS:
		for cls in ["operator", "soldier", "corpsman"]:
			print("[balance] ---- %s, level %d (starter weapon, kit trained), vs level-%d enemies" % [cls.capitalize(), lvl, lvl])
			_single_ttk.erase(cls)
			for sc in SCENARIOS:
				n += 1
				if only != "" and not only.split(",").has(cls):
					continue
				var r := await _fight(cls, sc[1], sc[2], sc[3], 7000 + n, lvl)
				_judge(cls, sc, r)
	for cls in ["operator", "soldier", "corpsman"]:
		print("[balance] ---- %s at level %d (a new character keeps the feel)" % [cls.capitalize(), EARLY_LEVEL])
		for sc in SCENARIOS.slice(0, 2):
			n += 1
			if only != "" and not only.split(",").has(cls):
				continue
			_judge(cls, sc, await _fight(cls, sc[1], sc[2], sc[3], 7000 + n, EARLY_LEVEL))
	Engine.time_scale = 1.0
	_ql.reset()
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("[balance] all ok: ", _ok)
	quit()


## One fight: the player (class `cls`, LEVEL, full health / resource, starter weapon) at SPOT vs `count` level-LEVEL
## `type` enemies around it. {"won", "time", "hp", "killed"}.
func _fight(cls: String, type: String, count: int, mode: String, rng_seed: int, level: int) -> Dictionary:
	seed(rng_seed)
	# after a lost fight let the player's own respawn happen (its timer would otherwise move the player to the gate
	# in the middle of the next fight)
	for i in 600:
		if not _player.is_dead():
			break
		await physics_frame
	_ql.reset()
	_player.set_class(cls)
	_ql.grant(PlayerStats.xp_for_level(level), 0)
	await physics_frame
	_ql.train_class_kit(cls, level)
	await physics_frame
	_ab.load_class(_player.stats)
	var names: Array = ROTATION[cls] + (COOLDOWNS[cls] if mode == "full" else [])
	for i in AbilitySystem.SLOT_COUNT:
		_ab.slots[i] = null
	var placed := 0
	var cds := 0
	for nm: String in names:
		var a := _ab.find_ability(nm)
		if a and a.is_unlocked(level) and placed < AbilitySystem.SLOT_COUNT:
			_ab.slots[placed] = a
			placed += 1
			cds += int(COOLDOWNS[cls].has(nm))
	_teleport(SPOT)
	_player.health = _player.max_health
	_player.resource.set_current(0.0 if _player.resource.refill_type() == "build" else _player.resource.maximum)
	await physics_frame
	_taken = 0.0
	var last_hp: float = _player.health
	var drones: Array = []                 # (untyped: a killed drone is freed, and a typed lambda parameter rejects it)
	for i in count:
		var ang := TAU * i / count
		drones.append(_spawn(type, SPOT + Vector3(cos(ang), 0, sin(ang)) * 4.0, level))
	await physics_frame
	var t := 0.0
	var won := false
	while t < TIMEOUT:
		await physics_frame
		t += SPEED / Engine.physics_ticks_per_second            # game seconds per physics frame
		var alive := drones.filter(func(d: Variant) -> bool: return is_instance_valid(d) and not d.is_dead())
		if alive.is_empty():
			won = true
			break
		_taken += maxf(last_hp - _player.health, 0.0)
		last_hp = _player.health
		if _player.is_dead():
			break
		_bot(cls, mode, alive)
	if OS.get_cmdline_user_args().has("--debug"):
		for d in drones:
			print("   drone valid=%s %s" % [is_instance_valid(d), ("state=%s hp=%.0f/%.0f lvl=%d dead=%s" % [d.state, d.health, d.max_health, d.level, d.is_dead()]) if is_instance_valid(d) else ""])
	var hp: float = 0.0 if _player.is_dead() else _player.health / _player.max_health
	var killed := drones.filter(func(d: Variant) -> bool: return not is_instance_valid(d) or d.is_dead()).size()
	_ab.stop_auto_attack()
	Targeting.instance().clear_target()
	for d in drones:
		if is_instance_valid(d):
			d.queue_free()
	for c in _scene.get_children():
		if c is LootCorpse:
			c.queue_free()
	await physics_frame
	return {"won": won, "time": t, "hp": hp, "killed": killed, "taken": _taken / _player.max_health, "cooldowns": cds}


## The bot's decisions for one frame.
func _bot(cls: String, mode: String, alive: Array) -> void:
	var tgt := Targeting.instance()
	var cur: Variant = tgt.current_target
	if cur == null or not is_instance_valid(cur) or not alive.has(cur):
		var best: EnemyDrone = null
		for d: EnemyDrone in alive:
			if best == null or _player.global_position.distance_to(d.global_position) < _player.global_position.distance_to(best.global_position):
				best = d
		tgt.select_target(best)
	_ab.start_auto_attack()
	if _ab.is_casting() or _ab.gcd_remaining > 0.0:
		return
	var hp: float = _player.health / _player.max_health
	var in_melee := alive.any(func(d: EnemyDrone) -> bool: return _player.global_position.distance_to(d.global_position) < 5.0)
	var attackers := alive.filter(func(d: EnemyDrone) -> bool: return d.state == EnemyDrone.State.AGGRO).size()
	# a cast bar under melee blows usually gets interrupted: only tried when the bar has no instant attack at all (a
	# level-1 Operator with nothing but Rail Shot tries it anyway)
	var instant_ready := false
	for k in AbilitySystem.SLOT_COUNT:
		var b: Ability = _ab.slots[k]
		instant_ready = instant_ready or (b != null and b.cast_time <= 0.0 and b.type in ["damage", "damage_over_time", "aoe_damage"])
	for i in AbilitySystem.SLOT_COUNT:
		var a: Ability = _ab.slots[i]
		if a == null or _ab.cooldown_left(a) > 0.0 or (a.cost > 0.0 and not _player.resource.has(a.cost)):
			continue
		if a.cast_time > 0.0 and in_melee and a.ability_name != "Nano Beam" and instant_ready:
			continue
		var cur_t: Node = tgt.current_target
		match a.ability_name:
			"Holo-Decoy":
				if attackers < 3:
					continue                          # split a big pull: the others wait while you kill one
			"Shockwave", "Intimidating Roar":
				if alive.size() < 2:
					continue
			"Battle Cry", "Neural Boost", "Tactical Uplink":
				if _ab.buffs.any(func(b: Dictionary) -> bool: return b.ability.ability_name == a.ability_name):
					continue                          # a party buff stays up
			"Lacerate", "Toxin Dart", "Hotshot":
				if cur_t and _ab.get_dots_on_target(cur_t).any(func(dd: Dictionary) -> bool: return dd.ability.ability_name == a.ability_name):
					continue                          # one at a time
			"Mark Target":
				if cur_t == null or (cur_t.has_method("debuff_value") and cur_t.debuff_value("vulnerability") > 0.0):
					continue
			"Combat Knife":
				if not in_melee:
					continue
			"Second Wind":
				if hp > 0.5:
					continue
			"Nanite Ward":
				if hp > 0.8 or _player.shield.is_active():
					continue
			"Neural Jolt", "Flashbang":
				if attackers < 2:
					continue                          # take one out of a pull for a moment
			"Sidewinder":
				if attackers < 2 or not in_melee:
					continue                          # out of the scrum, to shoot
			"Triage":
				if hp > 0.7:
					continue
			"Regen Field":
				if hp > 0.85 or not _ab.get_hots_on_target(_player).is_empty():
					continue
			"Nano Beam":
				if hp > 0.5:
					continue
		if _ab.try_use_ability(i):
			return


func _check(cond: bool, what: String) -> void:
	print("[balance]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


## XP table, kill XP, quest XP, save migration (no fights).
func _pacing() -> void:
	print("[balance] ---- pacing: XP table, kill XP, quest XP, save migration")
	var table: Array = PlayerStats.class_table().xp_table
	var same := table.size() == 39
	for i in range(mini(table.size(), 39)):
		same = same and is_equal_approx(float(table[i]), float(XP_TABLE[i])) and is_equal_approx(PlayerStats.xp_to_next(i + 1), float(XP_TABLE[i]))
	var to40 := 0.0
	for i in 39:
		to40 += XP_TABLE[i]
	_check(same and PlayerStats.max_level() == 40 and PlayerStats.level_for_xp(399.0) == 1 and PlayerStats.level_for_xp(400.0) == 2
			and PlayerStats.level_for_xp(1300.0) == 3 and is_equal_approx(PlayerStats.xp_for_level(40), to40) and PlayerStats.level_for_xp(to40 * 3.0) == 40,
		"XP table: Classic WoW's first 39 steps (400, 900, 1400 ... %.0f), %.0f XP from 1 to 40, capped there" % [XP_TABLE[38], to40])
	var k := KillXP.for_kill
	var same_level_ok := true
	for l in [1, 5, 10, 30, 60]:
		same_level_ok = same_level_ok and is_equal_approx(k.call(l, l, false), 45.0 + 5.0 * l)
	_check(same_level_ok and k.call(10, 12, false) > k.call(10, 10, false) and is_equal_approx(k.call(10, 12, false), roundf(95.0 * 1.1))
			and k.call(10, 8, false) < k.call(10, 10, false) and is_equal_approx(k.call(10, 8, false), roundf(95.0 * (1.0 - 2.0 / 7.0)))
			and k.call(10, 3, false) == 0.0 and KillXP.is_gray(3, 10) and not KillXP.is_gray(4, 10)
			and DifficultyColors.get_color(3, 10) == DifficultyColors.COLOR_TRIVIAL and DifficultyColors.get_color(4, 10) != DifficultyColors.COLOR_TRIVIAL
			and is_equal_approx(k.call(5, 5, true), 2.0 * 70.0),
		"kill XP: same level 45 + 5 x level (L1 %.0f, L10 %.0f, L60 %.0f); L10 vs L12 %.0f, vs L8 %.0f, vs L3 gray %.0f; an elite x2 (%.0f at L5)" % [
			k.call(1, 1, false), k.call(10, 10, false), k.call(60, 60, false), k.call(10, 12, false), k.call(10, 8, false), k.call(10, 3, false), k.call(5, 5, true)])
	var quests: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/quests.json")) as Dictionary).quests
	var is_prereq := {}
	for q: Dictionary in quests:
		if String(q.get("prerequisite", "")) != "":
			is_prereq[q.prerequisite] = true
	# the finale: the last main-chain quest -- or, when the chain ends in a talk-only epilogue (A Hero's Welcome, the
	# Outpost-42 ceremony after Up the Well), the quest before it; the epilogue is an ordinary chained quest
	var finale_ids := {}
	for q: Dictionary in quests:
		if String(q.get("prerequisite", "")) != "" and not is_prereq.has(q.id) and String(q.get("quest_type", "")) == "main":
			var epilogue := String(q.get("objective", {}).get("type", "")) == "talk"
			finale_ids[String(q.prerequisite) if epilogue else String(q.id)] = true
	var bad := PackedStringArray()
	var finales := PackedStringArray()
	for q: Dictionary in quests:
		var kills := int(q.get("xp_kills", -1))
		var lvl := int(q.get("level", 0))
		var xp := float(q.rewards.get("xp", 0.0))
		var chained := String(q.get("prerequisite", "")) != ""
		var finale: bool = finale_ids.has(String(q.id))
		if finale:
			finales.append(q.id)
		var expect := roundf(kills * KillXP.same_level(lvl) / 5.0) * 5.0
		var range_ok: bool = (kills > 12) if finale else ((kills >= 8 and kills <= (18 if chained else 12)) 			or (q.get("repeatable", false) and kills <= 6))
		if lvl < 1 or not is_equal_approx(xp, expect) or not range_ok:
			bad.append("%s (L%d, %d kills, %.0f XP)" % [q.id, lvl, kills, xp])
	_check(bad.is_empty() and not finales.is_empty(), "quest XP: every quest worth 8-12 same-level kills (up to 18 in a chain; repeatables / daily bounties 6 or fewer), the main story's finale more (%s)%s" % [
		", ".join(finales), (" BAD: %s" % ", ".join(bad)) if not bad.is_empty() else ""])
	var old7 := 0.0
	for l in range(1, 7):
		old7 += PlayerStats.legacy_xp_to_next(l)
	var half7 := old7 + PlayerStats.legacy_xp_to_next(7) * 0.5
	var migrated := QuestLog.migrate_xp(half7)
	var q := QuestLog.new()
	q.apply_save_dict({"version": 3, "xp": half7})
	var q4 := QuestLog.new()
	q4.apply_save_dict({"version": 4, "xp": 1234.0})
	var q60 := QuestLog.new()          # a version-4 character past level 40 (the old cap was 60) lands on 40
	q60.apply_save_dict({"version": 4, "xp": PlayerStats.xp_for_level(40) + 500000.0})
	_check(PlayerStats.level_for_xp(migrated) == 7 and is_equal_approx(migrated - PlayerStats.xp_for_level(7), floorf(XP_TABLE[6] * 0.5))
			and is_equal_approx(q.xp, migrated) and is_equal_approx(q4.xp, 1234.0) and _ql.to_save_dict().version == QuestLog.SAVE_VERSION
			and is_equal_approx(q60.xp, PlayerStats.xp_for_level(40)) and PlayerStats.level_for_xp(q60.xp) == 40,
		"save migration: a level-7 character halfway to 8 (%.0f old XP) stays level 7, halfway: %.0f XP in the new table; a level-40+ save lands on 40; others untouched" % [half7, migrated])
	q.free()
	q4.free()


## Out-of-combat regen (slow, with the food hook) and camp pulls, in the scene.
func _regen_and_camps() -> void:
	print("[balance] ---- regen and camp pulls")
	_teleport(SPOT)
	_player.health = _player.max_health * 0.5
	_player._since_combat = 99.0
	var h0: float = _player.health
	await create_timer(2.0).timeout
	var per_s: float = (_player.health - h0) / 2.0 / _player.max_health
	_player.set_rest_bonus(4.0, 30.0)
	h0 = _player.health
	await create_timer(2.0).timeout
	var fed: float = (_player.health - h0) / 2.0 / _player.max_health
	_player.take_damage(1.0, "Test")
	var bonus_gone: bool = is_equal_approx(_player.health_regen_rate(), 0.006)
	_check(absf(per_s - 0.006) < 0.0015 and absf(fed - 0.024) < 0.004 and bonus_gone,
		"out-of-combat regen %.2f%% of max health / s (full in ~%.0f s, was 3%%), food hook x4 -> %.2f%% / s, ended by combat" % [
			per_s * 100.0, 1.0 / maxf(per_s, 0.0001), fed * 100.0])
	# a camp: three mates spread wider than the social radius, and an outsider
	var camp := EnemySpawnPoint.new()
	camp.name = "TestCamp"
	camp.enemy_type = "sentry_drone"
	camp.count = 3
	camp.respawn_time = 999.0
	camp.position = SPOT + Vector3(0, 0, -15)          # (within leash range of the player)
	_scene.get_node("Enemies").add_child(camp)
	for i in 4:
		await physics_frame
	var mates: Array = camp.drones
	var social := float(EnemyTypes.get_value("social_aggro_radius", 8.3))
	for i in mates.size():
		(mates[i] as EnemyDrone).global_position = camp.global_position + Vector3((i - 1) * (social + 2.0), 2.0, 0)
		(mates[i] as EnemyDrone).spawn_position = (mates[i] as EnemyDrone).global_position
	var outsider := _spawn("sentry_drone", camp.global_position + Vector3(0, 0, -(social + 4.0)), 1)     # ~16 m from the pulled one, out of the player's aggro range
	await physics_frame
	(mates[0] as EnemyDrone).take_damage(1.0, false, _player)
	await physics_frame
	var states := mates.map(func(d: EnemyDrone) -> String: return EnemyDrone.State.keys()[d.state])
	_check(mates.all(func(d: EnemyDrone) -> bool: return d.state == EnemyDrone.State.AGGRO) and outsider.state == EnemyDrone.State.IDLE,
		"pulling one camp member pulls its camp mates %.0f m away (beyond the %.1f m social radius): %s; a non-camp drone as close stays idle" % [
			(social + 2.0) * 2.0, social, states])
	camp.queue_free()
	for d in mates + [outsider]:
		if is_instance_valid(d):
			d.queue_free()
	if _player.is_dead():
		_player.respawn()
	await physics_frame


func _judge(cls: String, sc: Array, r: Dictionary) -> void:
	var target: String = sc[4]
	var good := false
	if target == "survives" and int(r.get("cooldowns", 1)) == 0:
		# no cooldown learned yet (the Soldier's Shockwave and the Operator's Target Acquired come at 6): the fight is the
		# rotation fight again, which a class should lose -- nothing to check
		print("[balance]   n/a  %s: %-22s %-11s no cooldowns at this level yet (%s, %.0f%% left)" % [cls, sc[0], target, "WON " if r.won else "DIED", r.hp * 100.0])
		_results.append([cls, sc[0], r])
		return
	match target:
		"comfortable":
			good = r.won and r.hp >= COMFORT
		"hurts":
			good = r.won and r.hp >= HURT_LOW and r.hp <= HURT_HIGH
		"dies":
			good = not r.won
		"survives":
			good = r.won
		"tough":
			good = r.won and r.taken >= TOUGH and r.time >= 2.0 * _single_ttk.get(cls, 0.0)
	if sc[2] == 1 and sc[1] == "sentry_drone":
		_single_ttk[cls] = r.time
	var line := "%-22s %-11s %s  %5.1f s, %3.0f%% health left, %3.0f%% taken, %d killed" % [sc[0], target,
		("WON " if r.won else "DIED"), r.time, r.hp * 100.0, r.taken * 100.0, r.killed]
	print("[balance]   %s %s: %s" % ["ok  " if good else "FAIL", cls, line])
	_ok = _ok and good
	_results.append([cls, sc[0], r])


func _spawn(type: String, at: Vector3, level := LEVEL) -> EnemyDrone:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30, at + Vector3.DOWN * 30, 1))
	var d := EnemyDrone.new()
	d.name = "BalanceDrone"
	d.enemy_type = type
	d.level = level
	d.position = (hit.position if not hit.is_empty() else at)
	_scene.get_node("Enemies").add_child(d)
	return d


func _teleport(p: Vector3) -> void:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30, p + Vector3.DOWN * 30, 1, [_player.get_rid()]))
	_player.global_position = (hit.position if not hit.is_empty() else p) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
