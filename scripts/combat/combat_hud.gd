extends CanvasLayer
## Combat HUD (1080p base, scales with the window; Hollowfront frontier style, see UIKit):
##   top left   player frame: portrait slot, level badge, name, health bar, class resource bar (Focus / Rage / Energy
##              colours; the resource itself isn't ported yet, so it reads full)
##   next to it target frame: portrait slot, name, level badge in the difficulty colour, category, health with percent,
##              gold / silver corner trim for bosses / elites
##   bottom     the 9-slot action bar in a metal frame (keybinds, cooldown sweeps, out-of-range / no-resource tints),
##              and below it the full-width XP bar (20 segments; hover for "Level X — current/needed (percent)")
## plus red combat warnings ("Out of range"...) and a small crosshair while the mouse is captured.

const SLOT := 64.0
const SLOT_GAP := 6.0
const XP_HEIGHT := 16.0
const FRAME_SIZE := Vector2(440, 112)
## Display-only class resource until it's ported (abilities cost nothing yet, see data/classes.json).
const RESOURCE_MAX := 100.0

var _player: Node
var _p_level: Label
var _p_name: Label
var _p_bar: ProgressBar
var _p_text: Label
var _p_res: ProgressBar
var _p_res_text: Label
var _p_res_name: Label
var _t_panel: Control
var _t_frame: HudFrame
var _t_portrait: PortraitSlot
var _t_name: Label
var _t_level: Label
var _t_kind: Label
var _t_bar: ProgressBar
var _t_text: Label
var _t_pct: Label
var _slots: Array[ActionSlot] = []
var _xp_bar: XpBar
var _warning: Label
var _crosshair: Control
var _resource := RESOURCE_MAX


## Portrait well: a texture when there is one, otherwise a head-and-shoulders silhouette in the frame's tint.
class PortraitSlot extends Control:
	var texture: Texture2D
	var tint := UIKit.CYAN_DIM

	func _draw() -> void:
		var c := 6.0
		var pts := PackedVector2Array([Vector2(c, 0), Vector2(size.x - c, 0), Vector2(size.x, c), Vector2(size.x, size.y - c),
				Vector2(size.x - c, size.y), Vector2(c, size.y), Vector2(0, size.y - c), Vector2(0, c)])
		draw_colored_polygon(pts, Color(0.02, 0.025, 0.03, 0.96))
		if texture:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, size).grow(-4), false)
		else:
			var cx := size.x * 0.5
			draw_circle(Vector2(cx, size.y * 0.4), size.x * 0.17, tint)
			draw_colored_polygon(PackedVector2Array([Vector2(cx - size.x * 0.32, size.y - 4), Vector2(cx - size.x * 0.22, size.y * 0.66),
					Vector2(cx + size.x * 0.22, size.y * 0.66), Vector2(cx + size.x * 0.32, size.y - 4)]), tint)
		for y in range(3, int(size.y) - 3, 3):
			draw_line(Vector2(3, y), Vector2(size.x - 3, y), Color(1, 1, 1, 0.03), 1.0)
		pts.append(pts[0])
		draw_polyline(pts, UIKit.METAL_DARK, 3.0)
		draw_polyline(pts, UIKit.METAL, 1.0)


