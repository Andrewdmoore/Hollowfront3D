class_name TalentsWindow
extends CanvasLayer
## The talent window (N; the micro-menu; Esc closes), SWTOR-style: the class's two spec trees side by side, each on
## its own themed backdrop (TreeView: the spec's colour, a pattern of its own and its baseline ability's emblem) under
## its title, role and points spent. Nodes sit in a tier grid (8 rows: tier_step points in the tree per tier, the
## capstone at 21), each an icon button (TalentNode) with a rank counter ("2/3") and a frame for its state: locked
## (dim), available (green), partly taken (green with the rank lit), maxed (gold); a cyan frame and "+" mark points
## previewed but not saved yet. Prerequisite arrows run from a node
## to the one it opens. Hover for the tooltip: rank, the current and next rank's effect, what it still needs.
## Points are previewed first: left-click adds a point, right-click takes back one added since the last confirm; the
## footer shows points left / spent, CONFIRM commits (QuestLog.commit_talents()) and RESET drops the preview.
## Committed points only come back with a respec: the RESPEC button shows while a trainer of your class has their
## window open (TrainerWindow), for Talents.respec_cost(level) Credits. Group "talents_window".

const W := 1500.0
const H := 930.0
const NODE := 58.0
const COL_W := 124.0
const ROW_H := 74.0
const TITLE_H := 92.0

var panel: Control
var preview: Talents
var class_id := ""
var level := 1
var _window: UIWindow
var _trees: HBoxContainer
var _views: Dictionary = {}
var _points: Label
var _status: Label
var _confirm: Button
var _reset: Button
var _respec: Button


