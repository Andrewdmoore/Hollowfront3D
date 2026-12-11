class_name AchievementsPanel
extends MmoWindow
## Achievements, I ("toggle_achievements"; the micro-menu's Achievements button). Left: SUMMARY and the eight
## categories with their earned / total and points; right: the category's achievements (earned ones lit with the day
## they came, the rest dim with a progress bar where it's counted; hidden ones "???" until earned). The summary page:
## total points, a bar per category, the most recent five and the TITLE picker (shown beside your name).

const W := 1180.0
const H := 780.0
var _cats: VBoxContainer
var _page: VBoxContainer
var _points: Label
var _title_pick: OptionButton
var _cat := "Summary"
var _cat_buttons := {}


func _ready() -> void:
	add_to_group(&"achievements_panel")
	var c := build("achievements", "ACHIEVEMENTS", "I", "toggle_achievements", Vector2(W, H), UIKit.AMBER)
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 16)
	c.add_child(hb)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(270, 0)
	left.add_theme_constant_override("separation", 6)
	hb.add_child(left)
	_points = UIKit.label("", 26, UIKit.AMBER, "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	_points.name = "Points"
	left.add_child(_points)
	_cats = VBoxContainer.new()
	_cats.name = "Categories"
	_cats.add_theme_constant_override("separation", 4)
	left.add_child(_cats)
	for cat in ["Summary"] + Achievements.categories():
		var b := UIKit.tab_button(String(cat).to_upper())
		b.name = "Cat_" + String(cat).replace(" ", "")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(show_category.bind(String(cat)))
		_cats.add_child(b)
		_cat_buttons[cat] = b
	var tl := UIKit.label("TITLE", 16, UIKit.CYAN, "head_bold")
	left.add_child(tl)
	_title_pick = OptionButton.new()
	_title_pick.name = "TitlePicker"
	_title_pick.custom_minimum_size = Vector2(0, 36)
	_title_pick.item_selected.connect(_on_title)
	left.add_child(_title_pick)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hb.add_child(scroll)
	_page = VBoxContainer.new()
	_page.name = "Page"
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 8)
	scroll.add_child(_page)
	QuestLog.instance().changed.connect(func() -> void:
		if is_open():
			refresh.call_deferred())


func show_category(cat: String) -> void:
	_cat = cat
	refresh()


func refresh() -> void:
	_points.text = "%d POINTS" % Achievements.points()
	for cat in _cat_buttons:
		var b := _cat_buttons[cat] as Button
		b.set_pressed_no_signal(cat == _cat)
		if cat != "Summary":
			b.text = "%s   %d/%d" % [String(cat).to_upper(), Achievements.earned_count(cat), Achievements.in_category(cat).size()]
	_fill_titles()
	MmoWindow.clear(_page)
	if _cat == "Summary":
		_summary()
	else:
		var head := UIKit.label("%s  ·  %d / %d points" % [_cat.to_upper(), Achievements.points(_cat), Achievements.total_points(_cat)], 20, UIKit.CYAN, "head_bold")
		_page.add_child(head)
		var list := Achievements.in_category(_cat)
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:     # earned first (newest first), then the rest in order
			var ha := Achievements.has(String(a.id))
			var hb := Achievements.has(String(b.id))
			if ha != hb:
				return ha
			return Achievements.earned_at(String(a.id)) > Achievements.earned_at(String(b.id)) if ha else false)
		for e: Dictionary in list:
			_page.add_child(_row(e))