func _ready() -> void:
	layer = 4
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)

	# ---- player frame (top left)
	var pf := _panel(root, "PlayerFrame", Vector2(20, 20), FRAME_SIZE, UIKit.AMBER)
	var pp := PortraitSlot.new()
	pp.name = "Portrait"
	pp.position = Vector2(14, 14)
	pp.size = Vector2(84, 84)
	pp.tint = Color(0.32, 0.42, 0.48)
	pf.add_child(pp)
	_p_level = _badge(pf, Vector2(4, 78), UIKit.AMBER)
	_p_name = _put(pf, UIKit.label("Operator", 24, UIKit.AMBER, "head"), Vector2(110, 8), Vector2(316, 30))
	_p_bar = _put(pf, UIKit.bar(UIKit.HEALTH), Vector2(110, 42), Vector2(316, 28))
	_p_text = _put(_p_bar, UIKit.label("", 18, Color(1, 1, 1), "mono", HORIZONTAL_ALIGNMENT_CENTER), Vector2.ZERO, Vector2(316, 28))
	_p_res = _put(pf, UIKit.bar(UIKit.RESOURCE_COLORS["focus"]), Vector2(110, 76), Vector2(316, 18))
	_p_res_name = _put(_p_res, UIKit.label("FOCUS", 13, Color(1, 1, 1, 0.85), "bold"), Vector2(8, 0), Vector2(120, 18))
	_p_res_text = _put(_p_res, UIKit.label("", 13, Color(1, 1, 1, 0.9), "mono", HORIZONTAL_ALIGNMENT_RIGHT), Vector2.ZERO, Vector2(308, 18))

	# ---- target frame (next to it), portrait on the right
	_t_panel = _panel(root, "TargetFrame", Vector2(480, 20), FRAME_SIZE, UIKit.CYAN)
	_t_frame = _t_panel.get_node("HudFrame")
	_t_portrait = PortraitSlot.new()
	_t_portrait.name = "Portrait"
	_t_portrait.position = Vector2(FRAME_SIZE.x - 98, 14)
	_t_portrait.size = Vector2(84, 84)
	_t_panel.add_child(_t_portrait)
	_t_level = _badge(_t_panel, Vector2(FRAME_SIZE.x - 50, 78), UIKit.METAL_LIGHT)
	_t_name = _put(_t_panel, UIKit.label("", 22, UIKit.TEXT, "head"), Vector2(16, 8), Vector2(220, 30))
	_t_name.clip_text = true
	_t_kind = _put(_t_panel, UIKit.label("", 13, UIKit.CYAN, "bold", HORIZONTAL_ALIGNMENT_RIGHT), Vector2(16, 10), Vector2(314, 26))
	_t_bar = _put(_t_panel, UIKit.bar(UIKit.HEALTH_ENEMY), Vector2(14, 42), Vector2(316, 28))
	_t_text = _put(_t_bar, UIKit.label("", 18, Color(1, 1, 1), "mono", HORIZONTAL_ALIGNMENT_CENTER), Vector2.ZERO, Vector2(316, 28))
	_t_pct = _put(_t_panel, UIKit.label("", 15, UIKit.TEXT_DIM, "mono", HORIZONTAL_ALIGNMENT_RIGHT), Vector2(14, 74), Vector2(316, 20))
	_t_panel.visible = false

	# ---- action bar (bottom centre) and the XP bar below it
	var count := AbilitySystem.SLOT_COUNT
	var bar_w := count * SLOT + (count - 1) * SLOT_GAP + 32.0
	var bar_h := SLOT + 30.0
	var ab := Control.new()
	ab.name = "AbilityBar"
	ab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ab.anchor_left = 0.5
	ab.anchor_right = 0.5
	ab.anchor_top = 1.0
	ab.anchor_bottom = 1.0
	ab.offset_left = -bar_w * 0.5
	ab.offset_right = bar_w * 0.5
	ab.offset_top = -bar_h - XP_HEIGHT - 8.0
	ab.offset_bottom = -XP_HEIGHT - 8.0
	root.add_child(ab)
	UIKit.decorate(ab, UIKit.AMBER).chamfer = 12.0
	for i in count:
		var s := ActionSlot.new()
		s.name = "Slot%d" % (i + 1)
		s.key_text = str(i + 1)
		s.position = Vector2(16 + i * (SLOT + SLOT_GAP), 15)
		s.size = Vector2(SLOT, SLOT)
		ab.add_child(s)
		_slots.append(s)
	_xp_bar = XpBar.new()
	_xp_bar.name = "XpBar"
	_xp_bar.anchor_left = 0.0
	_xp_bar.anchor_right = 1.0
	_xp_bar.anchor_top = 1.0
	_xp_bar.anchor_bottom = 1.0
	_xp_bar.offset_top = -XP_HEIGHT
	root.add_child(_xp_bar)

	# ---- warnings + crosshair
	_warning = UIKit.label("", 28, Color(1.0, 0.32, 0.22), "head", HORIZONTAL_ALIGNMENT_CENTER)
	_warning.anchor_left = 0.5
	_warning.anchor_right = 0.5
	_warning.offset_left = -450
	_warning.offset_right = 450
	_warning.offset_top = 150
	_warning.offset_bottom = 190
	root.add_child(_warning)
	_crosshair = Control.new()
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for r in [Rect2(-1.5, -9, 3, 6), Rect2(-1.5, 3, 3, 6), Rect2(-9, -1.5, 6, 3), Rect2(3, -1.5, 6, 3)]:
		var c := ColorRect.new()
		c.color = Color(1, 0.9, 0.75, 0.8)
		c.position = r.position
		c.size = r.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(c)
	root.add_child(_crosshair)

	Targeting.instance().target_changed.connect(_on_target_changed)
	QuestLog.instance().stats_changed.connect(_refresh_xp)
	_refresh_xp()


