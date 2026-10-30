extends SceneTree
## Talents, specs and the spellbook (headless): godot --headless --path . -s res://tools/verify_talents.gd
## Sandboxed (TestEnv: never the player's saves). Checks:
##  - the data: six trees (two per class), 16-18 nodes each, one capstone at tier 8, prereqs inside the tree and above
##    the node, every effect key read by the game (A:<ability>:<field> names a real ability field), every icon drawn,
##    a baseline and a trainer per spec, the level cap 40
##  - the rules: a point a level from 10 (31 at 40), tier gating (3 points in the tree per tier, points in the other
##    tree don't count), prereqs at max rank, multi-rank nodes, the capstone at 21 points, preview removal refused when
##    something depends on it, saving / loading, the level-cap migration
##  - per class: the first point in a tree grants its baseline; the trainer (Kael / Cyrus / Iri) through the dialogue's
##    Train button: level / spec / Credit checks, learning, another class's trainer refuses; respec for Credits (its cost
##    rises with level) takes the points, the baseline and the trained abilities' use away
##  - every spec ability on test drones: Taunt (threat to the top), Shield Wall / Bulwark / Guardian's Call / Fortress
##    Protocol (damage reduction, taunts), Magnetic Grasp (pull), Blade Rush / Phase Strike (dash), Whirlblade /
##    Bladestorm (area), Execute (low health), Ascendant Blade (attack speed); Aimed Shot, Frag Grenade, Piercing Shot
##    (line), Killshot, Perfect Shot (marks); Cryo Round (slow), Web Mine (arms, springs, roots), EMP Burst (freeze +
##    interrupt), Flash Freeze, Absolute Zero (freeze + shatter); Mending Pulse (shield), Suture, Lifebloom (HoT),
##    Triage Protocol, Salvation (heal + damage reduction); the DoT engine: Blight (spreads on death), Wasting (ramps),
##    Parasite (drains), stacking, Outbreak (detonates per DoT, spreads), Pandemic (every DoT on every enemy near)
##  - talent effects: every A:<ability>:<field> effect changes the ability; the stances (Iron Stance, Edge Stance); elites
##    shake off control; damage reduction, threat, Rage on hits,
##    damage vs slowed / frozen, Contagious, Bloodlust, marks, Soul Harvest; Vanguard is the sturdiest spec
##  - the windows: the talent window (two trees, states, preview / confirm / reset, tooltips, Respec only at your
##    trainer), the spellbook (General / class / spec / Passives tabs, how locked abilities are learned, drag)

const SPEED := 2.0
const SPOT := Vector3(38, 0, 0)
const TestEnv := preload("res://tools/test_env.gd")
## Global effect keys and the scripts that read them.
const READERS := ["res://scripts/combat/ability_system.gd", "res://scripts/combat/player_stats.gd"]

var _ok := true
var _scene: Node3D
var _player
var _ab: AbilitySystem
var _ql: QuestLog
var _drones: Array = []


