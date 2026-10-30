class_name Spellbook
extends CanvasLayer
## The spellbook (ported from the 2D spellbook.gd / spellbook_slot.gd, SWTOR-style), toggled with P ("toggle_spellbook";
## the micro-menu; Esc closes), in the shared window frame (UIWindow): a book (BookPages: two pages and a spine) with
## category tabs down its left edge --
##   GENERAL     the abilities every class has (Attack)
##   <CLASS>     the class's own abilities: the highest rank learned of each (or how to learn it: from the class
##               trainer at a level, for Credits); "Show all ranks" lists every rank, learned or not -- a lower rank
##               can still be dragged to the bar and cast (downranking)
##   <SPEC> x2   each spec's abilities, learned or not: its baseline (the first talent point in the tree), trainer
##               abilities (Kael / Cyrus / Iri, at a level, for Credits) and talent abilities
##   PASSIVES    the talents taken that aren't abilities, with their rank and effect (and a tree's stance: Iron Stance)
## Each entry: icon (UIIcons), name, rank (its Classic rank; "+N" when talents enhance it), a short description, cost / cast / range /
## cooldown, and either "Drag to your bar" or how it's learned (level X / from the trainer / a talent) when it's locked
## (dimmed, can't be dragged). Drag an unlocked entry onto an action-bar slot to place it there. Hover for the tooltip
## (with your talents applied).
## The entries are cards in a CardGrid: two columns with the divider in the gutter between them, one column when the
## window is too narrow for two readable ones; each card as tall as its content; the page scrolls when they overflow.
## The window is resizable (UIWindow.make_resizable) and keeps its size.

const W := 1240.0
const H := 800.0
const MIN_SIZE := Vector2(760, 560)
## Requirement lines: how to learn it (trainer / level / a talent point) amber, "Talent: ..." grey, learned green
const REQ_LEARN := Color(1.0, 0.68, 0.22, 1.0)
const REQ_TALENT := Color(0.6, 0.62, 0.62, 1.0)
const REQ_LEARNED := Color(0.45, 0.85, 0.4, 1.0)

var panel: Control
var _window: UIWindow
var _tabs: VBoxContainer
var _list: CardGrid
var _page_title: Label
var _page_sub: Label
var _tab := "class"
var _player: Node
var _all_ranks: CheckBox


## One spellbook entry; drag source for the action bar.
class SpellEntry extends PanelContainer:
	var ability: Ability
	var locked := false
	var caster: Node

	func _get_drag_data(_pos: Vector2) -> Variant:
		if locked or ability == null:
			return null
		set_drag_preview(ActionSlot.drag_preview(ability))
		return {"source": "spellbook", "ability": ability}

	func _make_custom_tooltip(_for_text: String) -> Object:
		if ability == null:
			return UIKit.tooltip(tooltip_text)
		if caster == null:
			return ability.tooltip(null)
		var shown: Ability = caster.abilities.effective(ability) if caster.get("abilities") else ability
		return shown.tooltip(caster.stats, caster.resource.display_name, caster.stats.level)


## The book's page: dark, lighter towards the middle, faint ruled lines (the column divider is the CardGrid's).
class BookPages extends Control:
	var accent := UIKit.CYAN

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.03, 0.032, 0.036))
		var pr := r.grow(-6.0)
		var steps := 24
		for i in steps:
			var t := float(i) / steps
			var c := Color(0.04, 0.045, 0.05).lerp(Color(0.075, 0.085, 0.095), 1.0 - absf(t - 0.5) * 2.0)
			draw_rect(Rect2(pr.position.x + pr.size.x * t, pr.position.y, pr.size.x / steps + 1.0, pr.size.y), c)
		draw_rect(pr, Color(accent, 0.22), false, 1.0)
		var y := pr.position.y + 24.0
		while y < pr.end.y:                                            # faint ruled lines
			draw_line(Vector2(pr.position.x + 14.0, y), Vector2(pr.end.x - 14.0, y), Color(1, 1, 1, 0.018), 1.0)
			y += 28.0
		draw_rect(r, UIKit.METAL_DARK, false, 2.0)