## One node button.
class TalentNode extends Control:
	var window: TalentsWindow
	var spec := ""
	var data: Dictionary = {}
	var icon: Texture2D
	var accent := Color.WHITE

	func _init() -> void:
		custom_minimum_size = Vector2(NODE, NODE)
		size = Vector2(NODE, NODE)
		mouse_filter = Control.MOUSE_FILTER_STOP
		tooltip_text = " "

	func rank() -> int:
		return window.preview.rank(String(data.id))

	## "locked" / "available" / "partial" / "maxed"
	func state() -> String:
		var r := rank()
		if r >= int(data.max_rank):
			return "maxed"
		if r > 0:
			return "partial"
		return "available" if window.preview.can_add(spec, String(data.id), window.level) else "locked"

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb and mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT:
				window.add_point(spec, String(data.id))
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				window.remove_point(spec, String(data.id))
				accept_event()

	func _draw() -> void:
		var st := state()
		var r := Rect2(Vector2.ZERO, size)
		var capstone := int(data.tier) >= int(Talents.data().get("capstone_tier", 8))
		var frame: Color = {"locked": UIKit.METAL_DARK, "available": UIKit.HEALTH, "partial": UIKit.HEALTH.lightened(0.2), "maxed": UIKit.BOSS_TRIM}[st]
		if capstone and st != "locked":
			frame = accent.lightened(0.25) if st != "maxed" else UIKit.BOSS_TRIM
		draw_rect(r.grow(3.0), Color(0, 0, 0, 0.55))
		draw_rect(r, Color(0.03, 0.03, 0.035))
		if icon:
			var tint := Color(0.32, 0.32, 0.34) if st == "locked" else (Color(0.8, 0.8, 0.8) if st == "available" else Color.WHITE)
			draw_texture_rect(icon, r.grow(-3.0), false, tint)
		if st == "maxed" or st == "partial":
			draw_rect(r.grow(2.0), Color(frame, 0.35), false, 4.0)
		draw_rect(r, frame, false, 3.0 if capstone else 2.0)
		if capstone:
			draw_rect(r.grow(5.0), Color(accent, 0.6 if st != "locked" else 0.25), false, 1.5)
		if rank() > QuestLog.instance().talents_for(window.class_id).rank(String(data.id)):
			draw_rect(r.grow(1.0), UIKit.CYAN, false, 3.0)          # previewed, not saved yet
			draw_string(UIKit.font("head_bold"), Vector2(4.0, 17.0), "+", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UIKit.CYAN)
		# rank counter
		var text := "%d/%d" % [rank(), int(data.max_rank)]
		var f := UIKit.font("mono")
		var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var badge := Rect2(Vector2(size.x - tw - 8.0, size.y - 15.0), Vector2(tw + 8.0, 17.0))
		draw_rect(badge, Color(0.02, 0.02, 0.025, 0.92))
		draw_rect(badge, frame, false, 1.0)
		var col := UIKit.BOSS_TRIM if st == "maxed" else (UIKit.HEALTH.lightened(0.3) if st != "locked" else UIKit.TEXT_DIM)
		draw_string(f, badge.position + Vector2(4.0, 13.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)

	func _make_custom_tooltip(_for_text: String) -> Object:
		return window.node_tooltip(spec, data)


## A tree: backdrop, title, tier labels, arrows; holds its TalentNodes.
class TreeView extends Control:
	var window: TalentsWindow
	var spec := ""
	var tree: Dictionary = {}
	var color := Color.WHITE
	var emblem: Texture2D
	var nodes: Dictionary = {}          # id -> TalentNode
	var _title: Label
	var _sub: Label
	var _count: Label

	func setup() -> void:
		var c: Array = tree.get("color", [1, 1, 1])
		color = Color(c[0], c[1], c[2])
		emblem = UIIcons.ability(String(tree.get("baseline", "")))
		clip_contents = true
		_title = UIKit.label(String(tree.get("display_name", spec)).to_upper(), 30, color.lightened(0.15), "head_bold")
		_title.position = Vector2(22, 10)
		add_child(_title)
		var st: Dictionary = tree.get("stance", {})
		_sub = UIKit.label(String(tree.get("role", "")).to_upper() + ("   ·   %s with your first point" % String(st.name).to_upper() if not st.is_empty() else ""),
				15, UIKit.TEXT_DIM, "bold")
		if not st.is_empty():
			_sub.mouse_filter = Control.MOUSE_FILTER_PASS
			_sub.tooltip_text = "%s\n%s" % [st.name, Talents.describe(st, 1)]
		_sub.position = Vector2(24, 50)
		add_child(_sub)
		_count = UIKit.label("", 26, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
		_count.name = "Spent"
		_count.size = Vector2(160, 36)
		add_child(_count)
		for n: Dictionary in tree.get("nodes", []):
			var b := TalentNode.new()
			b.name = "Node_" + String(n.id)
			b.window = window
			b.spec = spec
			b.data = n
			b.accent = color
			b.icon = UIIcons.talent(String(n.get("icon", "")))
			add_child(b)
			nodes[String(n.id)] = b
		resized.connect(_layout)
		_layout()

	func node_center(n: Dictionary) -> Vector2:
		return _node_pos(n) + Vector2(NODE, NODE) * 0.5

	func _node_pos(n: Dictionary) -> Vector2:
		var grid_w := COL_W * 4.0
		var x0 := (size.x - grid_w) * 0.5 + 34.0
		return Vector2(x0 + COL_W * int(n.col) + (COL_W - NODE) * 0.5, TITLE_H + ROW_H * (int(n.tier) - 1) + (ROW_H - NODE) * 0.5)

	func _layout() -> void:
		_count.position = Vector2(size.x - 180.0, 14.0)
		for id in nodes:
			(nodes[id] as TalentNode).position = _node_pos((nodes[id] as TalentNode).data)

	func refresh() -> void:
		_count.text = "%d" % window.preview.spent(spec)
		_count.add_theme_color_override("font_color", UIKit.AMBER if window.preview.invested(spec) else UIKit.TEXT_DIM)
		for id in nodes:
			(nodes[id] as TalentNode).queue_redraw()
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		# backdrop: the spec's colour fading to near-black, a pattern of its own, the baseline's emblem
		var steps := 24
		for i in steps:
			var t := float(i) / steps
			var c := Color(color.r * 0.22, color.g * 0.22, color.b * 0.22).lerp(Color(0.02, 0.022, 0.026), t)
			draw_rect(Rect2(0, size.y * t, size.x, size.y / steps + 1.0), c)
		var pat := Color(color, 0.07)
		var h := absi(hash(spec))
		match h % 3:
			0:          # diagonal hatching
				var x := -size.y
				while x < size.x:
					draw_line(Vector2(x, size.y), Vector2(x + size.y, 0), pat, 1.0)
					x += 22.0
			1:          # hex lattice
				var s := 26.0
				for row in int(size.y / (s * 1.5)) + 2:
					for col in int(size.x / (s * 1.732)) + 2:
						var c := Vector2(col * s * 1.732 + (s * 0.866 if row % 2 else 0.0), row * s * 1.5)
						var pts := PackedVector2Array()
						for k in 7:
							pts.append(c + Vector2.from_angle(PI / 6.0 + TAU * k / 6.0) * s * 0.92)
						draw_polyline(pts, pat, 1.0)
			_:          # concentric rings from the emblem
				for k in 14:
					draw_arc(Vector2(size.x * 0.5, size.y * 0.55), 40.0 + 34.0 * k, 0.0, TAU, 64, pat, 1.0)
		if emblem:
			var es := minf(size.x, size.y) * 0.62
			draw_texture_rect(emblem, Rect2(Vector2(size.x - es, size.y - es) * 0.5 + Vector2(0, 40), Vector2(es, es)), false, Color(1, 1, 1, 0.06))
		draw_rect(Rect2(0, 0, size.x, TITLE_H - 8.0), Color(0, 0, 0, 0.35))
		draw_line(Vector2(0, TITLE_H - 8.0), Vector2(size.x, TITLE_H - 8.0), Color(color, 0.7), 2.0)
		# tier rows: their requirement on the left, dim until reached
		var f := UIKit.font("mono")
		var spent := window.preview.spent(spec)
		for tier in range(1, int(Talents.data().get("capstone_tier", 8)) + 1):
			var need := Talents.tier_requirement(tier)
			var y := TITLE_H + ROW_H * (tier - 1)
			var open := spent >= need
			if tier % 2 == 0:
				draw_rect(Rect2(0, y, size.x, ROW_H), Color(1, 1, 1, 0.025))
			draw_string(f, Vector2(14, y + ROW_H * 0.5 + 6.0), str(need), HORIZONTAL_ALIGNMENT_LEFT, -1, 16,
					Color(color, 0.9) if open else Color(0.4, 0.4, 0.42, 0.7))
		# prerequisite arrows
		for id in nodes:
			var n: Dictionary = (nodes[id] as TalentNode).data
			var pre := String(n.get("prereq", ""))
			if pre == "" or not nodes.has(pre):
				continue
			var pn: Dictionary = (nodes[pre] as TalentNode).data
			var lit := window.preview.rank(pre) >= int(pn.max_rank)
			var col := UIKit.BOSS_TRIM if lit else Color(0.45, 0.46, 0.48, 0.8)
			var a := node_center(pn)
			var b := node_center(n)
			var pts := PackedVector2Array()
			if int(pn.col) == int(n.col):
				pts = PackedVector2Array([a + Vector2(0, NODE * 0.5), b - Vector2(0, NODE * 0.5 + 6.0)])
			elif int(pn.tier) == int(n.tier):
				var dir := signf(b.x - a.x)
				pts = PackedVector2Array([a + Vector2(dir * NODE * 0.5, 0), b - Vector2(dir * (NODE * 0.5 + 6.0), 0)])
			else:
				pts = PackedVector2Array([a + Vector2(signf(b.x - a.x) * NODE * 0.5, 0), Vector2(b.x, a.y), b - Vector2(0, NODE * 0.5 + 6.0)])
			draw_polyline(pts, Color(0, 0, 0, 0.6), 7.0)
			draw_polyline(pts, col, 3.0)
			var tip := pts[pts.size() - 1]
			var d := (tip - pts[pts.size() - 2]).normalized()
			var nrm := Vector2(-d.y, d.x)
			draw_colored_polygon(PackedVector2Array([tip + d * 6.0, tip - d * 4.0 + nrm * 7.0, tip - d * 4.0 - nrm * 7.0]), col)
		draw_rect(r, Color(color, 0.5), false, 2.0)


func _ready() -> void:
	layer = 7
	add_to_group(&"talents_window")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = (Vector2(1920, 1080) - Vector2(W, H)) * 0.5
	panel.size = Vector2(W, H)
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "talents", "TALENTS", "N", UIKit.AMBER, close)
	_window = UIWindow.of(panel)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	content.add_child(vb)
	_trees = HBoxContainer.new()
	_trees.name = "Trees"
	_trees.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_trees.add_theme_constant_override("separation", 14)
	vb.add_child(_trees)
	_status = UIKit.label("", 15, UIKit.HEALTH_ENEMY, "medium")
	vb.add_child(_status)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	vb.add_child(foot)
	_points = UIKit.label("", 20, UIKit.AMBER, "bold")
	_points.name = "Points"
	_points.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_points)
	_respec = _button("Respec", "RESPEC", respec)
	foot.add_child(_respec)
	_reset = _button("Reset", "RESET", reset_preview)
	foot.add_child(_reset)
	_confirm = _button("Confirm", "CONFIRM", confirm)
	foot.add_child(_confirm)
	var ql := QuestLog.instance()
	ql.talents_changed.connect(_on_committed)
	ql.stats_changed.connect(func() -> void:
		if panel.visible:
			_sync_level())