func _initialize() -> void:
	if not TestEnv.start(self, "verify_talents"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	Guard3D.stand_down = true             # (SPOT is just outside the east gate)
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
	_data()
	_rules()
	_saves()
	await _trainers()
	await _soldier()
	await _operator()
	await _corpsman()
	await _talent_effects()
	await _windows()
	Engine.time_scale = 1.0
	_ql.reset()
	print("[talents] all ok: ", _ok)
	quit()


# ------------------------------------------------------------------ data

func _data() -> void:
	print("[talents] ---- data")
	var d := Talents.data()
	var by_class := {}
	var global_keys := {}
	var bad := PackedStringArray()
	var readers := ""
	for p in READERS:
		readers += FileAccess.get_file_as_string(p)
	for spec: String in d.trees:
		var tr: Dictionary = d.trees[spec]
		var cls := String(tr["class"])
		by_class[cls] = int(by_class.get(cls, 0)) + 1
		var nodes: Array = tr.nodes
		var ids := {}
		var capstones := 0
		var ranks := 0
		var stats := PlayerStats.new(cls)
		var names := {}
		for a in stats.class_abilities() + stats.spec_abilities():
			names[a.ability_name] = a
		for n: Dictionary in nodes:
			ids[n.id] = n
			ranks += int(n.max_rank)
			if int(n.tier) == 8:
				capstones += 1
			if UIIcons.talent(String(n.icon)) == null:
				bad.append("%s icon %s" % [n.id, n.icon])
			if n.has("ability") and not names.has(String(n.ability)):
				bad.append("%s teaches unknown %s" % [n.id, n.ability])
			for e: Array in n.get("effects", []):
				var key := String(e[0])
				if key.begins_with("A:"):
					var parts := key.split(":")
					var field := parts[2].trim_suffix("_pct") if parts[2] != "amount" else "amount"
					if not names.has(parts[1]) or not (field in Ability.new()):
						bad.append("%s: %s" % [n.id, key])
				else:
					global_keys[key] = true
					if not readers.contains("\"%s\"" % key) and not (key.begins_with("stat_") and readers.contains("\"stat_\"")):
						bad.append("%s: %s isn't read" % [n.id, key])
		for n: Dictionary in nodes:
			var pre := String(n.get("prereq", ""))
			if pre != "" and (not ids.has(pre) or int(ids[pre].tier) > int(n.tier)):
				bad.append("%s prereq %s" % [n.id, pre])
		var spec_data: Dictionary = stats.class_data.get("specs", {}).get(spec, {})
		var trainers := stats.spec_abilities().filter(func(a: Ability) -> bool: return a.spec_id == spec and a.source == "trainer")
		_check(nodes.size() >= 16 and nodes.size() <= 18 and capstones == 1 and ranks >= 31 and names.has(String(tr.baseline))
				and String(spec_data.get("baseline", "")) == String(tr.baseline) and trainers.size() >= 3 and Talents.trainer_class(String(tr.trainer)) == cls,
			"%s (%s): %d nodes, %d ranks, one capstone, baseline %s, %d trainer abilities from %s" % [tr.display_name, cls, nodes.size(), ranks, tr.baseline,
				trainers.size(), tr.trainer])
	var icons_ok := true
	for cls in ["soldier", "operator", "corpsman"]:
		for a: Ability in PlayerStats.new(cls).spec_abilities():
			icons_ok = icons_ok and a.icon_texture != null
	_check(by_class.size() == 3 and by_class.values().all(func(v: int) -> bool: return v == 2) and bad.is_empty() and icons_ok,
		"two trees per class; every prereq, effect key (%d global) and icon is real%s" % [global_keys.size(), (" BAD: " + ", ".join(bad)) if not bad.is_empty() else ""])
	_check(PlayerStats.max_level() == 40 and Talents.points_for_level(9) == 0 and Talents.points_for_level(10) == 1 and Talents.points_for_level(40) == 31,
		"level cap 40; talent points: none at 9, 1 at 10, 31 at 40")


# ------------------------------------------------------------------ rules (pure Talents)

func _first(spec: String, tier: int, pred := Callable()) -> Dictionary:
	for n: Dictionary in Talents.tree(spec).nodes:
		if int(n.tier) == tier and (not pred.is_valid() or pred.call(n)):
			return n
	return {}


## Spends `points` points in `spec` as a player chasing its capstone would: always the deepest node open, ability
## nodes first. Returns the points spent.
func _fill(t: Talents, spec: String, points: int, level := 40) -> int:
	var added := 0
	while added < points:
		var best: Dictionary = {}
		var best_score := -1
		for n: Dictionary in Talents.tree(spec).nodes:
			if not t.can_add(spec, String(n.id), level):
				continue
			var score := int(n.tier) * 10 + (5 if n.has("ability") else 0)
			if score > best_score:
				best = n
				best_score = score
		if best.is_empty():
			break
		t.add(spec, String(best.id), level)
		added += 1
	return added


## The player as `cls` at 40 with every node of `spec` at max rank (effect checks: not a legal build).
func _setup_full(cls: String, spec: String) -> void:
	await _setup(cls, 40, {}, false)
	var t := _ql.talents_for(cls)
	for n: Dictionary in Talents.tree(spec).nodes:
		t.ranks[String(n.id)] = int(n.max_rank)
	t._dirty = true
	for a: Ability in _player.stats.spec_abilities():
		if a.source == "trainer" and a.spec_id == spec:
			_ql.trained[cls] = Array(_ql.trained.get(cls, [])) + [a.ability_name]
	_ql.talents_changed.emit()
	_ql.stats_changed.emit()
	await physics_frame
	_player.health = _player.max_health
	_player.resource.set_current(_player.resource.maximum)


func _rules() -> void:
	print("[talents] ---- rules: points, tiers, prereqs, capstone")
	var t := Talents.new("soldier")
	var t1 := _first("vanguard", 1)
	var t2 := _first("vanguard", 2)
	_check(t.add_problem("vanguard", t1.id, 9).begins_with("Talents open") and t.add("vanguard", t1.id, 10)
			and t.add_problem("vanguard", t1.id, 10) == "No talent points left",
		"level 9: no talents; level 10: one point, then none left")
	t.reset()
	_check(t.add_problem("vanguard", t2.id, 40).begins_with("Requires 3 points"), "tier 2 needs 3 points in the tree: '%s'" % t.add_problem("vanguard", t2.id, 40))
	_fill(t, "starblade", 6)
	_check(t.add_problem("vanguard", t2.id, 40).begins_with("Requires 3 points"), "points in the other tree (Starblade 6) don't open Vanguard's tiers")
	var multi := _first("vanguard", 1, func(n: Dictionary) -> bool: return int(n.max_rank) >= 2)
	var r_ok := true
	for i in int(multi.max_rank):
		r_ok = r_ok and t.add("vanguard", multi.id, 40)
	_check(r_ok and t.rank(multi.id) == int(multi.max_rank) and t.add_problem("vanguard", multi.id, 40) == "Already at its highest rank",
		"multi-rank %s takes %d points, then no more" % [multi.name, int(multi.max_rank)])
	_fill(t, "vanguard", 3 - t.spent("vanguard"))
	_check(t.add_problem("vanguard", t2.id, 40) == "" or t.add_problem("vanguard", t2.id, 40).begins_with("Requires ") and not t.add_problem("vanguard", t2.id, 40).contains("points"),
		"3 points in Vanguard open tier 2")
	# a prereq
	var dep := {}
	var spec_of_dep := ""
	for spec in Talents.trees_for("soldier"):
		for n: Dictionary in Talents.tree(spec).nodes:
			if String(n.get("prereq", "")) != "" and dep.is_empty():
				dep = n
				spec_of_dep = spec
	var p := Talents.new("soldier")
	var pre := Talents.node(spec_of_dep, String(dep.prereq))
	# reach the dependant's tier without its prereq
	var guard := 0
	while p.spent(spec_of_dep) < Talents.tier_requirement(int(dep.tier)) and guard < 60:
		guard += 1
		for n: Dictionary in Talents.tree(spec_of_dep).nodes:
			if n.id != pre.id and n.id != dep.id and int(n.tier) < int(dep.tier) and p.add(spec_of_dep, String(n.id), 40):
				break
	var blocked := p.add_problem(spec_of_dep, String(dep.id), 40)
	var took_pre := true
	for i in int(pre.max_rank):
		took_pre = took_pre and p.add(spec_of_dep, String(pre.id), 40)
	_check(blocked.begins_with("Requires %s" % pre.name) and took_pre and p.add(spec_of_dep, String(dep.id), 40),
		"%s needs %s at max rank first ('%s'), then it can be taken" % [dep.name, pre.name, blocked])
	_check(not p.remove(spec_of_dep, String(pre.id)) and p.rank(String(pre.id)) == int(pre.max_rank), "a point that something depends on can't be taken back")
	# capstone
	var c := Talents.new("soldier")
	var cap := _first("vanguard", 8)
	var filled := 0
	for n: Dictionary in Talents.tree("vanguard").nodes:
		if int(n.tier) < 8:
			while filled < 20 and c.add("vanguard", String(n.id), 40):
				filled += 1
	var at20 := c.add_problem("vanguard", cap.id, 40)
	var more := _fill(c, "vanguard", 21 - c.spent("vanguard"))
	_check(c.spent("vanguard") >= 20 and at20.begins_with("Requires 21 points") and c.spent("vanguard") == 21 and c.add("vanguard", cap.id, 40),
		"capstone %s: refused at 20 points ('%s'), taken at 21 (%d spent)" % [cap.name, at20, c.spent("vanguard")])
	var full := Talents.new("soldier")
	var n31 := _fill(full, "vanguard", 31)
	_check(n31 == 31 and full.unspent(40) == 0 and full.is_valid() and full.granted_abilities().has("Taunt"), "31 points fit in one tree, valid, Taunt granted")
	_check(Talents.respec_cost(10) < Talents.respec_cost(40) and Talents.respec_cost(10) > 0, "respec costs more as you level (%d at 10, %d at 40)" % [Talents.respec_cost(10), Talents.respec_cost(40)])


func _saves() -> void:
	print("[talents] ---- saving")
	_ql.reset()
	var t := _ql.talents_for("operator")
	_fill(t, "marksman", 5)
	_ql.trained["operator"] = ["Frag Grenade"]
	var d := _ql.to_save_dict()
	var q := QuestLog.new()
	q.apply_save_dict(JSON.parse_string(JSON.stringify(d)))
	_check(q.talents_for("operator").ranks == t.ranks and q.has_trained("operator", "Frag Grenade") and int(d.version) == QuestLog.SAVE_VERSION,
		"talent ranks and trained abilities save and load (version %d)" % QuestLog.SAVE_VERSION)
	var old := QuestLog.new()
	old.apply_save_dict({"version": 4, "xp": PlayerStats.xp_for_level(40) * 3.0})
	_check(PlayerStats.level_for_xp(old.xp) == 40 and is_equal_approx(old.xp, PlayerStats.xp_for_level(40)), "an old save past the cap lands on level 40")
	_ql.reset()


# ------------------------------------------------------------------ class setup

## The player as `cls` at `level`, with `points` per spec ({spec: n}) and every trainer ability of its invested specs.
func _setup(cls: String, level: int, points: Dictionary, train := true) -> void:
	_ab.interrupt_cast()
	_ql.reset()
	_player.set_class(cls)
	_ql.grant(PlayerStats.xp_for_level(level), 0)
	_ql.credits = 100000
	var t := _ql.talents_for(cls)
	t.reset()
	for spec in points:
		_fill(t, spec, int(points[spec]), level)
	if train:
		for a: Ability in _player.stats.spec_abilities():
			if a.source == "trainer" and t.invested(a.spec_id) and a.unlock_level <= level:
				_ql.trained[cls] = Array(_ql.trained.get(cls, [])) + [a.ability_name]
	_ql.talents_changed.emit()
	_ql.stats_changed.emit()
	await physics_frame
	_player.health = _player.max_health
	_player.resource.set_current(_player.resource.maximum)
	_teleport(SPOT)


## Uses `ability_name` on `target` (null: none selected) from slot 0, ready and paid for; waits out a cast bar.
func _use(ability_name: String, target: Node = null) -> bool:
	var a := _ab.find_ability(ability_name)
	if a == null:
		print("   (not known: %s)" % ability_name)
		return false
	_ab.set_slot(0, a)
	_ab.set_cooldown(a, 0.0)
	_ab.gcd_remaining = 0.0
	_player.resource.set_current(_player.resource.maximum)
	if target:
		Targeting.instance().select_target(target)
	else:
		Targeting.instance().clear_target()
	var ok := _ab.try_use_ability(0)
	if ok and _ab.is_casting():
		await _wait(_ab.cast_duration(a) + 0.2)
	await physics_frame
	return ok and not _ab.is_casting()


func _spawn(offset: Vector3, hp := 5000.0) -> EnemyDrone:
	var at := SPOT + offset
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30, at + Vector3.DOWN * 30, 1))
	var d := EnemyDrone.new()
	d.name = "TalentDrone"
	d.enemy_type = "sentry_drone"
	d.level = 20
	d.position = (hit.position if not hit.is_empty() else at)
	_scene.get_node("Enemies").add_child(d)
	await physics_frame
	d.max_health = hp
	d.health = hp
	d.aggro_radius = 1.0
	d.apply_freeze(600.0)          # held still and harmless; tests that need it moving / free clear it
	_drones.append(d)
	return d