## The entries: `columns` columns (2, or 1 when narrower than two MIN_COL columns and the gutter) of equal width, a
## GUTTER between them with the divider drawn in its middle; each row as tall as its tallest card. A child with meta
## "span" takes the whole row.
class CardGrid extends Container:
	const MIN_COL := 360.0
	const GUTTER := 40.0
	const ROW_GAP := 12.0
	const EDGE := 8.0                       # kept clear at the right (the scrollbar)
	var columns := 2
	var accent := UIKit.CYAN
	var _height := 0.0
	var _rows: Array[Vector2] = []           # each row's top and height (the divider runs beside them)

	func _get_minimum_size() -> Vector2:
		return Vector2(MIN_COL + EDGE, _height)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN:
			_sort()

	func column_width() -> float:
		return (size.x - EDGE - GUTTER * (columns - 1)) / columns

	func _sort() -> void:
		columns = 2 if size.x - EDGE >= MIN_COL * 2.0 + GUTTER else 1
		var col_w := column_width()
		var y := 0.0
		_rows.clear()
		var row: Array[Control] = []
		var cards: Array[Control] = []
		for c in get_children():
			if c is Control and (c as Control).visible:
				cards.append(c)
		var i := 0
		while i < cards.size():
			row.clear()
			if cards[i].has_meta("span"):
				row.append(cards[i])
				i += 1
			else:
				while i < cards.size() and row.size() < columns and not cards[i].has_meta("span"):
					row.append(cards[i])
					i += 1
			var w := size.x - EDGE if row.size() == 1 and row[0].has_meta("span") else col_w
			var h := 0.0
			for c in row:
				c.size = Vector2(w, c.size.y)    # (wrapped text's height follows its width)
				h = maxf(h, c.get_combined_minimum_size().y)
			for k in row.size():
				fit_child_in_rect(row[k], Rect2(k * (col_w + GUTTER), y, w, h))
			_rows.append(Vector2(y, h))
			y += h + ROW_GAP
		var total := maxf(0.0, y - ROW_GAP)
		if not is_equal_approx(total, _height):
			_height = total
			update_minimum_size()
		queue_redraw()

	func _draw() -> void:
		if columns < 2 or _rows.is_empty():
			return
		var x := column_width() + GUTTER * 0.5
		draw_line(Vector2(x, _rows[0].x + 4.0), Vector2(x, _height - 4.0), Color(accent, 0.3), 2.0)


func _ready() -> void:
	layer = 6
	add_to_group(&"spellbook")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = 50
	panel.offset_right = 50 + W
	panel.offset_top = -H * 0.5
	panel.offset_bottom = H * 0.5
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "spellbook", "SPELLBOOK", "P", UIKit.CYAN, close)
	_window = UIWindow.of(panel)
	_window.make_resizable(MIN_SIZE)
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 0)
	content.add_child(hb)
	_tabs = VBoxContainer.new()
	_tabs.name = "Tabs"
	_tabs.custom_minimum_size.x = 190
	_tabs.add_theme_constant_override("separation", 6)
	hb.add_child(_tabs)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	hb.add_child(right)
	var book := BookPages.new()
	book.name = "Book"
	book.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(book)
	var inner := VBoxContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.offset_left = 20
	inner.offset_right = -20
	inner.offset_top = 14
	inner.offset_bottom = -14
	inner.add_theme_constant_override("separation", 6)
	book.add_child(inner)
	var head := HBoxContainer.new()
	head.name = "Head"
	inner.add_child(head)
	_page_title = UIKit.label("", 24, UIKit.CYAN, "head_bold")
	_page_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_page_title)
	_all_ranks = CheckBox.new()
	_all_ranks.name = "AllRanks"
	_all_ranks.text = "Show all ranks"
	_all_ranks.focus_mode = Control.FOCUS_NONE
	_all_ranks.toggled.connect(func(_on: bool) -> void: _refresh())
	head.add_child(_all_ranks)
	_page_sub = UIKit.label("", 15, UIKit.TEXT_DIM, "medium")
	_page_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(_page_sub)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inner.add_child(scroll)
	scroll.name = "Scroll"
	_list = CardGrid.new()
	_list.name = "List"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	right.add_child(UIKit.label("Drag an ability onto your action bar. Drag it off the bar to clear the slot.", 15, UIKit.TEXT_DIM, "medium"))
	var ql := QuestLog.instance()
	for sig in [ql.stats_changed, ql.talents_changed]:
		sig.connect(func() -> void:
			if panel.visible:
				_refresh())


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		panel.visible = true
		_refresh()


func close() -> void:
	panel.visible = false


## The current tab: "general", "class", a spec id or "passives".
func current_tab() -> String:
	return _tab


func show_tab(id: String) -> void:
	_tab = id
	_refresh()


## Tab ids in order (tests, screenshots).
func tab_ids() -> Array[String]:
	var out: Array[String] = ["general", "class"]
	if _player and _player.get("stats"):
		for s in _player.stats.specs():
			out.append(String(s))
	out.append("passives")
	return out


## Shows every rank of the class abilities (true) or only the best learned one (false, the default).
func show_all_ranks(on: bool) -> void:
	_all_ranks.button_pressed = on
	_refresh()


