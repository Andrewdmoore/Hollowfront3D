extends SceneTree
## Class / stat / resource / ability check (headless): godot --headless --path . -s res://tools/verify_abilities.gd
## Uses its own save file (deleted afterwards). Runs every Operator ability on a test drone and checks:
##  - attributes (Might / Reflex / Vitality / Synapse) from class data + level growth + gear, max health, crit, Focus
##  - level gating and trainers: locked in the spellbook, can't go on the bar until the level and then until it's
##    bought from the class trainer; a level-up names what's new at the trainer
##  - the spellbook (P): drag-to-bar, bar swap, the layout saved
##  - Rail Shot: 1 s cast bar, cost and cooldown only when it lands; interrupts (damage, another key, moving) cost
##    nothing; not enough Focus; out of range
##  - the global cooldown; Hotshot's DoT ticks (4 x 1.5 s), refresh instead of stacking, ends when the target dies;
##    Target Acquired's +25% crit buff and its expiry; Rimeshot's damage + 50% slow (drone speed, chill tint,
##    target debuff icons); root and freeze; Holo-Decoy's aggro drop
##  - gear from the bags changes stats (character sheet rows); a new weapon drives auto-attack
## Then the dev class switcher (F9) and the other two classes, every ability:
##  - Soldier: Rage (starts empty, +10 per hit dealt, +5 per hit taken, decays after 3 s out of combat), the Scrap
##    Baton (held, melee range, Sword_Slash swings), Crush, Plasma Bash, Shockwave (area: every drone within 10 m)
##  - Corpsman: Energy (100 + Synapse, regen), the Scrap Injector (gun stance, Synapse-scaling 25 m auto-attack firing
##    green darts from its Socket_Muzzle; per-rarity catalog stats incl. Healing Power, added to heals; an old save's
##    Scrap MedStaff loads as the injector), the left-wrist nanite bracer (spells leave from it, brighter while
##    casting, channel pose through the cast bar), every ability's effect_source, Nano Beam (1.5 s cast heal on a
##    selected NPC with a nanite stream from the bracer, or
##    yourself without one; out of range), Pulse, Triage (self heal), Regen Field (HoT ticks on an NPC), Adrenal Boost
##    (+30% run speed), heal threat
##  - secondary stats (an augment carrying each in turn): Potency on tech damage only, Healing Power on heals / HoT ticks
##    / shields, Haste on casts (a timed Rail Shot), attack interval, DoT / HoT ticks and the GCD down to its floor,
##    Critical Strike on crit chance (heals crit too), Recovery on regen, Armor on physical damage only; Relic effects
##  - Hollowfront tiers: five rarities, old saves / names migrate, Relics only at max level with an effect, stat budgets
##    and slot profiles (Lifeline / Blight / Lifeblight), injectors and caster gear in loot, tooltips with ratings and
##    green / red comparison, the character sheet's SECONDARY section and its hover comparison
##  - the absorb-shield engine (2D Mending Pulse data): soaks damage, then lets the rest through; on an NPC too
##  - each class keeps its own bar layout; back to the Operator restores the pistol and its bar
## Then the gear library (data/gear_catalog.json): the catalog's model and tiers are valid, and equipping the Scrap
## Pistol in each rarity puts that tier's look in the hand (GEAR_Trim / GEAR_Glow materials as the catalog says); its
## Socket_Grip sits on the shared weapon offset in the RightHand, a HandGrip closes the fingers, and shots leave from
## its Socket_Muzzle. Then the Operator with a two-handed rifle: the Rifle_* clips, the left hand on its foregrip, every
## ability that fires.

const SAVE := "user://test_runs/verify_abilities/save.json"
## The level the classes are tested at (Holo-Decoy is taught at 14).
const LEVEL := 14
const SPEED := 2.0
const SPOT := Vector3(33.5, 0, 8)