func _thaw(d: EnemyDrone) -> void:
	d._freeze_timer = 0.0
	d._root_timer = 0.0
	d._slow_timer = 0.0


func _clear() -> void:
	_ab.stop_auto_attack()
	Targeting.instance().clear_target()
	for d in _drones:
		if is_instance_valid(d):
			d.queue_free()
	_drones.clear()
	for c in _scene.get_children():
		if c is LootCorpse:
			c.queue_free()
	_ab._dots.clear()
	_ab._hots.clear()
	_ab._clear_traps()
	_ab.buffs.clear()


func _baseline_and_known(cls: String) -> void:
	await _setup(cls, 40, {}, false)
	var specs := Talents.trees_for(cls)
	var none := specs.all(func(s: String) -> bool: return _ab.find_ability(String(Talents.tree(s).baseline)) == null)
	var t := _ql.talents_for(cls)
	_fill(t, specs[0], 1)
	_ql.talents_changed.emit()
	await physics_frame
	var b0 := String(Talents.tree(specs[0]).baseline)
	var b1 := String(Talents.tree(specs[1]).baseline)
	_check(none and _ab.find_ability(b0) != null and _ab.find_ability(b1) == null,
		"%s: no baselines without talents; the first point in %s grants %s (not %s)" % [cls.capitalize(), Talents.tree(specs[0]).display_name, b0, b1])


# ------------------------------------------------------------------ trainers + respec

