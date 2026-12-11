class_name CollectionsPanel
extends CanvasLayer
## The Ashen Reaches collection journal, J ("toggle_collections"; the micro-menu's Collections button) toggles, Esc
## closes; in the shared window frame (UIWindow). A tab per category -- Ash Echoes (the Foundry Collapse logs),
## Kassius's Verses (the Song Beneath the Ash), Caches, Discoveries (locations), Easter Eggs, Fishing (the Angling log:
## every catch of Pip's pool, its icon and how many you've landed; the Tank Wraith's legendary entry) -- each with its count and
## a progress bar. Its page: a grid of cards (the category's icon and name for what's been found, a dark silhouette and
## "???" for the rest) and, beside it, the reading pane, a worn datapad screen: a found log's, verse's or egg's text.

const W := 1260.0
const H := 800.0
const CARD := Vector2(236, 64)
const TABS := ["echoes", "verses", "caches", "discoveries", "eggs", "fishing", "heard"]
const TAB_NAMES := {"echoes": "ASH ECHOES", "verses": "KASSIUS'S VERSES", "caches": "CACHES", "discoveries": "DISCOVERIES", "eggs": "EASTER EGGS",
	"fishing": "FISHING", "heard": "HEARD LORE"}
const ICONS := {"echoes": "Ash Echo", "verses": "Verse", "caches": "Cache", "discoveries": "Discovery", "eggs": "Easter Egg", "fishing": "Fishing Log",
	"heard": "Ash Echo"}

var panel: Control
var _tab := "echoes"
var _tab_buttons := {}
var _pages := {}
var _pane_title: Label
var _pane_sub: Label
var _pane_body: Label
## HEARD LORE: the voiced lore this character has heard (VoiceLore), grouped by zone; PLAY says the selected one again.
var _pane_play: Button
var _lore_id := ""


## The reading pane: a worn datapad (a scuffed bezel round a dark green-black screen with scanlines).
class Datapad extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.11, 0.115, 0.12))
		var tex := UIKit.grunge()
		draw_texture_rect(tex, r, true, Color(0.6, 0.6, 0.6, 0.18))
		draw_rect(r, UIKit.METAL, false, 2.0)
		var s := r.grow(-14.0)
		draw_rect(s, Color(0.02, 0.05, 0.045))
		var y := s.position.y
		while y < s.end.y:
			draw_line(Vector2(s.position.x, y), Vector2(s.end.x, y), Color(0.3, 1.0, 0.8, 0.035), 1.0)
			y += 3.0
		draw_rect(s, Color(0.2, 0.55, 0.5, 0.6), false, 1.0)
		for c in [s.position, Vector2(s.end.x, s.position.y), s.end, Vector2(s.position.x, s.end.y)]:
			draw_circle(c + (r.get_center() - c).normalized() * -6.0, 2.5, UIKit.METAL_LIGHT)
		draw_rect(Rect2(s.position.x + 8, s.end.y - 18, 46, 6), Color(0.3, 0.9, 0.6, 0.5))     # a status LED strip


func _ready() -> void:
	layer = 6
	panel = Panel.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = (Vector2(1920, 1080) - Vector2(W, H)) * 0.5
	panel.size = Vector2(W, H)
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "collections", "COLLECTIONS  ·  THE ASHEN REACHES", "J", UIKit.CYAN, close)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	content.add_child(vb)
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 6)
	vb.add_child(tabs)
	for t: String in TABS:
		var b := UIKit.tab_button(TAB_NAMES[t])
		b.name = "Tab_" + t
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_tab.bind(t))
		tabs.add_child(b)
		_tab_buttons[t] = b
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	vb.add_child(cols)
	var pages := Control.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(pages)
	for t: String in TABS:
		var pg := VBoxContainer.new()
		pg.name = "Page_" + t
		pg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pg.add_theme_constant_override("separation", 8)
		pages.add_child(pg)
		_pages[t] = pg
	# the reading pane
	var pad := Datapad.new()
	pad.name = "ReadingPane"
	pad.custom_minimum_size = Vector2(460, 0)
	cols.add_child(pad)
	var pv := VBoxContainer.new()
	pv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pv.offset_left = 30
	pv.offset_right = -30
	pv.offset_top = 28
	pv.offset_bottom = -34
	pv.add_theme_constant_override("separation", 8)
	pad.add_child(pv)
	_pane_title = UIKit.label("", 22, Color(0.55, 1.0, 0.85), "head_bold")
	_pane_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_pane_title)
	_pane_sub = UIKit.label("", 15, Color(0.95, 0.72, 0.35), "mono")
	_pane_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_pane_sub)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(scroll)
	_pane_body = UIKit.label("", 17, Color(0.72, 0.95, 0.86), "mono")
	_pane_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pane_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pane_body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	scroll.add_child(_pane_body)
	_pane_play = Button.new()
	_pane_play.focus_mode = Control.FOCUS_NONE
	_pane_play.add_theme_font_size_override("font_size", 18)
	_pane_play.name = "PlayButton"
	_pane_play.text = "▶  PLAY"
	_pane_play.visible = false
	_pane_play.pressed.connect(func() -> void: play_selected())
	pv.add_child(_pane_play)
	QuestLog.instance().notify.connect(func(_t: String, _k: String) -> void:
		if panel.visible:
			refresh())


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		panel.visible = true
		refresh()


