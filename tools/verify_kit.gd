extends SceneTree
## General kit check (headless): godot --headless --path . -s res://tools/verify_kit.gd
## The Classic-style class kits, levels 1-40 (data/classes.json abilities; docs/ABILITIES.md):
##   data      each class's kit is exactly the designed list (names and levels), something new (an ability or a rank)
##             at least every 3 levels from 2 to 40, core damage / heal ranks every 6-8 levels up to the cap with the
##             amount, the price and (Energy / Focus) the cost rising; prices on the trainer curve; every ability has
##             an icon, a tooltip and a line in docs/ABILITIES.md; no general ability shares a name with a spec ability
##             or a talent; every class has a party buff
##   trainer   only level-1 first ranks are known at the start; the trainer lists the class kit and its ranks, sells
##             them for Credits (level-gated, once); a level-up names what's new at the trainer; learning a rank puts it
##             on the bar in place of the rank before it; the spellbook shows the best rank, "Show all ranks" every one;
##             a lower rank can still be dragged to the bar and cast (downranking; ranks share their cooldown); the bar
##             saves a kept lower rank by its rank key
##   abilities every new ability does what it says, in an arena on the dunes (Soldier, Corpsman, Operator in turn)
##   specs     the reconciled overlaps: Plasma Bash doesn't interrupt (Disrupt does), Cryo Round out-slows Rimeshot,
##             Flash Freeze out-holds Flashbang, Mending Pulse heals as well as Nanite Ward's absorb; talents renamed
##   saves     a version-5 save keeps the class abilities its level had unlocked (now trained)

const SPOT := Vector3(-60, 0, -30)        # open dunes on the navmesh, 20 m off the station's north-west corner (verify_mob_ai)
const KIT := {
	"soldier": [["Attack", 1], ["Crush", 1], ["Plasma Bash", 1], ["Battle Cry", 2], ["Breach Charge", 4], ["Lacerate", 4], ["Shockwave", 6],
		["Hobble", 8], ["Disrupt", 10], ["Second Wind", 12], ["Intimidating Roar", 14], ["Counterstrike", 16], ["Grit", 18], ["Cleave", 20],
		["Rally", 24], ["Berserk Protocol", 30], ["Hurl", 36]],
	"corpsman": [["Attack", 1], ["Nano Beam", 1], ["Pulse", 1], ["Toxin Dart", 2], ["Nanite Ward", 4], ["Triage", 4], ["Neural Boost", 6],
		["Mask Signature", 6], ["Regen Field", 8], ["Neural Jolt", 8], ["Purge", 10], ["Adrenal Boost", 12], ["Sedate", 14], ["Synapse Spike", 16],
		["Resuscitate", 18], ["Nanite Swarm", 20], ["Synthesize Rations", 22], ["Emergency Protocol", 26], ["Mass Mend", 30], ["Overflow", 36]],
	"operator": [["Attack", 1], ["Rail Shot", 1], ["Combat Knife", 2], ["Hotshot", 4], ["Target Acquired", 6], ["Mark Target", 6],
		["Tactical Uplink", 6], ["Rimeshot", 8], ["Disruptor Round", 10], ["Sidewinder", 10], ["Flashbang", 12], ["Holo-Decoy", 14],
		["Scatter Shot", 16], ["Camo Field", 18], ["Snare Trap", 20], ["Volley", 24], ["Adrenal Stim", 28], ["Overwatch", 36]],
}
const CORE_TYPES := ["damage", "damage_over_time", "heal", "heal_over_time", "aoe_damage", "chain_heal"]

var _ok := true
var _scene: Node3D
var _player
var _ab: AbilitySystem
var _ql: QuestLog
var _enemies: Node

const TestEnv := preload("res://tools/test_env.gd")


## A stand-in party member / fallen ally (there are no others in the game yet): health, heal(), an AbilitySystem, and
## revive() while is_dead().
class TestAlly extends CharacterBody3D:
	var health := 50.0
	var max_health := 100.0
	var dead := false
	var display_name := "Test Ally"
	var abilities: AbilitySystem
	var stats: PlayerStats
	var resource: ResourcePool

	func _ready() -> void:
		add_to_group(&"allies")
		stats = PlayerStats.new("soldier")
		resource = ResourcePool.new(stats.resource_data(), 100.0)
		abilities = AbilitySystem.new()
		abilities.caster = self
		add_child(abilities)

	func heal(amount: float) -> void:
		if not dead:
			health = minf(health + amount, max_health)

	func is_dead() -> bool:
		return dead

	func revive(fraction: float) -> void:
		dead = false
		health = max_health * fraction