func _trainers() -> void:
	print("[talents] ---- trainers (dialogue Train button), respec")
	for cls in ["soldier", "operator", "corpsman"]:
		await _baseline_and_known(cls)
	await _setup("soldier", 14, {}, false)
	var spawner: NpcSpawner = _scene.get_node("Npcs")
	var kael := spawner.spawned.get("NPC_Kael") as Npc3D
	var cyrus := spawner.spawned.get("NPC_Cyrus") as Npc3D
	var box = _scene.get_node("DialogueBox")
	var trainer: TrainerWindow = get_first_node_in_group(&"trainer_window")
	_player.global_position = kael.global_position + (-kael.global_basis.z) * 1.8 + Vector3.UP * 0.1
	await _frames(4)
	kael.interact()
	await _frames(4)
	while box.get_node("Root/Panel/Info/Buttons/ContinueButton").visible:
		box._advance()
	var train_b: Button = box.get_node("Root/Panel/Info/Buttons/TrainButton")
	var shown: bool = train_b.visible
	train_b.pressed.emit()
	await _frames(3)
	_check(shown and trainer.is_open() and trainer.class_id == "soldier" and not box.is_open(), "talking to Kael: the Train button opens his training")
	var rows := trainer.rows()
	var wall: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r.ability == "Shield Wall").front() if not rows.is_empty() else {}
	var spec_rows := rows.filter(func(r: Dictionary) -> bool:
		return _player.stats.spec_abilities().any(func(a: Ability) -> bool: return a.ability_name == r.ability and a.source == "trainer"))
	_check(spec_rows.size() == 6 and String(wall.get("problem", "")).begins_with("Requires a talent point in Vanguard"),
		"6 spec trainer abilities (both specs, after the class kit's %d rows); Shield Wall: '%s'" % [rows.size() - spec_rows.size(), wall.get("problem", "?")])
	var err := trainer.learn("Shield Wall")
	_check(err.begins_with("Requires a talent point") and _ab.find_ability("Shield Wall") == null, "can't learn a spec's abilities before investing in it")
	var t := _ql.talents_for("soldier")
	_fill(t, "vanguard", 1, 14)
	_ql.talents_changed.emit()
	await physics_frame
	var c0 := _ql.credits
	err = trainer.learn("Shield Wall")
	var cost := 0
	for a: Ability in _player.stats.spec_abilities():
		if a.ability_name == "Shield Wall":
			cost = a.train_cost
	_check(err == "" and _ab.find_ability("Shield Wall") != null and _ql.credits == c0 - cost and _ql.has_trained("soldier", "Shield Wall"),
		"with a point in Vanguard: Shield Wall learned for %d Credits, now known" % cost)
	_check(trainer.learn("Bulwark").begins_with("Requires level 20"), "Bulwark waits for level 20")
	_ql.credits = 10
	_check(trainer.learn("Magnetic Grasp") == "Requires level 16" or trainer.learn("Magnetic Grasp").begins_with("Requires level"), "Magnetic Grasp waits for level 16")
	_ql.grant(PlayerStats.xp_for_level(16) - _ql.xp, 0)
	await physics_frame
	_check(trainer.learn("Magnetic Grasp") == "Not enough Credits", "at 16 with 10 Credits: not enough Credits")
	_ql.credits = 100000
	# respec through the talent window while Kael's window is open
	var tw: TalentsWindow = get_first_node_in_group(&"talents_window")
	tw.open()
	await _frames(2)
	var vis: bool = tw.get_node("Panel/Content").find_child("Respec", true, false).visible
	var cost16 := Talents.respec_cost(16)
	c0 = _ql.credits
	tw.respec()
	await physics_frame
	_check(vis and _ql.credits == c0 - cost16 and t.spent() == 0 and _ab.find_ability("Taunt") == null and _ab.find_ability("Shield Wall") == null
			and _ql.has_trained("soldier", "Shield Wall"),
		"Respec at Kael: %d Credits, every point back, Taunt and Shield Wall gone until Vanguard has a point again (still trained)" % cost16)
	_fill(t, "vanguard", 1, 16)
	_ql.talents_changed.emit()
	await physics_frame
	_check(_ab.find_ability("Shield Wall") != null, "a point back in Vanguard: Shield Wall usable again, no retraining")
	tw.close()
	trainer.close()
	await _frames(2)
	_check(not tw.can_respec(), "away from the trainer the talent window has no Respec")
	# another class's trainer
	_player.global_position = cyrus.global_position + (-cyrus.global_basis.z) * 1.8 + Vector3.UP * 0.1
	await _frames(3)
	trainer.open(cyrus)
	await _frames(2)
	_check(trainer.learn("Frag Grenade").begins_with("I only train Operator") and trainer.rows().all(func(r: Dictionary) -> bool: return r.problem == "Wrong class"),
		"Cyrus won't train a Soldier")
	trainer.close()
	Interaction.instance().close()
	await _frames(2)


# ------------------------------------------------------------------ the specs

