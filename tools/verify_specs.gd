extends SceneTree
## Spec balance (headless): godot --headless --path . -s res://tools/verify_specs.gd [-- --report] [--only <spec>]
## [--no-talents] [--no-spec-abilities] (tuning: one spec; its build without talents beyond the first point, or without
## its trainer abilities)
## verify_balance's fights (the game's own AbilitySystem, EnemyDrone AI and damage, seeded) for every spec at LEVEL:
## the class's starter weapon, LEVEL - 9 talent points spent in the spec as a player chasing its capstone would
## (Talents: deepest node open, ability nodes first), the spec's trainer abilities and the class kit trained up to LEVEL
## (every rank), against level-LEVEL Sentry Drones.
## A bot per spec plays its rotation (SPECS: its single-target abilities, a healer's HoT) and, in "full" mode, its
## cooldowns -- area damage, hard control, defensive cooldowns and heals, as verify_balance counts Shockwave. Targets:
##   every spec       verify_balance's Classic-feel fights (SCENARIOS): 1 drone comfortable, 2 drones hurts, 3 drones on
##                    the rotation dies, 3 drones + cooldowns survives, 5 drones + cooldowns dies, the Heavy Drone (elite)
##                    tough -- except the tank:
##   Vanguard         TANK_TARGETS: 2 drones wins with half its health or more, 3 drones on the rotation it holds (wins),
##                    5 drones + cooldowns kills it or leaves it at a quarter of its health at most, the Heavy Drone is
##                    a long fight (>= 2x a drone) that takes TANK_TOUGH of its health
##   damage specs     (Starblade, Marksman, Suppressor, Plaguebringer) kill one drone faster than their class does
##                    without talents (the same fight, no points, no spec abilities)
##   Vanguard         the sturdiest: against SIEGE drones that can't be killed it lasts the longest of any spec, every
##                    spec using its rotation and defensive cooldowns but no heal spells (sturdiness is mitigation and
##                    health; healing is the Biosmith's job: it keeps the 3-drone and Heavy Drone fights above)
##   Biosmith         3 drones + cooldowns: wins (its heals carry it)
## Prints time to kill, health left and damage taken for every fight.

const SPEED := 4.0
const LEVEL := 20
const SPOT := Vector3(38, 0, 0)
const TIMEOUT := 180.0
## Fights averaged for the "kills a drone faster" comparison.
const TTK_FIGHTS := 4
const COMFORT := 0.5
## The sturdiness test: this many drones that can't be killed, for up to SIEGE_TIME game seconds.
const SIEGE := 5
const SIEGE_TIME := 120.0
const TestEnv := preload("res://tools/test_env.gd")
## spec -> [rotation, cooldowns]: ability names in priority order (the bot skips one that doesn't fit the moment)
const SPECS := {
	"vanguard": [["Taunt", "Plasma Bash", "Crush", "Magnetic Grasp"], ["Shield Wall", "Shockwave", "Bulwark"]],
	"starblade": [["Execute", "Blade Rush", "Plasma Bash", "Crush"], ["Whirlblade", "Bladestorm", "Shockwave"]],
	"marksman": [["Killshot", "Aimed Shot", "Piercing Shot", "Rail Shot", "Hotshot"], ["Frag Grenade", "Target Acquired", "Holo-Decoy"]],
	"suppressor": [["Cryo Round", "Rimeshot", "Hotshot", "Rail Shot"], ["Flash Freeze", "Web Mine", "EMP Burst", "Target Acquired", "Holo-Decoy"]],
	"biosmith": [["Lifebloom", "Pulse"], ["Mending Pulse", "Suture", "Triage Protocol", "Triage", "Nano Beam"]],
	"plaguebringer": [["Blight", "Wasting", "Parasite", "Pulse"], ["Outbreak", "Triage", "Regen Field"]],
}
## The unspecced class's rotation (verify_balance's)
const BASE := {"operator": ["Rimeshot", "Hotshot", "Rail Shot"], "soldier": ["Plasma Bash", "Crush"], "corpsman": ["Pulse"]}
const DAMAGE_SPECS := ["starblade", "marksman", "suppressor", "plaguebringer"]
## verify_balance's Classic-feel fights: [label, enemy type, count, mode, target]
const SCENARIOS := [
	["1 drone", "sentry_drone", 1, "rotation", "comfortable"],
	["2 drones", "sentry_drone", 2, "rotation", "hurts"],
	["3 drones", "sentry_drone", 3, "rotation", "dies"],
	["3 drones + cds", "sentry_drone", 3, "full", "survives"],
	["5 drones + cds", "sentry_drone", 5, "full", "dies"],
	["Heavy Drone", "heavy_drone", 1, "full", "tough"],
]
const HURT_LOW := 0.08
const HURT_HIGH := 0.55
const TOUGH := 0.6
## Vanguard's own targets (scenario label -> target): a tank holds what kills the others.
const TANK_TARGETS := {"2 drones": "sturdy", "3 drones": "survives", "5 drones + cds": "narrow"}
## Heal spells (left out of the sturdiness siege: it measures mitigation and health, not healing)
const HEAL_TYPES := ["heal", "heal_over_time", "absorb_shield", "chain_heal"]
const TANK_TOUGH := 0.35

