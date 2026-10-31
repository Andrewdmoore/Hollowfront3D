extends SceneTree
## Item UI check (windowed: hovers with the real mouse, renders the icons and the paper doll):
##   godot --path . --resolution 1920x1080 -s res://tools/verify_item_ui.gd [-- <shot_dir>]
## With its own save. Covers: item icons (tools/build_gear_icons.gd: one per gear model and rarity, 64 x 64) in the bags,
## the character sheet's gear slots, the bags beside it (hover: the sheet's rows show the change), the loot window and the quest log's reward item; hovering an item in each
## of those shows the full tooltip -- its icon, stats and the green / red comparison with what's equipped; the character
## sheet is a paper doll (gear slots down both sides of a large model wearing the gear, the weapons under it, stats
## beside) whose model turns when dragged; the sky clock runs a 2 h day (data/world.json); the dialogue box is the
## compact one. Screenshots (shot_dir): item_ui_sheet.png, item_ui_bags_tooltip.png, item_ui_loot_tooltip.png,
## item_ui_quest_reward.png.

const SAVE := "user://test_runs/verify_item_ui/save.json"

var _ok := true
var _scene: Node3D
var _shots := ""


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_item_ui"):
		return
	var a := OS.get_cmdline_user_args()
	_shots = a[0] if a.size() > 0 else ""
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("[item_ui]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	var sun := _scene.get_node("Sun") as DayNightCycle
	sun.paused = true
	for i in 30:
		await process_frame
	var ql := QuestLog.instance()
	var player: Node3D = _scene.get_node("TestPlayer3D")

	print("[item_ui] ---- world clock, dialogue box")
	_check(is_equal_approx(sun.cycle_length_minutes, 120.0), "a full day / night cycle takes %.0f min of real time (data/world.json)" % sun.cycle_length_minutes)
	var box := _scene.get_node("DialogueBox/Root/Panel") as Control
	_check(box.size.x <= 860.0 and box.size.y <= 290.0 + UIWindow.HEADER, "dialogue box is compact: %s with the window header (was 1200 x 390)" % box.size)

	print("[item_ui] ---- icons")
	var icons := 0
	var want := 0
	for id: String in GearCatalog.data().items:
		if GearCatalog.has_model(id) or String(GearCatalog.item(id).get("attach", {}).get("type", "")) == "region":
			for tier: String in GearCatalog.item(id).rarities:
				want += 1
				var it := Item.new()
				it.gear_id = id
				it.rarity = Item.rarity_from(tier)
				var tex := GearCatalog.icon(it)
				icons += 1 if tex and tex.get_size() == Vector2(64, 64) else 0
	_check(icons == want and want >= 100, "a 64 x 64 icon for every gear model and clothing item in every rarity (%d / %d)" % [icons, want])
	var blade := LootGenerator.generate_item(5, Item.Rarity.RECLAIMED, "primary_weapon", "Blade")
	_check(blade.gear_id == "loot_blade" and GearCatalog.icon(blade) != null, "a generated Blade drop takes its weapon type's model and icon (%s)" % blade.gear_id)

	# bags: a better and a worse weapon than the equipped one, armour without a model
	var good := LootGenerator.generate_item(8, Item.Rarity.PROTOTYPE, "primary_weapon", "Battle Axe")
	var hat := LootGenerator.generate_item(5, Item.Rarity.FIELD_TESTED, "headgear")          # (the ragged helmet)
	var legs := LootGenerator.generate_item(15, Item.Rarity.RECLAIMED, "legs", "Leggings")   # (a plain base name: no family, no model)
	for it in [good, hat, legs]:
		ql.bags.add_item(it)
	var bags = _scene.get_node("Bags")
	bags.open()
	await process_frame
	var bi := [ql.bags.slots.find(good), ql.bags.slots.find(hat), ql.bags.slots.find(legs)]
	_check(bags.slot(bi[0]).icon_texture() != null and bags.slot(bi[1]).icon_texture() != null and bags.slot(bi[2]).icon_texture() == null,
		"bags: the axe and the %s show their icons, the %s (no model) the initials plate" % [hat.item_name, legs.item_name])

	print("[item_ui] ---- tooltips")
	var tip := await _hover(bags.slot(bi[0]))
	_check(_has(tip, [good.item_name, "Damage", "damage per second", "vs equipped"]) and tip.icon and tip.green > 0,
		"bags: %s -- icon, damage, stats, comparison (%d green, %d red)" % [good.item_name, tip.green, tip.red])
	await _shot("item_ui_bags_tooltip")
	tip = await _hover(bags.slot(bi[2]))
	_check(_has(tip, [legs.item_name, "Armor", "vs equipped"]) and not tip.icon and tip.green > 0, "bags: %s (no model: no icon) with stats and comparison" % legs.item_name)
	bags.close()

	var sheet = _scene.get_node("CharacterSheet")
	sheet.toggle()
	for i in 20:
		await process_frame
	var weapon_slot = sheet.gear_slot("primary_weapon")
	tip = await _hover(weapon_slot)
	_check(weapon_slot.icon_texture() != null and _has(tip, [String(weapon_slot.item.item_name), "Damage", "Right-click to unequip"]) and tip.icon,
		"character sheet weapon slot: icon, tooltip with damage (%s)" % weapon_slot.item.item_name)
	bags.open()                                  # (the bags beside the character window: hovering compares on its rows)
	await process_frame
	var sheet_bag: ItemSlot = bags.slot(bi[1])
	tip = await _hover(sheet_bag)
	var deltas: Dictionary = sheet.compare_deltas()
	_check(sheet_bag.icon_texture() != null and _has(tip, [hat.item_name, "vs equipped"]) and tip.icon and not deltas.is_empty(),
		"bags beside the character window: %s, icon, comparison, and the stat rows show the change (%d rows)" % [hat.item_name, deltas.size()])
	bags.close()
	tip = await _hover(sheet.gear_slot("belt"))
	_check(_has(tip, ["Belt", "Empty"]), "an empty gear slot names the slot")

	print("[item_ui] ---- paper doll")
	var stage := sheet.panel.find_child("Stage", true, false) as Control
	var stats := sheet.panel.find_child("Stats", true, false) as Control
	var left := sheet.gear_slot("headgear") as Control
	var right := sheet.gear_slot("belt") as Control
	var pv: CharacterPreview = sheet.preview()
	var srect := stage.get_global_rect()
	_check(srect.size.x >= 300 and srect.size.y >= 400 and left.get_global_rect().end.x <= srect.position.x and right.get_global_rect().position.x >= srect.end.x
			and weapon_slot.get_global_rect().position.y >= srect.end.y - 2 and stats.get_global_rect().position.x >= right.get_global_rect().end.x,
		"paper doll: model stage %s between the gear columns, weapons under it, stats beside" % srect.size)
	var held := pv.model.find_children("Held_*", "", true, false)
	_check(pv.model != null and not held.is_empty(), "the model wears the gear: weapon in hand (%s)" % (held[0].name if held.size() else "none"))
	var yaw0 := pv.yaw()
	await _drag(srect.get_center(), Vector2(160, 0))
	var yaw1 := pv.yaw()
	await create_timer(0.5).timeout
	_check(absf(angle_difference(yaw0, yaw1)) > 0.5 and is_equal_approx(yaw1, pv.yaw()), "dragging turns the model (%.2f rad) and it stays put" % angle_difference(yaw0, yaw1))
	await _shot("item_ui_sheet")
	sheet.close()

	print("[item_ui] ---- loot window")
	var lc := LootCorpse.new()
	lc.setup(Node3D.new(), {"credits": 7, "items": [LootGenerator.generate_item(5, Item.Rarity.RECLAIMED, "primary_weapon", "Blade")]}, "Test Drone", 0.8, 1.0)
	_scene.add_child(lc)
	lc.global_position = player.global_position + Vector3(1, 0, 0)
	await process_frame
	var lw = _scene.get_node("LootWindow")
	lw.open(lc)
	for i in 5:
		await process_frame
	var row: Control = lw._rows.get_child(1)
	var row_icon := row.find_children("*", "ItemSlot", true, false)
	tip = await _hover(row)
	_check(not row_icon.is_empty() and (row_icon[0] as ItemSlot).icon_texture() != null and _has(tip, ["Blade", "Damage", "vs equipped", "Click to loot"]) and tip.icon,
		"loot window row: icon, tooltip with damage and comparison")
	await _shot("item_ui_loot_tooltip")
	lw.close()

	print("[item_ui] ---- quest log reward")
	ql.accept_quest("lost_cargo")
	var log_panel = _scene.get_node("QuestLogPanel")
	log_panel.toggle()
	await process_frame
	log_panel._select_quest("lost_cargo")
	for i in 5:
		await process_frame
	var reward := log_panel.find_child("RewardItem", true, false) as Control
	var rslot: ItemSlot = reward.get_child(0) if reward else null
	tip = await _hover(rslot) if rslot else {"text": "", "icon": false, "green": 0, "red": 0}
	_check(rslot != null and _has(tip, ["Salvaged Trinket", "Augment", "vs equipped"]), "quest reward item: hover shows its tooltip with the comparison")
	await _shot("item_ui_quest_reward")
	log_panel.toggle()

	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("[item_ui] all ok: ", _ok)
	quit()


## Hovers `c` with the mouse until its tooltip shows: {text (every label), icon (the tooltip shows an item icon),
## green / red (comparison lines)}.
func _hover(c: Control) -> Dictionary:
	var p := c.get_global_rect().get_center()
	root.warp_mouse(p)
	for i in 8:
		var m := InputEventMouseMotion.new()
		m.position = p + Vector2(i % 2, 0)
		m.global_position = m.position
		m.relative = Vector2(1, 0)
		Input.parse_input_event(m)
		await create_timer(0.05).timeout
	var out := {"text": "", "icon": false, "green": 0, "red": 0}
	for t in 30:
		await create_timer(0.05).timeout
		for pp in root.find_children("*", "PopupPanel", true, false):
			if not pp.visible:
				continue
			var texts := []
			for l: Label in pp.find_children("*", "Label", true, false):
				texts.append(l.text)
				var col: Color = l.get_theme_color("font_color")
				if col.is_equal_approx(UIKit.HEALTH):
					out.green += 1
				elif col.is_equal_approx(UIKit.HEALTH_ENEMY):
					out.red += 1
			out.text = " | ".join(texts)
			out.icon = not pp.find_children("Icon", "TextureRect", true, false).is_empty()
			return out
	return out


func _has(tip: Dictionary, parts: Array) -> bool:
	for p in parts:
		if not String(tip.text).contains(String(p)):
			print("[item_ui]        (tooltip lacks '%s': %s)" % [p, tip.text])
			return false
	return true


func _drag(from: Vector2, by: Vector2) -> void:
	root.warp_mouse(from)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = from
	down.global_position = from
	Input.parse_input_event(down)
	await process_frame
	for i in 8:
		var m := InputEventMouseMotion.new()
		m.position = from + by * (i + 1) / 8.0
		m.global_position = m.position
		m.relative = by / 8.0
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		Input.parse_input_event(m)
		await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = from + by
	up.global_position = up.position
	Input.parse_input_event(up)
	await process_frame


func _shot(shot_name: String) -> void:
	if _shots == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join(shot_name + ".png"))