func _soldier() -> void:
	print("[talents] ---- Soldier: Vanguard + Starblade abilities")
	await _setup("soldier", 40, {"vanguard": 22, "starblade": 9})
	var a := await _spawn(Vector3(4, 0, 0))
	var b := await _spawn(Vector3(6, 0, 3))
	var other := Node3D.new()
	_scene.add_child(other)
	a.add_threat(other, 1000.0)
	b.add_threat(other, 1000.0)
	var used := await _use("Taunt", a)
	var mine := float(a.threat_table.get(_player.get_instance_id(), 0.0))
	_check(used and mine > 1000.0 and float(b.threat_table.get(_player.get_instance_id(), 0.0)) > 1000.0,
		"Taunt: the target and the drone beside it put you on top of their threat (%.0f vs 1000)" % mine)
	other.queue_free()
	var dr0 := _ab.damage_reduction()
	await _use("Shield Wall")
	var dr1 := _ab.damage_reduction()
	_ab.buffs.clear()
	await _use("Bulwark")
	var dr2 := _ab.damage_reduction()
	_ab.buffs.clear()
	await _use("Fortress Protocol")
	var dr3 := _ab.damage_reduction()
	_ab.buffs.clear()
	await _use("Guardian's Call")
	var dr4 := _ab.damage_reduction()
	_ab.buffs.clear()
	_check(dr1 > dr0 + 0.4 and dr2 > dr1 and dr3 > dr2 and dr4 > dr0 + 0.25 and dr3 <= 0.9,
		"damage reduction: talents %.0f%%, Shield Wall %.0f%%, Bulwark %.0f%%, Fortress Protocol %.0f%% (cap 90), Guardian's Call %.0f%%" % [dr0 * 100, dr1 * 100, dr2 * 100, dr3 * 100, dr4 * 100])
	var far := await _spawn(Vector3(18, 0, 0))
	var d0: float = _player.global_position.distance_to(far.global_position)
	await _use("Magnetic Grasp", far)
	var d1: float = _player.global_position.distance_to(far.global_position)
	_check(d1 < 3.5 and d0 > 15.0 and far.health < far.max_health, "Magnetic Grasp pulls a drone from %.1f m to %.1f m" % [d0, d1])
	_clear()
	await physics_frame
	var e := await _spawn(Vector3(12, 0, 0))
	var p0: Vector3 = _player.global_position
	await _use("Blade Rush", e)
	var dist: float = _player.global_position.distance_to(e.global_position)
	_check(dist < 3.0 and p0.distance_to(_player.global_position) > 8.0 and e.health < e.max_health, "Blade Rush dashes 12 m to the target (now %.1f m) and hits" % dist)
	_clear()
	await _setup("soldier", 40, {"starblade": 22, "vanguard": 9})
	await physics_frame
	var e2 := await _spawn(Vector3(0, 0, -14))
	await _use("Phase Strike", e2)
	_check(_player.global_position.distance_to(e2.global_position) < 3.0, "Phase Strike dashes too")
	_clear()
	_teleport(SPOT)
	await physics_frame
	var ring: Array = []
	for i in 3:
		ring.append(await _spawn(Vector3(cos(TAU * i / 3.0), 0, sin(TAU * i / 3.0)) * 3.0))
	await _use("Whirlblade", ring[0])
	var hit_all := ring.all(func(d: EnemyDrone) -> bool: return d.health < d.max_health)
	var before: Array = ring.map(func(d: EnemyDrone) -> float: return d.health)
	await _use("Bladestorm", ring[0])
	var hit_again := true
	for i in 3:
		hit_again = hit_again and ring[i].health < before[i]
	_check(hit_all and hit_again, "Whirlblade and Bladestorm hit all three drones around you")
	var low: EnemyDrone = ring[1]
	var high: EnemyDrone = ring[2]
	low.health = low.max_health * 0.2
	var lh: float = low.health
	var hh: float = high.health
	seed(5)
	await _use("Execute", high)
	seed(5)
	await _use("Execute", low)
	var dl: float = lh - low.health
	var dh: float = hh - high.health
	_check(dl > dh * 1.6, "Execute: %.0f on a drone under 30%% vs %.0f on a healthy one" % [dl, dh])
	var ai0 := _ab.attack_interval()
	await _use("Ascendant Blade")
	var ai1 := _ab.attack_interval()
	_check(ai1 < ai0 * 0.75 and _ab.crit_chance() >= 1.0, "Ascendant Blade: swings every %.2f s instead of %.2f, every hit crits" % [ai1, ai0])
	_clear()
	await physics_frame


func _operator() -> void:
	print("[talents] ---- Operator: Marksman + Suppressor abilities")
	await _setup("operator", 40, {"marksman": 22, "suppressor": 9})
	var a := await _spawn(Vector3(12, 0, 0))
	var behind := await _spawn(Vector3(18, 0, 0.4))
	var aside := await _spawn(Vector3(12, 0, 8))
	var used := await _use("Aimed Shot", a)
	_check(used and a.health < a.max_health, "Aimed Shot: a 2 s cast, then a hit (%.0f)" % (a.max_health - a.health))
	var bh: float = behind.health
	await _use("Piercing Shot", a)
	_check(behind.health < bh and is_equal_approx(aside.health, aside.max_health), "Piercing Shot hits the drone behind its target too, not the one aside")
	var near := await _spawn(Vector3(13.5, 0, 1.5))
	var nh: float = near.health
	await _use("Frag Grenade", a)
	_check(near.health < nh and is_equal_approx(aside.health, aside.max_health), "Frag Grenade: every drone within 6 m of the target")
	a.health = a.max_health * 0.2
	var h0: float = a.health
	await _use("Killshot", a)
	_check(a.health < h0, "Killshot lands (%.0f on a low target)" % (h0 - a.health))
	a.health = a.max_health
	await _use("Perfect Shot", a)
	_check(_ab.marks_on(a) >= 3 and _ab.marks_on(behind) >= 3, "Perfect Shot pierces and marks both drones in line (%d / %d marks)" % [_ab.marks_on(a), _ab.marks_on(behind)])
	_clear()
	await _setup("operator", 40, {"suppressor": 22, "marksman": 9})
	var s := await _spawn(Vector3(10, 0, 0))
	_thaw(s)
	await _use("Cryo Round", s)
	_check(float(s.control_state().slow) > 0.0 and float(s.control_state().slow_amount) >= _ab.find_ability("Cryo Round").slow_amount - 0.001,
		"Cryo Round slows %.0f%%" % (float(s.control_state().slow_amount) * 100.0))
	_thaw(s)
	var hs: float = s.health
	await _use("Web Mine", s)
	var armed: bool = _ab.traps().size() == 1 and float(s.control_state().root) == 0.0
	await _wait(1.2)
	_check(armed and _ab.traps().is_empty() and float(s.control_state().root) > 0.0 and s.health < hs,
		"Web Mine: placed, arms after 0.75 s, springs on the drone standing on it (rooted %.1f s, %.0f damage)" % [float(s.control_state().root), hs - s.health])
	_thaw(s)
	var s2 := await _spawn(Vector3(11, 0, 2))
	_thaw(s2)
	await _use("EMP Burst", s)
	_check(float(s.control_state().freeze) > 0.0 and float(s2.control_state().freeze) > 0.0, "EMP Burst freezes (and interrupts) every drone in 6 m")
	_thaw(s)
	_thaw(s2)
	await _use("Flash Freeze", s)
	_check(float(s.control_state().freeze) >= _ab.find_ability("Flash Freeze").freeze_duration * 0.9, "Flash Freeze: %.1f s frozen" % float(s.control_state().freeze))
	_thaw(s)
	_thaw(s2)
	await _use("Absolute Zero", s)
	var shatter := _ab._damage_mult(null, s)
	_thaw(s)
	var plain := _ab._damage_mult(null, s)
	_check(float(s2.control_state().freeze) > 3.0 and shatter > plain * 1.3, "Absolute Zero freezes them all; frozen, they take x%.2f damage (shatter + talents) vs x%.2f" % [shatter, plain])
	_clear()
	await physics_frame


