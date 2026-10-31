extends SceneTree
## The AI companion party (scripts/world/companion_party.gd, companion.gd, companion_brain.gd, ui/party_frames.gd), in
## outpost_test with a level-13 Operator:
##   party     who fills the group for each player spec (a Vanguard and a Biosmith unless you're one, damage dealers
##             for the rest, never your own spec); /party summons four at your level -- their spec's talents spent, gear
##             for the level (item level 13), their class kits trained (the tank has Taunt, the healer her heals); the
##             party frames show each one's name, spec, health and resource; Party counts five
##   follow    they keep up with you, and come with you into the dungeon -- sized for five
##   pack      the party clears a trash pack (the tank takes what hits others; nobody dies)
##   focus     /party focus <name> puts their damage on that enemy
##   bosses    with you only shooting from range (tough enough to watch), the party kills each of the Underdeep's bosses:
##             Containment Warden K-7 (they jump the sweep, stand on the green grates in the purge, kill or kick the
##             repair drones), the Brood Matron (egg sacs burst, acid cleansed), The Maw (they hide behind the pillars
##             from the roar: the roar barely touches them) -- the tank holding it, the healer healing, at most one down
##   dismiss   /party dismiss: they go, the frames go, the party is you again
## Run: godot --headless --path . -s res://tools/verify_party.gd

const TestEnv := preload("res://tools/test_env.gd")
const LEVEL := 13
## Game seconds a boss fight may take.
const FIGHT_LIMIT := 360.0

var _ok := true
var _checks := 0
var _wipes := 0
## How many checks a full run makes.
const CHECKS := 12
var _scene: Node3D
var _player: Node3D
var _ud: Underdeep
var _party: CompanionParty


func _initialize() -> void:
	if not TestEnv.start(self, "verify_party"):
		return
	_run()


## --trace: every 10 s of a boss fight, the boss's health and what each companion is doing. --only <id>: one boss.
var _trace := OS.get_cmdline_user_args().has("--trace")
var _only := ""


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--only"):
		_only = args[args.find("--only") + 1]
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	QuestLog.instance().reset()
	QuestLog.instance().grant(PlayerStats.xp_for_level(LEVEL), 0)
	_player = _scene.get_node("TestPlayer3D")
	await _frames(5)
	_composition()
	await _summon()
	await _follow()
	await _dungeon()
	if _ud:
		if _only == "" or _only == "pack":
			await _pack()
		for id in ["warden", "matron", "maw"]:
			if _only == "" or _only == id:
				await _boss(id)
	await _dismiss()
	if _only == "" and _checks != CHECKS:
		_check(false, "every check ran (%d of %d: a script error cut one short)" % [_checks, CHECKS])
	print("[party] all ok: ", _ok)
	quit(0 if _ok else 1)


func _composition() -> void:
	print("[party] ---- who fills the group")
	var cases := {"": ["vanguard", "biosmith", "marksman", "starblade"], "vanguard": ["biosmith", "marksman", "starblade", "suppressor"],
		"biosmith": ["vanguard", "marksman", "starblade", "suppressor"], "marksman": ["vanguard", "biosmith", "starblade", "suppressor"],
		"starblade": ["vanguard", "biosmith", "marksman", "suppressor"], "plaguebringer": ["vanguard", "biosmith", "marksman", "starblade"]}
	var bad := PackedStringArray()
	for s in cases:
		var got := CompanionParty.composition(s)
		if got != Array(cases[s], TYPE_STRING, &"", null):
			bad.append("%s -> %s" % [s, got])
	_check(bad.is_empty(), "a Vanguard and a Biosmith unless you're one, damage for the rest, never your own spec%s" % (
		"" if bad.is_empty() else " BAD " + ", ".join(bad)))


