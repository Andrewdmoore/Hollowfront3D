extends SceneTree
## The AI companion party (scripts/world/companion_party.gd, companion.gd, companion_brain.gd, ui/party_frames.gd), in
## outpost_test with a level-13 Operator:
##   party     who fills the group for each player spec (a Vanguard and a Biosmith unless you're one, damage dealers
##             for the rest, never your own spec); /party summons four at your level -- their spec's talents spent, gear
##             for the level (item level 13: what questing leaves you in -- Field-Tested, a Reclaimed weapon), their
##             class kits trained (the tank has Taunt, the healer her heals); the party frames show each one's name,
##             spec, health and resource; Party counts five
##   follow    they keep up with you, and come with you into the dungeon -- sized for five
##   resize    /party dismiss inside: the dungeon goes back to solo (an idle Skitter a fifth of its health); /party
##             again: sized for five once more
##   pack      the party clears the first trash pack, then the Carapace Guard's -- the tank takes what hits others,
##             nobody dies, K-7 next door left alone; then a trash pack and an elite's, each on its own, timed once: in
##             PACK_TIME and ELITE_TIME (TOLERANCE either side)
##   focus     /party focus <name> puts their damage on that enemy
##   bosses    you'd be fighting too: a fifth companion stands in for your damage (you only shoot from range, tough
##             enough to watch). The party kills each of the Underdeep's bosses ROUNDS times (a fresh instance each
##             round): the median kill in its KILL_TIME window (TOLERANCE either side), and that kill passing the rest --
##             every mechanic firing at least MECHANICS times: Containment Warden K-7 (they jump the sweep, stand on the green grates
##             in the purge, kill or kick the repair drones), the Brood Matron (egg sacs burst, acid cleansed), The Maw
##             (they hide behind the pillars from the roar -- it catches them two times in five at most --
##             pillars break, the ceiling at 50%, the enrage at 25%) -- the tank holding it, the healer healing (at
##             least the tank's health over the fight: it's needed), at most one down (The Maw: MAX_DOWN)
##   meter     each pull's damage and healing per member (CombatMeter) and each boss's mechanics, printed
##   dismiss   /party dismiss: they go, the frames go, the party is you again
## Run: godot --headless --path . -s res://tools/verify_party.gd

const TestEnv := preload("res://tools/test_env.gd")
const LEVEL := 13
## Game seconds a boss fight may take.
const FIGHT_LIMIT := 460.0
## How far past a target window (either side, a fraction of it) a time still passes: an AI party's pull varies by
## about a fifth run to run; the tuning aims at the middle of each window.
const TOLERANCE := 0.15
## Each boss is fought this many times (out and back into a fresh instance between): its kill time is the median
## run's, and that run must pass the rest of the boss's checks too. --rounds <n> for fewer.
const ROUNDS := 3
## How long each boss takes a level-13 party of five in questing gear (s, min / max): the Underdeep's tuning.
const KILL_TIME := {"warden": Vector2(180.0, 240.0), "matron": Vector2(180.0, 240.0), "maw": Vector2(240.0, 360.0)}
## A trash pack's pull (s; Pack_6, five Skitters) and an elite's (Pack_4, a Spitter Mother and a Spitter), each pulled
## on its own (the packs round it cleared first: none bleeds into the pull).
const PACK_TIME := Vector2(25.0, 45.0)
const ELITE_TIME := Vector2(45.0, 75.0)
## How many of the five may go down in a kill (the rest: one). The Maw is the last and hardest fight.
const MAX_DOWN := {"maw": 2}
## The fewest times each boss's mechanics fire in a kill (BossEncounter.counts).
const MECHANICS := {
	"warden": {"quarantine_sweep": 4, "lockdown_field": 4, "purge_protocol": 3, "repair_drones": 2},
	"matron": {"egg_sacs": 4, "brood_tunnel": 3, "acid_spray": 5},
	"maw": {"devouring_roar": 4, "pillar_shattered": 1, "ceiling_collapse": 1, "enrage": 1, "burrow": 3, "charge": 3},
}