func _summary() -> void:
	_page.add_child(UIKit.label("SUMMARY  ·  %d of %d achievements  ·  %d / %d points" % [Achievements.earned_count(), Achievements.all().size(),
		Achievements.points(), Achievements.total_points()], 20, UIKit.CYAN, "head_bold"))
	for cat in Achievements.categories():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var l := UIKit.label(String(cat), 17, UIKit.TEXT, "head")
		l.custom_minimum_size = Vector2(200, 0)
		row.add_child(l)
		var bar := UIKit.bar(UIKit.AMBER)
		bar.custom_minimum_size = Vector2(0, 20)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = maxi(Achievements.in_category(cat).size(), 1)
		bar.value = Achievements.earned_count(cat)
		row.add_child(bar)
		row.add_child(UIKit.label("%d / %d" % [Achievements.earned_count(cat), Achievements.in_category(cat).size()], 15, UIKit.TEXT_DIM, "mono"))
		_page.add_child(row)
	_page.add_child(UIKit.label("RECENT", 18, UIKit.CYAN, "head_bold"))
	var rec := Achievements.recent(5)
	if rec.is_empty():
		_page.add_child(UIKit.label("Nothing yet. Quests, exploring, fights, the city's games: almost everything counts.", 16, UIKit.TEXT_DIM, "medium"))
	for e: Dictionary in rec:
		_page.add_child(_row(e))


func _row(e: Dictionary) -> Control:
	var id := String(e.id)
	var got := Achievements.has(id)
	var hidden := bool(e.get("hidden", false)) and not got
	var card := MmoWindow.card(70.0, UIKit.AMBER_DIM if got else UIKit.METAL_DARK)
	card.name = "Ach_" + id
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	card.add_child(hb)
	var badge := Badge.new()
	badge.lit = got
	badge.points = int(e.get("points", 0))
	badge.custom_minimum_size = Vector2(52, 52)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(badge)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	hb.add_child(vb)
	var top := HBoxContainer.new()
	vb.add_child(top)
	var nm := UIKit.label("???" if hidden else String(e.name), 19, UIKit.AMBER if got else UIKit.TEXT, "head_bold")
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	if got:
		top.add_child(UIKit.label(Time.get_date_string_from_unix_time(int(Achievements.earned_at(id))), 14, UIKit.TEXT_DIM, "mono"))
	var desc := UIKit.label("A hidden achievement." if hidden else String(e.desc) + (("   Title: %s" % String(e.title)) if e.has("title") else ""), 15,
		UIKit.TEXT if got else UIKit.TEXT_DIM, "medium")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)
	var prog := Achievements.progress(e)
	if not got and not hidden and prog.y > 1.0:
		var bar := UIKit.bar(UIKit.CYAN_DIM)
		bar.custom_minimum_size = Vector2(0, 14)
		bar.max_value = prog.y
		bar.value = prog.x
		var t := UIKit.label("%d / %d" % [int(prog.x), int(prog.y)], 11, Color(1, 1, 1, 0.85), "mono", HORIZONTAL_ALIGNMENT_CENTER)
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bar.add_child(t)
		vb.add_child(bar)
	return card


func _fill_titles() -> void:
	_title_pick.clear()
	_title_pick.add_item("(no title)")
	var cur := Achievements.current_title()
	var sel := 0
	for t in Achievements.titles():
		_title_pick.add_item(String(t))
		if String(t) == cur:
			sel = _title_pick.item_count - 1
	_title_pick.select(sel)


func _on_title(i: int) -> void:
	Achievements.set_title("" if i <= 0 else _title_pick.get_item_text(i))


## A shield badge: amber with the points when earned, a dim outline when not.
class Badge extends Control:
	var lit := false
	var points := 10

	func _draw() -> void:
		var s := size
		var pts := PackedVector2Array([Vector2(s.x * 0.5, 2), Vector2(s.x - 3, s.y * 0.22), Vector2(s.x - 6, s.y * 0.7),
			Vector2(s.x * 0.5, s.y - 2), Vector2(6, s.y * 0.7), Vector2(3, s.y * 0.22)])
		draw_colored_polygon(pts, Color(0.35, 0.24, 0.08) if lit else Color(0.08, 0.085, 0.09))
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_polyline(outline, UIKit.AMBER if lit else UIKit.METAL, 2.0, true)
		var f := UIKit.font("head_bold")
		var txt := str(points)
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 18).x
		draw_string(f, Vector2((s.x - w) * 0.5, s.y * 0.62), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UIKit.AMBER.lightened(0.2) if lit else UIKit.TEXT_DIM)