func _corpsman() -> void:
	print("[talents] ---- Corpsman: Biosmith + Plaguebringer abilities, the DoT engine")
	await _setup("corpsman", 40, {"biosmith": 22, "plaguebringer": 9})
	await _use("Mending Pulse")
	var sh: AbsorbShield = _player.shield
	_check(sh.is_active() and sh.amount > 40.0, "Mending Pulse shields you (%.0f)" % sh.amount)
	_player.health = _player.max_health * 0.3
	var h0: float = _player.health
	await _use("Suture")
	var h1: float = _player.health
	await _use("Triage Protocol")
	var h2: float = _player.health
	_check(h1 > h0 and h2 > h1 + 50.0, "Suture heals %.0f, Triage Protocol %.0f" % [h1 - h0, h2 - h1])
	_player.health = _player.max_health * 0.3
	h0 = _player.health
	await _use("Lifebloom")
	await _wait(4.2)
	_check(_player.health >= h0 + 4.0 and not _ab.get_hots_on_target(_player).is_empty(), "Lifebloom ticks (+%.0f in 4 s, still running)" % (_player.health - h0))
	_player.health = _player.max_health * 0.3
	h0 = _player.health
	await _use("Salvation")
	_check(_player.health > h0 + 50.0 and _ab.damage_reduction() >= 0.3, "Salvation heals %.0f and leaves %.0f%% damage reduction" % [_player.health - h0, _ab.damage_reduction() * 100])
	_ab.buffs.clear()
	_ab._hots.clear()
	# the DoT engine (Plaguebringer-heavy build)
	await _setup_full("corpsman", "plaguebringer")
	var a := await _spawn(Vector3(8, 0, 0))
	var b := await _spawn(Vector3(12, 0, 2))
	var c := await _spawn(Vector3(9, 0, -3))
	await _use("Blight", a)
	await _use("Wasting", a)
	await _use("Parasite", a)
	var kinds := _ab.get_dots_on_target(a).map(func(d: Dictionary) -> String: return d.ability.ability_name)
	_check(kinds.size() == 3, "three different DoTs on one drone: %s" % [kinds])
	var wasting: Dictionary = _ab.get_dots_on_target(a).filter(func(d: Dictionary) -> bool: return d.ability.ability_name == "Wasting").front()
	_player.health = _player.max_health * 0.5
	var hp0: float = _player.health
	var ah: float = a.health
	await _wait(4.4)
	_check(float(wasting.ramp_multiplier) > 1.25 and a.health < ah and _player.health > hp0,
		"after 4 s: Wasting ramped to x%.2f, the drone lost %.0f, Parasite healed you %.0f" % [float(wasting.ramp_multiplier), ah - a.health, _player.health - hp0])
	# stacking (a talent-given max_stacks, or the data's)
	var stacker: Ability = null
	for d in _ab.get_dots_on_target(a):
		if (d.ability as Ability).max_stacks > 1:
			stacker = d.ability
	if stacker:
		await _use(stacker.ability_name, a)
		await _use(stacker.ability_name, a)
		var st: Dictionary = _ab.get_dots_on_target(a).filter(func(d: Dictionary) -> bool: return d.ability.ability_name == stacker.ability_name).front()
		_check(int(st.stacks) >= 2 and int(st.stacks) <= stacker.max_stacks, "%s stacks (%d / %d)" % [stacker.ability_name, int(st.stacks), stacker.max_stacks])
	else:
		_check(false, "a Plaguebringer DoT stacks (talents give max_stacks)")
	# Outbreak
	var ah2: float = a.health
	await _use("Outbreak", a)
	var spread := [b, c].all(func(d: EnemyDrone) -> bool: return _ab.get_dots_on_target(d).size() >= 3)
	_check(_ab.get_dots_on_target(a).is_empty() and a.health < ah2 - 30.0 and spread,
		"Outbreak: detonates the DoTs on its target (%.0f damage) and spreads all three to both drones nearby" % (ah2 - a.health))
	_ab._dots.clear()
	_check(await _use("Outbreak", a) == false, "Outbreak with no DoTs on the target is refused")
	# Blight spreads on death
	await _use("Blight", a)
	a.take_damage(a.health + 10.0, false, _player)
	await physics_frame
	var jumped := [b, c].any(func(d: EnemyDrone) -> bool: return _ab.get_dots_on_target(d).any(func(x: Dictionary) -> bool: return x.ability.ability_name == "Blight"))
	_check(jumped, "Blight jumps to a nearby drone when its host dies")
	_ab._dots.clear()
	# Pandemic
	await _use("Pandemic")
	var all3 := [b, c].all(func(d: EnemyDrone) -> bool: return _ab.get_dots_on_target(d).size() >= 3)
	_check(all3 and _ab.epidemic_left > 0.0, "Pandemic: every DoT you know on every drone within 15 m, and an epidemic window")
	_clear()
	await physics_frame


# ------------------------------------------------------------------ talent effects