func _summon() -> void:
	print("[party] ---- /party")
	Chat.instance().submit("/party")
	await _frames(10)
	_party = CompanionParty.instance(self)
	if _party == null:
		_check(false, "/party makes a party")
		return
	var m := _party.members
	var specs := m.map(func(c: Companion) -> String: return c.spec)
	var levels_ok := m.all(func(c: Companion) -> bool: return c.stats.level == LEVEL and c.talents.spent(c.spec) == Talents.points_for_level(LEVEL))
	var gear_ok := m.all(func(c: Companion) -> bool:
		var w := c.equipped_weapon()
		return w != null and w.item_level == LEVEL and c.gear.get_item("chestplate") != null and c.gear.get_item("chestplate").item_level == LEVEL)
	var tank := _role("tank")
	var healer := _role("healer")
	var kit_ok := tank != null and tank.abilities.find_ability("Taunt") != null and healer != null \
		and healer.abilities.find_ability("Mending Pulse") != null and healer.abilities.find_ability("Purge") != null
	_check(m.size() == 4 and Party.members(self).size() == 5 and levels_ok and gear_ok and kit_ok and _chat_has("Your party:"),
		"/party: %s at level %d, their spec's talents spent, gear at item level %d, their kits trained (Taunt; Mending Pulse, Purge); the party is five" % [
			", ".join(PackedStringArray(m.map(func(c: Companion) -> String: return "%s (%s)" % [c.display_name, c.spec_name()]))), LEVEL, LEVEL])
	var frames := get_first_node_in_group(&"party_frames") as PartyFrames
	var texts := PackedStringArray()
	if frames:
		await _frames(2)
		for i in frames.rows.size():
			texts.append(frames.row_text(i))
	_check(frames != null and texts.size() == 4 and texts[0].contains(m[0].display_name) and texts[0].contains("Vanguard") and texts[0].contains("/"),
		"the party frames: %s" % " || ".join(texts))
	_check(Array(specs).has("vanguard") and Array(specs).has("biosmith"), "with a tank and a healer")


func _follow() -> void:
	print("[party] ---- follow")
	_player.global_position += Vector3(14.0, 0.5, 0.0)
	await _frames(60 * 6)
	var far := _party.members.map(func(c: Companion) -> float: return c.global_position.distance_to(_player.global_position))
	_check(far.all(func(d: float) -> bool: return d < 7.0), "they keep up with you (%s m)" % str(far.map(func(d: float) -> String: return "%.1f" % d)))


func _dungeon() -> void:
	print("[party] ---- into the Underdeep")
	var portal := _scene.find_child("UnderdeepPortal", true, false) as DungeonPortal
	_player.global_position = portal.global_position + (-portal.global_basis.z) * 1.2 + Vector3.UP * 0.2
	await _frames(30)
	portal.interact()
	for i in 900:
		await physics_frame
		_ud = get_first_node_in_group(&"underdeep") as Underdeep
		if _ud and _ud.is_prepared and _ud.inside and get_first_node_in_group(&"loading_screen") == null:
			break
	if _ud == null or not _ud.inside:
		_check(false, "into the dungeon")
		_ud = null
		return
	await _frames(30)
	var near := _party.members.all(func(c: Companion) -> bool: return c.global_position.distance_to(_player.global_position) < 8.0)
	_check(_ud.party_size == 5 and near, "they come with you into the Underdeep, sized for a party of %d" % _ud.party_size)


func _pack() -> void:
	print("[party] ---- a trash pack")
	var pack := _ud.find_child("Pack_1", true, false) as Node3D
	var mobs := pack.find_children("*", "EnemyDrone", true, false)
	_put_player(_ud.marker("DungeonEntrance").global_position)
	await _frames(30)
	var first := mobs[0] as EnemyDrone
	var first_name := first.enemy_name
	# /party focus on one of them
	Chat.instance().submit("/party focus %s" % first.enemy_name.split(" ")[0])
	var focus_ok := _party.focus_target == first or (_party.focus_target != null and (_party.focus_target as EnemyDrone).enemy_name == first_name)
	_put_player(NavigationServer3D.map_get_closest_point(_ud.nav_map(), _toward(first.global_position, _player.global_position, 16.0)))
	Targeting.instance().select_target(first)
	(_player.get("abilities") as AbilitySystem).start_auto_attack()
	var t0 := 0
	while t0 < 60 * 90 and mobs.any(func(e: Variant) -> bool: return is_instance_valid(e) and not (e as EnemyDrone).is_dead()):
		await physics_frame
		t0 += 1
		_fortify()
		_keep_shooting(mobs)
	var cleared := mobs.all(func(e: Variant) -> bool: return not is_instance_valid(e) or (e as EnemyDrone).is_dead())
	for e in mobs:
		if is_instance_valid(e) and not (e as EnemyDrone).is_dead():
			var m := e as EnemyDrone
			print("[party]     left: %s %s hp %.0f/%.0f state %d at %.1f m from you, burrowed/immune %s" % [m.name, m.enemy_type, m.health, m.max_health, m.state,
				m.global_position.distance_to(_player.global_position), m.immune])
	var down := _party.members.filter(func(c: Companion) -> bool: return c.is_dead()).size()
	var taunts := int(_role("tank").brain.counts.get("taunt", 0))
	_check(focus_ok and cleared and down == 0, "the party clears the first pack (%d mobs) in %.0f s, nobody down; /party focus put them on the %s; the tank taunted %d times" % [
		mobs.size(), t0 / 60.0, first_name, taunts])
	Chat.instance().submit("/party focus")
	await _frames(60 * 7)


