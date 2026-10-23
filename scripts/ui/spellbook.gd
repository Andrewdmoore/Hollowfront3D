class_name Spellbook
extends CanvasLayer
## The spellbook (ported from the 2D spellbook.gd / spellbook_slot.gd, SWTOR-style), toggled with P ("toggle_spellbook";
## the micro-menu; Esc closes), in the shared window frame (UIWindow): a book (BookPages: two pages and a spine) with
## category tabs down its left edge --
##   GENERAL     the abilities every class has (Attack)
##   <CLASS>     the class's own abilities
##   <SPEC> x2   each spec's abilities, learned or not: its baseline (the first talent point in the tree), trainer
##               abilities (Kael / Cyrus / Iri, at a level, for Credits) and talent abilities
##   PASSIVES    the talents taken that aren't abilities, with their rank and effect (and a tree's stance: Iron Stance)
## Each entry: icon (UIIcons), name, rank (1 + the talents enhancing it), a short description, cost / cast / range /
## cooldown, and either "Drag to your bar" or how it's learned (level X / from the trainer / a talent) when it's locked
## (dimmed, can't be dragged). Drag an unlocked entry onto an action-bar slot to place it there. Hover for the tooltip
## (with your talents applied).

const W := 1100.0
const H := 760.0

var panel: Control
var _window: UIWindow
var _tabs: VBoxContainer
var _list: GridContainer
var _page_title: Label
var _page_sub: Label
var _tab := "class"
var _player: Node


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


## The book itself: two dark pages either side of a spine.
class BookPages extends Control:
	var accent := UIKit.CYAN

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.03, 0.032, 0.036))
		var half := size.x * 0.5
		for side in 2:
			var pr := Rect2(Vector2(6.0 + side * half, 6.0), Vector2(half - 12.0, size.y - 12.0))
			var steps := 16
			for i in steps:
				var t := float(i) / steps
				var edge := absf(t - (1.0 if side == 0 else 0.0))       # darker towards the spine
				var c := Color(0.075, 0.085, 0.095).lerp(Color(0.04, 0.045, 0.05), 1.0 - edge)
				draw_rect(Rect2(pr.position.x + pr.size.x * t, pr.position.y, pr.size.x / steps + 1.0, pr.size.y), c)
			draw_rect(pr, Color(accent, 0.22), false, 1.0)
			var y := pr.position.y + 24.0
			while y < pr.end.y:                                        # faint ruled lines
				draw_line(Vector2(pr.position.x + 14.0, y), Vector2(pr.end.x - 14.0, y), Color(1, 1, 1, 0.018), 1.0)
				y += 28.0
		draw_rect(Rect2(half - 5.0, 0, 10.0, size.y), Color(0.015, 0.016, 0.018))
		draw_line(Vector2(half, 4), Vector2(half, size.y - 4), Color(accent, 0.35), 2.0)
		draw_rect(r, UIKit.METAL_DARK, false, 2.0)


func _ready() -> void:
	layer = 6
	add_to_group(&"spellbook")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = 60
	panel.offset_right = 60 + W
	panel.offset_top = -H * 0.5
	panel.offset_bottom = H * 0.5
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "spellbook", "SPELLBOOK", "P", UIKit.CYAN, close)
	_window = UIWindow.of(panel)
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
	inner.offset_left = 22
	inner.offset_right = -18
	inner.offset_top = 14
	inner.offset_bottom = -12
	inner.add_theme_constant_override("separation", 4)
	book.add_child(inner)
	_page_title = UIKit.label("", 24, UIKit.CYAN, "head_bold")
	inner.add_child(_page_title)
	_page_sub = UIKit.label("", 15, UIKit.TEXT_DIM, "medium")
	_page_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(_page_sub)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inner.add_child(scroll)
	_list = GridContainer.new()
	_list.name = "List"
	_list.columns = 2
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("h_separation", 30)
	_list.add_theme_constant_override("v_separation", 8)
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
	var known: Array[Ability] = _player.abilities.known
	var talents: Talents = stats.talents()
	match _tab:
		"general", "class":
			var general := _general_names()
			_page_title.text = "GENERAL" if _tab == "general" else class_name_text.to_upper()
			_page_title.add_theme_color_override("font_color", UIKit.CYAN)
			_page_sub.text = "Abilities every class has." if _tab == "general" else "Your class's own abilities, learned as you level."
			var shown := known.filter(func(a: Ability) -> bool:
				return a.spec_id == "" and (general.has(a.ability_name) == (_tab == "general")))
			shown.sort_custom(func(a: Ability, b: Ability) -> bool: return a.unlock_level < b.unlock_level)
			for a: Ability in shown:
				_list.add_child(_entry(a, level, "" if a.is_unlocked(level) else "Requires level %d" % a.unlock_level))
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
				l.custom_minimum_size.x = 420
				_list.add_child(l)
		_:
			var spec := _tab
			var sd: Dictionary = specs.get(spec, {})
			var c: Array = Talents.tree(spec).get("color", [1, 1, 1])
			_page_title.text = "%s  ·  %s" % [String(sd.get("display_name", spec)).to_upper(), String(sd.get("role", ""))]
			_page_title.add_theme_color_override("font_color", Color(c[0], c[1], c[2]))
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