var _ok := true
var _scene: Node3D
var _player  # the player (dynamic: stats, resource, abilities)
var _ab: AbilitySystem
var _ql: QuestLog
var _hud
var _warnings: Array[String] = []
var _interrupts: Array[String] = []
var _last := ""         # the warning a _press() produced


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_abilities"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_ql = QuestLog.instance()
	for i in 30:
		await physics_frame
	_ql.reset()
	_player = _scene.get_node("TestPlayer3D")
	_ab = _player.abilities
	_hud = _scene.get_node("CombatHud")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	Guard3D.stand_down = true             # (SPOT is just outside the east gate: its guards would shoot the test drone)
	_ab.combat_warning.connect(func(t: String) -> void: _warnings.append(t))
	_ab.cast_interrupted.connect(func(_a: Ability, r: String) -> void: _interrupts.append(r))
	_teleport(SPOT)
	Engine.time_scale = SPEED

	print("[abilities] ---- level 1: attributes, resource, bar")
	var st: PlayerStats = _player.stats
	_check(st.level == 1 and st.power == 7.0 and st.precision == 15.0 and st.vitality == 8.0 and st.synapse == 4.0,
		"L1 Operator: Might %d, Reflex %d (14 + 1 from the Scrap Pistol), Vitality %d, Synapse %d" % [st.power, st.precision, st.vitality, st.synapse])
	var base_hp := float(st.class_data.base_health)
	_check(_player.max_health == base_hp + 8.0 * 5.0 and is_equal_approx(_ab.crit_chance(), 0.03), "max health %.0f + Vitality x5 = %d, crit Reflex/500 = %.1f%%" % [base_hp, _player.max_health, _ab.crit_chance() * 100.0])
	var res: ResourcePool = _player.resource
	_check(res.display_name == "Focus" and res.maximum == 100.0 and res.current == 100.0 and _hud._p_res_name.text == "FOCUS"
			and _hud._p_res.value == 100.0, "Focus 100 / 100, shown on the HUD resource bar")
	var w: Item = _ab.weapon()
	_check(w != null and w.item_name == "Scrap Pistol" and w.weapon_speed == 2.6 and w.weapon_damage_min == 6.0 and w.weapon_damage_max == 8.0,
		"starter weapon equipped: %s (catalog Standard-Issue row: 6-8 damage, 2.6 s)" % (w.item_name if w else "none"))
	_check(_slot_names() == ["Attack", "Rail Shot", "", "", "", "", "", "", ""], "default bar: Attack, then the level-1 abilities %s" % [_slot_names()])
	_check(_ab.known[0].ability_name == "Attack" and _ab.known[0].spec_id == "" and _ab.known[0].type == "auto_attack",
		"Attack is a General ability, first in the spellbook")
	var tip_lines := (_ab.known[0].tooltip_lines(st, "Focus") as Array).map(func(l: Array) -> String: return String(l[0]))
	var item_tip := ItemSlot.tooltip_for(w)
	var item_text := " | ".join(item_tip.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	item_tip.free()
	_check(" ".join(tip_lines).contains("DPS") and item_text.contains("6 - 8 Damage") and item_text.contains("Speed 2.60")
			and item_text.contains("damage per second") and item_text.contains("+1 Reflex"),
		"tooltips: Attack shows the weapon's damage / speed / DPS; the pistol shows '%s'" % item_text)
	_check(QuestLog.migrate_bar(["Rail Shot", "Holo-Decoy", "", "Hotshot", "", "", "", "", ""]) == ["Attack", "Rail Shot", "Holo-Decoy", "Hotshot", "", "", "", "", ""]
			and QuestLog.migrate_bar(["Rail Shot", "Holo-Decoy"]) == ["Attack", "Rail Shot", "Holo-Decoy", "", "", "", "", "", ""]
			and QuestLog.migrate_bar(["A", "B", "C", "D", "E", "F", "G", "H", "I"]) == ["A", "B", "C", "D", "E", "F", "G", "H", "I"]
			and QuestLog.migrate_bar(["Attack", "Rail Shot"]) == ["Attack", "Rail Shot"],
		"bar migration: Attack into slot 1, the rest shift right up to the first gap; a full bar is left whole")
	var old_save := QuestLog.new()
	old_save.apply_save_dict({"version": 1, "bar_layouts": {"operator": ["Rail Shot", "", "Holo-Decoy"], "soldier": ["Crush", "Plasma Bash"]}})
	var new_save := QuestLog.new()
	new_save.apply_save_dict({"version": 2, "bar_layouts": {"operator": ["Rail Shot", "Holo-Decoy"]}})
	_check(old_save.bar_layout_for("operator").slice(0, 3) == ["Attack", "Rail Shot", "Holo-Decoy"] and old_save.bar_layout_for("soldier").slice(0, 3) == ["Attack", "Crush", "Plasma Bash"]
			and new_save.bar_layout_for("operator") == ["Rail Shot", "Holo-Decoy"] and _ql.to_save_dict().version == QuestLog.SAVE_VERSION and QuestLog.SAVE_VERSION == 8,
		"a version-1 save's bars migrate on load (%s); version-2 bars are left as saved" % [old_save.bar_layout_for("operator").slice(0, 4)])
	old_save.free()
	new_save.free()

	print("[abilities] ---- level gating + spellbook")
	_key(KEY_P)
	await _wait(0.1)
	var book = _scene.get_node("Spellbook")
	var hot_entry = book.entry("Hotshot")
	_check(book.is_open() and hot_entry != null and hot_entry.locked and hot_entry._get_drag_data(Vector2.ZERO) == null
			and not book.entry("Rail Shot").locked, "P opens the spellbook: Hotshot locked (from Cyrus at level 4: can't be dragged), Rail Shot ready")
	var hotshot: Ability = hot_entry.ability
	_check(not _ab.set_slot(3, hotshot) and _ab.slots[3] == null and _warnings.back() == "Requires level 4", "a level-4 ability can't go on the bar at level 1")
	var msgs: Array[String] = []
	_ql.notify.connect(func(t: String, _k: String) -> void: msgs.append(t))
	_ql.grant(PlayerStats.xp_for_level(LEVEL), 0)
	await _wait(0.1)
	st = _player.stats
	_check(st.level == LEVEL and st.precision == 14.0 + 2.0 * (LEVEL - 1) + 1.0 and _player.max_health == float(st.class_data.base_health) + (8.0 + LEVEL - 1.0) * 5.0,
		"level %d: Reflex %d, max health %d (per-level growth)" % [LEVEL, st.precision, _player.max_health])
	var unlocks := msgs.filter(func(t: String) -> bool: return t.begins_with("New at your trainer (Cyrus)"))
	_check(unlocks.size() == 1 and ["Hotshot", "Target Acquired", "Rimeshot", "Holo-Decoy", "Rail Shot (Rank 2)"].all(func(n: String) -> bool: return unlocks[0].contains(n)),
		"the level-up names what's new at the trainer: %s" % [unlocks])
	_check(book.entry("Hotshot").locked and not _ab.set_slot(3, book.entry("Hotshot").ability) and _warnings.back() == "You haven't learned Hotshot",
		"the level alone isn't enough: Hotshot is still to buy from the trainer ('%s')" % _warnings.back())
	_ql.train_class_kit("operator", LEVEL)
	await _wait(0.1)
	var slots: Array = _hud._slots
	for pair in [[2, "Holo-Decoy"], [3, "Hotshot"], [4, "Target Acquired"], [5, "Rimeshot"]]:
		var data := {"source": "spellbook", "ability": book.entry(pair[1]).ability}      # what dragging the entry carries
		if slots[pair[0]]._can_drop_data(Vector2.ZERO, data):
			slots[pair[0]]._drop_data(Vector2.ZERO, data)
	_check(_slot_names().slice(0, 6) == ["Attack", "Rail Shot", "Holo-Decoy", "Hotshot", "Target Acquired", "Rimeshot"]
			and _ql.bar_layout_for("operator").slice(0, 6) == _slot_names().slice(0, 6), "once trained, dragged from the spellbook onto slots 3-6, layout saved %s" % [_ql.bar_layout_for("operator")])
	slots[7]._drop_data(Vector2.ZERO, {"source": "bar", "index": 3, "ability": _ab.slots[3]})
	var swapped: bool = _slot_names()[7] == "Hotshot" and _slot_names()[3] == ""
	slots[3]._drop_data(Vector2.ZERO, {"source": "bar", "index": 7, "ability": _ab.slots[7]})
	_check(swapped and _slot_names()[3] == "Hotshot" and _slot_names()[7] == "", "bar slots swap by dragging")
	_key(KEY_P)
	await _wait(0.1)

	print("[abilities] ---- the test drone")
	var drone := await _spawn_drone(SPOT + Vector3(0, 0, -16))
	Targeting.instance().select_target(drone)
	drone.apply_freeze(60.0)          # held still (and harmless) until the Rimeshot section
	_check(drone.is_hard_controlled() and drone._speed() == 0.0, "freeze: can't move (speed 0)")

	print("[abilities] ---- Attack: auto-attack toggle, weapon-speed timing, swing timer")
	_ab.stop_auto_attack()
	Targeting.instance().clear_target()
	_last = await _press(KEY_1)
	_check(_last == "No target" and not _ab.auto_attack_enabled, "Attack with no target: '%s'" % _last)
	Targeting.instance().select_target(drone)
	_key(KEY_1)
	await _frames(4)
	var slot0: ActionSlot = _hud._slots[0]
	_check(_ab.auto_attack_enabled and slot0.glow and slot0.pulse and _hud.swing_visible() and _ab.gcd_remaining == 0.0,
		"Attack (key 1): auto-attack on, its slot glows and pulses, swing timer shown, no GCD [%s %s %s %s %.2f]" % [_ab.auto_attack_enabled, slot0.glow, slot0.pulse, _hud.swing_visible(), _ab.gcd_remaining])
	var hits: Array[float] = []
	var amounts: Array[float] = []
	var last_hp: float = drone.health
	var t := 0.0                                   # (game time: physics ticks)
	while hits.size() < 3 and t < 12.0 * SPEED:
		await physics_frame
		t += TestEnv.tick()
		if drone.health < last_hp:
			hits.append(t)
			amounts.append(last_hp - drone.health)
			last_hp = drone.health
	var gaps := PackedStringArray()
	var timed := hits.size() == 3
	for i in range(1, hits.size()):
		gaps.append("%.2f" % (hits[i] - hits[i - 1]))
		timed = timed and absf(hits[i] - hits[i - 1] - 2.6) < 0.15
	var mult: float = 1.0 + _player.stats.precision / 100.0
	var in_range := amounts.all(func(x: float) -> bool: return x >= roundf(6.0 * mult) - 1.0 and x <= roundf(8.0 * mult * 1.8) + 1.0)
	_check(timed and in_range, "shots every %s s (weapon speed 2.6), %s damage each (6-8 x %.2f Reflex, crits x1.8)" % [", ".join(gaps), amounts, mult])
	GameSettings.instance().set_value("show_swing_timer", false)
	await _frames(3)
	var hidden_by_setting: bool = not _hud.swing_visible()
	var panel: SettingsPanel = get_nodes_in_group(&"settings_panel")[0] if not get_nodes_in_group(&"settings_panel").is_empty() else null
	_key(KEY_O)
	await _frames(3)
	var box := panel.panel.find_child("ShowSwingTimer", true, false) as CheckBox if panel else null
	var opened: bool = panel != null and panel.panel.visible and box != null and not box.button_pressed
	box.button_pressed = true                       # (clicking it)
	await _frames(3)
	_check(hidden_by_setting and opened and GameSettings.instance().get_bool("show_swing_timer") and _hud.swing_visible(),
		"swing timer setting: off hides the bar; O opens Settings, ticking 'Show swing timer' brings it back (saved) [%s %s %s %s]" % [hidden_by_setting, opened, GameSettings.instance().get_bool("show_swing_timer"), _hud.swing_visible()])
	_key(KEY_O)
	_key(KEY_1)
	await _frames(4)
	var hp_off: float = drone.health
	await _wait(3.0)
	_check(not _ab.auto_attack_enabled and not slot0.glow and not _hud.swing_visible() and drone.health == hp_off,
		"Attack again: auto-attack off, slot back to normal, no more shots")
	_ab._auto_attack_timer = 0.0

	print("[abilities] ---- Rail Shot: cast bar, cost + cooldown when it lands")
	var rail := _ab.find_ability("Rail Shot")
	var hp0: float = drone.health
	_key(KEY_2)
	await _wait(0.05)
	_check(_ab.is_casting() and _hud.cast_text() == "Rail Shot" and res.current == 100.0 and _ab.cooldown_left(rail) == 0.0 and _ab.gcd_remaining > 0.0,
		"1: casting (cast bar '%s'), no Focus or cooldown spent yet, GCD running" % _hud.cast_text())
	await _wait(0.6)
	_check(_ab.is_casting() and drone.health == hp0, "still charging at 0.65 s, no damage yet")
	await _wait(0.5)
	_ab.stop_auto_attack()
	_check(not _ab.is_casting() and drone.health < hp0 and res.current < 80.0 and _ab.cooldown_left(rail) > 3.0,
		"lands after 1 s: %.0f damage, Focus %.0f, %.1f s cooldown" % [hp0 - drone.health, res.current, _ab.cooldown_left(rail)])

	print("[abilities] ---- interrupts")
	for how in ["damage", "key", "move"]:
		_ab.set_cooldown(rail, 0.0)
		await _wait(1.1)                     # GCD
		res.set_current(100.0)
		hp0 = drone.health
		_interrupts.clear()
		_key(KEY_2)
		await _wait(0.3)
		var was := _ab.is_casting()
		match how:
			"damage":
				_player.take_damage(1.0, "Test")
			"key":
				_key(KEY_3)
			"move":
				Input.action_press("move_up")
				await _wait(0.1)
				Input.action_release("move_up")
		await _wait(0.1)
		var shown: String = _hud.cast_text()
		await _wait(1.0)
		_check(was and not _ab.is_casting() and not _interrupts.is_empty() and drone.health == hp0 and res.current == 100.0
				and _ab.cooldown_left(rail) == 0.0 and _ab.cooldown_left(_ab.find_ability("Holo-Decoy")) == 0.0,
			"interrupted by %s ('%s'): no damage, no Focus, no cooldown" % [how, shown])
	_teleport(SPOT)

	print("[abilities] ---- not enough Focus, out of range")
	res.set_current(10.0)
	_last = await _press(KEY_2)
	_check(not _ab.is_casting() and _last == "Not enough Focus", "10 Focus: '%s'" % _last)
	res.set_current(100.0)
	_teleport(SPOT + Vector3(0, 0, 40))
	await _wait(0.1)
	_last = await _press(KEY_4)
	_check(_ab.get_dots_on_target(drone).is_empty() and _last == "Out of range", "Hotshot from 56 m: '%s'" % _last)
	_teleport(SPOT)
	await _wait(1.2)

	print("[abilities] ---- GCD + Hotshot (DoT)")
	var drone_hp: Array[float] = []
	hp0 = drone.health
	var f0 := res.current
	_key(KEY_4)
	await _wait(0.02)
	_ab.stop_auto_attack()
	_last = await _press(KEY_6)
	_check(_last == "Not ready yet" and _ab.cooldown_left(_ab.find_ability("Rimeshot")) == 0.0, "Rimeshot right after Hotshot: GCD ('%s')" % _last)
	var dots := _ab.get_dots_on_target(drone)
	_check(dots.size() == 1 and res.current <= f0 - 17.0 and Array(_hud.aura_names(true)).has("Hotshot"),
		"Hotshot on the drone: %d DoT, Focus %.1f -> %.1f, debuff icon on the target frame %s" % [dots.size(), f0, res.current, _hud.aura_names(true)])
	var ticks := 0
	var last: float = drone.health
	for i in 150:                          # 6.6 s
		await physics_frame
		await physics_frame
		if drone.health < last:
			ticks += 1
			last = drone.health
		if _ab.get_dots_on_target(drone).is_empty() and i > 20:
			break
	await _wait(0.2)
	var per_tick := 6.0 * (1.0 + st.precision / 100.0)
	_check(ticks == 4 and _ab.get_dots_on_target(drone).is_empty() and hp0 - drone.health >= 4 * per_tick * 0.85 - 0.5,
		"4 ticks over 6 s (%.0f damage, ~%.1f per tick) and it ends" % [hp0 - drone.health, per_tick])
	_ab.set_cooldown(hotshot, 0.0)
	_key(KEY_4)
	await _wait(1.1)
	_ab.set_cooldown(hotshot, 0.0)
	_key(KEY_4)
	await _wait(0.05)
	_ab.stop_auto_attack()
	_check(_ab.get_dots_on_target(drone).size() == 1 and _ab.get_dots_on_target(drone)[0].remaining > 5.8, "recast refreshes the DoT instead of stacking")

	print("[abilities] ---- Target Acquired (buff)")
	await _wait(1.1)
	var crit0 := _ab.crit_chance()
	_key(KEY_5)
	await _wait(0.05)
	_check(is_equal_approx(_ab.crit_chance(), crit0 + 0.25) and Array(_hud.aura_names()).has("Target Acquired"),
		"+25%% crit: %.1f%% -> %.1f%%, buff icon %s" % [crit0 * 100.0, _ab.crit_chance() * 100.0, _hud.aura_names()])
	await _wait(8.2)
	_check(is_equal_approx(_ab.crit_chance(), crit0) and not Array(_hud.aura_names()).has("Target Acquired"), "expires after 8 s")

	print("[abilities] ---- Rimeshot (damage + slow)")
	drone._freeze_timer = 0.0
	drone.notice(_player)
	await _wait(0.5)
	hp0 = drone.health
	_key(KEY_6)
	await _wait(0.05)
	_ab.stop_auto_attack()
	var cs: Dictionary = drone.control_state()
	_check(drone.health < hp0 and is_equal_approx(cs.slow_amount, 0.5) and cs.slow > 3.5 and is_equal_approx(drone._speed(), drone.move_speed * 0.5)
			and Array(_hud.aura_names(true)).has("Slowed"), "Rimeshot: %.0f damage, slowed 50%% for 4 s (speed %.2f of %.2f), debuff icon" % [hp0 - drone.health, drone._speed(), drone.move_speed])
	_teleport(drone.global_position + Vector3(0, 0, 14))
	await _wait(0.4)
	var p0: Vector3 = drone.global_position
	await _wait(0.5)
	var chase := Vector2(drone.global_position.x - p0.x, drone.global_position.z - p0.z).length() / 0.5
	_check(drone.state == EnemyDrone.State.AGGRO and chase <= drone.move_speed * 0.55 and chase > 0.1 and drone._meshes[0].material_overlay == drone._chill_mat,
		"chases at %.2f m/s (full speed %.2f), chill tint on" % [chase, drone.move_speed])
	await _wait(4.0)
	_check(not drone.is_controlled() and drone._speed() == drone.move_speed, "slow wears off after 4 s")

	print("[abilities] ---- root")
	drone.apply_root(3.0)
	_teleport(drone.global_position + Vector3(0, 0, 2.0))
	var php: float = _player.health
	await _wait(2.0)
	_check(drone._speed() == 0.0 and _player.health < php, "rooted: can't move, still attacks (player %.0f -> %.0f)" % [php, _player.health])
	_player.heal(9999.0)

	print("[abilities] ---- Holo-Decoy (aggro drop)")
	drone.level = _player.stats.level      # an even match: its full aggro radius (a gray mob's is 30%)
	_check(drone.state == EnemyDrone.State.AGGRO and drone.has_threat_on(_player), "the drone is fighting the player")
	await _wait(1.1)
	_key(KEY_3)
	await _wait(0.1)
	_teleport(drone.spawn_position + Vector3(2.5, 0, 0))     # stand where it walks back to
	var decoy := _scene.find_child("HoloDecoy", true, false)
	_check(not drone.has_threat_on(_player) and drone.state != EnemyDrone.State.AGGRO and decoy != null, "Holo-Decoy: aggro dropped, hologram left behind")
	await _wait(2.0)
	_check(drone.state != EnemyDrone.State.AGGRO and drone.global_position.distance_to(_player.global_position) < drone.aggro_range(_player),
		"it ignores the player for the decoy's duration although in aggro range (%.1f m)" % drone.global_position.distance_to(_player.global_position))
	var hold: float = _ab.find_ability("Holo-Decoy").duration
	await _wait(hold - 2.0 + 1.0)
	_check(drone.state == EnemyDrone.State.AGGRO, "then picks the player up again (after %.0f s)" % hold)

	print("[abilities] ---- DoT ends with its target")
	_teleport(drone.global_position + Vector3(0, 0, 10))
	_ab.set_cooldown(hotshot, 0.0)
	await _wait(1.1)
	_key(KEY_4)
	await _wait(0.1)
	var had := _ab.get_dots_on_target(drone).size()
	drone.take_damage(999999.0, false, _player)
	await _wait(0.2)
	_check(had == 1 and _ab._dots.is_empty(), "killing the target ends its DoT")
	_ab.stop_auto_attack()

	print("[abilities] ---- gear changes stats")
	var sheet = _scene.get_node("CharacterSheet")
	sheet.toggle()
	var plate := Item.from_dict({"item_name": "Test Chestguard", "rarity": "reclaimed", "slot_type": "chestplate", "vitality": 6.0, "power": 2.0})
	_ql.bags.add_item(plate)
	var hp_before: float = _player.max_health
	ItemSlot.activate(_ql.bags.slots.find(plate), _player)
	await process_frame
	await process_frame
	var rows: PackedStringArray = sheet.stat_rows()
	_check(_ql.gear.get_item("chestplate") == plate and _player.max_health == hp_before + 30.0 and rows.has("Vitality|%d|+6" % roundi(_player.stats.vitality))
			and rows.has("Might|%d|+2" % int(_player.stats.power)) and sheet.gear_slot("chestplate").item == plate,
		"right-click equips (+6 Vitality, +2 Might): max health %d -> %d, sheet %s" % [hp_before, _player.max_health, Array(rows).slice(0, 4)])
	sheet.gear_slot("chestplate").pressed.emit(sheet.gear_slot("chestplate"), MOUSE_BUTTON_RIGHT)
	await process_frame
	_check(_ql.gear.get_item("chestplate") == null and _ql.bags.slots.has(plate) and _player.max_health == hp_before, "right-click on the gear slot unequips it into the bags")
	var rifle := Item.from_dict({"item_name": "Test Rifle", "rarity": "field_tested", "slot_type": "primary_weapon", "weapon_speed": 2.0, "weapon_damage": 15.0, "precision": 3.0})
	_ql.bags.add_item(rifle)
	var data: Variant = {"source": "bag", "index": _ql.bags.slots.find(rifle), "item": rifle}
	var wslot = sheet.gear_slot("primary_weapon")
	if wslot._can_drop_data(Vector2.ZERO, data):
		wslot._drop_data(Vector2.ZERO, data)
	await process_frame
	_check(_ab.weapon() == rifle and _ql.bags.count_of("Scrap Pistol") == 1 and _player.stats.precision == 14.0 + 2.0 * (LEVEL - 1) + 3.0,
		"dropping a rifle on the weapon slot equips it (pistol back in the bags, Reflex %d); auto-attack uses it" % _player.stats.precision)
	sheet.toggle()
	var saved := _ql.to_save_dict()
	_check(saved.equipped.has("primary_weapon") and saved.equipped.primary_weapon.item_name == "Test Rifle" and saved.bar_layouts.operator[5] == "Rimeshot",
		"gear and bar layout are saved")

	await _soldier()
	await _corpsman()
	print("[abilities] ---- back to the Operator")
	_key(KEY_F9)
	await _wait(0.2)
	_check(_player.stats.class_id == "operator" and _slot_names().slice(0, 6) == ["Attack", "Rail Shot", "Holo-Decoy", "Hotshot", "Target Acquired", "Rimeshot"]
			and _ab.weapon() and _ab.weapon().item_name == "Scrap Pistol" and _held() == "Held_scrap_pistol",
		"F9 again: Operator with its own bar %s, the pistol in hand" % [_slot_names().slice(0, 6)])

	await _secondary_stats()
	await _rarity_and_loot()
	await _gear_library()
	await _operator_rifle()

	Engine.time_scale = 1.0
	_ql.reset()
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("[abilities] all ok: ", _ok)
	quit()


# ------------------------------------------------------------------ Soldier

func _soldier() -> void:
	print("[abilities] ---- F9: Soldier")
	_ql.gear.slots["primary_weapon"] = null           # (the test rifle from the gear checks: start from the starter)
	_ql.gear.changed.emit()
	await _wait(0.1)
	_key(KEY_F9)
	await _wait(0.2)
	var st: PlayerStats = _player.stats
	var rage: ResourcePool = _player.resource
	var w := _ab.weapon()
	_check(st.class_id == "soldier" and _hud._p_res_name.text == "RAGE" and rage.current == 0.0 and _hud._p_name.text == "Soldier",
		"F9 switches to the Soldier: Rage starts empty, HUD follows")
	_check(w != null and w.item_name == "Scrap Baton" and _held() == "Held_scrap_baton" and _idle_combat() == "Idle_Sword",
		"Scrap Baton equipped and held (%s), %s stance" % [_held(), _idle_combat()])
	_check(st.power == 12.0 + 2.0 * (LEVEL - 1) + 1.0 and _player.max_health == float(st.class_data.base_health) + (15.0 + 2.0 * (LEVEL - 1)) * 5.0
			and is_equal_approx(_player._speed_factor, 260.0 / 310.0), "L%d Soldier: Might %d, health %d, run speed x%.2f (2D 260 vs 310)" % [LEVEL, st.power, _player.max_health, _player._speed_factor])
	_ql.train_class_kit("soldier", LEVEL)
	await _wait(0.1)
	_check(_slot_names().slice(0, 4) == ["Attack", "Crush", "Plasma Bash", ""], "its own default bar %s" % [_slot_names().slice(0, 4)])
	_check(w.gear_id == "scrap_baton" and w.weapon_damage_min == 4.0 and w.weapon_damage_max == 6.0 and w.weapon_speed == 2.8 and w.power == 1.0 and w.weapon_type() == "melee",
		"Scrap Baton from the catalog: 4-6 damage, 2.8 s, +1 Might, melee")

	var d := await _spawn_drone(SPOT + Vector3(0, 0, -12))
	d.apply_freeze(120.0)
	Targeting.instance().select_target(d)
	_last = await _press(KEY_2)
	_check(_last == "Not enough Rage", "Crush with no Rage: '%s'" % _last)
	_teleport(d.global_position + Vector3(0, 0, 9))
	_ab.start_auto_attack()
	await _wait(3.2)
	_check(_warnings.back() == "Out of range" and rage.current == 0.0 and _ab.auto_attack_enabled,
		"baton auto-attack from 9 m: '%s' (melee range %.0f m), still on" % [_warnings.back(), st.class_data.auto_attack_range])
	_teleport(d.global_position + Vector3(0, 0, 2.5))
	var hp0: float = d.health
	var swung := false
	for i in 120:                                   # one swing at 2.8 s
		await physics_frame
		swung = swung or bool(_player.get_node("Visual/AnimationTree").get("parameters/melee/active"))
		if d.health < hp0:
			break
	for i in 3:                                     # (the one-shot shows as active once the tree has processed it)
		await process_frame
		swung = swung or bool(_player.get_node("Visual/AnimationTree").get("parameters/melee/active"))
	await _wait(0.1)
	_ab.stop_auto_attack()
	_check(d.health < hp0 and is_equal_approx(rage.current, 10.0) and swung, "in range again: it keeps trying and the baton hits without a new press: %.0f damage, Sword_Slash swing, +10 Rage (%.0f)" % [hp0 - d.health, rage.current])
	_player.take_damage(1.0, "Test")
	_check(is_equal_approx(rage.current, 15.0), "taking a hit: +5 Rage (%.0f)" % rage.current)

	for spec in [[KEY_2, "Crush", _ab.find_ability("Crush").cost], [KEY_3, "Plasma Bash", _ab.find_ability("Plasma Bash").cost]]:
		await _wait(1.1)
		rage.set_current(50.0)
		hp0 = d.health
		_ab._auto_attack_timer = 0.0               # (no baton swing right behind the strike: count only its own hit)
		_ab.stop_auto_attack()
		_key(spec[0])
		await _wait(0.05)
		var started: bool = _ab.auto_attack_enabled
		_ab.stop_auto_attack()
		var a := _ab.find_ability(spec[1])
		_check(d.health < hp0 and is_equal_approx(rage.current, 50.0 - spec[2] + 10.0) and _ab.cooldown_left(a) > a.cooldown - 0.5 and started,
			"%s: %.0f damage, -%.0f Rage then +10 for the hit (%.0f), %.0fs cooldown, starts auto-attack" % [spec[1], hp0 - d.health, spec[2], rage.current, a.cooldown])
	print("[abilities] ---- melee auto-attack keeps swinging on the move")
	_teleport(d.global_position + Vector3(0, 0, 2.5))
	await _wait(0.2)
	_key(KEY_1)                                    # Attack
	await process_frame
	await process_frame
	var on_after_press: bool = _ab.auto_attack_enabled
	var hp_move: float = d.health
	Input.action_press("move_left")
	await _wait(3.2)                               # > one 2.8 s swing while strafing
	Input.action_release("move_left")
	_check(on_after_press and _ab.auto_attack_enabled and d.health < hp_move and _ab.is_melee(),
		"Attack (key 1) on the drone, strafing for 3 s: still attacking, the baton keeps hitting (%.0f)" % (hp_move - d.health))
	_key(KEY_1)
	await process_frame
	await process_frame
	_check(not _ab.auto_attack_enabled, "Attack again: stops")
	_teleport(d.global_position + Vector3(0, 0, 8))
	_ab.set_cooldown(_ab.find_ability("Crush"), 0.0)
	await _wait(1.1)
	_last = await _press(KEY_2)
	_check(_last == "Out of range", "Crush from 8 m: '%s'" % _last)

	print("[abilities] ---- Shockwave (area damage)")
	_hud._slots[3]._drop_data(Vector2.ZERO, {"source": "spellbook", "ability": _ab.find_ability("Shockwave")})
	var near := [d, await _spawn_drone(d.global_position + Vector3(4, 0, 0)), await _spawn_drone(d.global_position + Vector3(-3, 0, 5))]
	var far := await _spawn_drone(d.global_position + Vector3(0, 0, -16))
	for x in near + [far]:
		x.apply_freeze(60.0)
	_teleport(d.global_position + Vector3(0, 0, 3))
	await _wait(0.3)
	var before := near.map(func(x: EnemyDrone) -> float: return x.health)
	var far_hp: float = far.health
	await _wait(1.1)
	rage.set_current(100.0)
	rage._since_combat = 0.0                       # (no out-of-combat decay mixed in)
	_ab.stop_auto_attack()
	Targeting.instance().select_target(d)
	_key(KEY_4)
	await _wait(0.1)
	var shock_started: bool = _ab.auto_attack_enabled
	var hit := 0
	for i in near.size():
		hit += int(near[i].health < before[i])
	_check(hit == 3 and far.health == far_hp and _scene.find_child("Shockwave", true, false) != null and rage.current >= 100.0 - 40.0 + 10.0 * 3 - 1.0,
		"Shockwave hits all 3 drones within 10 m, not the one at 16 m; -40 Rage, +10 per hit (%.0f) [hits %d, far %s, fx %s]" % [rage.current, hit, far.health == far_hp, _scene.find_child("Shockwave", true, false) != null])
	_check(shock_started, "Shockwave starts auto-attack on the target")
	_ab.stop_auto_attack()
	for x in near + [far]:
		x.queue_free()

	print("[abilities] ---- Rage decay")
	rage.set_current(50.0)
	rage._since_combat = 0.0
	await _wait(2.5)
	var mid := rage.current
	await _wait(2.0)
	_check(is_equal_approx(mid, 50.0) and rage.current < 50.0 and rage.current > 50.0 - 2.0 * 5.0 - 1.5,
		"Rage holds for 3 s out of combat, then drains 5/s (%.0f -> %.1f)" % [mid, rage.current])


# ------------------------------------------------------------------ Corpsman

func _corpsman() -> void:
	print("[abilities] ---- F9: Corpsman")
	_key(KEY_F9)
	await _wait(0.2)
	var st: PlayerStats = _player.stats
	var energy: ResourcePool = _player.resource
	var w := _ab.weapon()
	_check(st.class_id == "corpsman" and energy.display_name == "Energy" and energy.maximum == 100.0 + st.synapse and energy.current == energy.maximum
			and w and w.item_name == "Scrap Injector" and w.gear_id == "scrap_injector" and _ql.bags.count_of("Scrap Baton") == 0
			and _held() == "Held_scrap_injector" and _idle_combat() == "Idle_Gun"
			and w.rarity == Item.Rarity.STANDARD_ISSUE and w.weapon_damage_min == 3.0 and w.weapon_damage_max == 5.0 and w.weapon_speed == 3.0 and w.synapse == 1.0,
		"Corpsman: Energy %d / %d (100 + Synapse %d), Standard-Issue Scrap Injector held (%s: %.0f-%.0f dmg / %.1fs, +%.0f Synapse), %s stance" % [
			energy.current, energy.maximum, st.synapse, _held(), w.weapon_damage_min, w.weapon_damage_max, w.weapon_speed, w.synapse, _idle_combat()])
	var sources := {}
	for c in ["operator", "soldier", "corpsman"]:
		for a: Dictionary in PlayerStats.class_table()[c].abilities:
			sources[a.ability_name] = "%s/%s" % [c, a.get("effect_source", "-")]
	var src_ok := true
	for n in sources:
		var cs := String(sources[n]).split("/")
		src_ok = src_ok and (cs[1] == "cast_hand" or (n == "Toxin Dart" and cs[1] == "weapon_muzzle") if cs[0] == "corpsman" else cs[1] in ["weapon_muzzle", "self"])
	_check(src_ok, "effect_source: Corpsman spells cast_hand (Toxin Dart: a dart from the injector), Operator / Soldier weapon_muzzle or self (%s)" % ", ".join(sources.values()))
	var bracer := (_player.get_node("Visual/Model") as Node).find_child("CastEmitter", true, false) as BoneAttachment3D
	var emitter := bracer.find_child("Socket_Emitter", true, false) as Node3D if bracer else null
	var sk := (_player.get_node("Visual/Model") as Node).get_node("%GeneralSkeleton") as Skeleton3D
	var lhand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
	var idle_glow: float = _player.emitter_glow()
	_check(bracer != null and bracer.bone_name == "LeftLowerArm" and emitter != null and emitter.global_position.distance_to(lhand) < 0.15
			and _player.cast_hand_position().is_equal_approx(emitter.global_position) and is_equal_approx(idle_glow, 0.6),
		"nanite bracer on LeftLowerArm, Socket_Emitter %.2f m from the left hand, idle glow %.1f" % [emitter.global_position.distance_to(lhand) if emitter else -1.0, idle_glow])
	var old_staff := Item.from_dict({"item_name": "Scrap MedStaff", "slot_type": "primary_weapon", "rarity": Item.Rarity.RECLAIMED,
		"weapon_speed": 3.2, "weapon_damage": 3.0, "synapse": 1.0})
	var old_gear := Equipment.new()
	old_gear.from_dict({"primary_weapon": {"item_name": "Scrap MedStaff", "slot_type": "primary_weapon", "weapon_speed": 3.2, "weapon_damage": 3.0}})
	var moved := old_gear.get_item("primary_weapon")
	_check(old_staff.item_name == "Scrap Injector" and old_staff.gear_id == "scrap_injector" and old_staff.rarity == Item.Rarity.RECLAIMED
			and old_staff.weapon_damage_min == 7.0 and old_staff.weapon_damage_max == 10.0 and old_staff.healing_power == 9.0 and old_staff.synapse == 7.0
			and moved and moved.item_name == "Scrap Injector" and moved.gear_id == "scrap_injector" and moved.rarity == Item.Rarity.STANDARD_ISSUE,
		"a save's Scrap MedStaff (equipped or in the bags) loads as the Scrap Injector, rarity kept, with that rarity's catalog stats")
	var rows := PackedStringArray()
	var scales := true
	var prev := {}
	for r in [Item.Rarity.STANDARD_ISSUE, Item.Rarity.FIELD_TESTED, Item.Rarity.RECLAIMED, Item.Rarity.PROTOTYPE, Item.Rarity.RELIC]:
		var inj := Item.from_dict({"item_name": "Scrap Injector", "gear_id": "scrap_injector", "slot_type": "primary_weapon", "rarity": r})
		if not prev.is_empty():
			scales = scales and inj.weapon_damage_max > prev.dmax and inj.weapon_speed < prev.speed and inj.synapse > prev.syn and inj.healing_power > prev.hp
		prev = {"dmax": inj.weapon_damage_max, "speed": inj.weapon_speed, "syn": inj.synapse, "hp": inj.healing_power}
		rows.append("%s %.0f-%.0f/%.1fs +%.0f syn +%.0f heal" % [Item.RARITY_NAMES[r], inj.weapon_damage_min, inj.weapon_damage_max, inj.weapon_speed, inj.synapse, inj.healing_power])
	_check(scales, "injector stats scale up by rarity: %s" % "; ".join(rows))
	_check(_slot_names().slice(0, 4) == ["Attack", "Nano Beam", "Pulse", ""], "its own default bar %s" % [_slot_names().slice(0, 4)])
	_ql.train_class_kit("corpsman", LEVEL)
	await _wait(0.1)
	var book = _scene.get_node("Spellbook")
	for pair in [[3, "Triage"], [4, "Regen Field"], [5, "Adrenal Boost"]]:
		_hud._slots[pair[0]]._drop_data(Vector2.ZERO, {"source": "spellbook", "ability": _ab.find_ability(pair[1])})
	_check(_slot_names().slice(0, 6) == ["Attack", "Nano Beam", "Pulse", "Triage", "Regen Field", "Adrenal Boost"], "Triage, Regen Field, Adrenal Boost dragged on")
	var syn := 1.0 + st.synapse / 100.0
	var npc: Npc3D = _scene.get_node("Npcs").spawned.get("NPC_Mira")

	print("[abilities] ---- Scrap Injector auto-attack (darts)")
	_teleport(SPOT)
	await _wait(0.2)
	var dd := await _spawn_drone(_player.global_position + Vector3(0, 0, -20))
	dd.apply_freeze(60.0)
	Targeting.instance().select_target(dd)
	var dhp: float = dd.health
	var syn_aa := 1.0 + st.synapse / 100.0
	_ab.start_auto_attack()
	var dart_at := Vector3.INF
	var dart_muzzle := Vector3.ZERO
	for i in 90:
		await process_frame
		var dart := _scene.find_child("Dart", true, false) as Node3D
		if dart:
			dart_at = dart.get_meta(&"from", dart.global_position)
			dart_muzzle = _player.muzzle_position()
			break
	await _wait(1.0)
	_ab.stop_auto_attack()
	var dealt: float = dhp - dd.health
	var to_target: Vector3 = dd.aim_point() - dart_muzzle
	var off_line := (dart_at - dart_muzzle - to_target.normalized() * (dart_at - dart_muzzle).dot(to_target.normalized())).length() if dart_at != Vector3.INF else INF
	_check(st.class_data.auto_attack_range == 25.0 and st.class_data.auto_attack_scaling == "synapse" and dealt > 0.0
			and dealt >= roundf(3.0 * syn_aa) - 1.0 and dealt <= roundf(5.0 * syn_aa * 1.8) + 1.0
			and dart_muzzle.distance_to(dart_at) < 0.25 and off_line < 0.15,
		"auto-attack at 20 m (range 25): %.0f damage (Synapse scaling), a dart leaving %.2f m from Socket_Muzzle, on the line to the drone (%.3f m off)" % [dealt, dart_muzzle.distance_to(dart_at), off_line])
	dd.queue_free()
	Targeting.instance().clear_target()

	print("[abilities] ---- a cast bar pauses ranged auto-attack")
	_teleport(SPOT)
	await _wait(0.2)
	var pd := await _spawn_drone(_player.global_position + Vector3(0, 0, -15))
	pd.apply_freeze(60.0)
	Targeting.instance().select_target(pd)
	_ab._auto_attack_timer = 0.0
	_key(KEY_1)                                     # Attack
	await _wait(1.0)
	_ab.set_cooldown(_ab.find_ability("Nano Beam"), 0.0)
	_key(KEY_2)                                     # Nano Beam: no friendly target -> on yourself, 1.5 s cast
	await _wait(0.1)
	var sw0: float = _ab.swing_timer().elapsed
	var hp_cast: float = pd.health
	await _wait(1.0)
	var sw1: float = _ab.swing_timer().elapsed
	var paused: bool = _ab.is_casting() and is_equal_approx(sw0, sw1) and _ab.swing_timer().paused and pd.health == hp_cast and _ab.auto_attack_enabled
	await _wait(0.6)
	var sw2: float = _ab.swing_timer().elapsed
	await _wait(0.4)
	_check(paused and not _ab.is_casting() and _ab.swing_timer().elapsed > sw2,
		"Nano Beam's cast bar holds the injector's swing timer at %.2f s (no darts); it runs again after the cast" % sw0)
	_ab.stop_auto_attack()
	pd.queue_free()
	Targeting.instance().clear_target()
	await _wait(1.1)

	print("[abilities] ---- Nano Beam (cast heal on an NPC, on yourself)")
	npc.health = 20.0
	Targeting.instance().select_target(npc)
	_teleport(npc.global_position + Vector3(6, 0, 0))
	await _wait(0.3)
	var e0 := energy.current
	_key(KEY_2)
	await _wait(0.1)
	var casting: bool = _ab.is_casting() and _hud.cast_text() == "Nano Beam"
	await _wait(0.5)
	var cast_glow: float = _player.emitter_glow()
	var channel: float = _player.get_node("Visual/AnimationTree").get("parameters/channel/blend_amount")
	var stream: Node3D = null
	var stream_from := Vector3.INF
	var hand_at := Vector3.ZERO
	for i in 400:                                  # the stream appears when the 1.5 s channel completes
		await physics_frame
		var found := _scene.find_children("*NaniteStream*", "Node3D", true, false)
		if not found.is_empty():
			stream = found[0]
			stream_from = stream.global_position
			hand_at = _player.cast_hand_position()
			break
	var e_after := energy.current
	var hp_after: float = npc.health
	var bar_after: String = _hud.cast_text()
	var released := false
	for i in 4:                                    # the release one-shot turns active on the tree's next update
		released = released or bool(_player.get_node("Visual/AnimationTree").get("parameters/cast/active"))
		await process_frame
	var beam_mesh := stream.get_node_or_null(^"Beam") as MeshInstance3D if stream else null
	var beam_col: Color = ((beam_mesh.mesh as BoxMesh).material as StandardMaterial3D).emission if beam_mesh else Color.BLACK
	var to_npc := npc.aim_point() - stream_from
	var aimed := (-stream.global_basis.z).normalized().dot(to_npc.normalized()) if stream else 0.0
	_check(casting and cast_glow > idle_glow * 3.0 and channel > 0.9 and stream != null and stream_from.distance_to(hand_at) < 0.2
			and aimed > 0.99 and beam_col.g > 0.9 and beam_col.r < 0.5 and released,
		"Nano Beam: channel pose (%.2f) and bracer glow %.1f -> %.1f through the cast bar, then a green nanite stream from the bracer (%.2f m) to Mira (aim %.3f), cast release %s" % [
			channel, idle_glow, cast_glow, stream_from.distance_to(hand_at), aimed, released])
	await _wait(1.0)
	_check(is_equal_approx(_player.emitter_glow(), idle_glow) and float(_player.get_node("Visual/AnimationTree").get("parameters/channel/blend_amount")) < 0.05,
		"after the cast: bracer back to idle glow, channel pose released")
	var beam: float = _ab.find_ability("Nano Beam").amount      # (the class data's amount, not a copy of it)
	_check(casting and hp_after > 20.0 and hp_after - 20.0 >= beam * 0.85 * syn - 1.0 and e_after < e0 - 17.0 and bar_after == "",
		"1.5 s channel on Mira: +%.0f health (%.0f..%.0f before crits), -20 Energy" % [hp_after - 20.0, beam * 0.85 * syn, beam * 1.15 * syn])
	_teleport(npc.global_position + Vector3(40, 0, 0))
	await _wait(0.3)
	_ab.set_cooldown(_ab.find_ability("Nano Beam"), 0.0)
	_last = await _press(KEY_2)
	_check(not _ab.is_casting() and _last == "Out of range", "Nano Beam on Mira from 40 m: '%s'" % _last)
	Targeting.instance().clear_target()
	_player.health = 60.0
	_teleport(SPOT)                                # (open ground: from Mira's spot + 40 m the drone would be behind the wall)
	var d := await _spawn_drone(_player.global_position + Vector3(0, 0, -10))
	d.apply_freeze(120.0)
	d.notice(_player)                                # a drone fighting you: healing yourself makes it angrier
	var threat0: float = d.threat_table.get(_player.get_instance_id(), 0.0)
	await _wait(1.1)
	_player._since_combat = 0.0                    # (no out-of-combat regen mixed into the heal)
	var before: float = _player.health
	_key(KEY_2)
	await _wait(1.7)
	var healed: float = _player.health - before
	var threat1: float = d.threat_table.get(_player.get_instance_id(), 0.0)
	_check(healed > 0.0 and is_equal_approx(threat1 - threat0, healed * 0.5), "no friendly target: heals yourself (+%.0f); the drone fighting you gains half as threat (+%.1f)" % [healed, threat1 - threat0])

	print("[abilities] ---- Triage (self heal)")
	_player.health = 50.0
	await _wait(1.1)
	_key(KEY_4)
	await _wait(0.1)
	var self_stream := not _scene.find_children("*NaniteStream*", "Node3D", true, false).is_empty()
	var tri := _ab.find_ability("Triage")
	_check(_player.health - 50.0 >= tri.amount * 0.85 * syn - 1.0 and _ab.cooldown_left(tri) > tri.cooldown - 1.0 and self_stream,
		"Triage: +%.0f health, %.0f s cooldown, nanite stream from the bracer" % [_player.health - 50.0, tri.cooldown])
	var starter := _ab.weapon()
	var rare := Item.from_dict({"item_name": "Scrap Injector", "gear_id": "scrap_injector", "slot_type": "primary_weapon", "rarity": Item.Rarity.RECLAIMED})
	_ql.gear.slots["primary_weapon"] = rare
	_ql.gear.changed.emit()
	_ql.equipment_changed.emit()
	await process_frame
	var triage := _ab.find_ability("Triage")
	var lo := INF
	for i in 40:
		var r: Dictionary = _ab._scale_amount(triage)
		if not r.is_crit:
			lo = minf(lo, r.amount)
	var syn_r := 1.0 + st.synapse / 100.0
	var ta: float = triage.amount
	_check(is_equal_approx(st.healing_power, 9.0) and lo >= ta * 0.85 * syn_r + 9.0 - 0.01 and lo <= ta * 1.15 * syn_r + 9.0,
		"Rare injector: +9 Healing Power added to every heal (Triage rolls from %.1f = %.0f x 0.85 x %.2f + 9)" % [lo, ta, syn_r])
	_ql.gear.slots["primary_weapon"] = starter
	_ql.gear.changed.emit()
	_ql.equipment_changed.emit()
	await process_frame

	print("[abilities] ---- Pulse")
	Targeting.instance().select_target(d)
	var hp0: float = d.health
	await _wait(1.1)
	e0 = energy.current
	_key(KEY_3)
	await _wait(0.05)
	_ab.stop_auto_attack()
	var bolts := _scene.get_children().filter(func(n: Node) -> bool: return n.name == "Bolt" or String(n.name).begins_with("@Bolt@"))
	var bolt_from_hand: bool = not bolts.is_empty() and (bolts[0] as Node3D).global_position.distance_to(_player.cast_hand_position()) < 1.5
	_check(d.health < hp0 and energy.current < e0 - 12.0 and bool(_player.get_node("Visual/AnimationTree").get("parameters/cast/active")) and bolts.size() == 1 and bolt_from_hand,
		"Pulse: %.0f damage, -15 Energy, cast animation, a green energy bolt from the bracer" % (hp0 - d.health))

	print("[abilities] ---- Regen Field (HoT on an NPC)")
	npc.health = 10.0
	Targeting.instance().select_target(npc)
	_teleport(npc.global_position + Vector3(6, 0, 0))
	await _wait(1.1)
	_key(KEY_5)
	await _wait(0.05)
	var aura_shown := Array(_hud.aura_names(true)).has("Regen Field")
	var ticks := 0
	var last := npc.health
	for i in 120:                              # 8 s
		await physics_frame
		await physics_frame
		if npc.health > last:
			ticks += 1
			last = npc.health
		if _ab.get_hots_on_target(npc).is_empty() and i > 10:
			break
	_check(ticks == 6 and _ab.get_hots_on_target(npc).is_empty() and aura_shown, "6 heals over 6 s on Mira (+%.0f), shown on her target frame" % (npc.health - 10.0))

	print("[abilities] ---- Adrenal Boost (buff)")
	Targeting.instance().clear_target()
	await _wait(1.1)
	var sp0 := _ab.speed_multiplier()
	_key(KEY_6)
	await _wait(0.05)
	_check(is_equal_approx(_ab.speed_multiplier(), sp0 * 1.3) and Array(_hud.aura_names()).has("Adrenal Boost"), "Adrenal Boost: run speed x1.3, buff icon")
	_teleport(SPOT)                                # open ground
	await _wait(0.2)
	Input.action_press("move_up")
	await _wait(0.6)
	var boosted := Vector2(_player.velocity.x, _player.velocity.z).length()
	Input.action_release("move_up")
	await _wait(6.0)
	_check(is_equal_approx(_ab.speed_multiplier(), sp0) and boosted > _player.run_speed * _player._speed_factor * 1.25,
		"moving at %.2f m/s while boosted (run %.2f); wears off after 6 s" % [boosted, _player.run_speed * _player._speed_factor])

	print("[abilities] ---- absorb shield engine (2D Mending Pulse)")
	var mending := Ability.from_dict({"ability_name": "Mending Pulse", "unlock_level": 1, "icon_color": [0.3, 0.75, 1.0],
		"type": "absorb_shield", "target_type": "ally", "damage_scaling": "synapse", "amount": 60.0, "duration": 8.0,
		"cast_range": 29.2, "cooldown": 15.0, "cost": 30.0})
	_ab.known.append(mending)                      # (a stand-in, not one of the Corpsman's own: learned by hand)
	_ab.set_slot(6, mending)
	await _wait(1.1)
	_key(KEY_7)
	await _wait(0.05)
	var sh: AbsorbShield = _player.shield
	var amount := sh.amount
	var bubble: Node3D = _player.get_node_or_null("ShieldBubble")
	_check(sh.is_active() and amount >= 60.0 * 0.85 * syn - 1.0 and bubble and bubble.visible and Array(_hud.aura_names()).has("Shield"),
		"shield on yourself: absorbs %.0f, bubble up, buff icon" % amount)
	var hp: float = _player.health
	_player.take_damage(20.0, "Test")
	_check(_player.health == hp and is_equal_approx(sh.amount, amount - 20.0), "a 20 hit is absorbed (shield %.0f left), health untouched" % sh.amount)
	_player.take_damage(amount, "Test")
	_check(not sh.is_active() and is_equal_approx(_player.health, hp - 20.0) and not bubble.visible, "a bigger hit breaks it: the rest (20) reaches health, bubble gone")
	_ab.set_cooldown(mending, 0.0)
	Targeting.instance().select_target(npc)
	_teleport(npc.global_position + Vector3(6, 0, 0))
	await _wait(1.1)
	_key(KEY_7)
	await _wait(0.1)
	_check(npc.shield != null and npc.shield.is_active() and Array(_hud.aura_names(true)).has("Shield"), "on Mira: her shield shows on the target frame")
	_ab.clear_slot(5)
	Targeting.instance().clear_target()
	d.queue_free()


# ------------------------------------------------------------------ gear library

func _gear_library() -> void:
	print("[abilities] ---- gear library (data/gear_catalog.json)")
	var info := GearCatalog.item("scrap_pistol")
	var model := GearCatalog.instantiate("scrap_pistol", "standard_issue")
	var slots := {}
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			slots[mi.mesh.surface_get_material(i).resource_name] = true
	model.free()
	var tiers: Array = GearCatalog.data().rarities.keys()
	_check(slots.has("GEAR_Body") and slots.has("GEAR_Trim") and slots.has("GEAR_Glow") and tiers.size() == 5
			and Array(info.rarities) == ["standard_issue", "field_tested", "reclaimed", "prototype", "relic"],
		"scrap_pistol.glb has the three gear slots %s; 5 tiers" % [slots.keys()])
	var mapping := PackedStringArray()
	for r in Item.Rarity.values():
		mapping.append("%s->%s" % [Item.RARITY_NAMES[r], GearCatalog.tier_for_rarity(r)])
	var same := true
	for r in Item.Rarity.values():
		same = same and GearCatalog.tier_for_rarity(r) == Item.RARITY_IDS[r] and GearCatalog.tier_name(Item.RARITY_IDS[r]) == Item.RARITY_NAMES[r]
	_check(same and Item.Rarity.size() == 5, "item rarity = gear tier, five of them: %s" % ", ".join(mapping))
	var ok := true
	var seen := PackedStringArray()
	for r in [Item.Rarity.STANDARD_ISSUE, Item.Rarity.FIELD_TESTED, Item.Rarity.RECLAIMED, Item.Rarity.PROTOTYPE, Item.Rarity.RELIC]:
		var gun := Item.from_dict({"item_name": "Scrap Pistol", "gear_id": "scrap_pistol", "slot_type": "primary_weapon",
			"rarity": r, "weapon_speed": 2.6, "weapon_damage": 7.0})
		_ql.bags.add_item(gun)
		var xp_was := _ql.xp
		if r == Item.Rarity.RELIC:
			_ql.xp = PlayerStats.xp_for_level(PlayerStats.max_level())      # Relics need the level cap (no signal: stats stay)
		ItemSlot.activate(_ql.bags.slots.find(gun), _player)
		_ql.xp = xp_was
		await process_frame
		var tier := GearCatalog.tier_for_rarity(r)
		var td := GearCatalog.tier(tier)
		var att := (_player.get_node("Visual/Model") as Node).find_child("Held_scrap_pistol", true, false)
		var held: Node3D = att.get_child(0) if att else null
		var trim: StandardMaterial3D = null
		var glow: StandardMaterial3D = null
		for mi: MeshInstance3D in held.find_children("*", "MeshInstance3D", true, false) if held else []:
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i) as StandardMaterial3D
				if m.resource_name.begins_with("GEAR_Trim"):
					trim = m
				elif m.resource_name.begins_with("GEAR_Glow"):
					glow = m
		var tc: Array = td.trim.color
		var good: bool = held != null and held.get_meta(&"tier") == tier and trim != null and glow != null \
				and trim.albedo_color.is_equal_approx(Color(tc[0], tc[1], tc[2])) and is_equal_approx(glow.emission_energy_multiplier, float(td.glow.energy)) \
				and _ab.weapon() == gun and _held() == "Held_scrap_pistol"
		ok = ok and good
		seen.append("%s:%s%s" % [Item.RARITY_NAMES[r], GearCatalog.tier_name(tier), "" if good else "(WRONG)"])
	_check(ok, "equipping each rarity shows its tier in hand: %s" % ", ".join(seen))
	await _weapon_sockets()
	await _loot_weapons()