var _ok := true
var _checks := 0
var _wipes := 0
## How many checks a full run makes.
const CHECKS := 16
var _scene: Node3D
var _player: Node3D
var _ud: Underdeep
var _party: CompanionParty
var _roar_hits_seen := 0


func _initialize() -> void:
	# (the generic watchdog is far too short: 3 bosses x ROUNDS fights of up to FIGHT_LIMIT, plus the packs and walks)
	if not TestEnv.start(self, "verify_party", "operator", true, 3.0 * ROUNDS * FIGHT_LIMIT + 1200.0):
		return
	_run()


## --trace: every 10 s of a fight, the boss's (an elite's) health and what each companion is doing; each roar hit; who
## pulled K-7 if anything did. --only warden|matron|maw|pack: one part.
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
	_stand_in()
	await _follow()
	await _dungeon()
	if _ud:
		await _resize()
		if _only == "" or _only == "pack":
			await _pack()
			await _elite_pack()
			await _timed_pull(4, ELITE_TIME, "an elite's pack")
			await _timed_pull(6, PACK_TIME, "a trash pack")
		var runs := {}
		var rounds := int(args[args.find("--rounds") + 1]) if args.has("--rounds") else ROUNDS
		for r in rounds:
			if r > 0 and runs.size() > 0:
				await _reenter()
				if _ud == null:
					break
			for id in ["warden", "matron", "maw"]:
				if _only == "" or _only == id:
					if not runs.has(id):
						runs[id] = []
					runs[id].append(await _boss(id))
		for id in runs:
			_judge(id, runs[id])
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


## You'd be fighting too: a fifth companion (a Suppressor, its gear like theirs) stands in for your damage, so the
## kills are a real party of five's (you stay out of it: shooting, made tough). The instance still counts five.
func _stand_in() -> void:
	if _party == null:
		return
	var c := Companion.new()
	c.setup("suppressor", LEVEL, _player, 1000 + 4 * 7919)
	_party.add_child(c)
	c.brain.set_slot("dps2")
	c.teleport(_player.global_position + Vector3(2.0, 0.3, -2.0))
	_party.members.append(c)


func _follow() -> void:
	print("[party] ---- follow")
	_player.global_position += Vector3(14.0, 0.5, 0.0)
	await _frames(60 * 6)
	var far := _party.members.map(func(c: Companion) -> float: return c.global_position.distance_to(_player.global_position))
	_check(far.all(func(d: float) -> bool: return d < 7.0), "they keep up with you (%s m)" % str(far.map(func(d: float) -> String: return "%.1f" % d)))


func _dungeon(check := true) -> void:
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
	if not check:
		return
	var near := _party.members.all(func(c: Companion) -> bool: return c.global_position.distance_to(_player.global_position) < 8.0)
	_check(_ud.party_size == 5 and near, "they come with you into the Underdeep, sized for a party of %d" % _ud.party_size)


func _on_k7_engaged() -> void:
	var k7: BossEncounter = _ud.encounters["warden"]
	print("[party]   trace K-7 ENGAGED: threat %s" % [k7.boss.threat_table.keys().map(func(id: int) -> String:
		var o := instance_from_id(id)
		return String(o.name) if o else "?")])
	for n in Party.members(self):
		print("[party]     %-22s inside %s  %.1f m from its middle, doorway %s, target %s" % [n.name, k7.inside(n.global_position), _flat(n.global_position, k7.arena_center),
			k7.in_doorway(n.global_position), (n as Companion).combat_target().name if n is Companion and (n as Companion).combat_target() else "-"])
		var q := PhysicsRayQueryParameters3D.create(k7.boss.aim_point(), n.global_position + Vector3.UP * 1.2, 1, [k7.boss.get_rid()])
		var h := k7.boss.get_world_3d().direct_space_state.intersect_ray(q)
		print("[party]       offset from the middle (%.1f, %.1f); rock between it and K-7: %s" % [n.global_position.x - k7.arena_center.x,
			n.global_position.z - k7.arena_center.z, (h.collider.name if not h.is_empty() else "none")])
		if n is Companion:
			var c := n as Companion
			print("[party]       dest %s (inside %s) anchor %s, pinned %s, casting %s, counts %s" % [c._dest, k7.inside(c._dest) if c._dest != Vector3.INF else false,
				c.brain._anchor, c.pinned, c.abilities.is_casting(), c.brain.counts])