func close() -> void:
	panel.visible = false


func show_tab(t: String) -> void:
	_tab = t
	for k in _pages:
		(_pages[k] as Control).visible = k == t
		(_tab_buttons[k] as Button).set_pressed_no_signal(k == t)


## The reading pane's text (tests).
func reading_text() -> String:
	return _pane_body.text


func reading_title() -> String:
	return _pane_title.text


func read(title: String, sub: String, body: String) -> void:
	_lore_id = ""
	if _pane_play:
		_pane_play.visible = false
	_pane_title.text = title
	_pane_sub.text = sub
	_pane_body.text = body


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_collections") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


## Rebuilds every page from the saved progress.
func refresh() -> void:
	var ql := QuestLog.instance()
	# Ash Echoes
	var echoes: Array = []
	for n in range(1, Secrets.echo_count() + 1):
		if Secrets.has_echo(n):
			var e := Secrets.echo(n)
			echoes.append(["Echo_%d" % n, "%d. %s" % [n, String(e.title)], String(e.title),
				"ASH ECHO %d OF %d  ·  %s  ·  %s" % [n, Secrets.echo_count(), String(e.get("by", "")).to_upper(), String(e.get("where", ""))], String(e.text)])
		else:
			echoes.append(["Echo_%d" % n, "%d. ???" % n])
	var reward: Dictionary = Secrets.data().get("echoes_reward", {})
	var reward_name := String(reward.get("item", {}).get("item_name", ""))
	_fill("echoes", "ASH ECHOES  %d / %d" % [Secrets.echoes_found(), Secrets.echo_count()], Secrets.echoes_found(), Secrets.echo_count(),
		["The story of the Foundry Collapse, in twelve recovered logs.",
		"Reward claimed: %s." % reward_name if ql.flags.get("echoes_complete", false) else "Find all twelve: %s (cosmetic) and a large XP reward." % reward_name], echoes)
	# Kassius's verses
	var verses: Array = []
	for n in range(1, Secrets.verse_count() + 1):
		if Secrets.has_verse(n):
			var v := Secrets.verse(n)
			verses.append(["Verse_%d" % n, "%d. %s" % [n, v.get_slice(" ", 0) + " " + v.get_slice(" ", 1) + "..."], "Verse %d" % n,
				"THE SONG BENEATH THE ASH  ·  VERSE %d OF %d" % [n, Secrets.verse_count()], "\"%s\"" % v])
		else:
			verses.append(["Verse_%d" % n, "%d. ???" % n])
	_fill("verses", "THE SONG BENEATH THE ASH  %d / %d" % [Secrets.verses_found(), Secrets.verse_count()], Secrets.verses_found(), Secrets.verse_count(),
		["Kassius Vol's verses: scratched, painted, wired into broadcast loops."], verses)
	# caches
	var caches: Array = []
	for n in range(1, 7):
		if Secrets.cache_opened(n):
			caches.append(["Cache_%d" % n, "Hidden Cache %d" % n, "Hidden Cache %d" % n, "OPENED", "A scavenger's stash, cleaned out: Credits and gear went into your bags."])
		else:
			caches.append(["Cache_%d" % n, "%d. ???" % n])
	_fill("caches", "HIDDEN CACHES  %d / 6" % Secrets.caches_opened(), Secrets.caches_opened(), 6, ["Six stashes hidden round the Reaches."], caches)
	# discoveries
	var places: Array = []
	for key in Secrets.discovery_keys():
		if Secrets.is_discovered(key):
			var nm := Secrets.discovery_name(key)
			places.append(["Discovery_" + String(key), nm, nm, "LOCATION DISCOVERED", "On your map (M)."])
		else:
			places.append(["Discovery_" + String(key), "???"])
	for key in Secrets.discovery_keys(true):          # (Outpost-42's, after the Reaches')
		if Secrets.is_discovered(key):
			var cn := Secrets.discovery_name(key)
			places.append(["Discovery_" + String(key), cn, cn, "LOCATION DISCOVERED  ·  OUTPOST-42", "In the capital, in orbit."])
		elif Secrets.flags_any_city():
			places.append(["Discovery_" + String(key), "???"])
	var city_line := "   ·   OUTPOST-42  %d / %d" % [Secrets.discovered_count(true), Secrets.discovery_keys(true).size()] if Secrets.flags_any_city() else ""
	_fill("discoveries", "LOCATIONS DISCOVERED  %d / %d%s" % [Secrets.discovered_count(), Secrets.discovery_keys().size(), city_line],
		Secrets.discovered_count(), Secrets.discovery_keys().size(), ["Every named place in the Ashen Reaches%s." % (" and Outpost-42" if city_line != "" else "")], places)
	# easter eggs
	var eggs: Array = []
	var egg_keys: Array = Secrets.data().get("eggs", {}).keys()
	var found := 0
	for key in egg_keys:
		var e := Secrets.egg(String(key))
		if ql.flags.get("egg:" + String(key), false):
			found += 1
			eggs.append(["Egg_" + String(key), String(e[0]), String(e[0]), "SOMETHING ODD", String(e[1])])
		else:
			eggs.append(["Egg_" + String(key), "???"])
	_fill("eggs", "EASTER EGGS  %d / %d" % [found, egg_keys.size()], found, egg_keys.size(), ["Things somebody left out here for you to find."], eggs)
	# the fishing log (Angling): every catch of Pip's pool
	var fish: Array = []
	for c: Dictionary in Angling.catches():
		var id := String(c.id)
		var n := Angling.caught(id)
		if n > 0:
			var legendary := id == Angling.WRAITH
			var body := String(c.flavor) + ("\n\n" + String(c.lore) if c.has("lore") else "")
			fish.append(["Fish_" + id, ("★ " if legendary else "") + String(c.name), String(c.name),
				"%s  ·  %s  ·  CAUGHT %d" % ["LEGENDARY" if legendary else String(Item.RARITY_NAMES[Item.rarity_from(String(c.rarity))]).to_upper(),
				String(c.kind).to_upper(), n], body, UIIcons.ui(String(c.name))])
		else:
			fish.append(["Fish_" + id, "???"])
	_fill("fishing", "FISHING LOG  %d / %d" % [Angling.log_size(), Angling.log_total()], Angling.log_size(), Angling.log_total(),
		["Pip's pool, the station's north-west corner. " + ("Angling %d." % Angling.level() if Angling.knows() else "Pip teaches Angling."),
		"Reward claimed: Pip's Lucky Lure -- the Tank Wraith is in your log." if Angling.caught(Angling.WRAITH) > 0
			else "Find all twelve: one of them glows, and only bites at Angling 20."], fish)
	_fill_heard()
	show_tab(_tab)
	if _pane_title.text == "":
		read("NO ENTRY SELECTED", "DATAPAD  ·  ASHEN REACHES", "Pick something you've found to read it here.")