func _button(id: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150, 42)
	b.pressed.connect(cb)
	return b


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		open()


func open() -> void:
	panel.visible = true
	_load()


func close() -> void:
	panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_talents") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


func _player() -> Node:
	return get_tree().get_first_node_in_group(&"player")


## (Re)builds the trees for the player's class, previewing its committed talents.
func _load() -> void:
	var p := _player()
	if p == null:
		return
	level = int(p.stats.level)
	var cls := String(p.stats.class_id)
	if cls != class_id or _views.is_empty():
		class_id = cls
		for c in _trees.get_children():
			_trees.remove_child(c)
			c.queue_free()
		_views.clear()
		preview = QuestLog.instance().talents_for(class_id).duplicate_state()
		for spec in Talents.trees_for(class_id):
			var v := TreeView.new()
			v.name = "Tree_" + spec
			v.window = self
			v.spec = spec
			v.tree = Talents.tree(spec)
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v.size_flags_vertical = Control.SIZE_EXPAND_FILL
			_trees.add_child(v)
			v.setup()
			_views[spec] = v
	else:
		preview = QuestLog.instance().talents_for(class_id).duplicate_state()
	_window.set_title("TALENTS  ·  %s" % String(p.stats.class_data.get("display_name", "")).to_upper())
	_status.text = ""
	_refresh()