## Socket rule: every weapon GLB has Socket_Grip / Socket_Muzzle; attach() aligns Socket_Grip to the bone at the
## catalog's shared offset (per-item keys override the rule), closes the hand, and shots leave from Socket_Muzzle.
func _weapon_sockets() -> void:
	var m := GearCatalog.instantiate("scrap_pistol", "standard_issue")
	var grip_t := GearCatalog.socket_transform(m, GearCatalog.SOCKET_GRIP)
	var muzzle_t := GearCatalog.socket_transform(m, GearCatalog.SOCKET_MUZZLE)
	var ahead := (muzzle_t.origin - grip_t.origin).dot(-grip_t.basis.z)
	_check(m.find_child(GearCatalog.SOCKET_GRIP, true, false) != null and m.find_child(GearCatalog.SOCKET_MUZZLE, true, false) != null
			and ahead > 0.15 and grip_t.basis.y.dot(Vector3.UP) > 0.99,
		"scrap_pistol.glb has Socket_Grip (+Y up) and Socket_Muzzle %.2f m ahead along the barrel (-Z)" % ahead)
	m.free()
	var inj := GearCatalog.instantiate("scrap_injector", "relic")
	var inj_slots := {}
	var fluid: StandardMaterial3D = null
	for mi: MeshInstance3D in inj.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as StandardMaterial3D
			inj_slots[mi.mesh.surface_get_material(i).resource_name] = true
			if mat.resource_name == "GEAR_Fluid":
				fluid = mat
	var inj_grip := GearCatalog.socket_transform(inj, GearCatalog.SOCKET_GRIP)
	var inj_ahead := (GearCatalog.socket_transform(inj, GearCatalog.SOCKET_MUZZLE).origin - inj_grip.origin).dot(-inj_grip.basis.z)
	_check(inj_slots.has_all(["GEAR_Body", "GEAR_Trim", "GEAR_Glow", "GEAR_Fluid", "GEAR_Glass"]) and fluid != null
			and fluid.emission.g > 2.0 * fluid.emission.r and fluid.emission.g > 2.0 * fluid.emission.b and inj_ahead > 0.2 and GearCatalog.attach_settings("scrap_injector").position == GearCatalog.attach_rule("weapon").position,
		"scrap_injector.glb: rarity slots + fixed GEAR_Fluid / GEAR_Glass (vials stay green in Relic), sockets (muzzle %.2f m ahead), shared weapon offset" % inj_ahead)
	inj.free()
	var rule := GearCatalog.attach_rule("weapon")          # (as resolved for the bodies in use: the Synty hand has its own)
	var items: Dictionary = GearCatalog.data().items
	items["_override_test"] = {"attach": {"rule": "weapon", "position": [0, 0.1, 0]}}
	var merged := GearCatalog.attach_settings("_override_test")
	items.erase("_override_test")
	_check(GearCatalog.attach_settings("scrap_pistol").position == rule.position and merged.position == [0, 0.1, 0]
			and merged.bone == rule.bone and merged.rotation_degrees == rule.rotation_degrees and merged.has("grip_pose"),
		"weapons share the catalog's attach.weapon offset; an item's own attach keys override it (rest kept)")
	var model := _player.get_node("Visual/Model") as Node3D
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	var att := model.find_child("Held_scrap_pistol", true, false) as BoneAttachment3D
	await process_frame
	var grip := att.find_child(GearCatalog.SOCKET_GRIP, true, false) as Node3D if att else null
	# (the hand as the attachment sees it: after the skeleton's modifiers -- the posture, the stance -- which only hold
	# while the skeleton updates; sampled there, with the socket in the same update)
	var got := {}
	var sample := func() -> void:
		got["hand"] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand"))
		if grip:
			got["grip"] = grip.global_transform
	sk.skeleton_updated.connect(sample)
	for i in 3:
		await process_frame
	sk.skeleton_updated.disconnect(sample)
	var want: Transform3D = (got.get("hand", Transform3D()) as Transform3D) * GearCatalog.attach_offset(rule)
	var at: Transform3D = got.get("grip", grip.global_transform if grip else Transform3D())
	var err := at.origin.distance_to(want.origin) if grip else INF
	var turn := rad_to_deg(Quaternion(at.basis.orthonormalized()).angle_to(Quaternion(want.basis.orthonormalized()))) if grip else INF
	var hand_grip := sk.get_node_or_null(^"HandGrip_scrap_pistol") as HandGrip
	_check(err < 0.002 and turn < 0.5 and hand_grip != null and _held() == "Held_scrap_pistol",
		"Socket_Grip sits on the RightHand offset (%.1f mm, %.2f deg off), HandGrip closes the fingers" % [err * 1000.0, turn])
	var muzzle := GearCatalog.muzzle(att)
	_check(muzzle != null and _player.muzzle_position().is_equal_approx(muzzle.global_position),
		"shots and muzzle effects leave from Socket_Muzzle")


