extends SceneTree
## Class / stat / resource / ability check (headless): godot --headless --path . -s res://tools/verify_abilities.gd
## Uses its own save file (deleted afterwards). Runs every Operator ability on a test drone and checks:
##  - attributes (Might / Reflex / Vitality / Synapse) from class data + level growth + gear, max health, crit, Focus
##  - level gating (2D unlock levels): locked in the spellbook, can't go on the bar, unlock messages on level-up
##  - the spellbook (P): drag-to-bar, bar swap, the layout saved
##  - Rail Shot: 1 s cast bar, cost and cooldown only when it lands; interrupts (damage, another key, moving) cost
##    nothing; not enough Focus; out of range
##  - the global cooldown; Hotshot's DoT ticks (4 x 1.5 s), refresh instead of stacking, ends when the target dies;
##    Target Acquired's +25% crit buff and its expiry; Rimeshot's damage + 50% slow (drone speed, chill tint,
##    target debuff icons); root and freeze; Holo-Decoy's aggro drop
##  - gear from the bags changes stats (character sheet rows); a new weapon drives auto-attack

const SAVE := "user://verify_abilities_save.json"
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


func _initialize() -> void:
	QuestLog.save_path = SAVE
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
	_ab.combat_warning.connect(func(t: String) -> void: _warnings.append(t))
	_ab.cast_interrupted.connect(func(_a: Ability, r: String) -> void: _interrupts.append(r))
	_teleport(SPOT)
	Engine.time_scale = SPEED

	print("[abilities] ---- level 1: attributes, resource, bar")
	var st: PlayerStats = _player.stats
	_check(st.level == 1 and st.power == 7.0 and st.precision == 15.0 and st.vitality == 8.0 and st.synapse == 4.0,
		"L1 Operator: Might %d, Reflex %d (14 + 1 from the Scrap Pistol), Vitality %d, Synapse %d" % [st.power, st.precision, st.vitality, st.synapse])
	_check(_player.max_health == 150.0 and is_equal_approx(_ab.crit_chance(), 0.03), "max health 110 + Vitality x5 = %d, crit Reflex/500 = %.1f%%" % [_player.max_health, _ab.crit_chance() * 100.0])
	var res: ResourcePool = _player.resource
	_check(res.display_name == "Focus" and res.maximum == 100.0 and res.current == 100.0 and _hud._p_res_name.text == "FOCUS"
			and _hud._p_res.value == 100.0, "Focus 100 / 100, shown on the HUD resource bar")
	var w: Item = _ab.weapon()
	_check(w != null and w.item_name == "Scrap Pistol" and w.weapon_speed == 2.6, "starter weapon equipped: %s" % (w.item_name if w else "none"))
	_check(_slot_names() == ["Rail Shot", "Holo-Decoy", "", "", "", "", "", "", ""], "default bar: the level-1 abilities %s" % [_slot_names()])

	print("[abilities] ---- level gating + spellbook")
	_key(KEY_P)
	await _wait(0.1)
	var book = _scene.get_node("Spellbook")
	var hot_entry = book.entry("Hotshot")
	_check(book.is_open() and hot_entry != null and hot_entry.locked and hot_entry._get_drag_data(Vector2.ZERO) == null
			and not book.entry("Rail Shot").locked, "P opens the spellbook: Hotshot locked until level 3 (can't be dragged), Rail Shot ready")
	var hotshot := _ab.find_ability("Hotshot")
	_check(not _ab.set_slot(2, hotshot) and _ab.slots[2] == null and _warnings.back() == "Requires level 3", "a level-3 ability can't go on the bar at level 1")
	var msgs: Array[String] = []
	_ql.notify.connect(func(t: String, _k: String) -> void: msgs.append(t))
	_ql.grant(PlayerStats.xp_for_level(7), 0)
	await _wait(0.1)
	st = _player.stats
	_check(st.level == 7 and st.precision == 14.0 + 2.0 * 6 + 1.0 and _player.max_health == 110.0 + (8.0 + 6.0) * 5.0,
		"level 7: Reflex %d, max health %d (per-level growth)" % [st.precision, _player.max_health])
	var unlocks := msgs.filter(func(t: String) -> bool: return t.begins_with("New ability"))
	_check(unlocks.size() == 3, "unlock messages for Hotshot, Target Acquired, Rimeshot (%d)" % unlocks.size())
	hot_entry = book.entry("Hotshot")
	var slots: Array = _hud._slots
	for pair in [[2, "Hotshot"], [3, "Target Acquired"], [4, "Rimeshot"]]:
		var data := {"source": "spellbook", "ability": book.entry(pair[1]).ability}      # what dragging the entry carries
		if slots[pair[0]]._can_drop_data(Vector2.ZERO, data):
			slots[pair[0]]._drop_data(Vector2.ZERO, data)
	_check(_slot_names().slice(0, 5) == ["Rail Shot", "Holo-Decoy", "Hotshot", "Target Acquired", "Rimeshot"]
			and _ql.bar_layout.slice(0, 5) == _slot_names().slice(0, 5), "dragged from the spellbook onto slots 3-5, layout saved %s" % [_ql.bar_layout])
	slots[6]._drop_data(Vector2.ZERO, {"source": "bar", "index": 2, "ability": _ab.slots[2]})
	var swapped: bool = _slot_names()[6] == "Hotshot" and _slot_names()[2] == ""
	slots[2]._drop_data(Vector2.ZERO, {"source": "bar", "index": 6, "ability": _ab.slots[6]})
	_check(swapped and _slot_names()[2] == "Hotshot" and _slot_names()[6] == "", "bar slots swap by dragging")
	_key(KEY_P)
	await _wait(0.1)

	print("[abilities] ---- the test drone")
	var drone := await _spawn_drone(SPOT + Vector3(0, 0, -16))
	Targeting.instance().select_target(drone)
	drone.apply_freeze(60.0)          # held still (and harmless) until the Rimeshot section
	_check(drone.is_hard_controlled() and drone._speed() == 0.0, "freeze: can't move (speed 0)")

	print("[abilities] ---- Rail Shot: cast bar, cost + cooldown when it lands")
	var rail := _ab.find_ability("Rail Shot")
	var hp0: float = drone.health
	_key(KEY_1)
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
		_key(KEY_1)
		await _wait(0.3)
		var was := _ab.is_casting()
		match how:
			"damage":
				_player.take_damage(1.0, "Test")
			"key":
				_key(KEY_2)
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
	_key(KEY_1)
	await _wait(0.05)
	_check(not _ab.is_casting() and _warnings.back() == "Not enough Focus", "10 Focus: '%s'" % _warnings.back())
	res.set_current(100.0)
	_teleport(SPOT + Vector3(0, 0, 40))
	await _wait(0.1)
	_key(KEY_3)
	await _wait(0.05)
	_check(_ab.get_dots_on_target(drone).is_empty() and _warnings.back() == "Out of range", "Hotshot from 56 m: '%s'" % _warnings.back())
	_teleport(SPOT)
	await _wait(1.2)

	print("[abilities] ---- GCD + Hotshot (DoT)")
	var drone_hp: Array[float] = []
	hp0 = drone.health
	var f0 := res.current
	_key(KEY_3)
	await _wait(0.02)
	_ab.stop_auto_attack()
	_key(KEY_5)
	await _wait(0.02)
	_check(_warnings.back() == "Not ready yet" and _ab.cooldown_left(_ab.find_ability("Rimeshot")) == 0.0, "Rimeshot right after Hotshot: GCD ('%s')" % _warnings.back())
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
	_key(KEY_3)
	await _wait(1.1)
	_ab.set_cooldown(hotshot, 0.0)
	_key(KEY_3)
	await _wait(0.05)
	_ab.stop_auto_attack()
	_check(_ab.get_dots_on_target(drone).size() == 1 and _ab.get_dots_on_target(drone)[0].remaining > 5.8, "recast refreshes the DoT instead of stacking")

	print("[abilities] ---- Target Acquired (buff)")
	await _wait(1.1)
	var crit0 := _ab.crit_chance()
	_key(KEY_4)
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
	_key(KEY_5)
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
	_check(drone.state == EnemyDrone.State.AGGRO and drone.has_threat_on(_player), "the drone is fighting the player")
	await _wait(1.1)
	_key(KEY_2)
	await _wait(0.1)
	_teleport(drone.spawn_position + Vector3(2.5, 0, 0))     # stand where it walks back to
	var decoy := _scene.find_child("HoloDecoy", true, false)
	_check(not drone.has_threat_on(_player) and drone.state != EnemyDrone.State.AGGRO and decoy != null, "Holo-Decoy: aggro dropped, hologram left behind")
	await _wait(2.0)
	_check(drone.state != EnemyDrone.State.AGGRO and drone.global_position.distance_to(_player.global_position) < drone.aggro_radius,
		"it ignores the player for a few seconds although in aggro range (%.1f m)" % drone.global_position.distance_to(_player.global_position))
	await _wait(3.0)
	_check(drone.state == EnemyDrone.State.AGGRO, "then picks the player up again")

	print("[abilities] ---- DoT ends with its target")
	_teleport(drone.global_position + Vector3(0, 0, 10))
	_ab.set_cooldown(hotshot, 0.0)
	await _wait(1.1)
	_key(KEY_3)
	await _wait(0.1)
	var had := _ab.get_dots_on_target(drone).size()
	drone.take_damage(999999.0, false, _player)
	await _wait(0.2)
	_check(had == 1 and _ab._dots.is_empty(), "killing the target ends its DoT")
	_ab.stop_auto_attack()

	print("[abilities] ---- gear changes stats")
	var sheet = _scene.get_node("CharacterSheet")
	sheet.toggle()
	var plate := Item.from_dict({"item_name": "Test Chestguard", "rarity": "rare", "slot_type": "chestplate", "vitality": 6.0, "power": 2.0})
	_ql.bags.add_item(plate)
	var hp_before: float = _player.max_health
	ItemSlot.activate(_ql.bags.slots.find(plate), _player)
	await process_frame
	await process_frame
	var rows: PackedStringArray = sheet.stat_rows()
	_check(_ql.gear.get_item("chestplate") == plate and _player.max_health == hp_before + 30.0 and rows.has("Vitality|20|+6")
			and rows.has("Might|14|+2") and sheet.gear_slot("chestplate").item == plate,
		"right-click equips (+6 Vitality, +2 Might): max health %d -> %d, sheet %s" % [hp_before, _player.max_health, Array(rows).slice(0, 4)])
	sheet.gear_slot("chestplate").pressed.emit(sheet.gear_slot("chestplate"), MOUSE_BUTTON_RIGHT)
	await process_frame
	_check(_ql.gear.get_item("chestplate") == null and _ql.bags.slots.has(plate) and _player.max_health == hp_before, "right-click on the gear slot unequips it into the bags")
	var rifle := Item.from_dict({"item_name": "Test Rifle", "rarity": "uncommon", "slot_type": "primary_weapon", "weapon_speed": 2.0, "weapon_damage": 15.0, "precision": 3.0})
	_ql.bags.add_item(rifle)
	var data: Variant = {"source": "bag", "index": _ql.bags.slots.find(rifle), "item": rifle}
	var wslot = sheet.gear_slot("primary_weapon")
	if wslot._can_drop_data(Vector2.ZERO, data):
		wslot._drop_data(Vector2.ZERO, data)
	await process_frame
	_check(_ab.weapon() == rifle and _ql.bags.count_of("Scrap Pistol") == 1 and _player.stats.precision == 14.0 + 12.0 + 3.0,
		"dropping a rifle on the weapon slot equips it (pistol back in the bags, Reflex %d); auto-attack uses it" % _player.stats.precision)
	sheet.toggle()
	var saved := _ql.to_save_dict()
	_check(saved.equipped.has("primary_weapon") and saved.equipped.primary_weapon.item_name == "Test Rifle" and saved.bar_layout[4] == "Rimeshot",
		"gear and bar layout are saved")

	Engine.time_scale = 1.0
	_ql.reset()
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("[abilities] all ok: ", _ok)
	quit()


# ------------------------------------------------------------------ helpers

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
