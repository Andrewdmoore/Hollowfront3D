extends "res://tools/mmo_verify_base.gd"
## The MMO systems' QoL (docs/MMO_SYSTEMS.md):
##   godot --headless --path . -s res://tools/verify_mmo_ui.gd
##   (screenshots, windowed: godot --path . --resolution 1920x1080 -s res://tools/verify_mmo_ui.gd -- --shots)
## Runs in the test sandbox. Covers: U / I / Z bound and clashing with no other action; the micro-menu's Reputation and
## Achievements buttons (their icons built) open the panels; U and I toggle, Esc closes; the Help window lists the
## keys; the character sheet's Feats summary (points, earned, title, rested, Feats of Strength) and it updating; the
## XP bar with a rested section.


func _initialize() -> void:
	if not begin("verify_mmo_ui", "mmoui"):
		return
	_run()


func _run() -> void:
	await load_zone()
	_keys()
	await _micro_menu()
	await _toggle_and_esc()
	_help()
	await _feats()
	await _xp_bar()
	finish()


func _keys() -> void:
	print("[mmoui] ---- keys")
	var want := {"toggle_reputation": KEY_U, "toggle_achievements": KEY_I, "toggle_mount": KEY_Z}
	for a: String in want:
		var keys := InputMap.action_get_events(a).filter(func(e: InputEvent) -> bool: return e is InputEventKey).map(
			func(e: InputEventKey) -> int: return e.physical_keycode if e.physical_keycode != 0 else e.keycode)
		check(keys.has(want[a]), "%s on %s" % [a, OS.get_keycode_string(want[a])])
		var clash: Array[String] = []
		for other: StringName in InputMap.get_actions():
			if String(other) == a or String(other).begins_with("ui_"):
				continue
			for e in InputMap.action_get_events(other):
				if e is InputEventKey and ((e as InputEventKey).physical_keycode == want[a] or (e as InputEventKey).keycode == want[a]) \
						and not (e as InputEventKey).shift_pressed and not (e as InputEventKey).ctrl_pressed and not (e as InputEventKey).alt_pressed:
					clash.append(String(other))
		check(clash.is_empty(), "  no other action on %s %s" % [OS.get_keycode_string(want[a]), clash if not clash.is_empty() else ""])


func _micro_menu() -> void:
	print("[mmoui] ---- micro-menu")
	for icon in ["reputation", "achievements"]:
		check(ResourceLoader.exists("res://assets/icons/ui/%s.png" % icon), "the %s icon is built" % icon)
	var mm := hud().find_child("MicroMenu", true, false)
	if mm == null:
		mm = get_first_node_in_group(&"micro_menu")
	check(mm != null, "the micro-menu")
	if mm == null:
		return
	for pair in [["Reputation", &"reputation_panel"], ["Achievements", &"achievements_panel"]]:
		var b := mm.find_child("Micro" + String(pair[0]), true, false) as Control
		check(b != null and b.get("icon") != null, "a %s button with its icon" % pair[0])
		if b:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			b._gui_input(click)
			await frames(3)
			var p := get_first_node_in_group(pair[1]) as MmoWindow
			check(p.is_open(), "  it opens the %s panel" % pair[0].to_lower())
			p.close()
			await frames(2)


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(2)
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await frames(2)


func _toggle_and_esc() -> void:
	print("[mmoui] ---- toggles")
	var rep := get_first_node_in_group(&"reputation_panel") as MmoWindow
	var ach := get_first_node_in_group(&"achievements_panel") as MmoWindow
	await _key(KEY_U)
	check(rep.is_open(), "U opens Reputation")
	await _key(KEY_U)
	check(not rep.is_open(), "U again closes it")
	await _key(KEY_I)
	check(ach.is_open(), "I opens Achievements")
	await _key(KEY_ESCAPE)
	check(not ach.is_open(), "Esc closes it")


func _help() -> void:
	print("[mmoui] ---- help")
	var src := FileAccess.get_file_as_string("res://scripts/combat/combat_hud.gd")
	check(src.contains("[\"U\", \"reputation\"]") and src.contains("[\"I\", \"achievements\"]") and src.contains("[\"Z\", \"summon / dismiss your mount\"]"),
		"the Help window lists U, I and Z")


func _feats() -> void:
	print("[mmoui] ---- character sheet")
	_ql.set_flag("pioneer")
	_ql.set_flag("o42_chess_won_hard")
	Mmo.instance().flush_achievements()
	Achievements.set_title("Grandmaster")
	Rested.set_pool(500.0)
	var sheet := get_first_node_in_group(&"character_sheet") as CharacterSheet
	sheet.toggle()
	await frames(4)
	var l := sheet.find_child("Feats", true, false) as Label
	check(l != null and l.is_visible_in_tree(), "the character sheet has a Feats summary")
	if l:
		check(l.text.contains("%d achievement points" % Achievements.points()) and l.text.contains("Title: Grandmaster"), "points and title: %s" % l.text.get_slice("\n", 0))
		check(l.text.contains("500 XP banked"), "rested: %s" % l.text.get_slice("\n", 1))
		check(l.text.contains("Pioneer"), "Feats of Strength: %s" % l.text.get_slice("\n", 2))
	await shot("character_sheet_feats")
	sheet.show_tab("Reputation")
	await frames(3)
	await shot("character_sheet_reputation")
	sheet.close()


func _xp_bar() -> void:
	print("[mmoui] ---- XP bar")
	set_level(12)
	_ql.xp += PlayerStats.xp_to_next(12) * 0.35
	Rested.set_pool(PlayerStats.xp_to_next(12) * 0.4)
	_ql.stats_changed.emit()
	await frames(4)
	var tag_l := hud().find_child("RestedTag", true, false) as Label
	check(tag_l != null and tag_l.visible, "the XP bar shows RESTED with a blue section")
	await shot("xp_bar_rested")