## The entry for `ability_name` (tests), or null; turns to its tab if it's on another one.
func entry(ability_name: String) -> SpellEntry:
	var e := _find(ability_name)
	if e == null and _player:
		var was := _tab
		for t in tab_ids():
			_tab = t
			_refresh()
			e = _find(ability_name)
			if e:
				return e
		_tab = was
		_refresh()
	return e


func _find(ability_name: String) -> SpellEntry:
	for e in _list.get_children():
		if e is SpellEntry and (e as SpellEntry).ability and (e as SpellEntry).ability.ability_name == ability_name:
			return e
	return null


## Every entry on the current page (tests).
func entries() -> Array:
	return _list.get_children().filter(func(c: Node) -> bool: return c is SpellEntry)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_spellbook") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


func _general_names() -> Array:
	return PlayerStats.class_table().get("general_abilities", []).map(func(d: Dictionary) -> String: return String(d.get("ability_name", "")))


func _refresh() -> void:
	_player = get_tree().get_first_node_in_group(&"player")
	if _player == null or _player.get("abilities") == null:
		return
	var stats: PlayerStats = _player.stats
	var level: int = stats.level
	var class_name_text := String(stats.class_data.get("display_name", ""))
	_window.set_title("SPELLBOOK  ·  %s" % class_name_text.to_upper())
	if not tab_ids().has(_tab):
		_tab = "class"
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	var specs: Dictionary = stats.class_data.get("specs", {})
	for id in tab_ids():
		var text := "GENERAL"
		var col := UIKit.CYAN
		match id:
			"class":
				text = class_name_text.to_upper()
			"passives":
				text = "PASSIVES"
			"general":
				pass
			_:
				text = String(specs.get(id, {}).get("display_name", id.capitalize())).to_upper()
				var c: Array = Talents.tree(id).get("color", [1, 1, 1])
				col = Color(c[0], c[1], c[2])
		var b := UIKit.tab_button(text)
		b.name = "Tab_" + id
		b.custom_minimum_size = Vector2(176, 46)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_color_override("font_pressed_color", col)
		b.add_theme_color_override("font_hover_pressed_color", col)
		b.button_pressed = id == _tab
		b.pressed.connect(show_tab.bind(id))
		_tabs.add_child(b)
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_list.accent = UIKit.CYAN
	var talents: Talents = stats.talents()
	_all_ranks.visible = _tab == "class"
	match _tab:
		"general", "class":
			var general := _general_names()
			_page_title.text = "GENERAL" if _tab == "general" else class_name_text.to_upper()
			_page_title.add_theme_color_override("font_color", UIKit.CYAN)
			_page_sub.text = "Abilities every class has." if _tab == "general" else \
				"Your class's own abilities. Your trainer (%s) teaches new ones and stronger ranks as you level." % _trainer_name(stats.class_id)
			var all := stats.class_abilities().filter(func(a: Ability) -> bool: return general.has(a.ability_name) == (_tab == "general"))
			var shown: Array = []
			if _all_ranks.button_pressed and _tab == "class":
				shown = all
			else:
				var order: Array = []
				var pick := {}
				for a: Ability in all:
					if not pick.has(a.ability_name):
						order.append(a.ability_name)
						pick[a.ability_name] = a              # rank 1 until a learned rank beats it
					var best: Ability = pick[a.ability_name]
					if _player.abilities.is_learned(a) and (not _player.abilities.is_learned(best) or a.rank > best.rank):
						pick[a.ability_name] = a
				for n in order:
					shown.append(pick[n])
			shown.sort_custom(func(a: Ability, b: Ability) -> bool:
				return a.unlock_level < b.unlock_level if a.ability_name != b.ability_name or a.rank == b.rank else a.rank < b.rank)
			for a: Ability in shown:
				_list.add_child(_entry(a, level, _class_requirement(a, level)))
		"passives":
			_page_title.text = "PASSIVES"
			_page_title.add_theme_color_override("font_color", UIKit.AMBER)
			_page_sub.text = "Your talents that work on their own (N opens the talent trees)."
			if talents:
				for spec in Talents.trees_for(stats.class_id):
					var st := Talents.stance(spec)
					if not st.is_empty() and talents.invested(spec):
						_list.add_child(_passive(spec, st.merged({"max_rank": 1}), 1))
					for n: Dictionary in Talents.tree(spec).get("nodes", []):
						if not n.has("ability") and talents.rank(String(n.id)) > 0:
							_list.add_child(_passive(spec, n, talents.rank(String(n.id))))
			if _list.get_child_count() == 0:
				var l := UIKit.label("No talents taken yet. You get your first talent point at level %d." % Talents.first_level(), 17, UIKit.TEXT_DIM, "medium")
				l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				l.set_meta("span", true)
				_list.add_child(l)
		_:
			var spec := _tab
			var sd: Dictionary = specs.get(spec, {})
			var c: Array = Talents.tree(spec).get("color", [1, 1, 1])
			_page_title.text = "%s  ·  %s" % [String(sd.get("display_name", spec)).to_upper(), String(sd.get("role", ""))]
			_page_title.add_theme_color_override("font_color", Color(c[0], c[1], c[2]))
			_list.accent = Color(c[0], c[1], c[2])
			_page_sub.text = String(sd.get("description", ""))
			for a: Ability in stats.spec_abilities():
				if a.spec_id != spec:
					continue
				var learned: Ability = _player.abilities.find_ability(a.ability_name)
				var why := ""
				if learned == null:
					why = _how_learned(a, talents)
				elif not learned.is_unlocked(level):
					why = "Requires level %d" % learned.unlock_level
				_list.add_child(_entry(learned if learned else a, level, why))


