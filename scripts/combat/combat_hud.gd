extends CanvasLayer
## Combat HUD (1080p, shared UI theme): player frame (level + health, ported from the 2D player_frame), target frame
## (name / level in difficulty colour + health, ported from the 2D target_frame), the 9-slot ability bar with
## cooldown sweeps (slot 1 = the class's first ability), red combat warnings ("Out of range"...), and a small
## crosshair while the mouse is captured (left / right click then pick at screen centre).

const COL_GOLD := Color(1.0, 0.85, 0.2)
const COL_TEXT := Color(0.9, 0.9, 0.95)
const COL_HP := Color(0.25, 0.8, 0.3)
const COL_HP_ENEMY := Color(0.85, 0.2, 0.2)
const SLOT := 64.0

var _player: Node
var _p_level: Label
var _p_name: Label
var _p_bar: ProgressBar
var _p_text: Label
var _t_panel: Panel
var _t_name: Label
var _t_bar: ProgressBar
var _t_text: Label
var _slots: Array[Panel] = []
var _slot_cd: Array[ColorRect] = []
var _slot_cd_text: Array[Label] = []
var _warning: Label
var _crosshair: Control


func _ready() -> void:
	layer = 4
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)

	# ---- player frame (top left)
	var pf := _frame(root, "PlayerFrame", Vector2(24, 24), Vector2(420, 86))
	var badge := _frame(pf, "LevelBadge", Vector2(10, 10), Vector2(66, 66))
	_p_level = _label(badge, "1", 30, COL_GOLD, Vector2.ZERO, Vector2(66, 66), HORIZONTAL_ALIGNMENT_CENTER)
	_p_name = _label(pf, "Operator", 22, COL_GOLD, Vector2(88, 6), Vector2(320, 30))
	_p_bar = _bar(pf, Vector2(88, 42), Vector2(318, 30), COL_HP)
	_p_text = _label(_p_bar, "", 18, COL_TEXT, Vector2.ZERO, Vector2(318, 30), HORIZONTAL_ALIGNMENT_CENTER)

	# ---- target frame (next to it)
	_t_panel = _frame(root, "TargetFrame", Vector2(464, 24), Vector2(420, 86))
	_t_name = _label(_t_panel, "", 22, COL_TEXT, Vector2(14, 6), Vector2(392, 30))
	_t_bar = _bar(_t_panel, Vector2(14, 42), Vector2(392, 30), COL_HP_ENEMY)
	_t_text = _label(_t_bar, "", 18, COL_TEXT, Vector2.ZERO, Vector2(392, 30), HORIZONTAL_ALIGNMENT_CENTER)
	_t_panel.visible = false

	# ---- ability bar (bottom centre)
	var count := AbilitySystem.SLOT_COUNT
	var bar_w := count * SLOT + (count - 1) * 8.0 + 20.0
	var ab := _frame(root, "AbilityBar", Vector2.ZERO, Vector2(bar_w, SLOT + 20.0))
	ab.anchor_left = 0.5
	ab.anchor_right = 0.5
	ab.anchor_top = 1.0
	ab.anchor_bottom = 1.0
	ab.offset_left = -bar_w * 0.5
	ab.offset_right = bar_w * 0.5
	ab.offset_top = -(SLOT + 20.0) - 18.0
	ab.offset_bottom = -18.0
	for i in count:
		var s := Panel.new()
		s.name = "Slot%d" % (i + 1)
		s.position = Vector2(10 + i * (SLOT + 8.0), 10)
		s.size = Vector2(SLOT, SLOT)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ab.add_child(s)
		var cd := ColorRect.new()
		cd.color = Color(0, 0, 0, 0.65)
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cd.size = Vector2(SLOT, 0)
		s.add_child(cd)
		_label(s, str(i + 1), 16, COL_TEXT, Vector2(5, 2), Vector2(20, 20))
		var cdt := _label(s, "", 24, Color(1, 1, 1), Vector2.ZERO, Vector2(SLOT, SLOT), HORIZONTAL_ALIGNMENT_CENTER)
		_slots.append(s)
		_slot_cd.append(cd)
		_slot_cd_text.append(cdt)

	# ---- warnings + crosshair
	_warning = _label(root, "", 26, Color(1.0, 0.3, 0.25), Vector2.ZERO, Vector2(900, 40), HORIZONTAL_ALIGNMENT_CENTER)
	_warning.anchor_left = 0.5
	_warning.anchor_right = 0.5
	_warning.offset_left = -450
	_warning.offset_right = 450
	_warning.offset_top = 150
	_warning.offset_bottom = 190
	_crosshair = Control.new()
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for r in [Rect2(-1.5, -9, 3, 6), Rect2(-1.5, 3, 3, 6), Rect2(-9, -1.5, 6, 3), Rect2(3, -1.5, 6, 3)]:
		var c := ColorRect.new()
		c.color = Color(1, 1, 1, 0.75)
		c.position = r.position
		c.size = r.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(c)
	root.add_child(_crosshair)

	Targeting.instance().target_changed.connect(_on_target_changed)