## HEARD LORE: every voiced lore entry this character has heard, a group per zone; a card selects it, PLAY says it.
func _fill_heard() -> void:
	var pg: VBoxContainer = _pages["heard"]
	for c in pg.get_children():
		pg.remove_child(c)
		c.queue_free()
	var heard: Array = VoiceLore.heard_entries()
	var total := VoiceLore.entries().size()
	(_tab_buttons["heard"] as Button).text = "%s  %d/%d" % [TAB_NAMES["heard"], heard.size(), total]
	pg.add_child(UIKit.label("HEARD LORE  %d / %d" % [heard.size(), total], 21, UIKit.CYAN, "head_bold"))
	var note := UIKit.label("Every voiced log, verse and landmark you've heard: each plays once where you find it. Select one and press PLAY to hear it again.", 16, UIKit.TEXT_DIM, "medium")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pg.add_child(note)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pg.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "Zones"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	scroll.add_child(list)
	if heard.is_empty():
		list.add_child(UIKit.label("Nothing heard yet. Read an Ash Echo, find a verse, or stand at a landmark.", 16, UIKit.TEXT_DIM, "medium"))
	for zone: String in VoiceLore.ZONES:
		var es: Array = heard.filter(func(e: Dictionary) -> bool: return e.zone == zone)
		if es.is_empty():
			continue
		list.add_child(UIKit.label(zone.to_upper(), 18, UIKit.AMBER, "head_bold"))
		var grid := GridContainer.new()
		grid.name = "Zone_" + zone.replace(" ", "").replace("-", "")
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		list.add_child(grid)
		for e: Dictionary in es:
			var b := Button.new()
			b.name = "Lore_" + String(e.id).replace(".", "_")
			b.text = String(e.title)
			b.clip_text = true
			b.focus_mode = Control.FOCUS_NONE
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.custom_minimum_size = CARD
			b.tooltip_text = String(e.title)
			var id := String(e.id)
			b.pressed.connect(func() -> void: select_lore(id))
			grid.add_child(b)