func _resize() -> void:
	print("[party] ---- dismissed and summoned again inside")
	var mob := (_ud.find_child("Pack_6", true, false) as Node3D).get_child(0) as EnemyDrone
	var five := mob.max_health
	Chat.instance().submit("/party dismiss")
	await _frames(60)
	var solo := mob.max_health
	var solo_size := _ud.party_size
	Chat.instance().submit("/party")
	await _frames(10)
	_party = CompanionParty.instance(self)
	_stand_in()
	await _frames(60)
	_check(solo_size == 1 and is_equal_approx(solo * Underdeep.scaling(5).x, five) and _ud.party_size == 5 and is_equal_approx(mob.max_health, five)
		and _chat_has("re-sizes for your party") and _party != null and _party.members.size() == 5,
		"/party dismiss inside: sized for %d (an idle Skitter %.0f -> %.0f health); /party again: sized for %d (%.0f)" % [solo_size, five, solo, _ud.party_size, mob.max_health])


func _pack() -> void:
	print("[party] ---- a trash pack")
	if _trace:
		(_ud.encounters["warden"] as BossEncounter).engaged.connect(_on_k7_engaged)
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
	await _gather()
	Targeting.instance().select_target(first)
	(_player.get("abilities") as AbilitySystem).start_auto_attack()
	CombatMeter.reset()
	var t0 := 0
	while t0 < 60 * 200 and mobs.any(func(e: Variant) -> bool: return is_instance_valid(e) and not (e as EnemyDrone).is_dead()):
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
	print("[party]     meter: ", CombatMeter.report_text(t0 / 60.0))
	var down := _party.members.filter(func(c: Companion) -> bool: return c.is_dead()).size()
	var taunts := int(_role("tank").brain.counts.get("taunt", 0))
	var k7_alone := (_ud.encounters["warden"] as BossEncounter).stage == BossEncounter.Stage.WAITING
	_check(focus_ok and cleared and down == 0 and k7_alone, "the party clears the first pack (%d mobs) in %.0f s, nobody down, K-7 next door %s; /party focus put them on the %s; the tank taunted %d times" % [
		mobs.size(), t0 / 60.0, "left alone" if k7_alone else "PULLED", first_name, taunts])
	Chat.instance().submit("/party focus")
	if _trace:
		print("[party]   trace after the first pack: K-7 stage %d" % (_ud.encounters["warden"] as BossEncounter).stage)
	await _frames(60 * 7)


