extends SceneTree
## Checks the HUD overhaul (UI v2) in outpost_test.tscn:
##  - every ability (all classes + Attack) has its icon (UIIcons), the action bar draws it, buffs / debuffs too
##  - the bottom bar: action bar centred with the XP bar under it, the micro-menu (9 buttons: each opens its window,
##    its tooltip names the key) right of it, the 4 bag slots at the far right; the minimap's old text buttons are gone
##  - bag slots: a bag dropped on an empty slot equips (its slots show as their own section), right-click takes an
##    empty one off; the backpack opens the bags
##  - every window is in the shared frame (title, key, close button); Esc closes them one at a time, newest first;
##    a dragged window keeps its place (GameSettings "window:<id>", restored by UIWindow.frame)
##  - character window: 4 tabs, collapsible stat groups, no overlapping row text; collections: 5 tabs with progress
##  - the spellbook: every tab of each class laid out as cards (no overlaps, divider in the gutter, text inside the
##    padding, requirement colours), two columns at the default size, one when resized narrow (scrolling), min size
##  - Settings: the music volume slider drives the "Music" bus; Kassius' song is inert without its file
## Run: godot --headless --path . -s res://tools/verify_ui.gd

const TestEnv := preload("res://tools/test_env.gd")

var _ok := true
var _scene: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "verify_ui"):
		return
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	var player: Node3D = _scene.get_node("TestPlayer3D")
	var ql := QuestLog.instance()
	var hud := _scene.get_node("CombatHud")

	print("[ui] ---- icons")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/classes.json"))
	var missing: Array[String] = []
	var all_abilities: Array = data.get("general_abilities", []).duplicate()
	for cid in ["operator", "soldier", "corpsman"]:
		all_abilities.append_array(data[cid].get("abilities", []))
	for d: Dictionary in all_abilities:
		if Ability.from_dict(d).icon_texture == null:
			missing.append(String(d.ability_name))
	_check(missing.is_empty(), "every ability has a 64x64 icon (%d checked; missing %s)" % [all_abilities.size(), missing])
	var tex := UIIcons.ability("Rail Shot")
	_check(tex != null and tex.get_size() == Vector2(64, 64), "icons are 64 x 64")
	var states := ["Slowed", "Rooted", "Frozen", "Shield", "Burning"].filter(func(s: String) -> bool: return UIIcons.status(s) == null)
	_check(states.is_empty(), "the buff / debuff states have icons (missing %s)" % [states])
	var slot: ActionSlot = hud.find_child("Slot1", true, false)
	_check(slot != null and slot.ability != null and slot.ability.icon_texture != null and slot._glyph.text == "",
		"the action bar shows the icon, no letters (%s)" % (slot.ability.ability_name if slot and slot.ability else "-"))

	print("[ui] ---- bottom bar")
	var ab := hud.find_child("AbilityBar", true, false) as Control
	var xp := hud.find_child("XpBar", true, false) as Control
	var micro := hud.find_child("MicroMenu", true, false) as MicroMenu
	var bag_bar := hud.find_child("BagBar", true, false) as BagBar
	var vp := Vector2(1920, 1080)
	var abr := ab.get_global_rect()
	_check(absf(abr.get_center().x - vp.x * 0.5) < 2.0 and xp.get_global_rect().position.y >= abr.end.y and absf(xp.get_global_rect().get_center().x - vp.x * 0.5) < 2.0,
		"action bar centred, the XP bar under it (%s, %s)" % [abr, xp.get_global_rect()])
	_check(micro != null and micro.buttons.size() == MicroMenu.ENTRIES.size() and MicroMenu.ENTRIES.size() == 11 and micro.get_global_rect().position.x > abr.end.x and bag_bar.get_global_rect().position.x > micro.get_global_rect().end.x
			and bag_bar.get_global_rect().end.x <= vp.x, "micro-menu right of the bar, the bag slots at the far right")
	var minimap := _scene.get_node("Minimap")
	_check(minimap.find_children("Btn*", "Button", true, false).is_empty(), "the minimap's MAP / LOG / CHR / SET buttons are gone")
	var opened := []
	for b: MicroMenu.IconButton in micro.buttons:
		_click(b)
		await _frames(4)
		var top := UIWindow.top()
		var w := UIWindow.of(top) if top else null
		opened.append("%s:%s" % [b.window_id, w.id if w else "-"])
		var ok := w != null and w.id == b.window_id and b.tip.contains("[")
		_check(ok, "%s button opens its window (tooltip '%s')" % [b.name, b.tip])
		if top:
			_esc()
			await _frames(3)

	print("[ui] ---- bag slots")
	var bags: BagsPanel = _scene.get_node("Bags")
	ql.bags.add_item(Item.create_consumable("frame_pack"))
	var bi := ql.bags.slots.find(ql.bags.slots.filter(func(s: Variant) -> bool: return s != null and s.item_name == "Trader's Frame Pack")[0])
	var slot1 := bag_bar.buttons[1]
	var drag := {"source": "bag", "index": bi, "item": ql.bags.get_item(bi)}
	_check(slot1._can_drop_data(Vector2.ZERO, drag), "an empty bag slot takes a bag")
	slot1._drop_data(Vector2.ZERO, drag)
	await _frames(2)
	_click(bag_bar.buttons[0])
	await _frames(4)
	_check(bags.is_open() and ql.bags.capacity() == 32 and bags.panel.find_child("Bag1", true, false) != null
			and (bags.panel.find_child("Bag1", true, false) as GridContainer).get_child_count() == 12,
		"dropped on bag slot 1: 12 more slots, their own section; the backpack opens the bags (%d slots)" % ql.bags.capacity())
	var rc := InputEventMouseButton.new()
	rc.button_index = MOUSE_BUTTON_RIGHT
	rc.pressed = true
	slot1._gui_input(rc)
	await _frames(2)
	_check(ql.bags.capacity() == 20 and ql.bags.count_of("Trader's Frame Pack") == 1, "right-click takes the empty bag off")
	bags.close()

	print("[ui] ---- windows: one frame, Esc one at a time, remembered places")
	var sheet = _scene.get_node("CharacterSheet")
	var book = _scene.get_node("Spellbook")
	var coll = _scene.get_node("Collections")
	for w in [sheet, book, coll, bags, _scene.get_node("QuestLogPanel"), _scene.get_node("ZoneMap"), _scene.get_node("ShopWindow"),
			_scene.get_node("LootWindow"), hud.get_node("SettingsPanel")]:
		var chrome := UIWindow.of(w.panel)
		_check(chrome != null and chrome.close_button != null and chrome.title_label != null, "%s is in the shared frame" % w.name)
	var box := _scene.get_node("DialogueBox")
	_check(UIWindow.of(box.get_node("Root/Panel")) != null and UIWindow.of(box.get_node("Root/WantedBoard")) != null, "the dialogue box and the Wanted Board too")
	sheet.toggle()
	book.toggle()
	coll.toggle()
	await _frames(3)
	var order: Array[String] = []
	for i in 3:
		_esc()
		await _frames(2)
		order.append("%s%s%s" % ["C" if sheet.is_open() else "-", "P" if book.is_open() else "-", "J" if coll.is_open() else "-"])
	_check(order == ["CP-", "C--", "---"], "Esc closes the newest first, one per press (%s)" % [order])
	sheet.toggle()
	await _frames(2)
	var chrome := UIWindow.of(sheet.panel)
	var hp := chrome.header.get_global_rect().position + Vector2(200, 20)
	_mouse(hp, true, chrome.header)
	_motion(hp + Vector2(-120, 60), chrome.header)
	_mouse(hp + Vector2(-120, 60), false, chrome.header)
	var saved: Variant = GameSettings.instance().get_value("window:character")
	_check(saved is Vector2 and (saved as Vector2).is_equal_approx(sheet.panel.position), "dragging the header moves it; its place is saved (%s)" % [saved])
	var probe := Control.new()
	probe.size = Vector2(300, 200)
	var probe_layer := CanvasLayer.new()
	_scene.add_child(probe_layer)
	probe_layer.add_child(probe)
	UIWindow.frame(probe, "character", "PROBE")
	_check(probe.position.is_equal_approx(saved), "a window opens where it was left (%s)" % probe.position)
	probe_layer.queue_free()

	print("[ui] ---- character window, collections")
	var tabs: Array = sheet.panel.find_children("Tab*", "Button", true, false)
	_check(tabs.size() == 4, "character: 4 tabs (%s)" % [tabs.map(func(b: Button) -> String: return b.text)])
	var head: Button = sheet.panel.find_child("Group_offense", true, false)
	var rows: Control = sheet.panel.find_child("Rows_offense", true, false)
	head.button_pressed = false
	head.toggled.emit(false)
	var hidden := not rows.visible
	head.button_pressed = true
	head.toggled.emit(true)
	_check(hidden and rows.visible, "stat groups collapse and expand")
	await _frames(3)
	var overlaps := 0
	for g in ["attributes", "offense", "defense", "secondary"]:
		for row in (sheet.panel.find_child("Rows_" + g, true, false) as Control).get_children():
			var labels := (row as Node).find_children("*", "Label", true, false).filter(func(l: Label) -> bool: return l.visible and l.text != "")
			for i in labels.size():
				for j in range(i + 1, labels.size()):
					var a := (labels[i] as Label).get_global_rect()
					var b := (labels[j] as Label).get_global_rect()
					if a.intersects(b) and a.intersection(b).get_area() > 4.0:
						overlaps += 1
	_check(overlaps == 0, "no stat row's labels overlap (%d)" % overlaps)
	sheet.close()
	coll.toggle()
	await _frames(3)
	var ctabs: Array = coll.panel.find_children("Tab_*", "Button", true, false)
	var bars: Array = coll.panel.find_children("Progress", "ProgressBar", true, false)
	_check(ctabs.size() == CollectionsPanel.TABS.size() and bars.size() == ctabs.size() and ctabs.size() == 6,
		"collections: 6 category tabs (Fishing too), a progress bar each (%s)" % [ctabs.map(func(b: Button) -> String: return b.text)])
	coll.close()

	print("[ui] ---- spellbook layout")
	await _spellbook_layout(player, ql)

	print("[ui] ---- music")
	var settings = hud.get_node("SettingsPanel")
	var slider := settings.panel.find_child("MusicVolume", true, false) as HSlider
	slider.value = 0.5
	var bus := AudioServer.get_bus_index(GameSettings.MUSIC_BUS)
	_check(bus >= 0 and absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.5)) < 0.01 and is_equal_approx(float(GameSettings.instance().get_value("music_volume")), 0.5),
		"the music volume slider sets the Music bus (%.1f dB)" % (AudioServer.get_bus_volume_db(bus) if bus >= 0 else 0.0))
	var music := _scene.find_child("KassiusMusic", true, false) as KassiusMusic
	var has_file := ResourceLoader.exists(KassiusMusic.SONG)
	_check(music != null and (has_file or (music.player == null and not music.playing())),
		"Kassius' song: %s" % ("the file is there: it plays from the stage while he performs" if has_file else "no file yet, so nothing plays"))
	print("[ui] all ok: ", _ok)
	quit()