## Two-handed weapons (gear catalog two_handed): the Operator with the Pipe Rifle stands, shoots and reloads with the
## Rifle_* clips (tools/build_rifle_clips.gd), the left hand on the rifle's foregrip (RifleGrip); every Operator ability
## that fires from the weapon plays the rifle shot (standing and running) with the shot leaving the rifle's muzzle, the
## knife strike stays a melee swing; back on the pistol the pistol clips return and the left hand is free.
func _operator_rifle() -> void:
	print("[abilities] ---- two-handed rifles (Operator)")
	var tree: AnimationTree = _player.get_node("Visual/AnimationTree")
	var root := tree.tree_root as AnimationNodeBlendTree
	var clip := func(node: StringName) -> String:
		return String((root.get_node(node) as AnimationNodeAnimation).animation)
	var pistol := _ql.gear.get_item("primary_weapon")
	var rifle := Item.from_dict({"item_name": "Pipe Rifle", "gear_id": "scrap_pipe_rifle", "rarity": "standard_issue", "slot_type": "primary_weapon",
		"weapon_speed": 2.6, "weapon_damage": 9.0, "precision": 2.0})
	_ql.gear.slots["primary_weapon"] = rifle
	_ql.gear.changed.emit()
	_player._refresh_held()
	await _wait(0.2)
	var grip: RifleGrip = _player.rifle_grip()
	_check(_player.holds_rifle() and grip != null and _held() == "Held_scrap_pipe_rifle" and _idle_combat() == "Rifle_Idle"
			and clip.call(&"stand_shot") == "Rifle_Shoot" and clip.call(&"run_shot") == "Rifle_Run_Shoot" and clip.call(&"reload_clip") == "Rifle_Reload",
		"the Pipe Rifle is two-handed: combat stance %s, shots %s / %s, reload %s, a RifleGrip on the left hand"
			% [_idle_combat(), clip.call(&"stand_shot"), clip.call(&"run_shot"), clip.call(&"reload_clip")])
	var lib := CharacterCatalog.animation_library()
	_check(["Rifle_Idle", "Rifle_Aim", "Rifle_Shoot", "Rifle_Run_Shoot", "Rifle_Reload"].all(func(n: String) -> bool: return lib.has_animation(n)),
		"the v7 library has the five rifle clips")
	var drone := await _spawn_drone(_player.global_position + Vector3(0, 0, -12))
	var muzzle := GearCatalog.muzzle(_player.get_node("Visual/Model").find_child("Held_scrap_pipe_rifle", true, false))
	var abilities: Array = (_player.stats.class_data.get("abilities", []) as Array) + (_player.stats.class_data.get("spec_abilities", []) as Array)
	var fired := PackedStringArray()
	var bad := PackedStringArray()
	var worst := 0.0
	for d: Dictionary in abilities:
		if String(d.get("effect_source", "weapon_muzzle")) != "weapon_muzzle" or String(d.get("target_type", "")) == "self":
			continue
		var anim := String(d.get("animation", ""))
		_player.on_shot(drone, true, Color(), anim, "weapon_muzzle")
		# (the left hand read inside the skeleton's update, after RifleGrip has placed it)
		var got := {}
		var sk := grip.get_skeleton()
		var sample := func() -> void:
			got["hand"] = grip.hands["Left"]
			got["fore"] = grip.fore_global
			got["n"] = int(got.get("n", 0)) + 1
		sk.skeleton_updated.connect(sample)
		await _wait(0.12)
		sk.skeleton_updated.disconnect(sample)
		var shot := bool(tree.get("parameters/shoot/active"))
		var melee := bool(tree.get("parameters/melee/active"))
		var name := String(d.get("ability_name", "?"))
		if anim == "melee":
			if not melee or shot or grip.weight > 0.5:
				bad.append("%s (melee: shoot %s melee %s, left hand on the rifle %.2f)" % [name, shot, melee, grip.weight])
			await _wait(1.0)                       # (the global cooldown: the swing is over before the next shot)
		else:
			var off := (got.get("hand", Vector3.INF) as Vector3).distance_to(got.get("fore", Vector3.ZERO)) if got.has("hand") else INF
			worst = maxf(worst, off)
			print("[abilities]        %s: left wrist %.3f m from the fore grip (grip weight %.2f, %d samples)" % [name, off, grip.weight, int(got.get("n", 0))])
			if not shot or grip.weight < 0.9 or off > 0.15 or not _player.muzzle_position().is_equal_approx(muzzle.global_position):
				bad.append("%s (shot %s, grip %.2f, hand %.2f m from the fore grip)" % [name, shot, grip.weight, off])
			fired.append(name)
		await _wait(0.5)
	_check(bad.is_empty() and fired.size() >= 15,
		"every Operator ability that fires (%d: %s) plays Rifle_Shoot with both hands on the rifle (left wrist <= %.2f m from the fore grip) from its muzzle; the knife strike stays melee (the left hand off the rifle)%s"
			% [fired.size(), ", ".join(fired.slice(0, 6)) + "...", worst, (" BAD: %s" % ", ".join(bad)) if not bad.is_empty() else ""])
	_player.velocity = Vector3(5, 0, 0)
	_player._update_animation(0.016)
	_player.on_shot(drone, false)
	_check(float(tree.get("parameters/shoot_pick/blend_amount")) == 1.0 and clip.call(&"run_shot") == "Rifle_Run_Shoot",
		"running fire picks Rifle_Run_Shoot")
	_player.velocity = Vector3.ZERO
	drone.queue_free()
	if pistol:
		_ql.gear.slots["primary_weapon"] = pistol
		_ql.gear.changed.emit()
	_player._refresh_held()
	await _wait(0.2)
	_check(not _player.holds_rifle() and _player.rifle_grip() == null and clip.call(&"stand_shot") == "Gun_Shoot" and clip.call(&"run_shot") == "Run_Shoot"
			and _idle_combat() == String(_player.stats.class_data.get("idle_combat", "Idle_Gun")),
		"back on the pistol: Gun_Shoot / Run_Shoot and the class's %s stance, the left hand free" % _idle_combat())


