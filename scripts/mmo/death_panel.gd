class_name DeathPanel
extends CanvasLayer
## The death and ghost UI (GhostRun): dead -> "You have died" with RELEASE SPIRIT (and a companion's offer to
## resurrect you: ACCEPT); a ghost -> how far your body is and, close enough, RESURRECT. Top centre, small, never
## blocking the world; ghosts can still open their windows.

var _panel: PanelContainer
var _title: Label
var _line: Label
var _release: Button
var _res: Button
var _accept: Button
var _mode := ""


static func ensure(tree: SceneTree) -> DeathPanel:
	var d := tree.get_first_node_in_group(&"death_panel") as DeathPanel
	if d == null:
		d = DeathPanel.new()
		d.name = "DeathPanel"
		tree.current_scene.add_child(d)
	return d


func _ready() -> void:
	layer = 7
	add_to_group(&"death_panel")
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.offset_left = -260
	_panel.offset_right = 260
	_panel.offset_top = 150
	root.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_panel.add_child(vb)
	_title = UIKit.label("YOU HAVE DIED", 26, Color(0.95, 0.35, 0.3), "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_title)
	_line = UIKit.label("", 17, UIKit.TEXT, "medium", HORIZONTAL_ALIGNMENT_CENTER)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size = Vector2(480, 0)
	vb.add_child(_line)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	_release = _button(row, "ReleaseButton", "RELEASE SPIRIT", func() -> void: GhostRun.release(get_tree()))
	_accept = _button(row, "AcceptButton", "ACCEPT", func() -> void: GhostRun.accept_offer(get_tree()))
	_res = _button(row, "ResurrectButton", "RESURRECT", func() -> void: GhostRun.res_at_body(get_tree()))
	hide_all()


func _button(parent: Control, n: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.custom_minimum_size = Vector2(170, 40)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func hide_all() -> void:
	_mode = ""
	_panel.visible = false


func show_dead() -> void:
	_mode = "dead"
	_panel.visible = true
	_title.text = "YOU HAVE DIED"
	_title.add_theme_color_override(&"font_color", Color(0.95, 0.35, 0.3))
	_line.text = "Release your spirit to return as a ghost at the nearest med-station, then run back to your body. No gear is lost."
	_release.visible = true
	_accept.visible = false
	_res.visible = false


func show_ghost() -> void:
	_mode = "ghost"
	_panel.visible = true
	_title.text = "SPIRIT"
	_title.add_theme_color_override(&"font_color", Color(0.6, 0.85, 1.0))
	_release.visible = false
	_accept.visible = false
	_refresh_ghost()


func show_offer(who: Node3D) -> void:
	_panel.visible = true
	_line.text = "%s offers to resurrect you where you fell." % String(who.get("display_name"))
	_accept.visible = true
	_accept.grab_focus()


func mode() -> String:
	return _mode


func line_text() -> String:
	return _line.text


func _refresh_ghost() -> void:
	var d := GhostRun.distance_to_body(get_tree())
	var near := d <= GhostRun.RES_RADIUS
	_res.visible = near
	if GhostRun.pending_offer():
		return
	_line.text = "You're beside your body: resurrect." if near else \
		("Your body lies %d m away (the pillar of light). Or ask the med-station's medic to bring you back here." % int(d) if d < INF else "Find your way back.")


func _process(_delta: float) -> void:
	if _mode == "ghost":
		_refresh_ghost()