func _boss(id: String) -> void:
	var f: BossEncounter = _ud.encounters[id]
	print("[party] ---- %s" % f.display_name())
	# the trash on the way goes (other checks fight it); the party is put at the door with you
	for e in _ud.mobs():
		if e.get_parent() and String(e.get_parent().name).begins_with("Pack_"):
			e.immune = false
			e.take_damage(999999.0, false, _player)
	await _frames(10)
	var door: Vector3 = f.seals[0].global_position if not f.seals.is_empty() else f.arena_center
	var spot := _toward(f.arena_center, door, f.arena_radius * 0.75)
	spot = NavigationServer3D.map_get_closest_point(_ud.nav_map(), spot)
	_put_player(spot)
	await _frames(30)
	for c in _party.members:
		c.teleport(spot + Vector3(randf_range(-1.5, 1.5), 0.3, randf_range(-1.5, 1.5)))
		if c.is_dead():
			c.revive(1.0)
		c.heal(c.max_health)
		c.brain.counts.clear()
		c.hits_by.clear()
	await _frames(20)
	var boss := f.boss
	_wipes = 0
	if not f.wiped.is_connected(_on_wipe):
		f.wiped.connect(_on_wipe)
	Targeting.instance().select_target(boss)
	(_player.get("abilities") as AbilitySystem).start_auto_attack()
	boss.take_damage(1.0, false, _player)
	var ticks := 0
	var tank_held := 0
	var fighting := 0
	var deaths := {}
	var low_seen := 1.0
	while ticks < int(FIGHT_LIMIT * 60) and is_instance_valid(boss) and not boss.is_dead():
		await physics_frame
		ticks += 1
		if not is_instance_valid(boss) or boss.is_dead():
			break
		_fortify()
		_put_back_if_far(spot)
		Targeting.instance().select_target(boss)
		(_player.get("abilities") as AbilitySystem).start_auto_attack()
		if f.stage == BossEncounter.Stage.FIGHTING:
			fighting += 1
			if boss.current_target() == _role("tank"):
				tank_held += 1
		for c in _party.members:
			if c.is_dead() and not deaths.has(c.spec):
				deaths[c.spec] = ticks / 60.0
			low_seen = minf(low_seen, c.get_health_fraction())
		if _trace and ticks % 600 == 0:
			_print_trace(boss)
	var dead := f.stage == BossEncounter.Stage.DEFEATED
	var sum := {}
	for c in _party.members:
		for k in c.brain.counts:
			sum[k] = int(sum.get(k, 0)) + int(c.brain.counts[k])
	var heals := 0
	for k in sum:
		if k in ["Mending Pulse", "Nano Beam", "Triage", "Suture", "Lifebloom", "Regen Field", "Nanite Ward", "Triage Protocol", "Mass Mend"]:
			heals += int(sum[k])
	var held := float(tank_held) / maxf(fighting, 1)
	print("[party]        %s: %.0f s, deaths %s, tank held it %.0f%%, did %s" % [f.display_name(), ticks / 60.0, deaths, held * 100.0, sum])
	var mech := true
	var mech_text := ""
	match id:
		"warden":
			var swept := int(f.counts.get("quarantine_sweep", 0)) > 0
			var purged := int(f.counts.get("purge_protocol", 0)) > 0
			mech = (not swept or int(sum.get("jump", 0)) >= 1) and (not purged or int(sum.get("safe_spot", 0)) >= 1)
			mech_text = "jumped the sweep %d times, went to the green grates %d times, %d interrupts" % [int(sum.get("jump", 0)), int(sum.get("safe_spot", 0)), int(sum.get("interrupt", 0))]
		"matron":
			var burned := int(f.counts.get("acid_spray_hit", 0))
			mech = int(f.counts.get("hatch", 0)) < maxi(int(f.counts.get("egg_sacs", 0)), 1) and (burned == 0 or int(sum.get("cleanse", 0)) >= 1)
			mech_text = "%d egg sacs called, %d hatched; acid on %d of them, %d cleanses" % [int(f.counts.get("egg_sacs", 0)), int(f.counts.get("hatch", 0)),
				burned, int(sum.get("cleanse", 0))]
		"maw":
			var roar_hits := 0
			var who := PackedStringArray()
			for c in _party.members:
				roar_hits += int(c.hits_by.get("Devouring Roar", 0))
				if c.hits_by.has("Devouring Roar"):
					who.append("%s x%d" % [c.spec, int(c.hits_by["Devouring Roar"])])
			print("[party]     roar hits: ", who)
			var roars := int(f.counts.get("devouring_roar", 0))
			mech = roars == 0 or (int(sum.get("safe_spot", 0)) >= 1 and roar_hits <= roars)
			mech_text = "%d roars: they hid behind the pillars (%d runs to them), %d roar hits on them" % [roars, int(sum.get("safe_spot", 0)), roar_hits]
	_check(dead and _wipes == 0 and deaths.size() <= 1 and held >= 0.6 and (heals >= 3 or low_seen > 0.7) and mech,
		"the party kills %s (%s) in %.0f s, no wipe (%d wipes; %d of 4 went down, the lowest at %.0f%%; the tank held it %.0f%% of the fight; %d heals); %s" % [
			f.display_name(), "dead" if dead else "ALIVE", ticks / 60.0, _wipes, deaths.size(), low_seen * 100.0, held * 100.0, heals, mech_text])
	await _frames(60 * 7)