## Generated weapons (LootGenerator) and old statless drops get damage range, attack speed and their type's stat from
## data/gear_catalog.json weapon_rules, so no equippable weapon can switch auto-attack off.
func _loot_weapons() -> void:
	print("[abilities] ---- generated weapons: catalog weapon_rules")
	var kinds := {}
	var bad := PackedStringArray()
	var weapons := 0
	for i in 400:
		var it := LootGenerator.generate_item(1 + i % 23)         # (every band's family: Scrap, Salvager, Frontier Guard)
		if it.slot_type != "primary_weapon":
			continue
		weapons += 1
		var injector := it.gear_id in ["scrap_injector", "patchwork_injector"]
		var rule := GearCatalog.weapon_rule(it.weapon_kind)
		var stat := "synapse" if injector else String(rule.get("stat", ""))
		if (it.weapon_speed <= 0.0 or it.weapon_damage_min <= 0.0 or it.weapon_damage_max <= it.weapon_damage_min or (it.weapon_kind == "" and not injector)
				or float(it.get(stat)) < 1.0 or it.weapon_type() != ("ranged" if injector else String(rule.get("weapon_type", "")))):
			bad.append(it.item_name)
		var k := "Injector" if injector else it.weapon_kind
		kinds[k] = int(kinds.get(k, 0)) + 1
	# (random drops come in the gear families' four kinds: Rifle, Pulse Pistol, Blade and an injector -- the Scrap
	# family's is the catalog Scrap Injector line, the others roll the Injector rule; axes and cannons come from tables
	# that ask for them: verify_gear_families)
	_check(weapons > 0 and bad.is_empty() and kinds.size() == 4 and not kinds.has("default"),
		"%d generated weapons all have damage range, speed and their type's stat (%s)%s" % [weapons, kinds, (" BAD: %s" % bad) if not bad.is_empty() else ""])
	var rows := PackedStringArray()
	var scales := true
	var prev: Item = null
	for r in [Item.Rarity.STANDARD_ISSUE, Item.Rarity.FIELD_TESTED, Item.Rarity.RECLAIMED, Item.Rarity.PROTOTYPE, Item.Rarity.RELIC]:
		var rifle := Item.new()
		rifle.item_name = "Test Rifle"
		rifle.slot_type = "primary_weapon"
		rifle.rarity = r
		GearCatalog.apply_weapon_rule(rifle, "Rifle", 6)
		if prev:
			scales = scales and rifle.weapon_damage_max > prev.weapon_damage_max and rifle.precision >= prev.precision
		prev = rifle
		rows.append("%s %.0f-%.0f +%.0f" % [Item.RARITY_NAMES[r], rifle.weapon_damage_min, rifle.weapon_damage_max, rifle.precision])
	var low := Item.new()
	low.slot_type = "primary_weapon"
	var high := Item.new()
	high.slot_type = "primary_weapon"
	GearCatalog.apply_weapon_rule(low, "Blade", 1)
	GearCatalog.apply_weapon_rule(high, "Blade", 10)
	_check(scales and high.weapon_damage_max > low.weapon_damage_max and low.weapon_speed == 2.4 and low.weapon_type() == "melee",
		"weapon rules scale with rarity (L6 Rifle: %s) and level (Blade L1 %.0f-%.0f, L10 %.0f-%.0f; 2.4 s, melee)" % [
			"; ".join(rows), low.weapon_damage_min, low.weapon_damage_max, high.weapon_damage_min, high.weapon_damage_max])
	var old := Item.from_dict({"item_name": "Hardened Battle Axe", "slot_type": "primary_weapon", "rarity": Item.Rarity.RECLAIMED, "power": 10.0, "vitality": 7.0})
	var again := Item.from_dict(old.to_dict())
	var unknown := Item.from_dict({"item_name": "Odd Thing", "slot_type": "primary_weapon", "rarity": Item.Rarity.STANDARD_ISSUE, "precision": 2.0})
	_check(old.weapon_kind == "Battle Axe" and old.weapon_speed == 3.4 and old.weapon_damage_max > old.weapon_damage_min and old.power == 10.0
			and old.vitality == 7.0 and old.weapon_type() == "melee" and again.weapon_kind == "Battle Axe" and again.weapon_damage_max == old.weapon_damage_max
			and unknown.weapon_speed > 0.0 and unknown.weapon_kind == "default",
		"an old statless drop loads as a weapon: Hardened Battle Axe %.0f-%.0f / %.1f s, its +10 Might kept (level estimated 5); an unknown name uses the default rule" % [
			old.weapon_damage_min, old.weapon_damage_max, old.weapon_speed])
	var keep := _ql.gear.get_item("primary_weapon")
	var axe := LootGenerator.generate_item(4)
	while axe.slot_type != "primary_weapon":
		axe = LootGenerator.generate_item(4)
	_ql.gear.slots["primary_weapon"] = axe
	_ql.gear.changed.emit()
	await process_frame
	var d := await _spawn_drone(SPOT + Vector3(0, 0, -6))
	d.apply_freeze(10.0)
	Targeting.instance().select_target(d)
	var started := _ab.toggle_auto_attack()
	_ab.stop_auto_attack()
	_check(started and _ab.weapon() == axe, "equipping a generated %s (%s): Attack switches auto-attack on" % [axe.item_name, axe.weapon_type()])
	d.queue_free()
	Targeting.instance().clear_target()
	_ql.gear.slots["primary_weapon"] = keep
	_ql.gear.changed.emit()
	await process_frame