## Why a class ability (rank) can't be dragged yet ("" if it's learned): the trainer, the level and the price.
func _class_requirement(a: Ability, level: int) -> String:
	if _player.abilities.is_learned(a):
		return "" if a.is_unlocked(level) else "Requires level %d" % a.unlock_level
	return "From %s at level %d (%d cr)" % [_trainer_name(_player.stats.class_id), a.unlock_level, a.train_cost]


static func _trainer_name(class_id: String) -> String:
	var t := Talents.trainer_for_class(class_id).trim_prefix("NPC_")
	return t if t != "" else "your trainer"


## How a spec ability is learned (shown while it isn't).
func _how_learned(a: Ability, talents: Talents) -> String:
	var tree_name := String(Talents.tree(a.spec_id).get("display_name", a.spec_id))
	match a.source:
		"baseline":
			return "Spend a talent point in %s" % tree_name
		"trainer":
			var who := String(Talents.tree(a.spec_id).get("trainer", "")).trim_prefix("NPC_")
			var bits := "From %s at level %d (%d cr)" % [who, a.unlock_level, a.train_cost]
			if talents and not talents.invested(a.spec_id):
				bits += "; needs a point in %s" % tree_name
			return bits
		"talent":
			for n: Dictionary in Talents.tree(a.spec_id).get("nodes", []):
				if String(n.get("ability", "")) == a.ability_name:
					return "Talent: %s (%s, %d points)" % [String(n.name), tree_name, Talents.tier_requirement(int(n.tier))]
	return "Not learned"


## The talents that enhance `a` (A:<name>: effects taken).
func _enhancements(a: Ability) -> int:
	var t: Talents = _player.stats.talents()
	if t == null:
		return 0
	var n := 0
	for spec in Talents.trees_for(_player.stats.class_id):
		for node: Dictionary in Talents.tree(spec).get("nodes", []):
			if t.rank(String(node.id)) <= 0:
				continue
			for e: Array in node.get("effects", []):
				if String(e[0]).begins_with("A:%s:" % a.ability_name):
					n += 1
					break
	return n


## The description as shown on the card: all of it when it's short, else its first sentence.
func _short(text: String) -> String:
	if text.length() <= 200:
		return text
	var dot := text.find(". ")
	var s := text.substr(0, dot + 1) if dot > 0 else text
	return s if s.length() <= 200 else s.substr(0, 197) + "..."


## The colour of a requirement line: how it's learned amber, from a talent grey.
static func requirement_color(why: String) -> Color:
	return REQ_TALENT if why.begins_with("Talent:") or why == "Not learned" else REQ_LEARN


## A green check mark (a learned ability's status line).
static func _check_mark() -> Control:
	var c := Control.new()
	c.name = "Check"
	c.custom_minimum_size = Vector2(16, 16)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		c.draw_polyline(PackedVector2Array([Vector2(2, 8.5), Vector2(6.5, 13), Vector2(14, 3.5)]), REQ_LEARNED, 2.5, true))
	return c


## A wrapped label (its height follows the card's width).
static func _wrapped(text: String, size: int, color: Color, kind := "medium") -> Label:
	var l := UIKit.label(text, size, color, kind)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## A card: padded on every side, the icon at the left, then a column (the returned VBox) with the name and rank on