func _talent_effects() -> void:
	print("[talents] ---- talent effects")
	# every A:<ability>:<field> effect changes its ability
	var dead := PackedStringArray()
	var n_checked := 0
	for cls in ["soldier", "operator", "corpsman"]:
		await _setup(cls, 40, {}, false)
		var stats: PlayerStats = _player.stats
		var all := {}
		for ab in stats.class_abilities() + stats.spec_abilities():
			all[ab.ability_name] = ab
		for spec in Talents.trees_for(cls):
			for n: Dictionary in Talents.tree(spec).nodes:
				for e: Array in n.get("effects", []):
					var key := String(e[0])
					if not key.begins_with("A:"):
						continue
					var parts := key.split(":")
					var base: Ability = all[parts[1]]
					var t := Talents.new(cls)
					t.ranks[String(n.id)] = int(n.max_rank)
					stats.talent_override = t
					_ab._effective.clear()
					_ab._effective_key = ""
					var eff := _ab.effective(base)
					var field := parts[2].trim_suffix("_pct") if parts[2] != "amount" else "amount"
					var changed: bool = eff.get(field) != base.get(field)
					n_checked += 1
					if not changed:
						dead.append("%s %s" % [n.id, key])
		stats.talent_override = null
		_ab._effective.clear()
		_ab._effective_key = ""
	_check(dead.is_empty() and n_checked > 20, "all %d ability enhancements change their ability%s" % [n_checked, (" DEAD: " + ", ".join(dead)) if not dead.is_empty() else ""])

	# Vanguard: damage reduction, threat, Rage on hits; the sturdiest spec
	var dr := {}
	for spec in ["vanguard", "starblade", "marksman", "suppressor", "biosmith", "plaguebringer"]:
		var cls := String(Talents.tree(spec)["class"])
		await _setup(cls, 40, {spec: 31}, false)
		var drone := await _spawn(Vector3(3, 0, 0))
		var hp0: float = _player.health
		for i in 5:
			_player.take_damage(40.0, "Test")
		var lost: float = hp0 - _player.health
		dr[spec] = {"lost": lost, "max": _player.max_health, "ehp": _player.max_health * 200.0 / maxf(lost, 1.0)}
		drone.queue_free()
		_clear()
	var van: float = dr.vanguard.ehp
	var sturdiest := dr.keys().all(func(s: String) -> bool: return s == "vanguard" or float(dr[s].ehp) < van)
	_check(sturdiest, "Vanguard (31 points) is the sturdiest: effective health %s" % [", ".join(dr.keys().map(func(s: String) -> String: return "%s %.0f" % [s, dr[s].ehp]))])
	# stances: on with the tree's first point
	var stance_t := Talents.new("soldier")
	var before := stance_t.value("dr")
	_fill(stance_t, "vanguard", 1)
	var iron := stance_t.value("dr") - before
	var edge_t := Talents.new("soldier")
	_fill(edge_t, "starblade", 1)
	_check(iron > 0.0 and stance_t.value("max_health_pct") > 0.0 and edge_t.value("damage_taken_pct") > 0.0 and edge_t.value("damage_pct") > 0.0,
		"stances come with the first point: Iron Stance (-%.0f%% damage taken, +%.0f%% health), Edge Stance (+%.0f%% damage, +%.0f%% taken)" % [
			iron * 100, stance_t.value("max_health_pct") * 100, edge_t.value("damage_pct") * 100, edge_t.value("damage_taken_pct") * 100])
	# elites shake off control
	var el := await _spawn(Vector3(6, 0, 0))
	_thaw(el)
	el.elite = true
	el.apply_freeze(4.0)
	el.apply_root(4.0)
	_check(is_equal_approx(float(el.control_state().freeze), 4.0 * EnemyDrone.ELITE_CONTROL) and is_equal_approx(float(el.control_state().root), 4.0 * EnemyDrone.ELITE_CONTROL),
		"elites shake off freezes and roots in half the time")
	_clear()
	await _setup_full("soldier", "vanguard")
	var t := _player.stats.talents() as Talents
	var dt := await _spawn(Vector3(3, 0, 0))
	_player.resource.set_current(0.0)
	_ab.on_hit_taken()
	var rage: float = _player.resource.current
	_check(t.value("rage_on_hit") > 0.0 and rage >= t.value("rage_on_hit") - 0.01, "Kinetic Absorption: a hit builds +%.0f extra Rage" % rage)
	_ab._damage(dt, 100.0, false)
	var threat := float(dt.threat_table.get(_player.get_instance_id(), 0.0))
	_check(t.value("threat_pct") > 0.0 and threat > 100.0, "Threat Protocol: 100 damage -> %.0f threat" % threat)
	_clear()
	# Suppressor: damage vs controlled
	await _setup_full("operator", "suppressor")
	var s := await _spawn(Vector3(10, 0, 0))
	var frozen := _ab._damage_mult(null, s)
	_thaw(s)
	s.apply_slow(0.5, 5.0)
	var slowed := _ab._damage_mult(null, s)
	_thaw(s)
	var free := _ab._damage_mult(null, s)
	_check(frozen > slowed and slowed > free, "Suppressor talents: damage x%.2f vs frozen, x%.2f vs slowed, x%.2f vs free" % [frozen, slowed, free])
	_clear()
	# Plaguebringer: Contagious (a non-spreading DoT jumps), Soul Harvest
	await _setup_full("corpsman", "plaguebringer")
	var pt := _player.stats.talents() as Talents
	var x := await _spawn(Vector3(8, 0, 0))
	var y := await _spawn(Vector3(11, 0, 0))
	await _use("Wasting", x)
	x.take_damage(x.health + 10.0, false, _player)
	await physics_frame
	var jumped := _ab.get_dots_on_target(y).any(func(d: Dictionary) -> bool: return d.ability.ability_name == "Wasting")
	_check((pt.value("contagious") > 0.0 or pt.value("epidemic") > 0.0) and jumped, "Contagious / Epidemic: Wasting jumps to the next drone when its host dies")
	_ab._dots.clear()
	await _use("Blight", y)
	await _use("Parasite", y)
	_player.health = _player.max_health * 0.5
	var hb: float = _player.health
	await _use("Outbreak", y)
	_check(pt.value("soul_harvest") > 0.0 and _player.health > hb, "Soul Harvest: Outbreak heals you (+%.0f)" % (_player.health - hb))
	_clear()
	# Starblade: Bloodlust (kills speed up attacks), marks / Exposed Weakness
	await _setup_full("soldier", "starblade")
	var st := _player.stats.talents() as Talents
	var k := await _spawn(Vector3(2, 0, 0), 50.0)
	var i0 := _ab.attack_interval()
	k.take_damage(1000.0, false, _player)
	await physics_frame
	var i1 := _ab.attack_interval()
	_check(st.value("kill_haste") > 0.0 and i1 < i0, "Bloodlust: a kill speeds up your swings (%.2f s -> %.2f s)" % [i0, i1])
	var v := await _spawn(Vector3(2, 0, 1))
	var m0 := _ab._damage_mult(null, v)
	_ab._after_hit(null, v, true)
	var m1 := _ab._damage_mult(null, v)
	_check(st.value("crit_vuln") > 0.0 and m1 > m0, "Exposed Weakness: after a crit the target takes x%.2f instead of x%.2f" % [m1, m0])
	_clear()
	await physics_frame