# ------------------------------------------------------------------ secondary stats

## Equips `stats` (Item property -> value) on a test augment ("" relic_effect = none) and lets the player recompute.
func _wear(stats: Dictionary, relic := "") -> Item:
	var it := Item.new()
	it.item_name = "Test Augment"
	it.slot_type = "augment"
	for k in stats:
		it.set(k, stats[k])
	if relic != "":
		it.rarity = Item.Rarity.RELIC
		it.relic_effect = relic
	_ql.gear.slots["augment"] = it
	_ql.gear.changed.emit()
	_ql.equipment_changed.emit()
	await _frames(2)
	_player.max_health = 5000.0                    # (the recompute put max health back: room for the hits / heals below)
	_player.health = 4000.0
	return it


func _unwear() -> void:
	_ql.gear.slots["augment"] = null
	_ql.gear.changed.emit()
	_ql.equipment_changed.emit()
	await _frames(2)


## A non-crit roll of `ab` (amount fixed by amount_min / amount_max): the first of up to 200 tries that didn't crit.
func _plain(ab: Ability) -> float:
	for i in 200:
		var r: Dictionary = _ab._scale_amount(ab)
		if not r.is_crit:
			return float(r.amount)
	return -1.0


func _secondary_stats() -> void:
	print("[abilities] ---- secondary stats in the combat math (Operator, level %d)" % _player.stats.level)
	_teleport(SPOT)
	await _wait(0.3)
	var st: PlayerStats = _player.stats
	var lvl := st.level
	var per := func(stat: String) -> float:      # rating for 1% at this level
		var c: Dictionary = PlayerStats.secondary_table()[stat]
		return float(c.rating_per_percent) + float(c.per_level) * (lvl - 1)
	var tech := Ability.from_dict({"ability_name": "T", "type": "damage", "effect_source": "cast_hand", "amount_min": 10.0, "amount_max": 10.0})
	var dot := Ability.from_dict({"ability_name": "D", "type": "damage_over_time", "effect_source": "weapon_muzzle", "amount_min": 10.0, "amount_max": 10.0, "tick_interval": 1.0, "duration": 4.0})
	var shot := Ability.from_dict({"ability_name": "W", "type": "damage", "effect_source": "weapon_muzzle", "amount_min": 10.0, "amount_max": 10.0})
	var heal := Ability.from_dict({"ability_name": "H", "type": "heal", "amount_min": 20.0, "amount_max": 20.0})
	var hot := Ability.from_dict({"ability_name": "HoT", "type": "heal_over_time", "amount_min": 5.0, "amount_max": 5.0, "tick_interval": 1.0, "duration": 6.0})
	var shield := Ability.from_dict({"ability_name": "S", "type": "absorb_shield", "amount_min": 30.0, "amount_max": 30.0})
	var base := [_plain(tech), _plain(dot), _plain(shot), _plain(heal), _plain(hot), _plain(shield)]

	await _wear({"potency": 12.0})
	_check(is_equal_approx(_plain(tech), base[0] + 12.0) and is_equal_approx(_plain(dot), base[1] + 12.0) and is_equal_approx(_plain(shot), base[2])
			and is_equal_approx(_plain(heal), base[3]),
		"Potency +12: tech damage %.0f -> %.0f, DoT tick %.0f -> %.0f; weapon shot and heals unchanged" % [base[0], _plain(tech), base[1], _plain(dot)])
	await _wear({"healing_power": 9.0})
	_check(is_equal_approx(_plain(heal), base[3] + 9.0) and is_equal_approx(_plain(hot), base[4] + 9.0) and is_equal_approx(_plain(shield), base[5] + 9.0)
			and is_equal_approx(_plain(tech), base[0]),
		"Healing Power +9: heal %.0f -> %.0f, HoT tick %.0f -> %.0f, absorb shield %.0f -> %.0f; damage unchanged" % [base[3], _plain(heal), base[4], _plain(hot), base[5], _plain(shield)])

	# Haste: 25%
	var rail := _ab.find_ability("Rail Shot")
	var cast0 := _ab.cast_duration(rail)
	var swing0 := _ab.attack_interval()
	var gcd0 := _ab.gcd_duration()
	await _wear({"haste": 25.0 * per.call("haste")})
	var drone := await _spawn_drone(SPOT + Vector3(0, 0, -12))
	drone.apply_freeze(30.0)
	_ab._add_dot(dot, drone)
	var dot_tick: float = _ab._dots.back().tick_interval
	_ab._dots.clear()
	_ab._use_hot(hot, 8, _player)
	var hot_tick: float = _ab._hots.back().tick_interval
	_ab._hots.clear()
	_ab.active_slot_buffs.erase(8)
	_check(is_equal_approx(st.haste_pct(), 25.0) and is_equal_approx(_ab.cast_duration(rail), cast0 / 1.25) and is_equal_approx(_ab.attack_interval(), swing0 / 1.25)
			and is_equal_approx(_ab.gcd_duration(), gcd0 / 1.25) and is_equal_approx(dot_tick, 0.8) and is_equal_approx(hot_tick, 0.8),
		"Haste 25%%: Rail Shot cast %.2f -> %.2f s, pistol %.2f -> %.2f s, GCD %.2f -> %.2f s, DoT / HoT ticks 1.0 -> %.2f / %.2f s" % [
			cast0, _ab.cast_duration(rail), swing0, _ab.attack_interval(), gcd0, _ab.gcd_duration(), dot_tick, hot_tick])
	Targeting.instance().select_target(drone)
	_ab.stop_auto_attack()
	_ab.set_cooldown(rail, 0.0)
	await _wait(1.1)
	var landed: Array[float] = []                  # (lambdas capture locals by value: collect into an array)
	var t := [0.0]                                 # (game time: physics ticks, counted below)
	var done := func(_a: Ability) -> void: landed.append(t[0])
	_ab.cast_finished.connect(done)
	_player.resource.set_current(100.0)
	_ab.gcd_remaining = 0.0
	var n_warn := _warnings.size()
	_ab.try_use_ability(1)
	for i in 200:
		await physics_frame
		t[0] += TestEnv.tick()
		if not landed.is_empty():
			break
	_ab.cast_finished.disconnect(done)
	var cast_s: float = landed[0] if not landed.is_empty() else -1.0
	_ab.stop_auto_attack()
	_check(cast_s > 0.0 and absf(cast_s - 0.8) < 0.08, "a hasted Rail Shot lands after %.2f s (1.0 / 1.25)%s" % [cast_s, "" if cast_s > 0.0 else " %s" % [_warnings.slice(n_warn)]])
	await _wear({"haste": 1000.0})
	_check(is_equal_approx(_ab.gcd_duration(), 0.75), "huge Haste: the GCD stops at its 0.75 s floor (%.2f)" % _ab.gcd_duration())

	# Critical Strike
	var crit0 := _ab.crit_chance()
	await _wear({"crit": 25.0 * per.call("crit")})
	var crit1 := _ab.crit_chance()
	await _wear({"crit": 1000.0})
	var heal_crits := 0
	for i in 20:
		heal_crits += int(_ab._scale_amount(heal).is_crit)
	_check(is_equal_approx(crit1 - crit0, 0.25) and heal_crits == 20, "Critical Strike: +25%% rating -> crit %.1f%% -> %.1f%%; heals crit too (%d / 20 at 100%%+)" % [crit0 * 100.0, crit1 * 100.0, heal_crits])

	# Recovery: Focus regen
	var res: ResourcePool = _player.resource
	await _unwear()
	res.set_current(0.0)
	await _wait(1.0)
	var regen0 := res.current
	await _wear({"recovery": 50.0 * per.call("recovery")})
	res.set_current(0.0)
	await _wait(1.0)
	var regen1 := res.current
	_check(is_equal_approx(_player.stats.recovery_pct(), 50.0) and absf(regen1 / maxf(regen0, 0.01) - 1.5) < 0.12,
		"Recovery 50%%: Focus regen over 1 s %.1f -> %.1f" % [regen0, regen1])

	# Armor: physical only
	_player.max_health = 5000.0
	_player.health = 5000.0
	await _wear({"armor": 100.0})
	var red := PlayerStats.armor_to_reduction(100.0, lvl)
	var h0: float = _player.health
	_player.take_damage(100.0, "Test", null, "physical")
	var phys: float = h0 - _player.health
	h0 = _player.health
	_player.take_damage(100.0, "Test", null, "energy")
	var energy: float = h0 - _player.health
	_check(is_equal_approx(phys, 100.0 * (1.0 - red)) and is_equal_approx(energy, 100.0) and red > 0.3,
		"Armor 100: a 100 physical hit takes %.0f (-%.1f%%), a 100 energy hit takes %.0f" % [phys, red * 100.0, energy])

	# Relic effects
	await _wear({"armor": 100.0}, "aegis")
	h0 = _player.health
	Targeting.instance().select_target(drone)
	_player.take_damage(100.0, "Test", null, "physical")
	var aegis_hit: float = h0 - _player.health
	await _wear({}, "siphon")
	_player.health = 1000.0
	_ab._damage(drone, 100.0, false)
	var siphoned: float = _player.health - 1000.0
	await _wear({}, "bulwark")
	var bulwark_heal := _plain(heal)
	await _wear({}, "overclock")
	_player.resource.set_current(100.0)
	_ab.set_cooldown(rail, 0.0)
	_ab.gcd_remaining = 0.0
	_ab.try_use_ability(1)
	for i in 200:
		await physics_frame
		if not _ab.is_casting():
			break
	var after_cast: float = _player.resource.current
	await _wear({}, "echo")
	var echo: Dictionary = GearCatalog.data().relic_effects.echo
	var chance: float = echo.chance
	echo.chance = 1.0
	_ab.echo_strikes = 0
	_ab._auto_attack_timer = 10.0
	_ab.start_auto_attack()
	await _wait(0.5)
	_ab.stop_auto_attack()
	echo.chance = chance
	_check(is_equal_approx(aegis_hit, 100.0 * (1.0 - red) * 0.9) and is_equal_approx(siphoned, 8.0) and is_equal_approx(bulwark_heal, base[3] * 1.15)
			and after_cast >= 100.0 - rail.cost + rail.cost * 0.25 - 0.01 and _ab.echo_strikes >= 1,
		"Relics: Aegis %.0f physical (-10%% more), Siphon heals %.0f of 100 dealt, Bulwark heal %.0f -> %.0f, Overclock refunds a quarter of Rail Shot's %.0f Focus (%.1f left), Echo strikes again (%d)" % [
			aegis_hit, siphoned, base[3], bulwark_heal, rail.cost, after_cast, _ab.echo_strikes])
	var twin := Item.new()
	twin.slot_type = "implant"
	twin.rarity = Item.Rarity.RELIC
	twin.relic_effect = "echo"
	_ql.gear.slots["implant"] = twin
	_ql.equipment_changed.emit()
	await _frames(2)
	_check(_player.stats.relic_effects.size() == 1, "two Relics with the same effect count once (unique)")
	_ql.gear.slots["implant"] = null
	await _unwear()
	drone.queue_free()
	Targeting.instance().clear_target()


