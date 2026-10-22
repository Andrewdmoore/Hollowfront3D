class_name ActionSlot
extends Control
## One action-bar button: dark chamfered well, the ability's icon (UIIcons; its colour plate with its initials if it has
## none), a clockwise cooldown
## sweep (WoW style) with the seconds left, the keybind top-left and the name along the bottom. Tints: "range" (red,
## target out of reach), "resource" (blue, not enough Focus / Rage / Energy), "locked" (grey, level too low); an
## amber glow while its buff / DoT runs or it's being cast (pulsing for a toggle that's on: Attack while auto-attacking). As the 2D ability_slot.gd: left-click uses it, drag it to
## another slot to swap, drag it off the bar to clear the slot, drop a spellbook ability on it to place it there.
## Hover for the ability tooltip.

const CHAMFER := 6.0

var ability: Ability
## Bar slot index and the AbilitySystem it shows (set by the HUD).
var index := 0
var system: AbilitySystem
var key_text := "1"
## 0 = ready .. 1 = full cooldown left.
var cd_frac := 0.0
var cd_text := ""
var tint := ""
var glow := false
var pulse := false
var _dragging_self := false

var _key: Label
var _cd: Label
var _name: Label
var _glyph: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(64, 64)


func _ready() -> void:
	_glyph = UIKit.label("", 26, Color(1, 1, 1, 0.92), "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	_glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glyph.offset_bottom = -12
	add_child(_glyph)
	_name = UIKit.label("", 12, UIKit.TEXT, "bold", HORIZONTAL_ALIGNMENT_CENTER)
	_name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_name.offset_top = -17
	_name.offset_bottom = -2
	_name.clip_text = true
	add_child(_name)
	_cd = UIKit.label("", 24, Color(1, 1, 1), "mono", HORIZONTAL_ALIGNMENT_CENTER)
	_cd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_cd)
	_key = UIKit.label(key_text, 14, UIKit.AMBER, "mono")
	_key.position = Vector2(5, 1)
	_key.size = Vector2(20, 16)
	add_child(_key)


func set_ability(a: Ability) -> void:
	ability = a
	tooltip_text = a.ability_name if a else ""       # non-empty: Godot asks _make_custom_tooltip() for the panel
	_name.text = a.ability_name if a else ""
	var initials := ""
	if a and a.icon_texture == null:
		for w in a.ability_name.split(" ", false):
			initials += w.substr(0, 1)
	_glyph.text = initials.substr(0, 2).to_upper()
	_name.visible = a != null and a.icon_texture == null      # (the icon says what it is; the tooltip names it)
	queue_redraw()


func set_state(frac: float, text: String, new_tint: String) -> void:
	if not is_equal_approx(frac, cd_frac) or new_tint != tint:
		cd_frac = frac
		tint = new_tint
		queue_redraw()
	if _cd.text != text:
		_cd.text = text
		_glyph.modulate.a = 0.35 if text != "" else 1.0      # the seconds read over the initials


func set_glow(on: bool, pulsing := false) -> void:
	if on != glow or pulsing != pulse:
		glow = on
		pulse = pulsing
		queue_redraw()
	if pulse:
		queue_redraw()              # the pulse animates every frame


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and system and ability:
		system.try_use_ability(index)
		accept_event()


func _make_custom_tooltip(_for_text: String) -> Object:
	if ability == null:
		return null
	var caster = system.caster if system else null
	return ability.tooltip(caster.stats if caster else null, caster.resource.display_name if caster else "Focus",
			caster.stats.level if caster else 99)


func _get_drag_data(_pos: Vector2) -> Variant:
	if ability == null or system == null:
		return null
	set_drag_preview(ActionSlot.drag_preview(ability))
	_dragging_self = true
	return {"source": "bar", "index": index, "ability": ability}


func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
	return system != null and data is Dictionary and data.get("ability") is Ability