## Every tab of each class (a level-16 character with 7 points in its first tree): cards don't overlap and stay on the
## page, the divider is in the gutter, text and rank stay inside the card's padding, requirement lines are coloured
## by kind; two columns at the default size, one when narrow (and the list scrolls); the grip resizes and is kept.
func _spellbook_layout(player: Node3D, ql: QuestLog) -> void:
	var book = _scene.get_node("Spellbook")
	var chrome := UIWindow.of(book.panel)
	var grid: Control = book.panel.find_child("List", true, false)
	var scroll: ScrollContainer = book.panel.find_child("Scroll", true, false)
	var first := {"soldier": "vanguard", "operator": "marksman", "corpsman": "plaguebringer"}
	var problems: Array[String] = []
	var colours_ok := true
	var two_cols := true
	var pages := 0
	for cls in first:
		ql.reset()
		player.set_class(cls)
		ql.grant(PlayerStats.xp_for_level(16), 0)
		var t := ql.talents_for(cls)
		t.reset()
		for i in 7:
			for n: Dictionary in Talents.tree(first[cls]).nodes:
				if t.can_add(first[cls], String(n.id), 16):
					t.add(first[cls], String(n.id), 16)
					break
		ql.talents_changed.emit()
		await _frames(2)
		if not book.is_open():
			book.toggle()
		for tab in book.tab_ids():
			book.show_tab(tab)
			await _frames(4)
			pages += 1
			var cards: Array = book.entries()
			two_cols = two_cols and (cards.size() < 2 or grid.columns == 2)
			var page := scroll.get_global_rect().grow(1.0)
			var divider: float = grid.global_position.x + grid.column_width() + grid.GUTTER * 0.5
			for i in cards.size():
				var r: Rect2 = cards[i].get_global_rect()
				var where: String = "%s/%s %s" % [cls, tab, cards[i].tooltip_text.get_slice("\n", 0)]
				if r.position.x < page.position.x or r.end.x > page.end.x:
					problems.append("%s off the page" % where)
				if grid.columns == 2 and divider > r.position.x - 2.0 and divider < r.end.x + 2.0:
					problems.append("%s under the divider" % where)
				for j in range(i + 1, cards.size()):
					if r.grow(-0.5).intersects(cards[j].get_global_rect()):
						problems.append("%s overlaps %s" % [where, cards[j].tooltip_text.get_slice("\n", 0)])
				var inner: Rect2 = r.grow(-11.0)
				for l: Label in cards[i].find_children("*", "Label", true, false):
					if l.is_visible_in_tree() and l.text != "" and not inner.encloses(l.get_global_rect()):
						problems.append("%s: '%s' outside the padding" % [where, l.text.left(24)])
				var req := cards[i].find_child("Requirement", true, false) as Label
				if req:
					var want: Color = Spellbook.REQ_LEARNED if not cards[i].locked else Spellbook.requirement_color(req.text)
					colours_ok = colours_ok and req.get_theme_color("font_color").is_equal_approx(want) and cards[i].modulate == Color.WHITE
	_check(pages == 15 and problems.is_empty(), "15 spellbook pages: no overlapping cards, none off the page or under the divider, text and rank inside the padding %s" % [problems.slice(0, 6)])
	_check(two_cols, "two columns at the default size (%.0f x %.0f)" % [book.panel.size.x, book.panel.size.y])
	_check(colours_ok, "requirement lines: trainer / level / talent point amber, 'Talent: ...' grey, learned green with a check; locked cards not faded")
	book.show_tab("class")
	var g := chrome.grip.get_global_rect().get_center()
	_mouse(g, true, chrome.grip)
	_motion(g - Vector2(420, 180), chrome.grip)
	_mouse(g - Vector2(420, 180), false, chrome.grip)
	await _frames(5)
	var saved: Variant = GameSettings.instance().get_value("window_size:spellbook")
	var cards: Array = book.entries()
	var one_col: bool = grid.columns == 1 and cards.size() > 1 and cards.all(func(c) -> bool: return is_equal_approx(c.position.x, cards[0].position.x))
	_check(saved is Vector2 and (saved as Vector2).is_equal_approx(book.panel.size) and book.panel.size.x < Spellbook.W - 300.0,
		"dragging the grip resizes the window; its size is kept (%s)" % [saved])
	_check(one_col and scroll.get_v_scroll_bar().visible, "too narrow for two columns: one column, and the list scrolls")
	g = chrome.grip.get_global_rect().get_center()
	_mouse(g, true, chrome.grip)
	_motion(g - Vector2(900, 900), chrome.grip)
	_mouse(g - Vector2(900, 900), false, chrome.grip)
	await _frames(2)
	_check(book.panel.size.is_equal_approx(Spellbook.MIN_SIZE), "it stops at its minimum size (%s)" % [book.panel.size])
	chrome.set_window_size(Vector2(Spellbook.W, Spellbook.H))
	book.close()
	ql.reset()
	player.set_class("operator")
	await _frames(2)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _click(c: Control) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	c._gui_input(ev)


func _esc() -> void:
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = "ui_cancel"
	up.pressed = false
	Input.parse_input_event(up)


func _mouse(at: Vector2, pressed: bool, target: Control) -> void:
	Input.warp_mouse(at)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = at
	ev.global_position = at
	target.gui_input.emit(ev)


func _motion(at: Vector2, target: Control) -> void:
	Input.warp_mouse(at)
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	target.gui_input.emit(ev)


func _check(cond: bool, what: String) -> void:
	_ok = _ok and cond
	print("  [%s] %s" % ["ok" if cond else "FAIL", what])