## The elite's pack (Pack_2: a Carapace Guard and two Skitters), pulled the same way.
func _elite_pack() -> void:
	print("[party] ---- an elite's pack")
	var pack := _ud.find_child("Pack_2", true, false) as Node3D
	var mobs := pack.find_children("*", "EnemyDrone", true, false)
	var elite: EnemyDrone = null
	for e in mobs:
		if (e as EnemyDrone).elite:
			elite = e
	# from where the first pack stood (the far side is K-7's hall: standing in it would pull K-7 too)
	_put_player(NavigationServer3D.map_get_closest_point(_ud.nav_map(), _ud.marker("TrashPack_1").global_position))
	await _gather()
	Targeting.instance().select_target(elite)
	(_player.get("abilities") as AbilitySystem).start_auto_attack()
	CombatMeter.reset()
	var t0 := 0
	var low := 1.0
	while t0 < 60 * 200 and mobs.any(func(e: Variant) -> bool: return is_instance_valid(e) and not (e as EnemyDrone).is_dead()):
		await physics_frame
		t0 += 1
		_fortify()
		_keep_shooting(mobs)
		for c in _party.members:
			low = minf(low, c.get_health_fraction())
		if _trace and t0 % 600 == 0:
			var k7: BossEncounter = _ud.encounters["warden"]
			print("[party]   trace K-7 stage %d threat %s, fight %.0f s" % [k7.stage, k7.boss.threat_table.keys().map(func(id: int) -> String:
				var o := instance_from_id(id)
				return String(o.name) if o else "?"), k7.fight_time])
			for e in mobs:
				if is_instance_valid(e) and not (e as EnemyDrone).is_dead():
					var m := e as EnemyDrone
					var fwd := -m.global_basis.z
					print("[party]   trace %s hp %.0f/%.0f on %s state %d stuck %d" % [m.enemy_type, m.health, m.max_health, m.current_target().name if m.current_target() else "-", m.state, m._stuck_count])
					if m.elite:
						for c in _party.members:
							var to := c.global_position - m.global_position
							to.y = 0.0
							print("[party]     %-10s d %4.1f angle %3.0f target %s clipped %s" % [c.spec, to.length(), rad_to_deg(Vector3(fwd.x, 0, fwd.z).angle_to(to)),
								c.combat_target().name if c.combat_target() else "-", c._clipped])
	var cleared := mobs.all(func(e: Variant) -> bool: return not is_instance_valid(e) or (e as EnemyDrone).is_dead())
	print("[party]     meter: ", CombatMeter.report_text(t0 / 60.0))
	var down := _party.members.filter(func(c: Companion) -> bool: return c.is_dead()).size()
	var k7_alone := (_ud.encounters["warden"] as BossEncounter).stage == BossEncounter.Stage.WAITING
	_check(cleared and down == 0 and k7_alone, "the party clears the %s's pack (%d mobs) in %.0f s, nobody down (the lowest at %.0f%%), K-7 %s" % [
		elite.enemy_name if is_instance_valid(elite) else "elite", mobs.size(), t0 / 60.0, low * 100.0, "left alone" if k7_alone else "PULLED"])
	await _frames(60 * 7)


## Pack_<k> pulled on its own (every other pack within 25 m of it cleared first), timed: in `window`, nobody down (an
## elite's: one at most); its meter printed.
func _timed_pull(k: int, window: Vector2, what: String) -> void:
	print("[party] ---- %s, timed (Pack_%d)" % [what, k])
	var pack := _ud.find_child("Pack_%d" % k, true, false) as Node3D
	for e in _ud.mobs():
		if e.get_parent() and String(e.get_parent().name).begins_with("Pack_") and e.get_parent() != pack 				and _flat(e.global_position, pack.global_position) < 25.0:
			e.immune = false
			e.take_damage(999999.0, false, _player)
	var mobs := pack.find_children("*", "EnemyDrone", true, false)
	if mobs.is_empty():
		_check(false, "%s: Pack_%d is there to pull" % [what, k])
		return
	var lead := mobs[0] as EnemyDrone
	var names := ", ".join(PackedStringArray(mobs.map(func(e: Node) -> String: return String((e as EnemyDrone).enemy_name))))
	await _frames(30)
	_put_player(NavigationServer3D.map_get_closest_point(_ud.nav_map(), _toward(lead.global_position, _ud.marker("DungeonEntrance").global_position, 15.0)))
	await _gather()
	Targeting.instance().select_target(lead)
	(_player.get("abilities") as AbilitySystem).start_auto_attack()
	CombatMeter.reset()
	var t0 := 0
	var low := 1.0
	var w := _widen(window)
	while t0 < int(w.y * 1.5 * 60) and mobs.any(func(e: Variant) -> bool: return is_instance_valid(e) and not (e as EnemyDrone).is_dead()):
		await physics_frame
		t0 += 1
		_fortify()
		_keep_shooting(mobs)
		for c in _party.members:
			low = minf(low, c.get_health_fraction())
	var secs := t0 / 60.0
	print("[party]     meter: ", CombatMeter.report_text(secs))
	var cleared := mobs.all(func(e: Variant) -> bool: return not is_instance_valid(e) or (e as EnemyDrone).is_dead())
	var down := _party.members.filter(func(c: Companion) -> bool: return c.is_dead()).size()
	var in_time := secs >= w.x and secs <= w.y
	var may_lose := 1 if window == ELITE_TIME else 0                # (an elite's pull can cost someone; a trash pack shouldn't)
	_check(cleared and in_time and down <= may_lose, "the party clears %s (%s) in %.0f s (%s: target %.0f-%.0f s, with the tolerance %.0f-%.0f), %d down (at most %d; the lowest at %.0f%%)" % [
		what, names, secs, "in time" if in_time else ("TOO FAST" if secs < w.x else "TOO SLOW"), window.x, window.y, w.x, w.y, down, may_lose, low * 100.0])
	await _frames(60 * 5)