## its first line (the rank right-aligned).
func _card(dim: bool, accent: Color, icon: Control, title: String, title_color: Color, rank_text: String, rank_color: Color) -> Array:
	var e := SpellEntry.new()
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UIKit.box(Color(0.025, 0.028, 0.032, 0.9) if dim else Color(0.035, 0.042, 0.05, 0.92),
			Color(UIKit.METAL_DARK, 1.0) if dim else Color(accent, 0.55), 1, 6.0, 14.0)
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	e.add_theme_stylebox_override("panel", sb)
	var h := HBoxContainer.new()
	h.name = "Row"
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.add_child(h)
	icon.custom_minimum_size = Vector2(56, 56)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon)
	var vb := VBoxContainer.new()
	vb.name = "Text"
	vb.add_theme_constant_override("separation", 3)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(vb)
	var top := HBoxContainer.new()
	top.name = "Top"
	top.add_theme_constant_override("separation", 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)
	var name_l := UIKit.label(title, 20, title_color, "head_bold")
	name_l.name = "Name"
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(name_l)
	var rank_l := UIKit.label(rank_text, 14, rank_color, "bold", HORIZONTAL_ALIGNMENT_RIGHT)
	rank_l.name = "Rank"
	rank_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(rank_l)
	return [e, vb]


func _entry(a: Ability, level: int, why: String) -> SpellEntry:
	var locked := why != ""
	var icon := ActionSlot.new()
	icon.key_text = ""
	icon.ready.connect(icon.set_ability.bind(a))          # (its labels exist once it's in the tree)
	if locked:
		icon.modulate = Color(0.62, 0.62, 0.62)            # dimmed, still recognisable
	var enhanced := _enhancements(a) if not locked else 0
	var name_col := a.icon_color.lightened(0.2)
	var made := _card(locked, UIKit.CYAN_DIM, icon, a.ability_name, name_col.lerp(UIKit.TEXT_DIM, 0.55) if locked else name_col,
			"Rank %d%s" % [a.rank, ("  +%d" % enhanced) if enhanced > 0 else ""], UIKit.AMBER if enhanced > 0 else UIKit.TEXT_DIM)
	var e: SpellEntry = made[0]
	var vb: VBoxContainer = made[1]
	e.ability = a
	e.caster = _player
	e.locked = locked
	e.tooltip_text = a.ability_name
	e.mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_DRAG
	var shown: Ability = _player.abilities.effective(a) if not locked else a
	var bits := PackedStringArray()
	if shown.cost > 0.0:
		bits.append("%.0f %s" % [shown.cost, _player.resource.display_name])
	if shown.type != "auto_attack":
		bits.append("%.1f sec cast" % shown.cast_time if shown.cast_time > 0.0 else "Instant")
	if shown.cast_range > 0.0:
		bits.append("%.0f m" % shown.cast_range)
	if shown.cooldown > 0.0:
		bits.append("%.0fs cd" % shown.cooldown)
	var stats_l := _wrapped("  ·  ".join(bits), 14, UIKit.TEXT_DIM)
	stats_l.name = "Stats"
	vb.add_child(stats_l)
	if a.description != "":
		var d := _wrapped(_short(a.description), 15, UIKit.TEXT.darkened(0.2) if locked else UIKit.TEXT)
		d.name = "Description"
		vb.add_child(d)
	var status := HBoxContainer.new()
	status.name = "Status"
	status.add_theme_constant_override("separation", 6)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(status)
	if not locked:
		status.add_child(_check_mark())
	var req := _wrapped(why if locked else "Learned  ·  drag to your bar", 14, requirement_color(why) if locked else REQ_LEARNED, "bold")
	req.name = "Requirement"
	status.add_child(req)
	return e


func _passive(spec: String, n: Dictionary, r: int) -> SpellEntry:
	var c: Array = Talents.tree(spec).get("color", [1, 1, 1])
	var col := Color(c[0], c[1], c[2])
	var icon := TextureRect.new()
	icon.texture = UIIcons.talent(String(n.get("icon", "")))
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var made := _card(false, col, icon, String(n.name), col.lightened(0.2), "Rank %d/%d" % [r, int(n.max_rank)],
			UIKit.BOSS_TRIM if r >= int(n.max_rank) else UIKit.AMBER)
	var e: SpellEntry = made[0]
	var vb: VBoxContainer = made[1]
	e.locked = true
	e.caster = _player
	e.tooltip_text = "%s (rank %d/%d)\n%s" % [String(n.name), r, int(n.max_rank), Talents.describe(n, r)]
	var sub := _wrapped("%s  ·  passive" % String(Talents.tree(spec).get("display_name", spec)), 14, UIKit.TEXT_DIM)
	sub.name = "Stats"
	vb.add_child(sub)
	var d := _wrapped(Talents.describe(n, r), 15, UIKit.TEXT)
	d.name = "Description"
	vb.add_child(d)
	return e