# ------------------------------------------------------------------ windows

func _windows() -> void:
	print("[talents] ---- the talent window and the spellbook")
	await _setup("soldier", 20, {}, false)
	var tw: TalentsWindow = get_first_node_in_group(&"talents_window")
	_key(KEY_N)
	await _frames(3)
	var views := tw.get_node("Panel/Content").find_children("Tree_*", "", true, false)
	var v_view := tw.tree_view("vanguard")
	_check(tw.is_open() and views.size() == 2 and v_view != null and v_view.nodes.size() == Talents.tree("vanguard").nodes.size(),
		"N opens the talent window: Vanguard and Starblade side by side, every node a button")
	var t1 := _first("vanguard", 1, func(n: Dictionary) -> bool: return int(n.max_rank) >= 2)
	var t2 := _first("vanguard", 2)
	var b1 := tw.node_button(String(t1.id))
	var b2 := tw.node_button(String(t2.id))
	_check(b1.state() == "available" and b2.state() == "locked", "tier 1 available, tier 2 locked")
	_click(b2, MOUSE_BUTTON_LEFT)
	_check(tw.preview.rank(String(t2.id)) == 0, "clicking a locked node does nothing")
	_click(b1, MOUSE_BUTTON_LEFT)
	await _frames(1)
	var partial := b1.state() == "partial" or b1.state() == "maxed"
	var tip := tw.node_tooltip("vanguard", t1)
	var tip_text := " | ".join(tip.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	_check(partial and tw.pending() and _ql.talents_for("soldier").spent() == 0 and tip_text.contains("Next rank") and tip_text.contains("Rank 1 / %d" % int(t1.max_rank)),
		"a click previews a point (rank 1/%d, not saved yet); tooltip shows this and the next rank: %s" % [int(t1.max_rank), tip_text.left(140)])
	_click(b1, MOUSE_BUTTON_RIGHT)
	_check(tw.preview.rank(String(t1.id)) == 0 and not tw.pending(), "right-click takes a previewed point back")
	for i in 3:
		tw.add_point("vanguard", String(_first("vanguard", 1, func(n: Dictionary) -> bool: return tw.preview.can_add("vanguard", String(n.id), 20)).id))
	await _frames(1)
	_check(b2.state() == "available", "3 points in Vanguard: tier 2 lights up")
	tw.reset_preview()
	_check(tw.preview.spent() == 0, "RESET drops the preview")
	for i in 4:
		tw.add_point("vanguard", String(_first("vanguard", 1, func(n: Dictionary) -> bool: return tw.preview.can_add("vanguard", String(n.id), 20)).id))
	var confirmed := tw.confirm()
	await _frames(2)
	_check(confirmed and _ql.talents_for("soldier").spent() == 4 and _ab.find_ability("Taunt") != null and not tw.pending(),
		"CONFIRM commits 4 points: Taunt learned")
	var committed := String(_ql.talents_for("soldier").ranks.keys()[0])
	_check(tw.remove_point("vanguard", committed).contains("respec"), "committed points only come back with a respec")
	tw.add_point("vanguard", String(_first("vanguard", 1, func(n: Dictionary) -> bool: return tw.preview.can_add("vanguard", String(n.id), 20)).id))
	var points_text: String = (tw.get_node("Panel/Content").find_child("Points", true, false) as Label).text
	_check(points_text.contains("POINTS LEFT  6") and points_text.contains("unsaved"), "footer: '%s'" % points_text)
	tw.close()
	# spellbook
	var book = _scene.get_node("Spellbook")
	book.toggle()
	await _frames(2)
	_check(book.tab_ids() == ["general", "class", "vanguard", "starblade", "passives"], "spellbook tabs: %s" % [book.tab_ids()])
	book.show_tab("general")
	var gen: Array = book.entries().map(func(e) -> String: return e.ability.ability_name)
	book.show_tab("class")
	var cls_names: Array = book.entries().map(func(e) -> String: return e.ability.ability_name)
	_check(gen == ["Attack"] and cls_names.has("Crush") and not cls_names.has("Attack"), "General: %s; Soldier: %s" % [gen, cls_names])
	book.show_tab("vanguard")
	var taunt = book.entry("Taunt")
	var wall = book.entry("Shield Wall")
	var fort = book.entry("Fortress Protocol")
	var wall_text := " ".join(wall.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)) if wall else ""
	var fort_text := " ".join(fort.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)) if fort else ""
	_check(taunt and not taunt.locked and taunt._get_drag_data(Vector2.ZERO) != null and wall and wall.locked and wall_text.contains("From Kael at level 12")
			and fort and fort.locked and fort_text.contains("Talent: Fortress Protocol"),
		"Vanguard tab: Taunt learned (drag it), Shield Wall 'From Kael at level 12', Fortress Protocol from its talent")
	book.show_tab("passives")
	var passives: Array = book.entries()
	_check(passives.size() >= 1 and passives.all(func(e) -> bool: return e.locked), "Passives tab: the %d passive talents taken" % passives.size())
	book.close()
	tw.reset_preview()


# ------------------------------------------------------------------ helpers

func _click(c: Control, button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	c._gui_input(ev)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _teleport(p: Vector3) -> void:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.z), Vector3(p.x, -20, p.z), 1, [_player.get_rid()]))
	_player.global_position = (hit.position if not hit.is_empty() else p) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)


func _check(cond: bool, what: String) -> void:
	print("[talents]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