## The party up with you (beside you, at full health), ready to pull.
func _gather() -> void:
	await _frames(60)
	for c in _party.members:
		if c.is_dead():
			c.revive(1.0)
		c.heal(c.max_health)
		c.teleport(_player.global_position + Vector3(randf_range(-1.5, 1.5), 0.3, randf_range(-1.5, 1.5)))
	await _frames(60)


## One kill of boss `id`: {secs, ok (every check but the kill time), text}.
func _boss(id: String) -> Dictionary:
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
		if c.resource.maximum > 100.0:                 # rested before the pull: a caster's pool full (Rage / Energy as they are)
			c.resource.set_current(c.resource.maximum)
		c.brain.counts.clear()
		c.hits_by.clear()
	await _frames(20)
	var boss := f.boss
	_wipes = 0
	if not f.wiped.is_connected(_on_wipe):
		f.wiped.connect(_on_wipe)
	Targeting.instance().select_target(boss)
	(_player.get("abilities") as AbilitySystem).start_auto_attack()
	CombatMeter.reset()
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
		if not _hide_with_party():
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
		if _trace and int(f.counts.get("roar_hit", 0)) != _roar_hits_seen:
			_roar_hits_seen = int(f.counts.get("roar_hit", 0))
			var who := PackedStringArray()
			var claimed := Vector3.INF
			var spots := 0
			for t in get_nodes_in_group(&"telegraph"):
				if t is Telegraph and (t as Telegraph).has_meta(&"shared"):
					spots += 1
					if int(t.get_meta(&"claimed", 0)) != 0:
						claimed = (t as Telegraph).global_position
			for c in _party.members:
				who.append("%s %.0f%% pinned %s moving %s d-boss %.0f d-claimed %.1f" % [c.spec, c.get_health_fraction() * 100.0, c.pinned, c.moving(),
					c.global_position.distance_to(boss.global_position), c.global_position.distance_to(claimed) if claimed != Vector3.INF else -1.0])
			who.append("%d spots" % spots)
			print("[party]   trace roar hit at %.0f s (enraged %s, %d roars): %s" % [f.fight_time, f.get("enraged"), int(f.counts.get("devouring_roar", 0)), ", ".join(who)])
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
	print("[party]     meter: ", CombatMeter.report_text(ticks / 60.0))
	print("[party]     mechanics: ", f.counts)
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
			for c in _party.members:
				print("[party]     %s was hit by %s" % [c.spec, c.hits_by])
			var roars := int(f.counts.get("devouring_roar", 0))
			# (two in five of the times one of them had to hide, at most: the enraged pairs, through the rockfall, catch
			# some -- the AI's roar dodging is its weakest; a person does better)
			mech = roars == 0 or (int(sum.get("safe_spot", 0)) >= 1 and roar_hits * 5 <= roars * _party.members.size() * 2)
			mech_text = "%d roars: they hid behind the pillars (%d runs to them), %d roar hits on them" % [roars, int(sum.get("safe_spot", 0)), roar_hits]
	var secs := ticks / 60.0
	var short := PackedStringArray()
	for k: String in MECHANICS[id]:
		if int(f.counts.get(k, 0)) < int(MECHANICS[id][k]):
			short.append("%s %d of %d" % [k, int(f.counts.get(k, 0)), int(MECHANICS[id][k])])
	var healer := _role("healer")
	var healed := float(CombatMeter.healing.get(healer.get_instance_id(), {}).get("amount", 0.0))
	var needed := healed >= _role("tank").max_health          # without the healer the tank would have gone down
	var ok: bool = dead and short.is_empty() and needed and _wipes == 0 and deaths.size() <= MAX_DOWN.get(id, 1) and held >= 0.6 and (heals >= 3 or low_seen > 0.7) and mech
	var text := "%s, no wipe (%d wipes; %d of 5 went down, the lowest at %.0f%%; the tank held it %.0f%% of the fight; %d heals, %.0f healing: %.1fx the tank's health%s); mechanics %s; %s" % [
		"dead" if dead else "ALIVE", _wipes, deaths.size(), low_seen * 100.0, held * 100.0, heals, healed, healed / _role("tank").max_health, "" if needed else " NOT NEEDED",
		"all fired enough" if short.is_empty() else "SHORT: " + ", ".join(short), mech_text]
	print("[party]     this kill: %.0f s, %s -- %s" % [secs, "ok" if ok else "NOT OK", text])
	await _frames(60 * 7)
	return {"secs": secs, "ok": ok, "text": text}