## Hollowfront's five tiers, migration, Relics, stat budgets, profiles, loot contents, tooltips and the character sheet.
func _rarity_and_loot() -> void:
	print("[abilities] ---- rarity tiers, stat budgets, loot profiles")
	var names := Item.Rarity.values().map(func(r: int) -> String: return Item.RARITY_NAMES[r])
	_check(names == ["Standard-Issue", "Field-Tested", "Reclaimed", "Prototype", "Relic"]
			and Item.RARITY_COLORS[Item.Rarity.STANDARD_ISSUE].s < 0.05 and Item.RARITY_COLORS[Item.Rarity.FIELD_TESTED].g > 0.8
			and Item.RARITY_COLORS[Item.Rarity.RECLAIMED].b > 0.9 and Item.RARITY_COLORS[Item.Rarity.PROTOTYPE].r > 0.6 and Item.RARITY_COLORS[Item.Rarity.PROTOTYPE].b > 0.8
			and Item.RARITY_COLORS[Item.Rarity.RELIC].r > 0.95 and Item.RARITY_COLORS[Item.Rarity.RELIC].g > 0.5,
		"five tiers %s: gray, green, blue, purple, orange" % [names])
	var rows_ok := true
	for id in GearCatalog.data().items:
		var ws: Dictionary = GearCatalog.item(id).get("weapon_stats", {})
		rows_ok = rows_ok and (ws.is_empty() or ws.keys() == Item.RARITY_IDS.values())
	var wr: Dictionary = GearCatalog.data().weapon_rules
	rows_ok = rows_ok and wr.rarity_damage.keys() == Item.RARITY_IDS.values() and wr.rarity_stat.keys() == Item.RARITY_IDS.values() \
			and GearCatalog.stat_budget().tiers.keys() == Item.RARITY_IDS.values()
	_check(rows_ok, "every catalog weapon_stats row set, weapon_rules and stat_budget use the five tier ids")
	var old := QuestLog.migrate_item_rarities({"version": 2, "inventory": [{"item_name": "A", "slot_type": "belt", "rarity": 0},
		{"item_name": "B", "slot_type": "belt", "rarity": 1}, {"item_name": "C", "slot_type": "belt", "rarity": 2}, {"item_name": "D", "slot_type": "belt", "rarity": 5}],
		"equipped": {"augment": {"item_name": "E", "slot_type": "augment", "rarity": 4}, "belt": {"item_name": "F", "slot_type": "belt", "rarity": "rare"}}})
	var q := QuestLog.new()
	q.apply_save_dict({"version": 2, "inventory": [{"item_name": "Old Relic Belt", "slot_type": "belt", "rarity": 5}], "equipped": {"augment": {"item_name": "Old Core", "slot_type": "augment", "rarity": 3}}})
	var loaded: Item = q.bags.get_item(0)
	var eq: Item = q.gear.get_item("augment")
	_check(old.inventory.map(func(d: Dictionary) -> String: return d.rarity) == ["standard_issue", "standard_issue", "field_tested", "relic"]
			and old.equipped.augment.rarity == "prototype" and old.equipped.belt.rarity == "reclaimed"
			and loaded.rarity == Item.Rarity.RELIC and loaded.relic_effect != "" and eq.rarity == Item.Rarity.RECLAIMED
			and Item.rarity_from("uncommon") == Item.Rarity.FIELD_TESTED and Item.rarity_from("Prototype") == Item.Rarity.PROTOTYPE,
		"old saves migrate (Poor / Common -> Standard-Issue ... Legendary -> Relic, which gains a relic effect: %s); old names still read" % loaded.relic_effect)
	q.free()

	# Relics: max level only, always with an effect
	var relics_low := 0
	for i in 1500:
		relics_low += int(LootGenerator.generate_item(PlayerStats.max_level() - 1).rarity == Item.Rarity.RELIC)
	var relics: Array[Item] = []
	for i in 1500:
		var it := LootGenerator.generate_item(PlayerStats.max_level())
		if it.rarity == Item.Rarity.RELIC:
			relics.append(it)
	var forced := LootGenerator.generate_item(PlayerStats.max_level() - 1, Item.Rarity.RELIC, "augment")
	var fx_ok := relics.all(func(it: Item) -> bool: return it.relic_effect != "" and it.item_name.ends_with(String(GearCatalog.relic_effect(it.relic_effect).suffix)))
	_check(relics_low == 0 and relics.size() > 0 and fx_ok and forced.rarity == Item.Rarity.PROTOTYPE,
		"Relics drop only at max level %d (%d of 1500 at level %d, none at %d), each with a special effect (e.g. %s)" % [
			PlayerStats.max_level(), relics.size(), PlayerStats.max_level(), PlayerStats.max_level() - 1, relics[0].item_name if not relics.is_empty() else "-"])

	# level cap 40, XP curve, drop caps, Relics generated under the old cap
	var steps: Array[float] = []
	for l in range(1, PlayerStats.max_level()):
		steps.append(PlayerStats.xp_to_next(l))
	var rising := true
	for i in range(1, steps.size()):
		rising = rising and steps[i] > steps[i - 1]
	var capped := PlayerStats.level_for_xp(PlayerStats.xp_for_level(40) * 10.0)
	_check(PlayerStats.max_level() == 40 and int(PlayerStats.class_table().max_level) == 40 and steps[0] == 400.0 and steps[1] == 900.0
			and rising and capped == 40 and PlayerStats.level_for_xp(PlayerStats.xp_for_level(40) - 1.0) == 39
			and steps.size() == 39 and steps[38] / steps[9] > 8.0 and steps[38] / steps[9] < 20.0,
		"level cap 40 (data max_level); XP per level 400, 900 ... L10 %.0f, L30 %.0f, L39 %.0f: always rising (L39 / L10 = %.0fx), %.0f XP to 40, capped there" % [
			steps[9], steps[29], steps[38], steps[38] / steps[9], PlayerStats.xp_for_level(40)])
	var caps := PackedStringArray()
	var cap_ok := true
	var best := Item.Rarity.STANDARD_ISSUE
	var raised := []          # bosses / rare elites with their own max_loot_rarity (Vex Harrow, Ashjaw): Prototype
	for t in _enemy_ids():
		var cap := LootGenerator.max_rarity_for(t)
		var data := EnemyTypes.get_enemy_data(t)
		if data.has("max_loot_rarity"):
			cap_ok = cap_ok and (data.get("boss", false) or data.get("rare", false)) and cap == LootGenerator.max_rarity_from(data)
			raised.append(t)
			continue
		cap_ok = cap_ok and cap == Item.Rarity.RECLAIMED
		for i in 150:
			for it: Item in LootGenerator.roll(t, int(EnemyTypes.get_enemy_data(t).get("level", 1))).items:
				if it.rolled_stats:
					best = maxi(best, it.rarity) as Item.Rarity
	var boss_cap := LootGenerator.max_rarity_from({"max_loot_rarity": "prototype"})
	var boss_best := Item.Rarity.STANDARD_ISSUE
	for i in 600:
		boss_best = maxi(boss_best, LootGenerator.generate_item(12, -1, "", "", boss_cap).rarity) as Item.Rarity
	_check(cap_ok and best <= Item.Rarity.RECLAIMED and boss_cap == Item.Rarity.PROTOTYPE and boss_best == Item.Rarity.PROTOTYPE,
		"drops: every ordinary enemy tops out at Reclaimed (best seen: %s); only bosses / rare elites raise it (%s); an enemy with max_loot_rarity prototype can drop Prototype, still no Relic below 40" % [Item.RARITY_NAMES[best], raised])
	var old_relic := Item.from_dict({"item_name": "Relic Girdle of the Bulwark", "slot_type": "belt", "rarity": "relic", "relic_effect": "bulwark",
		"rolled_stats": true, "item_level": 10, "crit": 5.0, "armor": 12.0})
	var cap_relic := Item.from_dict({"item_name": "Relic Girdle of the Bulwark", "slot_type": "belt", "rarity": "relic", "relic_effect": "bulwark",
		"rolled_stats": true, "item_level": 40})
	var lure := Item.from_dict({"item_name": "Pip's Lucky Fishing Lure", "slot_type": "tool", "rarity": "relic", "relic_effect": "siphon"})
	_check(old_relic.rarity == Item.Rarity.PROTOTYPE and old_relic.relic_effect == "" and old_relic.item_name == "Prototype Girdle"
			and old_relic.crit == 5.0 and old_relic.armor == 12.0 and cap_relic.rarity == Item.Rarity.RELIC and lure.rarity == Item.Rarity.RELIC,
		"a Relic generated below 40 loads as '%s' (Prototype, no effect, stats kept); a level-40 drop and the quest's Relic lure stay Relics" % old_relic.item_name)

	# stat budgets by tier (an augment: primary + pool secondaries)
	var counts := PackedStringArray()
	var budget_ok := true
	var sums := {}
	for r in Item.Rarity.values():
		var it := LootGenerator.generate_item(PlayerStats.max_level(), r, "augment")
		var secs := ["potency", "healing_power", "haste", "crit", "recovery", "armor"].filter(func(x: String) -> bool: return float(it.get(x)) > 0.0)
		var prim := ["power", "precision", "vitality", "synapse"].filter(func(x: String) -> bool: return float(it.get(x)) > 0.0)
		sums[r] = secs.reduce(func(a: float, x: String) -> float: return a + float(it.get(x)), 0.0)
		var want: int = [0, 1, 2, 2, 2][r]
		budget_ok = budget_ok and secs.size() == want and prim.size() == 1 and it.item_level == PlayerStats.max_level() and (r == Item.Rarity.RELIC) == (it.relic_effect != "")
		counts.append("%s %d+%d" % [Item.RARITY_NAMES[r], prim.size(), secs.size()])
	_check(budget_ok and sums[Item.Rarity.PROTOTYPE] > sums[Item.Rarity.RECLAIMED], "stat budget: %s (primary + secondaries); Prototype's are bigger than Reclaimed's (%.0f vs %.0f)" % [
		", ".join(counts), sums[Item.Rarity.PROTOTYPE], sums[Item.Rarity.RECLAIMED]])

	# profiles
	var prof_ok := true
	var seen := {}
	for i in 60:
		var gun := LootGenerator.generate_item(6, Item.Rarity.RECLAIMED, "primary_weapon", "Rifle")
		var melee := LootGenerator.generate_item(6, Item.Rarity.RECLAIMED, "primary_weapon", "Blade")
		prof_ok = prof_ok and gun.precision > 0.0 and gun.crit > 0.0 and gun.haste > 0.0 and gun.armor == 0.0 and gun.potency == 0.0
		prof_ok = prof_ok and melee.power > 0.0 and melee.crit > 0.0 and melee.armor > 0.0 and melee.haste == 0.0
	for i in 400:
		var base: String = ["Scrap Injector", "Focus Orb", ""][i % 3]
		var slot: String = ["primary_weapon", "offhand", "neural_link"][i % 3]
		var c := LootGenerator.generate_item(6, Item.Rarity.RECLAIMED, slot, base)
		var heal := c.healing_power > 0.0
		var pot := c.potency > 0.0
		var word := "Lifeblight" if heal and pot else ("Lifeline" if heal else ("Blight" if pot else "?"))
		prof_ok = prof_ok and c.synapse > 0.0 and c.item_name.contains(word) and (heal or pot)
		if heal and pot:
			prof_ok = prof_ok and c.healing_power < roundf(6 * 1.6 * 0.7) and c.potency < roundf(6 * 1.6 * 0.7)
		seen[word] = int(seen.get(word, 0)) + 1
	_check(prof_ok and seen.has("Lifeline") and seen.has("Blight") and seen.has("Lifeblight"),
		"loot profiles: Rifles Reflex + Crit / Haste, Blades Might + Crit / Armor; injectors and caster gear Synapse + Lifeline (healing) / Blight (potency) / Lifeblight (both, reduced): %s" % seen)
	var injectors := 0
	var caster := 0
	for i in 1500:
		var it := LootGenerator.generate_item(5)
		injectors += int(it.slot_type == "primary_weapon" and String(it.weapon_kind).ends_with("Injector") and it.synapse > 0.0)      # (the Salvager family's at level 5)
		caster += int(it.slot_type in ["neural_link", "implant"] or it.item_name.ends_with("Focus Orb"))
	_check(injectors > 0 and caster > 0, "loot includes injectors (%d) and caster gear (%d) in 1500 drops" % [injectors, caster])

	# tooltip: ratings with their worth, comparison vs equipped
	var worn := await _wear({"crit": 10.0, "haste": 5.0})
	var better := Item.new()
	better.item_name = "Better Core"
	better.slot_type = "augment"
	better.crit = 20.0
	var tip := ItemSlot.tooltip_for(better)
	var labels := tip.find_children("*", "Label", true, false)
	var crit_line: Label = null
	var gain: Label = null
	var loss: Label = null
	for l: Label in labels:
		if l.text.begins_with("+20 Critical Strike ("):
			crit_line = l
		elif l.text.begins_with("+10 Critical Strike"):
			gain = l
		elif l.text.begins_with("-5 Haste"):
			loss = l
	_check(crit_line != null and gain != null and loss != null and gain.get_theme_color("font_color") == UIKit.HEALTH
			and loss.get_theme_color("font_color") == UIKit.HEALTH_ENEMY,
		"tooltip: '%s'; vs equipped '%s' (green), '%s' (red)" % [crit_line.text if crit_line else "-", gain.text if gain else "-", loss.text if loss else "-"])
	tip.free()

	# character sheet: SECONDARY rows and the hover comparison
	var sheet = _scene.get_node("CharacterSheet")
	sheet.toggle()
	await _frames(3)
	var rows: PackedStringArray = sheet.stat_rows()
	var has_rows := ["Potency|", "Healing Power|", "Haste|", "Critical Strike|", "Recovery|", "Armor|"].all(func(n: String) -> bool:
		return Array(rows).any(func(r: String) -> bool: return r.begins_with(n)))
	var haste_row := Array(rows).filter(func(r: String) -> bool: return r.begins_with("Haste|"))
	sheet.compare_with(better)
	await _frames(2)
	var deltas: Dictionary = sheet.compare_deltas()
	sheet.compare_with(null)
	await _frames(2)
	sheet.toggle()
	_check(has_rows and not haste_row.is_empty() and haste_row[0].contains("%") and float(deltas.get("Critical Strike", 0.0)) > 0.0
			and float(deltas.get("Haste", 0.0)) < 0.0 and sheet.compare_deltas().is_empty(),
		"character sheet: SECONDARY rows (%s); hovering a better-crit / no-haste core: Crit %+.1f%%, Haste %+.1f%%" % [
			haste_row[0] if not haste_row.is_empty() else "-", deltas.get("Critical Strike", 0.0), deltas.get("Haste", 0.0)])
	await _unwear()