func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player")
		if _player == null or _player.get("abilities") == null:
			_player = null
			return
		_player.abilities.combat_warning.connect(show_warning)
		_p_name.text = String(_player.stats.class_data.get("display_name", "Operator"))
		var res := String(_player.stats.class_data.get("resource", "focus"))
		_p_res_name.text = res.to_upper()
		(_p_res.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UIKit.RESOURCE_COLORS.get(res, UIKit.RESOURCE_COLORS["focus"])
		_refresh_slots()
		_player.abilities.cooldowns_changed.connect(_refresh_slots)
		_refresh_xp()
	_p_level.text = str(_player.stats.level)
	_p_bar.max_value = _player.max_health
	_p_bar.value = _player.health
	_p_text.text = "%d / %d" % [ceili(_player.health), int(_player.max_health)]
	_p_res.max_value = RESOURCE_MAX
	_p_res.value = _resource
	_p_res_text.text = "%d / %d" % [int(_resource), int(RESOURCE_MAX)]
	var t := Targeting.instance().current_target
	var has_t := Targeting.is_hostile(t)          # (a selected NPC: friendly, fixed frame set in _on_target_changed)
	if has_t:
		_t_bar.max_value = t.max_health
		_t_bar.value = t.health
		_t_text.text = "%d / %d" % [ceili(t.health), int(t.max_health)]
		_t_pct.text = "%.0f%%" % (100.0 * t.health / maxf(t.max_health, 1.0))
		_t_level.add_theme_color_override("font_color", DifficultyColors.get_color(t.level, _player.stats.level))
	var ab: AbilitySystem = _player.abilities
	for i in _slots.size():
		var ability: Ability = ab.slots[i]
		var cd := float(ab.cooldowns[i]) if ability else 0.0
		var frac := clampf(cd / maxf(ability.cooldown, 0.01), 0.0, 1.0) if ability else 0.0
		if ability and ab.gcd_remaining > 0.0 and cd <= 0.0:
			frac = ab.gcd_remaining / AbilitySystem.GCD_DURATION
		var tint := ""
		if ability:
			if ability.cost > _resource:
				tint = "resource"
			elif ability.target_type == "enemy" and has_t \
					and (_player as Node3D).global_position.distance_to((t as Node3D).global_position) > ability.cast_range:
				tint = "range"
		_slots[i].set_state(frac, ("%.0f" % ceilf(cd)) if cd > 0.0 else "", tint)
	_crosshair.visible = false           # free cursor (WoW-style): the mouse is only captured while a button turns the camera


func show_warning(text: String) -> void:
	_warning.text = text
	_warning.modulate.a = 1.0
	var tw := _warning.create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(_warning, "modulate:a", 0.0, 0.5)


## "<Name> [L<level>] | <health>" while a target is shown.
func target_frame_text() -> String:
	return "%s [L%s] | %s" % [_t_name.text, _t_level.text, _t_text.text] if _t_panel.visible else ""


## The XP bar's hover text ("Level X — current/needed (percent)").
func xp_text() -> String:
	return _xp_bar.text()


func _on_target_changed(target: Node) -> void:
	_t_panel.visible = target != null
	if target == null:
		return
	if not Targeting.is_hostile(target):           # an NPC / terminal selected with a left-click
		_t_name.text = String(target.get("display_name"))
		_t_level.text = "--"
		_t_level.add_theme_color_override("font_color", UIKit.TEXT_DIM)
		_t_kind.text = String(target.get("role") if target.get("role") else "terminal").to_upper()
		_t_kind.add_theme_color_override("font_color", UIKit.HEALTH)
		_t_frame.set_trim("")
		(_t_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UIKit.HEALTH
		_t_bar.max_value = 1.0
		_t_bar.value = 1.0
		_t_text.text = ""
		_t_pct.text = ""
		_t_portrait.tint = Color(0.3, 0.5, 0.28)
		_t_portrait.queue_redraw()
		return
	(_t_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UIKit.HEALTH_ENEMY
	_t_name.text = String(target.enemy_name)
	_t_level.text = str(target.level)
	var data := EnemyTypes.get_enemy_data(String(target.get("enemy_type")))
	var category := String(data.get("category", "drone"))
	var rank := "boss" if data.get("boss", false) else ("elite" if data.get("elite", false) else "")
	_t_kind.text = (rank.to_upper() + "  " if rank != "" else "") + category.to_upper()
	_t_kind.add_theme_color_override("font_color", UIKit.BOSS_TRIM if rank == "boss" else (UIKit.ELITE_TRIM if rank == "elite" else UIKit.CYAN))
	_t_frame.set_trim(rank)
	_t_portrait.tint = {"brood": Color(0.45, 0.55, 0.2), "wildlife": Color(0.5, 0.38, 0.26)}.get(category, UIKit.CYAN_DIM)
	_t_portrait.queue_redraw()


func _refresh_slots() -> void:
	if _player == null:
		return
	for i in _slots.size():
		_slots[i].set_ability(_player.abilities.slots[i])


func _refresh_xp() -> void:
	var ql := QuestLog.instance()
	var prog := PlayerStats.xp_progress(ql.xp)
	_xp_bar.set_progress(PlayerStats.level_for_xp(ql.xp), prog.x, prog.y)


func _panel(parent: Control, node_name: String, pos: Vector2, size: Vector2, accent: Color) -> Control:
	var p := Control.new()
	p.name = node_name
	p.position = pos
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	UIKit.decorate(p, accent)
	return p


## A small chamfered level plate overlapping the portrait's corner; returns its label.
func _badge(parent: Control, pos: Vector2, color: Color) -> Label:
	var b := Control.new()
	b.name = "LevelBadge"
	b.position = pos
	b.size = Vector2(46, 30)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	var f := UIKit.decorate(b, color, false)
	f.chamfer = 6.0
	f.fill = UIKit.GUNMETAL_DARK
	f.scanlines = false
	f.accent_strip = false
	var l := UIKit.label("1", 20, color, "mono", HORIZONTAL_ALIGNMENT_CENTER)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(l)
	return l


func _put(parent: Control, c: Control, pos: Vector2, size: Vector2) -> Control:
	c.position = pos
	c.size = size
	parent.add_child(c)
	return c