func _initialize() -> void:
	if not TestEnv.start(self, "verify_kit"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	Guard3D.stand_down = true
	for i in 30:
		await physics_frame
	_ql = QuestLog.instance()
	_ql.reset()
	_player = _scene.get_node("TestPlayer3D")
	_ab = _player.abilities
	_enemies = _scene.get_node("Enemies")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	for camp in get_nodes_in_group(&"enemy_camp"):
		camp.queue_free()
	for e in get_nodes_in_group(&"enemies"):
		e.queue_free()
	var map := _scene.get_world_3d().navigation_map
	while NavigationServer3D.map_get_iteration_id(map) == 0:
		await physics_frame
	_data()
	await _trainer()
	await _soldier()
	await _corpsman()
	await _operator()
	await _specs()
	_saves()
	print("[kit] all ok: ", _ok)
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ data

func _data() -> void:
	print("[kit] ---- data")
	var md := FileAccess.get_file_as_string("res://docs/ABILITIES.md")
	var spec_names := {}
	var talent_names := {}
	for cls in KIT:
		for a: Ability in PlayerStats.new(cls).spec_abilities():
			spec_names[a.ability_name] = true
		for spec in Talents.trees_for(cls):
			for n: Dictionary in Talents.tree(spec).get("nodes", []):
				if not n.has("ability"):
					talent_names[String(n.name)] = true
	for cls: String in KIT:
		var ps := PlayerStats.new(cls)
		var all := ps.class_abilities()
		var firsts := all.filter(func(a: Ability) -> bool: return a.rank == 1)
		var got := firsts.map(func(a: Ability) -> Array: return [a.ability_name, a.unlock_level])
		got.sort_custom(func(x: Array, y: Array) -> bool: return x[1] < y[1] or (x[1] == y[1] and x[0] < y[0]))
		var want: Array = KIT[cls].duplicate()
		want.sort_custom(func(x: Array, y: Array) -> bool: return x[1] < y[1] or (x[1] == y[1] and x[0] < y[0]))
		_check(got == want, "%s: the kit is exactly the designed %d abilities at their levels%s" % [cls, want.size(), "" if got == want else " (got %s)" % [got]])
		var levels := {}
		for a: Ability in all:
			if a.unlock_level > 1:
				levels[a.unlock_level] = true
		var gap := 0
		var last := 1
		for lv in range(2, 41):
			if levels.has(lv):
				gap = maxi(gap, lv - last)
				last = lv
		gap = maxi(gap, 40 - last)
		_check(gap <= 3, "%s: something new at the trainer at least every 3 levels from 2 to 40 (widest gap %d, %d levels with something)" % [cls, gap, levels.size()])
		var bad_ranks := PackedStringArray()
		var bad_price := PackedStringArray()
		for a: Ability in firsts:
			var ranks := all.filter(func(b: Ability) -> bool: return b.ability_name == a.ability_name)
			if not a.is_free() and a.train_cost != _price(a.unlock_level):
				bad_price.append(a.ability_name)
			if CORE_TYPES.has(a.type) and ranks.size() > 1:
				for i in range(1, ranks.size()):
					var lo: Ability = ranks[i - 1]
					var hi: Ability = ranks[i]
					var step := hi.unlock_level - lo.unlock_level
					var stronger := hi.amount > lo.amount and hi.train_cost > lo.train_cost and hi.train_cost == _price(hi.unlock_level)
					var dearer: bool = ps.resource_data().get("refill_type", "") == "build" or lo.cost <= 0.0 or hi.cost > lo.cost
					if step < 6 or step > 8 or not stronger or not dearer or hi.max_rank != ranks.size():
						bad_ranks.append("%s r%d" % [a.ability_name, hi.rank])
				if 40 - (ranks.back() as Ability).unlock_level > 8:
					bad_ranks.append("%s stops at %d" % [a.ability_name, (ranks.back() as Ability).unlock_level])
		_check(bad_ranks.is_empty(), "%s: core damage / heal ranks every 6-8 levels to the cap, each stronger, dearer and (Energy / Focus) costlier%s" % [cls, "" if bad_ranks.is_empty() else " BAD: %s" % ", ".join(bad_ranks)])
		_check(bad_price.is_empty(), "%s: prices on the trainer curve (1.2 x level^2, to 5)%s" % [cls, "" if bad_price.is_empty() else " BAD: %s" % ", ".join(bad_price)])
		var no_icon := PackedStringArray()
		var no_doc := PackedStringArray()
		var no_tip := PackedStringArray()
		var clash := PackedStringArray()
		for a: Ability in firsts:
			if a.icon_texture == null or not ResourceLoader.exists("res://assets/icons/abilities/%s.png" % UIIcons.slug(a.ability_name)):
				no_icon.append(a.ability_name)
			if not md.contains("**%s**" % a.ability_name):
				no_doc.append(a.ability_name)
			if a.tooltip_lines(ps, ps.resource_name(), 40).size() < 3 or a.description == "":
				no_tip.append(a.ability_name)
			if spec_names.has(a.ability_name) or talent_names.has(a.ability_name):
				clash.append(a.ability_name)
		_check(no_icon.is_empty() and no_tip.is_empty(), "%s: every ability has its icon and a tooltip%s" % [cls, "" if no_icon.is_empty() and no_tip.is_empty() else " BAD: %s %s" % [no_icon, no_tip]])
		_check(no_doc.is_empty(), "%s: every ability is in docs/ABILITIES.md%s" % [cls, "" if no_doc.is_empty() else " missing: %s" % ", ".join(no_doc)])
		_check(clash.is_empty(), "%s: no general ability shares a name with a spec ability or a talent%s" % [cls, "" if clash.is_empty() else " clash: %s" % ", ".join(clash)])
		_check(firsts.any(func(a: Ability) -> bool: return a.target_type == "party"), "%s: has a party buff (%s)" % [cls,
			", ".join(PackedStringArray(firsts.filter(func(a: Ability) -> bool: return a.target_type == "party").map(func(a: Ability) -> String: return a.ability_name)))])


static func _price(level: int) -> int:
	return 0 if level <= 1 else int(5 * roundf((1.2 * level * level + 10) / 5.0))


# ------------------------------------------------------------------ trainer, ranks, spellbook, bar

func _trainer() -> void:
	print("[kit] ---- trainer, ranks, spellbook, bar")
	_ql.reset()
	_player.set_class("soldier")
	await physics_frame
	var known := _ab.known.map(func(a: Ability) -> String: return a.train_key())
	_check(known == ["Attack", "Crush", "Plasma Bash"], "a new Soldier knows only the level-1 first ranks: %s" % [known])
	var msgs: Array = []
	var grab := func(text: String, _kind: String) -> void: msgs.append(text)
	_ql.notify.connect(grab)
	_ql.grant(PlayerStats.xp_for_level(8), 0)
	await physics_frame
	_ql.notify.disconnect(grab)
	var told: Array = msgs.filter(func(t: String) -> bool: return t.begins_with("New at your trainer"))
	var says_all: bool = not told.is_empty() and ["Battle Cry", "Breach Charge", "Lacerate", "Shockwave", "Hobble", "Plasma Bash (Rank 2)", "Crush (Rank 2)"].all(
		func(n: String) -> bool: return told.any(func(t: String) -> bool: return t.contains(n)))
	_check(says_all and told.all(func(t: String) -> bool: return t.contains("(Kael)")), "levelling 1 -> 8 names what's new at the trainer: %s" % [told])
	var kael := _npc("NPC_Kael")
	var tw: TrainerWindow = get_first_node_in_group(&"trainer_window")
	_check(kael != null and tw != null and tw.open(kael), "Kael's trainer window opens")
	if tw == null or kael == null:
		return
	var rows := tw.rows()
	var keys := rows.map(func(r: Dictionary) -> String: return String(r.ability))
	_check(keys.has("Battle Cry") and keys.has("Crush (Rank 2)") and keys.has("Hurl") and keys.has("Shield Wall") and not keys.has("Crush"),
		"the trainer lists the class kit and its ranks (and the spec abilities), not what's known from the start (%d rows)" % rows.size())
	var why_hurl := ""
	for r in rows:
		if r.ability == "Hurl":
			why_hurl = r.problem
	_check(why_hurl == "Requires level 36", "level-gated: Hurl '%s'" % why_hurl)
	_ql.credits = 10
	_check(tw.learn("Battle Cry") == "Not enough Credits", "it costs Credits: refused at 10 cr")
	_ql.credits = 1000
	var place_crush := func() -> void:
		_ab.set_slot(1, _ab.find_ability("Crush"))
	place_crush.call()
	_check(tw.learn("Battle Cry") == "" and _ql.credits == 1000 - _price(2) and _ab.find_ability("Battle Cry") != null, "Battle Cry learned for %d cr" % _price(2))
	_check(tw.learn("Battle Cry") == "Already learned", "and only once")
	var r1: Ability = _ab.slots[1]
	_check(tw.learn("Crush (Rank 2)") == "", "Crush (Rank 2) learned for %d cr" % _price(8))
	var r2: Ability = _ab.slots[1]
	_check(r1.rank == 1 and r2 != null and r2.ability_name == "Crush" and r2.rank == 2 and r2.amount > r1.amount,
		"the new rank takes the old one's place on the bar (rank %d, %.1f -> rank %d, %.1f)" % [r1.rank, r1.amount, r2.rank if r2 else 0, r2.amount if r2 else 0.0])
	tw.close()
	var sb: Spellbook = get_first_node_in_group(&"spellbook")
	sb.toggle()
	sb.show_tab("class")
	var crushes := sb.entries().filter(func(e: Spellbook.SpellEntry) -> bool: return e.ability.ability_name == "Crush")
	_check(crushes.size() == 1 and (crushes[0] as Spellbook.SpellEntry).ability.rank == 2 and not crushes[0].locked,
		"the spellbook shows only the best rank by default (Crush rank %s)" % [crushes.map(func(e: Spellbook.SpellEntry) -> int: return e.ability.rank)])
	sb.show_all_ranks(true)
	crushes = sb.entries().filter(func(e: Spellbook.SpellEntry) -> bool: return e.ability.ability_name == "Crush")
	var ranks_shown := crushes.map(func(e: Spellbook.SpellEntry) -> int: return e.ability.rank)
	var lock_state := crushes.map(func(e: Spellbook.SpellEntry) -> bool: return e.locked)
	_check(ranks_shown == [1, 2, 3, 4, 5, 6] and lock_state == [false, false, true, true, true, true],
		"'Show all ranks' lists every rank: %s, learned ones draggable (%s)" % [ranks_shown, lock_state])
	var req := ""
	for e: Spellbook.SpellEntry in crushes:
		if e.ability.rank == 3:
			req = (e.find_child("Requirement", true, false) as Label).text
	_check(req == "From Kael at level 16 (%d cr)" % _price(16), "an unlearned rank says where and for how much: '%s'" % req)
	var drag: Variant = (crushes[0] as Spellbook.SpellEntry)._get_drag_data(Vector2.ZERO)
	_check(drag is Dictionary and _ab.set_slot(2, drag.ability) and (_ab.slots[2] as Ability).rank == 1, "a lower rank can be dragged to the bar (downranking)")
	sb.show_all_ranks(false)
	sb.close()
	await _place(SPOT)
	var dummy := await _spawn("sentry_drone", _player.global_position + Vector3(0, 0, -2.5), 8)
	_player.resource.set_current(100.0)
	_ab.gcd_remaining = 0.0
	Targeting.instance().select_target(dummy)
	var hp0: float = dummy.health
	var cast_r1 := _ab.try_use_ability(2)
	await physics_frame
	_check(cast_r1 and dummy.health < hp0 and _ab.cooldown_left(_ab.slots[1]) > 0.0, "the lower rank casts (%.0f damage), and the ranks share the cooldown" % (hp0 - dummy.health))
	var layout: Array = _ql.bar_layout_for("soldier")
	_check(layout[1] == "Crush" and layout[2] == "Crush (Rank 1)", "the bar saves the best rank by name, a kept lower rank by its rank key: %s" % [layout.slice(0, 4)])
	_ab.load_class(_player.stats)
	_check((_ab.slots[1] as Ability).rank == 2 and (_ab.slots[2] as Ability).rank == 1, "and loads them back")
	_ab.stop_auto_attack()
	dummy.queue_free()


# ------------------------------------------------------------------ Soldier

func _soldier() -> void:
	print("[kit] ---- Soldier")
	await _kit("soldier", 40)
	var p: Node3D = _player
	var m := await _spawn("sentry_drone", p.global_position + Vector3(0, 0, -3), 40)
	var might0: float = _player.stats.power
	_check(await _use("Battle Cry") and _player.stats.power > might0 and _ab.party_systems().size() == 1,
		"Battle Cry: +%.0f Might on you (and your party)" % (_player.stats.power - might0))
	var ally := TestAlly.new()
	_scene.add_child(ally)
	ally.add_to_group(&"party")
	ally.global_position = p.global_position + Vector3(2, 0, 0)
	await physics_frame
	_check(await _use("Battle Cry") and ally.abilities.buffs.any(func(b: Dictionary) -> bool: return b.ability.ability_name == "Battle Cry"),
		"Battle Cry reaches a party member within %.0f m" % AbilitySystem.PARTY_RANGE)
	ally.remove_from_group(&"party")
	# Breach Charge
	_check(not await _use("Breach Charge", m), "Breach Charge refused at 3 m (at least 8 m away)")
	var far := await _spawn("sentry_drone", p.global_position + Vector3(14, 0, 0), 40)
	_player.resource.set_current(0.0)
	var used := await _use("Breach Charge", far, false)
	_check(used and p.global_position.distance_to(far.global_position) < 3.5 and far.control_state().root > 0.0 and _player.resource.current >= 14.0,
		"Breach Charge: dashes 14 m to it (%.1f m left), roots it, +%.0f Rage" % [p.global_position.distance_to(far.global_position), _player.resource.current])
	far.queue_free()
	await _place(SPOT)
	m.global_position = _ground(p.global_position + Vector3(0, 0, -3))
	# Lacerate
	var hp := m.health
	_check(await _use("Lacerate", m) and _ab.get_dots_on_target(m).size() == 1, "Lacerate puts a bleed on the target")
	await _wait(3.2)
	_check(m.health < hp, "  and it ticks (%.0f)" % (hp - m.health))
	# Shockwave staggers
	_check(await _use("Shockwave") and m.debuff_value("attack_slow") >= 0.2, "Shockwave staggers: its attacks %.0f%% slower" % (m.debuff_value("attack_slow") * 100.0))
	# Hobble
	_check(await _use("Hobble", m) and m.control_state().slow > 0.0 and m.control_state().slow_amount >= 0.5, "Hobble slows it by %.0f%%" % (m.control_state().slow_amount * 100.0))
	# Disrupt (an interrupt on a casting Torchman)
	_check(await _interrupt_test("Disrupt"), "Disrupt interrupts the Torchman's Fire Grenade")
	await _place(SPOT)
	m.global_position = _ground(p.global_position + Vector3(0, 0, -3))
	# Second Wind
	_player.health = _player.max_health * 0.4
	var h0: float = _player.health
	_player.resource.set_current(30.0)
	_check(await _use("Second Wind", null, false) and _player.health > h0 and _player.resource.current <= 5.0 + 0.01,
		"Second Wind heals %.0f for %.0f Rage" % [_player.health - h0, 30.0 - _player.resource.current])
	# Intimidating Roar
	_check(await _use("Intimidating Roar") and is_equal_approx(m.debuff_value("weaken"), 0.2), "Intimidating Roar weakens the enemies round you (-%.0f%% damage)" % (m.debuff_value("weaken") * 100.0))
	m.attack_damage = 10.0
	var weak_hit := 0.0
	for i in 40:                                  # (a dodge or block doesn't count)
		_player.health = _player.max_health
		_ab._avoid_left = 0.0
		m._strike(_player)
		if _ab.avoid_window() <= 0.0 and _player.health < _player.max_health:
			weak_hit = _player.max_health - _player.health
			break
	var full_hit: float = 10.0 * (1.0 - _player.stats.armor_reduction()) * (1.0 - _ab.damage_reduction())
	_check(weak_hit > 0.0 and is_equal_approx(weak_hit, full_hit * 0.8), "  a weakened blow lands for %.1f (unweakened %.1f)" % [weak_hit, full_hit])
	m.attack_damage = 1.0
	# avoidance and Counterstrike
	_check(not await _use("Counterstrike", m), "Counterstrike refused without a dodge or block")
	_player.max_health = 1e7
	_player.health = 1e7
	var dodges := 0
	var blocks := 0
	for i in 4000:                                # (2% each: 400 rolls gave 8 +- 2.8 -- a floor of 8 passed by luck)
		var before: float = _player.health
		_ab._avoid_left = 0.0
		_player.take_damage(10.0, "Test", m, "physical")
		var lost: float = before - _player.health
		if lost <= 0.0:
			dodges += 1
		elif lost < 10.0 * (1.0 - _player.stats.armor_reduction()) * 0.9 and _ab.avoid_window() > 0.0:
			blocks += 1
	_check(dodges >= 45 and dodges <= 120 and blocks >= 45 and blocks <= 120, "Soldiers dodge (%d / 4000) and block (%d / 4000) physical blows (2%% each: 80 expected)" % [dodges, blocks])
	_player.refresh_stats()
	_player.health = _player.max_health
	_ab.on_avoid()
	_check(await _use("Counterstrike", m) and _ab.avoid_window() == 0.0, "Counterstrike lands after a dodge / block (and uses the opening up)")
	# Grit
	var dr0 := _ab.damage_reduction()
	_check(await _use("Grit") and _ab.damage_reduction() >= dr0 + 0.19, "Grit: %.0f%% less damage taken" % ((_ab.damage_reduction() - dr0) * 100.0))
	# Cleave
	var m2 := await _spawn("sentry_drone", m.global_position + Vector3(1.5, 0, 0), 40)
	var hp_a := m.health
	var hp_b := m2.health
	_check(await _use("Cleave", m) and m.health < hp_a and m2.health < hp_b, "Cleave hits the target and the enemy beside it")
	m2.queue_free()
	# Rally
	var max0: float = _player.max_health
	_player.health = max0 * 0.5
	var hr0: float = _player.health
	_check(await _use("Rally") and _player.max_health > max0 * 1.14 and _player.health > hr0 + max0 * 0.14,
		"Rally: max health %.0f -> %.0f, and the health to fill it" % [max0, _player.max_health])
	# Berserk Protocol
	_ab.apply_slow_debuff(0.5, 10.0, "Webbed")
	_player.resource.set_current(0.0)
	var slowed := _ab.speed_multiplier() < 0.9
	_check(slowed and await _use("Berserk Protocol", null, false) and _ab.speed_multiplier() > 0.99 and _player.resource.current >= 24.0,
		"Berserk Protocol frees you from a slow and gives %.0f Rage" % _player.resource.current)
	_ab.apply_slow_debuff(0.5, 10.0, "Webbed")
	_check(_ab.speed_multiplier() > 0.99, "  and no slow takes hold while it lasts")
	# Hurl
	var far2 := await _spawn("sentry_drone", p.global_position + Vector3(0, 0, 25), 40)
	var thp := far2.health
	_check(await _use("Hurl", far2) and far2.health < thp and float(far2.threat_table.get(_player.get_instance_id(), 0.0)) >= (thp - far2.health) * 1.9,
		"Hurl hits at 25 m with double threat (%.0f damage, %.0f threat)" % [thp - far2.health, float(far2.threat_table.get(_player.get_instance_id(), 0.0))])
	for n in [m, far2, ally]:
		if is_instance_valid(n):
			n.queue_free()


# ------------------------------------------------------------------ Corpsman

func _corpsman() -> void:
	print("[kit] ---- Corpsman")
	await _kit("corpsman", 40)
	var p: Node3D = _player
	var m := await _spawn("sentry_drone", p.global_position + Vector3(0, 0, -8), 40)
	var hp := m.health
	_check(await _use("Toxin Dart", m) and _ab.get_dots_on_target(m).size() == 1, "Toxin Dart poisons the target")
	await _wait(2.2)
	_check(m.health < hp, "  and it ticks (%.0f)" % (hp - m.health))
	_ab._dots.clear()                             # (its ticks would keep the drone fighting and interrupt the casts below)
	m.drop_aggro_on(_player)
	for f in 300:
		if m.state == EnemyDrone.State.IDLE:
			break
		await physics_frame
	Targeting.instance().clear_target()
	_check(await _use("Nanite Ward", null) and _player.shield.is_active(), "Nanite Ward: an absorb on you")
	var syn0: float = _player.stats.synapse
	_check(await _use("Neural Boost") and _player.stats.synapse > syn0, "Neural Boost: +%.0f Synapse (party)" % (_player.stats.synapse - syn0))
	m.add_threat(_player, 100.0)
	var th0 := float(m.threat_table[_player.get_instance_id()])
	_check(await _use("Mask Signature") and is_equal_approx(float(m.threat_table[_player.get_instance_id()]), th0 * 0.5), "Mask Signature halves your threat (%.0f -> %.0f)" % [th0, float(m.threat_table[_player.get_instance_id()])])
	var at_m := m.global_position
	m.queue_free()                                # (a drone with threat on you comes back for it: a fresh one for the rest)
	m = await _spawn("sentry_drone", at_m, 40)
	# Neural Jolt
	var j := await _spawn("sentry_drone", p.global_position + Vector3(16, 0, -2), 40)     # (out of the others' social range: a jolted mob is in the fight)
	_check(await _use("Neural Jolt", j) and j.is_asleep(), "Neural Jolt disorients it (asleep %.1f s)" % j.control_state().sleep)
	j.take_damage(1.0, false, null)                # (no source: a hit from you would pull its neighbours in too)
	_check(not j.is_asleep(), "  and any damage snaps it out of it")
	j.queue_free()
	# Purge (Rust Venom from a Rust Spinner's bite)
	var spinner := await _spawn("rust_widow", p.global_position + Vector3(1.5, 0, 0), 40)
	_player.health = _player.max_health
	_player.shield.clear()                        # (Nanite Ward would soak the venom)
	spinner._strike(_player)
	_check(_ab.has_debuff("poison"), "a Rust Spinner's bite leaves Rust Venom (poison) on you")
	var hv: float = _player.health
	await _wait(2.2)
	_check(_player.health < hv, "  which ticks (%.1f)" % (hv - _player.health))
	Targeting.instance().clear_target()
	_check(await _use("Purge", null) and not _ab.has_debuff("poison"), "Purge cleanses it")
	# Adrenal Boost already existed; Sedate: beasts / humanoids, not machines
	_check(not await _use("Sedate", m), "Sedate refused on a drone (machines don't sleep)")
	await _calm()
	_check(await _use("Sedate", spinner, true) and spinner.is_asleep() and spinner.control_state().sleep > 15.0, "Sedate puts a beast under (%.0f s)" % spinner.control_state().sleep)
	var rat := await _spawn("cinder_scavenger", p.global_position + Vector3(-4, 0, -6), 40)
	await _calm()
	_check(await _use("Sedate", rat, true) and rat.is_asleep(), "  and a humanoid (a Cinder Rat)")
	rat.take_damage(1.0, false, null)
	_check(not rat.is_asleep(), "  damage wakes it")
	spinner.queue_free()
	rat.queue_free()
	# Synapse Spike (cast)
	await _calm()
	hp = m.health
	_check(await _use("Synapse Spike", m, true) and m.health < hp - 20.0, "Synapse Spike: a %.0f-damage cast nuke" % (hp - m.health))
	# Nanite Swarm
	var m2 := await _spawn("sentry_drone", m.global_position + Vector3(2, 0, 0), 40)
	var a0 := m.health
	var b0 := m2.health
	_check(await _use("Nanite Swarm", m) and m.health < a0 and m2.health < b0, "Nanite Swarm eats at everything round the target")
	m2.queue_free()
	# Resuscitate / Synthesize Rations: out of combat only (a fresh drone: the old one's DoTs keep pulling it back in)
	m.queue_free()
	m = await _spawn("sentry_drone", p.global_position + Vector3(0, 0, -8), 40)
	m.add_threat(_player, 10.0)
	var ally := TestAlly.new()
	_scene.add_child(ally)
	ally.global_position = p.global_position + Vector3(2, 0, 2)
	ally.dead = true
	ally.health = 0.0
	await physics_frame
	Targeting.instance().select_target(ally)
	_check(not await _use("Resuscitate", ally), "Resuscitate refused in combat")
	_check(not await _use("Synthesize Rations", null), "Synthesize Rations refused in combat")
	m.drop_aggro_on(_player)
	await physics_frame
	Targeting.instance().select_target(ally)
	_check(await _use("Resuscitate", ally, true) and not ally.dead and ally.health > 30.0, "Resuscitate brings a fallen ally back (%.0f health)" % ally.health)
	ally.queue_free()
	var rations := _ql.bags.count_of("Ration Pack")
	Targeting.instance().clear_target()
	_check(await _use("Synthesize Rations", null, true) and _ql.bags.count_of("Ration Pack") == rations + 2, "Synthesize Rations makes two Ration Packs")
	var dr0 := _ab.damage_reduction()
	_check(await _use("Emergency Protocol") and _ab.damage_reduction() >= dr0 + 0.39, "Emergency Protocol: 40% less damage taken")
	_player.health = _player.max_health * 0.3
	var mh: float = _player.health
	_check(await _use("Mass Mend", null, true) and _player.health > mh, "Mass Mend heals you (and allies near you) for %.0f" % (_player.health - mh))
	_player.resource.set_current(10.0)
	var e0: float = _player.resource.current
	var started := await _use("Overflow", null, false, false)
	await _wait(6.3)
	_check(started and _player.resource.current >= e0 + 50.0 and not _ab.is_casting(), "Overflow channels %.0f Energy back over 6 s" % (_player.resource.current - e0))
	m.queue_free()


# ------------------------------------------------------------------ Operator

func _operator() -> void:
	print("[kit] ---- Operator")
	await _kit("operator", 40)
	var p: Node3D = _player
	var m := await _spawn("sentry_drone", p.global_position + Vector3(0, 0, -2.5), 40)
	var hp := m.health
	_check(await _use("Combat Knife", m) and m.health < hp, "Combat Knife slashes at melee range (%.0f)" % (hp - m.health))
	var vuln: float = _ab.find_ability("Mark Target").vulnerability
	_check(await _use("Mark Target", m) and vuln > 0.0 and is_equal_approx(m.debuff_value("vulnerability"), vuln), "Mark Target: it takes %.0f%% more damage" % (vuln * 100.0))
	hp = m.health
	m.take_damage(100.0, false, null)
	_check(is_equal_approx(hp - m.health, roundf(100.0 * (1.0 + vuln))), "  from everyone (100 -> %.0f)" % (hp - m.health))
	var crit0 := _ab.crit_chance()
	_check(await _use("Tactical Uplink") and is_equal_approx(_ab.crit_chance(), crit0 + 0.03), "Tactical Uplink: +3% crit (party)")
	_check(await _interrupt_test("Disruptor Round"), "Disruptor Round interrupts the Torchman's Fire Grenade")
	await _place(SPOT)
	m.global_position = _ground(p.global_position + Vector3(0, 0, -4))
	Targeting.instance().select_target(m)
	var from: Vector3 = p.global_position
	_check(await _use("Sidewinder", m) and from.distance_to(p.global_position) > 7.0 and m.global_position.distance_to(p.global_position) > m.global_position.distance_to(from) + 6.0,
		"Sidewinder leaps %.1f m straight back" % from.distance_to(p.global_position))
	await _place(SPOT)
	m.global_position = _ground(p.global_position + Vector3(0, 0, -4))
	_check(await _use("Flashbang", m) and m.control_state().freeze > 0.9, "Flashbang stuns it (%.1f s)" % m.control_state().freeze)
	# Scatter Shot: the one in front is knocked back, the one behind isn't hit
	var behind := await _spawn("sentry_drone", p.global_position + Vector3(0, 0, 4), 40)
	var front0 := m.global_position.distance_to(p.global_position)
	var bh := behind.health
	_check(await _use("Scatter Shot", m) and m.global_position.distance_to(p.global_position) > front0 + 3.0 and is_equal_approx(behind.health, bh),
		"Scatter Shot knocks back what's in front (%.1f -> %.1f m) and spares what's behind" % [front0, m.global_position.distance_to(p.global_position)])
	behind.queue_free()
	# Snare Trap
	m.global_position = _ground(p.global_position + Vector3(0, 0, -10))
	await physics_frame
	_check(await _use("Snare Trap", m) and _ab.traps().size() == 1, "Snare Trap set at its feet")
	await _wait(1.3)
	_check(m.control_state().root > 2.0 and _ab.traps().is_empty(), "  it springs and roots it (%.1f s)" % m.control_state().root)
	# Volley (channel)
	var m2 := await _spawn("sentry_drone", m.global_position + Vector3(2, 0, 0), 40)
	var a0 := m.health
	var b0 := m2.health
	var ticks_hp: Array = []
	var ok_v := await _use("Volley", m, false)
	for k in 5:
		await _wait(1.0)
		ticks_hp.append(a0 - m.health)
	var steps := 0
	for k in range(1, ticks_hp.size()):
		steps += int(ticks_hp[k] > ticks_hp[k - 1])
	_check(ok_v and m2.health < b0 and ticks_hp[1] > 0.0 and steps >= 2 and not _ab.is_casting(),
		"Volley rains on the area every second while channelled (%s), then ends" % [ticks_hp.map(func(x: float) -> int: return roundi(x))])
	m2.queue_free()
	# Adrenal Stim
	var cast0 := _ab.cast_duration(_ab.find_ability("Rail Shot"))
	var aa0 := _ab.attack_interval()
	_check(await _use("Adrenal Stim") and _ab.cast_duration(_ab.find_ability("Rail Shot")) < cast0 * 0.85 and _ab.attack_interval() < aa0 * 0.85,
		"Adrenal Stim: casts %.2f -> %.2f s, attacks %.2f -> %.2f s" % [cast0, _ab.cast_duration(_ab.find_ability("Rail Shot")), aa0, _ab.attack_interval()])
	crit0 = _ab.crit_chance()
	_check(await _use("Overwatch") and _ab.crit_chance() >= crit0 + 0.49, "Overwatch: +50% crit")
	m.queue_free()
	await physics_frame
	# Camo Field: an idle mob in aggro range doesn't notice you; attacking ends it
	await _place(SPOT)
	var watcher := await _spawn("sentry_drone", p.global_position + Vector3(0, 0, -20), 40)
	watcher.aggro_radius = 12.0                   # (spawned passive like the rest: this one should notice you)
	Targeting.instance().clear_target()
	_check(await _use("Camo Field") and _ab.is_stealthed(), "Camo Field stealths you (out of combat)")
	_player.global_position = _ground(watcher.global_position + Vector3(0, 0, 5)) + Vector3.UP * 0.05
	await _wait(1.0)
	_check(watcher.state == EnemyDrone.State.IDLE, "  an idle drone 5 m away doesn't notice you")
	_check(await _use("Mark Target", watcher) and not _ab.is_stealthed(), "  using an ability ends it")
	watcher.queue_free()


# ------------------------------------------------------------------ the reconciled spec abilities

func _specs() -> void:
	print("[kit] ---- general kit and spec routes")
	var find := func(cls: String, n: String) -> Ability:
		var ps := PlayerStats.new(cls)
		for a: Ability in ps.class_abilities() + ps.spec_abilities():
			if a.ability_name == n and a.rank == 1:
				return a
		return null
	var bash: Ability = find.call("soldier", "Plasma Bash")
	var disrupt: Ability = find.call("soldier", "Disrupt")
	_check(not bash.interrupts and disrupt.interrupts, "Plasma Bash no longer interrupts: Disrupt does")
	var rime: Ability = find.call("operator", "Rimeshot")
	var cryo: Ability = find.call("operator", "Cryo Round")
	_check(cryo.slow_amount > rime.slow_amount and cryo.slow_duration > rime.slow_duration, "Cryo Round (Suppressor) slows harder and longer than Rimeshot")
	var bang: Ability = find.call("operator", "Flashbang")
	var ff: Ability = find.call("operator", "Flash Freeze")
	_check(ff.freeze_duration > bang.freeze_duration, "Flash Freeze (Suppressor) holds longer than Flashbang (%.1f s vs %.1f s)" % [ff.freeze_duration, bang.freeze_duration])
	var ward: Ability = find.call("corpsman", "Nanite Ward")
	var mp: Ability = find.call("corpsman", "Mending Pulse")
	_check(mp.amount > ward.amount and mp.heal_on_cast > 0.0, "Mending Pulse absorbs more than Nanite Ward and heals too")
	var names := {}
	for spec in Talents.data().trees:
		for n: Dictionary in Talents.tree(spec).get("nodes", []):
			names[String(n.name)] = true
	_check(names.has("Undying Resolve") and names.has("Kill Zone") and not names.has("Second Wind") and not names.has("Overwatch"),
		"talents renamed where the kit took the name: Second Wind -> Undying Resolve, Overwatch -> Kill Zone")


# ------------------------------------------------------------------ saves

func _saves() -> void:
	print("[kit] ---- saves")
	var q := QuestLog.new()
	q.apply_save_dict({"version": 5, "xp": PlayerStats.xp_for_level(8), "player_class": "operator"})
	var op := ["Holo-Decoy", "Hotshot", "Target Acquired", "Rimeshot"].all(func(n: String) -> bool: return q.has_trained("operator", n))
	var corp := ["Triage", "Regen Field", "Adrenal Boost"].all(func(n: String) -> bool: return q.has_trained("corpsman", n))
	var q2 := QuestLog.new()
	q2.apply_save_dict({"version": 5, "xp": PlayerStats.xp_for_level(4)})
	_check(op and corp and q.has_trained("soldier", "Shockwave") and q2.has_trained("corpsman", "Triage") and not q2.has_trained("corpsman", "Regen Field")
			and q2.has_trained("operator", "Holo-Decoy") and _ql.to_save_dict().version == QuestLog.SAVE_VERSION,
		"a version-5 save keeps the class abilities its level had unlocked (level 8: all of them; level 4: Triage, Hotshot, Holo-Decoy)")
	q.free()
	q2.free()


# ------------------------------------------------------------------ helpers

## A fresh `cls` character at `level` who has trained the whole kit, full health and resource, in the arena.
func _kit(cls: String, level: int) -> void:
	_ql.reset()
	_player.set_class(cls)
	_ql.grant(PlayerStats.xp_for_level(level), 0)
	await physics_frame
	_ql.train_class_kit(cls, level)
	await physics_frame
	_ab.buffs.clear()
	_ab._sync_buff_stats()
	_player.health = _player.max_health
	await _place(SPOT)


## Uses the best rank of `ability_name` on `target` (null: no target) from slot 0, cooldown and GCD cleared and the
## resource topped up (`fill` false keeps it); waits out a cast bar (`wait_cast`). True if it went off.
func _use(ability_name: String, target: Node = null, wait_cast := true, fill := true) -> bool:
	var a := _ab.find_ability(ability_name)
	if a == null:
		print("[kit]   (not learned: %s)" % ability_name)
		return false
	_ab.slots[0] = a
	_ab.gcd_remaining = 0.0
	_ab.set_cooldown(a, 0.0)
	if fill and _player.resource.refill_type() != "build":
		_player.resource.set_current(_player.resource.maximum)
	elif fill and a.cost > _player.resource.current:
		_player.resource.set_current(100.0)
	_ab.stop_auto_attack()                        # (a weapon ability turns auto-attack on: it would keep shooting whatever is selected next)
	if target:
		Targeting.instance().select_target(target)
	var said: Array = []
	var grab := func(t: String) -> void: said.append(t)
	_ab.combat_warning.connect(grab)
	var ok := _ab.try_use_ability(0)
	_ab.combat_warning.disconnect(grab)
	if not ok and not said.is_empty():
		print("[kit]     (%s: %s)" % [ability_name, ", ".join(PackedStringArray(said))])
	if ok and wait_cast and a.cast_time > 0.0 and not a.channel:
		var cut: Array = []
		var on_cut := func(_ab_: Ability, reason: String) -> void: cut.append(reason)
		var log_: Array = []
		var on_msg := func(msg: Dictionary) -> void: log_.append(str(msg.get("text", msg)))
		_ab.cast_interrupted.connect(on_cut)
		Chat.instance().message_added.connect(on_msg)
		await _wait(_ab.cast_duration(a) + 0.1)
		_ab.cast_interrupted.disconnect(on_cut)
		Chat.instance().message_added.disconnect(on_msg)
		if not cut.is_empty():
			print("[kit]     (combat log: %s; fighting you: %s)" % [log_, get_nodes_in_group(&"enemies").filter(func(e: Node) -> bool: return e.has_threat_on(_player)).map(
				func(e: Node) -> String: return "%s %s %.1fm" % [e.name, EnemyDrone.State.keys()[e.state], (e as Node3D).global_position.distance_to(_player.global_position)])])
		ok = not _ab.is_casting() and cut.is_empty()
		if not cut.is_empty():
			print("[kit]     (%s interrupted: %s)" % [ability_name, ", ".join(PackedStringArray(cut))])
	_ab.stop_auto_attack()
	await physics_frame
	return ok


## `ability_name` against a Torchman in the middle of its Fire Grenade cast: true if it stopped it.
func _interrupt_test(ability_name: String) -> bool:
	await _place(SPOT)
	var torch := await _spawn("cinder_torchman", _player.global_position + Vector3(0, 0, -4.0), 40)
	torch._enter_aggro(_player, false)
	var casting := false
	for f in 600:
		await physics_frame
		if torch.is_casting() and torch._cast_elapsed > 0.2:
			casting = true
			break
	if casting and _player.global_position.distance_to(torch.global_position) > 4.5:
		_player.global_position = _ground(torch.global_position + (_player.global_position - torch.global_position).normalized() * 3.0) + Vector3.UP * 0.05
	var used := casting and await _use(ability_name, torch)
	var stopped := used and not torch.is_casting()
	torch.queue_free()
	await physics_frame
	return stopped


func _npc(id: String) -> Node:
	for n in get_nodes_in_group(&"npcs"):
		if String(n.get("npc_id")) == id:
			return n
	for n in _scene.find_children("*", "Node3D", true, false):
		if n.get("npc_id") != null and String(n.npc_id) == id:
			return n
	return null


func _spawn(type: String, at: Vector3, level := 1) -> EnemyDrone:
	var e := EnemySpawnPoint.create_enemy(type)
	e.name = "Kit_%s_%d" % [type, randi() % 100000]
	e.level = level
	e.position = _ground(at)
	_enemies.add_child(e)
	await physics_frame
	e.max_health = 1e6
	e.health = e.max_health
	e.aggro_radius = 0.0                          # passive until hit, and barely scratching: the abilities are on test
	e.attack_damage = 1.0
	_pin(e)
	return e


## Every mob out of the fight (threat wiped, idle) and none of our DoTs ticking: the next check starts clean.
func _calm() -> void:
	_ab._dots.clear()
	_ab.stop_auto_attack()
	for e: EnemyDrone in get_nodes_in_group(&"enemies"):
		e.threat_table.clear()
		if e.state == EnemyDrone.State.AGGRO or e.state == EnemyDrone.State.RETURNING:
			e._enter_idle()
	await physics_frame


func _pin(m: EnemyDrone) -> void:
	m._wander_target = m.spawn_position
	m._wander_timer = 1e6
	m.wander_radius = 0.01
	m.velocity = Vector3.ZERO


func _ground(at: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, at.y + 40, at.z), Vector3(at.x, at.y - 40, at.z), 1)
	var skip: Array[RID] = [_player.get_rid()]
	q.exclude = skip
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else at


func _place(p: Vector3) -> void:
	_player.global_position = _ground(p) + Vector3.UP * 0.05
	_player.velocity = Vector3.ZERO
	await physics_frame


func _wait(seconds: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _check(cond: bool, what: String) -> void:
	print("[kit]   %s %s" % ["ok  " if cond else "FAIL", what])

	_ok = _ok and cond