func _dismiss() -> void:
	print("[party] ---- /party dismiss")
	Chat.instance().submit("/party dismiss")
	await _frames(3)
	_check(CompanionParty.instance(self) == null or CompanionParty.instance(self).is_queued_for_deletion(), "/party dismiss: they go")
	_check(Party.members(self).size() == 1, "the party is you again")


# ------------------------------------------------------------------ helpers

func _on_wipe() -> void:
	_wipes += 1
	var f := _ud.encounters["maw"] as BossEncounter
	for k in _ud.encounters:
		if (_ud.encounters[k] as BossEncounter).boss and (_ud.encounters[k] as BossEncounter).counts.size() > 0:
			f = _ud.encounters[k]
	print("[party]     WIPE: boss state %d, %.1f m from the centre (r %.0f); party at %s" % [f.boss.state,
		Vector2(f.boss.global_position.x - f.arena_center.x, f.boss.global_position.z - f.arena_center.z).length(), f.arena_radius,
		Party.alive(self).map(func(n: Node3D) -> String: return "%.0f" % Vector2(n.global_position.x - f.arena_center.x, n.global_position.z - f.arena_center.z).length())])


func _print_trace(boss: EnemyDrone) -> void:
	print("[party]   trace boss %.0f/%.0f on %s, state %d, wipes %d" % [boss.health, boss.max_health,
		boss.current_target().name if boss.current_target() else "-", boss.state, _wipes])
	for c in _party.members:
		var t := c.combat_target()
		print("[party]     %-10s hp %4.0f/%4.0f res %3.0f  d %4.1f  target %-22s cast %s auto %s moving %s" % [c.spec, c.health, c.max_health,
			c.resource.current, c.global_position.distance_to(boss.global_position), (t.name if t else "-"),
			c.abilities.is_casting(), c.abilities.auto_attack_enabled, c.moving()])



func _role(r: String) -> Companion:
	for c in _party.members:
		if c.role == r:
			return c
	return null


## The player keeps shooting whatever's left of `mobs`.
func _keep_shooting(mobs: Array) -> void:
	var t := Targeting.instance().current_target
	if t == null or not is_instance_valid(t) or (t as EnemyDrone).is_dead():
		for e in mobs:
			if is_instance_valid(e) and not (e as EnemyDrone).is_dead():
				Targeting.instance().select_target(e)
				break
	(_player.get("abilities") as AbilitySystem).start_auto_attack()


func _put_back_if_far(spot: Vector3) -> void:
	if _player.global_position.distance_to(spot) > 6.0:
		_player.global_position = spot + Vector3.UP * 0.2


func _fortify() -> void:
	_player.set("max_health", 100000.0)
	_player.set("health", 100000.0)


func _put_player(at: Vector3) -> void:
	_player.global_position = at + Vector3.UP * 0.2
	_player.set("velocity", Vector3.ZERO)
	_fortify()


static func _toward(a: Vector3, b: Vector3, dist: float) -> Vector3:
	var d := b - a
	d.y = 0.0
	return a + d.normalized() * dist


func _chat_has(text: String) -> bool:
	return Chat.instance().history.any(func(m: Dictionary) -> bool: return String(m.get("text", "")).contains(text))


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _check(cond: bool, what: String) -> void:
	_checks += 1
	print("[party] %s %s" % ["  ok  " if cond else "  FAIL", what])
	if not cond:
		_ok = false
