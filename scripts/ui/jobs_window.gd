class_name JobsWindow
extends CanvasLayer
## The odd-jobs board (CityJobs; any of the city's notice boards): today's jobs, each with its pay and a TAKE button,
## what's in progress, your reputation with the city, and the neighbours' stories you've started.

static var _instance: JobsWindow

var panel: Control
var _list: VBoxContainer
var _rep: Label


static func instance() -> JobsWindow:
	if _instance == null or not is_instance_valid(_instance):
		_instance = JobsWindow.new()
		_instance.name = "JobsWindow"
		(Engine.get_main_loop() as SceneTree).root.add_child(_instance)
	return _instance


func _ready() -> void:
	layer = 8
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.size = Vector2(720, 640)
	panel.position = (Vector2(1920, 1080) - panel.size) * 0.5
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "jobs", "ODD-JOBS BOARD", "", UIKit.AMBER, close)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 10)
	content.add_child(col)
	_rep = UIKit.label("", 18, UIKit.CYAN, "head_bold")
	_rep.name = "Reputation"
	col.add_child(_rep)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "Jobs"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)


func open() -> void:
	panel.visible = true
	var j := CityJobs.instance(get_tree())
	if j and not j.changed.is_connected(refresh):
		j.changed.connect(refresh)
	refresh()


func is_open() -> bool:
	return panel.visible


func close() -> void:
	panel.visible = false


func refresh() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var jobs := CityJobs.instance(get_tree())
	_rep.text = "OUTPOST-42 REPUTATION: %s (%d)   ·   STATION TIME %s" % [CityJobs.rank().to_upper(), CityJobs.rep(), StationClock.label()]
	if jobs == null:
		return
	_list.add_child(UIKit.label("TODAY'S JOBS  (new ones every day)", 18, UIKit.AMBER, "head_bold"))
	for j: Dictionary in jobs.board():
		var row := PanelContainer.new()
		row.name = "Job_" + String(j.id)
		row.add_theme_stylebox_override("panel", UIKit.box(Color(0.045, 0.05, 0.056, 0.92), UIKit.CYAN_DIM, 1, 6.0, 10.0))
		var v := VBoxContainer.new()
		row.add_child(v)
		var step := jobs.step_of(j)
		var status := "DONE" if step == -2 else ("IN PROGRESS: %s" % String(j.steps[step].label).to_upper() if step >= 0 else "")
		v.add_child(UIKit.label("%s   ·   %d Credits, +%d rep%s" % [j.title, int(j.credits), int(j.rep), ("   ·   " + status) if status != "" else ""],
			17, UIKit.HEALTH if step == -2 else UIKit.TEXT, "head_bold"))
		var t := UIKit.label(String(j.get("text", "")), 15, UIKit.TEXT_DIM, "medium")
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(t)
		if step == -1:
			var b := Button.new()
			b.name = "Take"
			b.text = "TAKE THE JOB"
			b.focus_mode = Control.FOCUS_NONE
			var id := String(j.id)
			b.pressed.connect(func() -> void: jobs.take(id))
			v.add_child(b)
		_list.add_child(row)
	_list.add_child(UIKit.label("NEIGHBOURS", 18, UIKit.AMBER, "head_bold"))
	var stories: Dictionary = jobs.stories()
	for id: String in stories:
		var s: Dictionary = stories[id]
		var i := jobs.story_step(id)
		var line := "%s  --  %s" % [s.title, "done" if i == -2 else ("not started: %s has a \"!\" over them" % s.giver if i == -1 else String(s.steps[i].text))]
		var l := UIKit.label(line, 15, UIKit.HEALTH if i == -2 else UIKit.TEXT_DIM, "medium")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(l)


func _unhandled_input(event: InputEvent) -> void:
	if panel.visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