func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player")
		if _player == null or _player.get("abilities") == null:
			_player = null
			return
		_player.abilities.combat_warning.connect(show_warning)
		_p_name.text = String(_player.stats.class_data.get("display_name", "Operator"))
		_refresh_slots()
		_player.abilities.cooldowns_changed.connect(_refresh_slots)
	_p_level.text = str(_player.stats.level)
	_p_bar.max_value = _player.max_health
	_p_bar.value = _player.health
	_p_text.text = "%d / %d" % [ceili(_player.health), int(_player.max_health)]
	var t := Targeting.instance().current_target
	if t and is_instance_valid(t):
		_t_bar.max_value = t.max_health
		_t_bar.value = t.health
		_t_text.text = "%d / %d" % [ceili(t.health), int(t.max_health)]
		_t_name.add_theme_color_override("font_color", DifficultyColors.get_color(t.level, _player.stats.level))
	var ab: AbilitySystem = _player.abilities
	for i in _slots.size():
		var ability: Ability = ab.slots[i]
		var cd := float(ab.cooldowns[i]) if ability else 0.0
		var frac := clampf(cd / maxf(ability.cooldown, 0.01), 0.0, 1.0) if ability else 0.0
		if ability and ab.gcd_remaining > 0.0 and cd <= 0.0:
			frac = ab.gcd_remaining / AbilitySystem.GCD_DURATION
		_slot_cd[i].size = Vector2(SLOT, SLOT * frac)
		_slot_cd_text[i].text = ("%.0f" % ceilf(cd)) if cd > 0.0 else ""
	_crosshair.visible = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func show_warning(text: String) -> void:
	_warning.text = text
	_warning.modulate.a = 1.0
	var tw := _warning.create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(_warning, "modulate:a", 0.0, 0.5)


func target_frame_text() -> String:
	return "%s | %s" % [_t_name.text, _t_text.text] if _t_panel.visible else ""


func _on_target_changed(target: Node) -> void:
	_t_panel.visible = target != null
	if target:
		_t_name.text = "%s [L%d]" % [target.enemy_name, target.level]


func _refresh_slots() -> void:
	if _player == null:
		return
	for i in _slots.size():
		var ability: Ability = _player.abilities.slots[i]
		var sty := StyleBoxFlat.new()
		sty.bg_color = ability.icon_color.darkened(0.45) if ability else Color(0.05, 0.06, 0.09, 0.7)
		sty.border_color = ability.icon_color if ability else Color(0.3, 0.5, 0.65, 0.4)
		sty.set_border_width_all(2)
		sty.set_corner_radius_all(6)
		_slots[i].add_theme_stylebox_override("panel", sty)
		_slots[i].tooltip_text = ("%s\n%s" % [ability.ability_name, ability.description]) if ability else ""
		var name_label := _slots[i].get_node_or_null("AbilityName") as Label
		if name_label == null:
			name_label = _label(_slots[i], "", 13, COL_TEXT, Vector2(2, SLOT - 20), Vector2(SLOT - 4, 18), HORIZONTAL_ALIGNMENT_CENTER)
			name_label.name = "AbilityName"
		name_label.text = ability.ability_name if ability else ""


func _frame(parent: Control, node_name: String, pos: Vector2, size: Vector2) -> Panel:
	var p := Panel.new()
	p.name = node_name
	p.position = pos
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.06, 0.07, 0.09, 0.85)
	s.set_border_width_all(1)
	s.border_color = Color(0.35, 0.75, 0.95, 0.3)
	s.set_corner_radius_all(6)
	p.add_theme_stylebox_override("panel", s)
	parent.add_child(p)
	return p


func _label(parent: Control, text: String, size: int, color: Color, pos: Vector2, box: Vector2,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = box
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 1))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(l)
	return l


func _bar(parent: Control, pos: Vector2, size: Vector2, color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.position = pos
	b.size = size
	b.show_percentage = false
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.03, 0.04, 0.9)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	parent.add_child(b)
	return b