var _ok := true
var _scene: Node3D
var _player
var _ab: AbilitySystem
var _ql: QuestLog
var _taken := 0.0
var _results := {}
## ability name -> uses this fight (--report)
var _uses := {}
var _siege := false


func _initialize() -> void:
	if not TestEnv.start(self, "verify_specs"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	Guard3D.stand_down = true
	_ql = QuestLog.instance()
	for i in 30:
		await physics_frame
	_ql.reset()
	_player = _scene.get_node("TestPlayer3D")
	_ab = _player.abilities
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	for camp in get_nodes_in_group(&"enemy_camp"):
		camp.queue_free()
	for e in get_nodes_in_group(&"enemies"):
		e.queue_free()
	await physics_frame
	Engine.time_scale = SPEED
	var n := 0
	var base_ttk := {}
	var report := OS.get_cmdline_user_args().has("--report")
	for cls in ["soldier", "operator", "corpsman"]:
		print("[specs] ---- %s, level %d, no talents (reference)" % [cls.capitalize(), LEVEL])
		for sc in (SCENARIOS if report else SCENARIOS.slice(0, 1)):
			n += 1
			var r := await _fight(cls, "", sc[2], sc[3], _seed(cls, sc[0]), false, sc[1])
			_line(cls, sc[0], r, true)
		base_ttk[cls] = await _mean_ttk(cls, "")
	var only := _arg("--only")
	for spec in SPECS:
		if only != "" and not only.split(",").has(spec):
			continue
		var cls := String(Talents.tree(spec)["class"])
		print("[specs] ---- %s (%s), level %d, %d points" % [Talents.tree(spec).display_name, cls, LEVEL, Talents.points_for_level(LEVEL)])
		var res := {}
		for sc in SCENARIOS:
			n += 1
			var r := await _fight(cls, spec, sc[2], sc[3], _seed(spec, sc[0]), false, sc[1])
			res[sc[0]] = r
			var target: String = TANK_TARGETS.get(sc[0], sc[4]) if spec == "vanguard" else sc[4]
			_line(spec, sc[0], r, _judge(target, r, res, spec == "vanguard"))
		if DAMAGE_SPECS.has(spec):
			var ttk := await _mean_ttk(cls, spec)
			_check(ttk < float(base_ttk[cls]), "%s kills a drone faster than an untalented %s (%.1f s vs %.1f s, the mean of %d fights each)" % [spec, cls, ttk, base_ttk[cls], TTK_FIGHTS])
		n += 1
		res["siege"] = await _fight(cls, spec, SIEGE, "full", _seed(spec, "siege"), true)
		_line(spec, "siege", res.siege, true)
		_results[spec] = res
	var times := PackedStringArray()
	var longest := true
	if only != "":
		Engine.time_scale = 1.0
		print("[specs] all ok: ", _ok)
		quit()
		return
	for spec in _results:
		var r: Dictionary = _results[spec].siege
		times.append("%s %s" % [spec, "%.0f s" % r.time if not r.survived else "> %.0f s" % SIEGE_TIME])
		if spec != "vanguard":
			longest = longest and (r.time < _results.vanguard.siege.time or _results.vanguard.siege.survived and not r.survived)
	_check(longest, "Vanguard is the sturdiest: it lasts the longest against %d drones that can't die, no heal spells (%s)" % [SIEGE, ", ".join(times)])
	Engine.time_scale = 1.0
	_ql.reset()
	print("[specs] all ok: ", _ok)
	quit()


## Time to kill one drone on the rotation, the mean of TTK_FIGHTS seeded fights (one fight's crits and swing timing
## swing it by a few seconds); a lost fight counts as TIMEOUT.
func _mean_ttk(cls: String, spec: String) -> float:
	var total := 0.0
	for i in TTK_FIGHTS:
		var r := await _fight(cls, spec, 1, "rotation", _seed(spec if spec != "" else cls, "ttk %d" % i), false, "sentry_drone")
		total += r.time if r.won else TIMEOUT
	return total / TTK_FIGHTS


## One fight: `cls` at LEVEL with `spec`'s build ("" = no talents) vs `count` drones. {won, time, hp, taken, killed}
func _fight(cls: String, spec: String, count: int, mode: String, rng_seed: int, siege := false, type := "sentry_drone") -> Dictionary:
	seed(rng_seed)
	if _player.is_dead():                    # (since the MMO systems there's no automatic respawn: GhostRun)
		_player.respawn()
		await physics_frame
	_ql.reset()
	_player.set_class(cls)
	_ql.grant(PlayerStats.xp_for_level(LEVEL), 0)
	_ql.train_class_kit(cls, LEVEL)               # (the class kit and its ranks up to LEVEL, from the trainer)
	var t := _ql.talents_for(cls)
	t.reset()
	var args := OS.get_cmdline_user_args()
	if spec != "":
		if not args.has("--no-talents"):
			_fill(t, spec, Talents.points_for_level(LEVEL))
		else:
			_fill(t, spec, 1)
		for a: Ability in _player.stats.spec_abilities():
			if a.source == "trainer" and a.spec_id == spec and a.unlock_level <= LEVEL and not args.has("--no-spec-abilities"):
				_ql.trained[cls] = Array(_ql.trained.get(cls, [])) + [a.ability_name]
	_ql.talents_changed.emit()
	_ql.stats_changed.emit()
	await physics_frame
	_ab.load_class(_player.stats)
	var names: Array = (SPECS[spec][0] + (SPECS[spec][1] if mode == "full" else [])) if spec != "" else BASE[cls]
	for i in AbilitySystem.SLOT_COUNT:
		_ab.slots[i] = null
	var k := 0
	for nm in names:
		var a := _ab.find_ability(nm)
		if a and k < AbilitySystem.SLOT_COUNT:
			_ab.slots[k] = a
			k += 1
	_teleport(SPOT)
	_player.health = _player.max_health
	_player.resource.set_current(0.0 if _player.resource.refill_type() == "build" else _player.resource.maximum)
	await physics_frame
	_taken = 0.0
	_uses.clear()
	_siege = siege
	var last_hp: float = _player.health
	if OS.get_cmdline_user_args().has("--report"):
		print("   %s/%s: max health %.0f, damage reduction %.0f%%, crit %.0f%%, points %d, known %s" % [cls, spec, _player.max_health,
			_ab.damage_reduction() * 100.0, _ab.crit_chance() * 100.0, t.spent(), _ab.known.map(func(a: Ability) -> String: return a.ability_name)])
	var drones: Array = []
	for i in count:
		var ang := TAU * i / count
		drones.append(_spawn(SPOT + Vector3(cos(ang), 0, sin(ang)) * 4.0, type))
	await physics_frame
	if siege:
		for d in drones:
			d.max_health = 1e7
			d.health = 1e7
	var time := 0.0
	var won := false
	while time < (SIEGE_TIME if siege else TIMEOUT):
		await physics_frame
		time += SPEED / Engine.physics_ticks_per_second
		var alive := drones.filter(func(d: Variant) -> bool: return is_instance_valid(d) and not d.is_dead())
		if alive.is_empty():
			won = true
			break
		_taken += maxf(last_hp - _player.health, 0.0)
		if OS.get_cmdline_user_args().has("--heals") and fmod(time, 5.0) < SPEED / Engine.physics_ticks_per_second:
			print("   t=%.0f hp=%.0f states %s dist %s" % [time, _player.health, alive.map(func(d: EnemyDrone) -> String: return EnemyDrone.State.keys()[d.state]),
				alive.map(func(d: EnemyDrone) -> String: return "%.0f" % _player.global_position.distance_to(d.global_position))])
		if OS.get_cmdline_user_args().has("--heals") and _player.health > last_hp + 3.0:
			print("   +%.0f at %.1f s (hots %d, shield %s, max %.0f)" % [_player.health - last_hp, time, _ab.get_hots_on_target(_player).size(),
				_player.shield.is_active(), _player.max_health])
		last_hp = _player.health
		if _player.is_dead():
			break
		_bot(alive)
	var hp: float = 0.0 if _player.is_dead() else _player.health / _player.max_health
	if OS.get_cmdline_user_args().has("--report"):
		print("   uses: %s" % [_uses])
	var killed := drones.filter(func(d: Variant) -> bool: return not is_instance_valid(d) or d.is_dead()).size()
	_ab.stop_auto_attack()
	_ab.interrupt_cast()
	Targeting.instance().clear_target()
	for d in drones:
		if is_instance_valid(d):
			d.queue_free()
	_ab._dots.clear()
	_ab._hots.clear()
	_ab._clear_traps()
	for c in _scene.get_children():
		if c is LootCorpse:
			c.queue_free()
	await physics_frame
	return {"won": won, "time": time, "hp": hp, "killed": killed, "taken": _taken / _player.max_health, "survived": hp > 0.0}


func _bot(alive: Array) -> void:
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
	var target: EnemyDrone = tgt.current_target
	var hp: float = _player.health / _player.max_health
	var in_melee := alive.any(func(d: EnemyDrone) -> bool: return _player.global_position.distance_to(d.global_position) < 5.0)
	var near := alive.filter(func(d: EnemyDrone) -> bool: return _player.global_position.distance_to(d.global_position) < 6.0).size()
	var attackers := alive.filter(func(d: EnemyDrone) -> bool: return d.state == EnemyDrone.State.AGGRO).size()
	var shielded: bool = _player.shield != null and _player.shield.is_active()
	for i in AbilitySystem.SLOT_COUNT:
		var a: Ability = _ab.slots[i]
		if a == null or _ab.cooldown_left(a) > 0.0 or (_siege and HEAL_TYPES.has(a.type)):
			continue
		var e := _ab.effective(a)
		if e.cost > 0.0 and not _player.resource.has(e.cost):
			continue
		if e.cast_time > 0.0 and in_melee and not a.ability_name in ["Nano Beam", "Bladestorm"]:
			continue
		var dots: int = _ab.get_dots_on_target(target).size() if target else 0
		match a.ability_name:
			"Taunt":
				if not target or target.threat_table.size() <= 1:
					continue                          # (solo: nothing else holds its attention)
			"Holo-Decoy":
				if attackers < 3:
					continue
			"Shockwave", "Whirlblade", "Bladestorm":
				if near < 2:
					continue
			"Frag Grenade", "EMP Burst":
				if alive.size() < 2:
					continue
			"Execute", "Killshot":
				if target == null or target.get_health_fraction() > 0.3:
					continue
			"Shield Wall", "Bulwark":
				if hp > 0.6:
					continue
			"Mending Pulse":
				if shielded:
					continue
			"Lifebloom", "Regen Field":
				if hp > 0.9 or not _ab.get_hots_on_target(_player).is_empty():
					continue
			"Suture", "Triage":
				if hp > 0.7:
					continue
			"Triage Protocol", "Nano Beam":
				if hp > 0.45:
					continue
			"Blight", "Wasting", "Parasite":
				if target and _ab.get_dots_on_target(target).any(func(d: Dictionary) -> bool: return d.ability.ability_name == a.ability_name and d.remaining > 2.0 and int(d.get("stacks", 1)) >= (d.ability as Ability).max_stacks):
					continue
			"Outbreak":
				if dots < 3:
					continue
			"Cryo Round", "Rimeshot":
				if target and float(target.control_state().slow) > 1.0:
					continue
			"Flash Freeze", "Web Mine":
				if target and target.is_hard_controlled():
					continue
		if _ab.try_use_ability(i):
			_uses[a.ability_name] = int(_uses.get(a.ability_name, 0)) + 1
			return


## A fight's RNG seed, from who fights what (so a single spec's run repeats the full run's fights).
func _seed(who: String, what: String) -> int:
	return absi(hash(who + "/" + what)) % 100000


## `--name value` from the command line's user args ("" if absent).
func _arg(name: String) -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(name)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else ""


func _fill(t: Talents, spec: String, points: int) -> void:
	for i in points:
		var best: Dictionary = {}
		var best_score := -1
		for n: Dictionary in Talents.tree(spec).nodes:
			if not t.can_add(spec, String(n.id), LEVEL):
				continue
			var score := int(n.tier) * 10 + (5 if n.has("ability") else 0)
			if score > best_score:
				best = n
				best_score = score
		if best.is_empty():
			return
		t.add(spec, String(best.id), LEVEL)


## verify_balance's judgement of one fight (`res`: this spec's fights so far, for the Heavy Drone's time).
func _judge(target: String, r: Dictionary, res: Dictionary, tank := false) -> bool:
	match target:
		"sturdy":
			return r.won and r.hp >= 0.5
		"narrow":
			return not r.won or r.hp <= 0.25
		"comfortable":
			return r.won and r.hp >= COMFORT
		"hurts":
			return r.won and r.hp >= HURT_LOW and r.hp <= HURT_HIGH
		"dies":
			return not r.won
		"survives":
			return r.won
		"tough":
			return r.won and r.taken >= (TANK_TOUGH if tank else TOUGH) and r.time >= 2.0 * float(res[SCENARIOS[0][0]].time)
	return true


func _line(who: String, what: String, r: Dictionary, good: bool) -> void:
	print("[specs]   %s %-14s %-9s %s  %5.1f s, %3.0f%% health left, %3.0f%% taken, %d killed" % ["ok  " if good else "FAIL", who, what,
		"WON " if r.won else "DIED", r.time, r.hp * 100.0, r.taken * 100.0, r.killed])
	_ok = _ok and good


func _spawn(at: Vector3, type := "sentry_drone") -> EnemyDrone:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30, at + Vector3.DOWN * 30, 1))
	var d := EnemyDrone.new()
	d.name = "SpecDrone"
	d.enemy_type = type
	d.level = LEVEL
	d.position = (hit.position if not hit.is_empty() else at)
	_scene.get_node("Enemies").add_child(d)
	return d


func _teleport(p: Vector3) -> void:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30, p + Vector3.DOWN * 30, 1, [_player.get_rid()]))
	_player.global_position = (hit.position if not hit.is_empty() else p) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO


func _check(cond: bool, what: String) -> void:
	print("[specs]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