func _short(text: String) -> String:
	var dot := text.find(". ")
	var s := text.substr(0, dot + 1) if dot > 0 else text
	return s if s.length() <= 110 else s.substr(0, 107) + "..."


func _card(dim: bool, accent: Color) -> SpellEntry:
	var e := SpellEntry.new()
	e.custom_minimum_size = Vector2(420, 0)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_stylebox_override("panel", UIKit.box(Color(0.03, 0.035, 0.04, 0.85), UIKit.METAL_DARK if dim else Color(accent, 0.55), 1, 6.0, 8.0))
	e.modulate = Color(1, 1, 1, 0.6) if dim else Color.WHITE
	return e


func _entry(a: Ability, level: int, why: String) -> SpellEntry:
	var e := _card(why != "", UIKit.CYAN_DIM)
	e.ability = a
	e.caster = _player
	e.locked = why != ""
	e.tooltip_text = a.ability_name
	e.mouse_default_cursor_shape = Control.CURSOR_ARROW if e.locked else Control.CURSOR_DRAG
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.add_child(h)
	var icon := ActionSlot.new()
	icon.custom_minimum_size = Vector2(56, 56)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.key_text = ""
	h.add_child(icon)
	icon.ready.connect(icon.set_ability.bind(a))          # (its labels exist once it's in the tree)
	if e.locked:
		icon.ready.connect(icon.set_state.bind(0.0, "", "locked"))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(vb)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)
	var name_l := UIKit.label(a.ability_name, 20, UIKit.TEXT_DIM if e.locked else a.icon_color.lightened(0.2), "head_bold")
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_l)
	var ranks := 1 + (_enhancements(a) if not e.locked else 0)
	top.add_child(UIKit.label("Rank %d" % ranks, 14, UIKit.AMBER if ranks > 1 else UIKit.TEXT_DIM, "bold"))
	var shown: Ability = _player.abilities.effective(a) if not e.locked else a
	var bits := PackedStringArray()
	if shown.cost > 0.0:
		bits.append("%.0f %s" % [shown.cost, _player.resource.display_name])
	if shown.type != "auto_attack":
		bits.append("%.1f sec cast" % shown.cast_time if shown.cast_time > 0.0 else "Instant")
	if shown.cast_range > 0.0:
		bits.append("%.0f m" % shown.cast_range)
	if shown.cooldown > 0.0:
		bits.append("%.0fs cd" % shown.cooldown)
	vb.add_child(UIKit.label("  ·  ".join(bits), 14, UIKit.TEXT_DIM, "medium"))
	if a.description != "":
		var d := UIKit.label(_short(a.description), 14, UIKit.TEXT, "medium")
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(d)
	var status := UIKit.label(why if e.locked else "Drag to your bar", 14, UIKit.HEALTH_ENEMY.lightened(0.25) if e.locked else UIKit.AMBER_DIM, "bold")
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(status)
	return e


func _passive(spec: String, n: Dictionary, r: int) -> SpellEntry:
	var c: Array = Talents.tree(spec).get("color", [1, 1, 1])
	var col := Color(c[0], c[1], c[2])
	var e := _card(false, col)
	e.locked = true
	e.caster = _player
	e.tooltip_text = "%s (rank %d/%d)\n%s" % [String(n.name), r, int(n.max_rank), Talents.describe(n, r)]
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.add_child(h)
	var icon := TextureRect.new()
	icon.texture = UIIcons.talent(String(n.get("icon", "")))
	icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(vb)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top)
	var name_l := UIKit.label(String(n.name), 20, col.lightened(0.2), "head_bold")
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_l)
	top.add_child(UIKit.label("Rank %d/%d" % [r, int(n.max_rank)], 14, UIKit.BOSS_TRIM if r >= int(n.max_rank) else UIKit.AMBER, "bold"))
	vb.add_child(UIKit.label("%s  ·  passive" % String(Talents.tree(spec).get("display_name", spec)), 14, UIKit.TEXT_DIM, "medium"))
	var d := UIKit.label(Talents.describe(n, r), 14, UIKit.TEXT, "medium")
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(d)
	return e