func _drop_data(_pos: Vector2, data: Variant) -> void:
	if data.source == "bar":
		system.swap_slots(index, int(data.index))
	else:
		system.set_slot(index, data.ability)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _dragging_self:
		_dragging_self = false
		if not get_viewport().gui_is_drag_successful() and system:
			system.clear_slot(index)          # dragged off the bar


## The icon that follows the mouse while dragging an ability (spellbook or bar).
static func drag_preview(a: Ability) -> Control:
	var p := ActionSlot.new()
	p.size = Vector2(56, 56)
	p.modulate.a = 0.85
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.ready.connect(p.set_ability.bind(a))
	return p


func _chamfer(r: Rect2, c: float) -> PackedVector2Array:
	var p := r.position
	var e := r.end
	return PackedVector2Array([Vector2(p.x + c, p.y), Vector2(e.x - c, p.y), Vector2(e.x, p.y + c), Vector2(e.x, e.y - c),
			Vector2(e.x - c, e.y), Vector2(p.x + c, e.y), Vector2(p.x, e.y - c), Vector2(p.x, p.y + c)])


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var outer := _chamfer(r, CHAMFER)
	draw_colored_polygon(outer, Color(0.025, 0.028, 0.03, 0.95))
	var inner := _chamfer(r.grow(-3.0), CHAMFER - 1.5)
	if ability and ability.icon_texture:
		draw_texture_rect(ability.icon_texture, r.grow(-2.0), false)
	elif ability:
		var top := ability.icon_color.lerp(Color.WHITE, 0.08)
		var bottom := ability.icon_color.darkened(0.55)
		var cols := PackedColorArray()
		for p in inner:
			cols.append(top.lerp(bottom, p.y / size.y))
		draw_polygon(inner, cols)
		var uv := PackedVector2Array()
		var tex := UIKit.grunge()
		for p in inner:
			uv.append(p / Vector2(tex.get_width(), tex.get_height()) * 1.5)
		draw_colored_polygon(inner, Color(0.4, 0.4, 0.4, 0.22), uv, tex)
		draw_line(inner[0] + Vector2(0, 1), inner[1] + Vector2(0, 1), Color(1, 1, 1, 0.25), 1.0)
	if cd_frac > 0.001:
		_draw_sweep(r.grow(-3.0), cd_frac)
	if tint == "range":
		draw_colored_polygon(inner, Color(0.85, 0.12, 0.08, 0.38))
	elif tint == "resource":
		draw_colored_polygon(inner, Color(0.15, 0.3, 0.9, 0.42))
	elif tint == "locked":
		draw_colored_polygon(inner, Color(0.1, 0.1, 0.1, 0.65))
	var border := outer.duplicate()
	border.append(outer[0])
	draw_polyline(border, UIKit.METAL_DARK, 3.0)
	draw_polyline(border, UIKit.METAL_LIGHT if ability else UIKit.METAL, 1.0)
	if glow:
		var a := 0.9
		if pulse:
			a = 0.45 + 0.5 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008))
			draw_colored_polygon(outer, Color(UIKit.AMBER, a * 0.18))
		draw_polyline(border, Color(UIKit.AMBER, a), 2.5 + (1.5 * a if pulse else 0.0))


## Dark pie covering the remaining fraction, clockwise from 12 o'clock, clipped to the slot square.
func _draw_sweep(r: Rect2, frac: float) -> void:
	var c := r.get_center()
	var rad := r.size.length()
	var pts := PackedVector2Array([c])
	var start := -PI / 2.0 + TAU * (1.0 - frac)
	var steps := maxi(4, int(48 * frac))
	for i in steps + 1:
		var a := start + TAU * frac * float(i) / steps
		var p := c + Vector2(cos(a), sin(a)) * rad
		pts.append(Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y)))
	draw_colored_polygon(pts, Color(0, 0, 0, 0.7))
	var edge := c + Vector2(cos(start), sin(start)) * rad
	edge = Vector2(clampf(edge.x, r.position.x, r.end.x), clampf(edge.y, r.position.y, r.end.y))
	draw_line(c, edge, Color(1.0, 0.8, 0.4, 0.55), 1.5)