# ------------------------------------------------------------------ helpers

## Every enemy type id in data/enemy_types.json.
func _enemy_ids() -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemy_types.json"))
	return ((d as Dictionary).get("types", {}) as Dictionary).keys()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _held() -> String:
	var found := (_player.get_node("Visual/Model") as Node).find_children("Held_*", "", true, false)
	return found[0].name if found.size() == 1 else "%d held items" % found.size()


func _idle_combat() -> String:
	var tree: AnimationTree = _player.get_node("Visual/AnimationTree")
	var loco := (tree.tree_root as AnimationNodeBlendTree).get_node(&"loco") as AnimationNodeStateMachine
	return String(((loco.get_node(&"Idle") as AnimationNodeBlendTree).get_node(&"armed") as AnimationNodeAnimation).animation)


func _spawn_drone(at: Vector3) -> EnemyDrone:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30, at + Vector3.DOWN * 30, 1))
	var d := EnemyDrone.new()
	d.name = "TestDrone"
	d.enemy_type = "sentry_drone"
	d.level = 1
	d.position = (hit.position if not hit.is_empty() else at)
	_scene.get_node("Enemies").add_child(d)
	await physics_frame
	d.max_health = 5000.0
	d.health = 5000.0
	d.aggro_radius = 8.0
	return d


func _slot_names() -> Array:
	return _ab.slots.map(func(a: Variant) -> String: return (a as Ability).ability_name if a else "")


func _teleport(p: Vector3) -> void:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.z), Vector3(p.x, -20, p.z), 1, [_player.get_rid()]))
	_player.global_position = (hit.position if not hit.is_empty() else p) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout     # scaled by Engine.time_scale


## Presses `code` and waits (up to half a second) for the warning it causes; returns it ("" if none). Reading the
## latest warning a fixed time after a key press is racy when frames run slow: an older warning can still be last.
func _press(code: Key) -> String:
	_warnings.clear()
	_key(code)
	for i in 30:
		await physics_frame
		if not _warnings.is_empty():
			break
	return _warnings.back() if not _warnings.is_empty() else ""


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
	print("[abilities]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