## Boss `id` judged on its median kill of `runs`: its time in KILL_TIME (with the TOLERANCE), the run's other checks
## passed.
func _judge(id: String, runs: Array) -> void:
	var sorted := runs.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.secs < b.secs)
	var med: Dictionary = sorted[sorted.size() / 2]
	var window: Vector2 = KILL_TIME[id]
	var w := _widen(window)
	var in_time: bool = med.secs >= w.x and med.secs <= w.y
	_check(in_time and med.ok, "the party kills %s: the median of %d kills %.0f s (%s: target %.0f-%.0f s, with the tolerance %.0f-%.0f; the kills %s); that kill: %s" % [
		(_ud.encounters[id] as BossEncounter).display_name() if _ud else id, runs.size(), med.secs,
		"in time" if in_time else ("TOO FAST" if med.secs < w.x else "TOO SLOW"), window.x, window.y, w.x, w.y,
		", ".join(PackedStringArray(runs.map(func(r: Dictionary) -> String: return "%.0f s%s" % [r.secs, "" if r.ok else " (not ok)"]))), med.text])


## `w` widened by TOLERANCE either side.
static func _widen(w: Vector2) -> Vector2:
	return Vector2(w.x * (1.0 - TOLERANCE), w.y * (1.0 + TOLERANCE))


## Out through the exit and back in: a fresh instance (every boss back) for the next round.
func _reenter() -> void:
	print("[party] ---- out, and back in to a fresh instance")
	var exit := _ud.find_child("ExitPortal", true, false) as DungeonPortal
	_put_player(exit.global_position)
	await _frames(10)
	exit.interact()
	await _frames(90)
	await _dungeon(false)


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


## The Maw's roar coming: you hide behind the pillar the party's making for (as a player would) -- standing on your own
## would crack a second pillar every roar. True while you're there.
func _hide_with_party() -> bool:
	for t in get_nodes_in_group(&"telegraph"):
		var s := t as Telegraph
		if s and s.has_meta(&"shared") and int(s.get_meta(&"claimed", 0)) != 0 and not s.is_queued_for_deletion():
			if _player.global_position.distance_to(s.global_position) > 0.8:
				_player.global_position = s.global_position + Vector3.UP * 0.2
			return true
	return false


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


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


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