func _sync_level() -> void:
	var p := _player()
	if p:
		level = int(p.stats.level)
	_refresh()


func _on_committed() -> void:
	if panel.visible:
		preview = QuestLog.instance().talents_for(class_id).duplicate_state()
		_refresh()


## The tree view for `spec` (tests, screenshots).
func tree_view(spec: String) -> TreeView:
	return _views.get(spec)


## The node button for talent `id` (tests).
func node_button(id: String) -> TalentNode:
	for v: TreeView in _views.values():
		if v.nodes.has(id):
			return v.nodes[id]
	return null


func pending() -> bool:
	return preview != null and preview.ranks != QuestLog.instance().talents_for(class_id).ranks


## Left-click: one more point into `id` (the preview). Returns "" or why not.
func add_point(spec: String, id: String) -> String:
	var err := preview.add_problem(spec, id, level)
	if err == "":
		preview.add(spec, id, level)
	_status.text = err
	_refresh()
	return err


## Right-click: takes back a previewed point (committed points need a respec).
func remove_point(spec: String, id: String) -> String:
	var err := ""
	if preview.rank(id) <= QuestLog.instance().talents_for(class_id).rank(id):
		err = "Spent points only come back with a respec at your trainer" if preview.rank(id) > 0 else ""
	elif not preview.remove(spec, id):
		err = "Other talents depend on that point"
	_status.text = err
	_refresh()
	return err