## Shows a heard lore entry in the reading pane with its PLAY button.
func select_lore(id: String) -> void:
	var e := VoiceLore.entry(id)
	if e.is_empty():
		return
	read(String(e.title), "%s  ·  %s" % [String(e.zone).to_upper(), String(e.speaker).to_upper()], String(e.text))
	_lore_id = id
	_pane_play.visible = true


## PLAY: the selected lore entry, said again (even with auto-play off).
func play_selected() -> bool:
	return _lore_id != "" and VoiceLore.replay(_lore_id)


## One category page: header (count) with its progress bar and notes, then the cards. cards: [node name, card text,
## (found only:) title, subtitle, text for the reading pane, optionally its own icon (the fishing log's catches)].
func _fill(t: String, header: String, have: int, total: int, notes: Array, cards: Array) -> void:
	var pg: VBoxContainer = _pages[t]
	for c in pg.get_children():
		pg.remove_child(c)
		c.queue_free()
	(_tab_buttons[t] as Button).text = "%s  %d/%d" % [TAB_NAMES[t], have, total]
	pg.add_child(UIKit.label(header, 21, UIKit.CYAN, "head_bold"))
	var bar := UIKit.bar(UIKit.AMBER if have < total else UIKit.HEALTH)
	bar.custom_minimum_size.y = 12
	bar.max_value = maxf(total, 1)
	bar.value = have
	bar.name = "Progress"
	pg.add_child(bar)
	for n in notes:
		var l := UIKit.label(String(n), 16, UIKit.AMBER if String(n).begins_with("Reward") or String(n).begins_with("Find all") else UIKit.TEXT_DIM, "medium")
		l.name = "Note"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		pg.add_child(l)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pg.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "Cards"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	var icon := UIIcons.ui(ICONS[t])
	for c: Array in cards:
		var b := Button.new()
		b.name = c[0]
		b.text = c[1]
		b.icon = icon
		b.expand_icon = false
		b.clip_text = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = CARD
		b.add_theme_constant_override("icon_max_width", 44)
		b.add_theme_font_override("font", UIKit.font("bold"))
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", UIKit.TEXT)
		b.add_theme_color_override("font_disabled_color", UIKit.TEXT_DIM)
		b.add_theme_color_override("icon_disabled_color", Color(0, 0, 0, 0.8))       # a silhouette
		var normal := UIKit.box(Color(0.045, 0.05, 0.056, 0.92), UIKit.CYAN_DIM, 1, 6.0, 8.0)
		var hover := UIKit.box(Color(0.07, 0.085, 0.09, 0.95), UIKit.CYAN, 1, 6.0, 8.0)
		var off := UIKit.box(Color(0.03, 0.032, 0.035, 0.85), UIKit.METAL_DARK, 1, 6.0, 8.0)
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", hover)
		b.add_theme_stylebox_override("pressed", hover)
		b.add_theme_stylebox_override("disabled", off)
		if c.size() > 5 and c[5] is Texture2D:
			b.icon = c[5]
		if c.size() > 2:
			b.tooltip_text = String(c[2])
			var title := String(c[2])
			var sub := String(c[3])
			var body := String(c[4])
			b.pressed.connect(func() -> void: read(title, sub, body))
		else:
			b.disabled = true
		grid.add_child(b)