func confirm() -> bool:
	if not pending():
		return false
	var ok := QuestLog.instance().commit_talents(class_id, preview, level)
	_status.text = "" if ok else "Those talents can't be committed"
	if ok:
		QuestLog.instance().notify.emit("Talents saved.", "system")
	return ok


func reset_preview() -> void:
	preview = QuestLog.instance().talents_for(class_id).duplicate_state()
	_status.text = ""
	_refresh()


## A trainer of the player's class has their window open: the respec is on offer.
func can_respec() -> bool:
	var t := get_tree().get_first_node_in_group(&"trainer_window")
	return t != null and t.training(class_id)


func respec() -> void:
	if not can_respec():
		return
	var err: String = get_tree().get_first_node_in_group(&"trainer_window").respec()
	_status.text = err


func _refresh() -> void:
	if preview == null:
		return
	var total := Talents.points_for_level(level)
	var left := total - preview.spent()
	if level < Talents.first_level():
		_points.text = "Talents open at level %d" % Talents.first_level()
	else:
		_points.text = "POINTS LEFT  %d     ·     SPENT  %d / %d%s" % [left, preview.spent(), int(Talents.data().get("max_points", 31)),
			"     ·     unsaved changes" if pending() else ""]
	_confirm.disabled = not pending()
	_reset.disabled = not pending()
	_respec.visible = can_respec()
	_respec.text = "RESPEC  (%d cr)" % Talents.respec_cost(level)
	_respec.disabled = QuestLog.instance().talents_for(class_id).spent() == 0 or QuestLog.instance().credits < Talents.respec_cost(level)
	for v: TreeView in _views.values():
		v.refresh()


## A node's tooltip: name, rank, the current and next rank's effect, what it needs, the ability it teaches.
func node_tooltip(spec: String, n: Dictionary) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	vb.custom_minimum_size.x = 360
	var tr := Talents.tree(spec)
	var c: Array = tr.get("color", [1, 1, 1])
	var col := Color(c[0], c[1], c[2])
	var r := preview.rank(String(n.id))
	var mx := int(n.max_rank)
	vb.add_child(UIKit.label(String(n.name), 21, col.lightened(0.2), "head_bold"))
	vb.add_child(UIKit.label("Rank %d / %d  ·  %s tier %d" % [r, mx, String(tr.get("display_name", spec)), int(n.tier)], 15, UIKit.TEXT_DIM, "bold"))
	if r > 0:
		vb.add_child(_wrap(Talents.describe(n, r), 16, UIKit.TEXT))
	if r < mx:
		if r > 0:
			vb.add_child(UIKit.label("Next rank:", 15, UIKit.AMBER_DIM, "bold"))
		vb.add_child(_wrap(Talents.describe(n, r + 1), 16, UIKit.TEXT if r == 0 else UIKit.TEXT_DIM))
		var err := preview.add_problem(spec, String(n.id), level)
		if err != "":
			vb.add_child(_wrap(err, 15, UIKit.HEALTH_ENEMY.lightened(0.25)))
		else:
			vb.add_child(UIKit.label("Click to learn", 15, UIKit.HEALTH.lightened(0.3), "bold"))
	if n.has("ability"):
		var p := _player()
		for a: Ability in (p.stats.spec_abilities() if p else []):
			if a.ability_name == String(n.ability):
				vb.add_child(HSeparator.new())
				for l: Array in a.tooltip_lines(p.stats, p.resource.display_name, level):
					vb.add_child(_wrap(String(l[0]), 15, l[1]))
	if r > QuestLog.instance().talents_for(class_id).rank(String(n.id)):
		vb.add_child(UIKit.label("Right-click to take the point back", 14, UIKit.TEXT_DIM, "medium"))
	return vb


func _wrap(text: String, size: int, color: Color) -> Label:
	var l := UIKit.label(text, size, color, "medium")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 360
	return l
