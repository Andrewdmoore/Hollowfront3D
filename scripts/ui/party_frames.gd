class_name PartyFrames
extends CanvasLayer
## The AI party's frames (CompanionParty), down the left under the player frame: per companion its name, spec (in the
## spec's colour) and level, a health bar with the numbers, its resource bar (Rage / Focus / Energy, in the resource's
## colour); a fallen one goes grey and says DEAD. Click a frame to target that companion (heal them yourself).

const TOP := 150.0
const LEFT := 20.0
const SIZE := Vector2(320, 70)
const GAP := 8.0

var party: CompanionParty
## Per companion: {panel, name, spec, hp, hp_text, res}.
var rows: Array[Dictionary] = []


func _ready() -> void:
	name = "PartyFrames"
	layer = 4
	add_to_group(&"party_frames")
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)
	for i in party.members.size():
		rows.append(_row(root, party.members[i], i))


func _row(root: Control, c: Companion, i: int) -> Dictionary:
	var p := Control.new()
	p.name = "Frame_" + c.spec.capitalize()
	p.position = Vector2(LEFT, TOP + i * (SIZE.y + GAP))
	p.size = SIZE
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.tooltip_text = "%s -- %s (%s)" % [c.display_name, c.spec_name(), String(PlayerStats.class_table()[c.class_id].get("display_name", c.class_id))]
	p.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and is_instance_valid(c):
			Targeting.instance().select_target(c))
	root.add_child(p)
	var f := UIKit.decorate(p, c.spec_color(), false)
	f.fill = Color(0.05, 0.055, 0.06, 0.8)
	f.scanlines = false
	var nm := UIKit.label(c.display_name, 17, UIKit.TEXT, "bold")
	nm.position = Vector2(10, 4)
	nm.size = Vector2(180, 22)
	p.add_child(nm)
	var sp := UIKit.label("%s  %d" % [c.spec_name(), c.stats.level], 14, c.spec_color(), "medium", HORIZONTAL_ALIGNMENT_RIGHT)
	sp.position = Vector2(150, 6)
	sp.size = Vector2(SIZE.x - 160, 20)
	p.add_child(sp)
	var hp := UIKit.bar(UIKit.HEALTH)
	hp.position = Vector2(10, 28)
	hp.size = Vector2(SIZE.x - 20, 18)
	p.add_child(hp)
	var hp_text := UIKit.label("", 13, UIKit.TEXT, "mono", HORIZONTAL_ALIGNMENT_CENTER)
	hp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp.add_child(hp_text)
	var res := UIKit.bar(c.resource.color)
	res.position = Vector2(10, 50)
	res.size = Vector2(SIZE.x - 20, 10)
	p.add_child(res)
	return {"companion": c, "panel": p, "name": nm, "spec": sp, "hp": hp, "hp_text": hp_text, "res": res}


func _process(_delta: float) -> void:
	for r in rows:
		var c: Companion = r.companion
		if not is_instance_valid(c):
			(r.panel as Control).visible = false
			continue
		var hp := r.hp as ProgressBar
		hp.max_value = c.max_health
		hp.value = c.health
		(r.hp_text as Label).text = "DEAD" if c.is_dead() else "%d / %d" % [roundi(c.health), roundi(c.max_health)]
		var res := r.res as ProgressBar
		res.max_value = c.resource.maximum
		res.value = c.resource.current
		(r.panel as Control).modulate = Color(0.55, 0.55, 0.55) if c.is_dead() else Color.WHITE


## The text a frame shows (tests): "name | spec level | health | resource".
func row_text(i: int) -> String:
	var r: Dictionary = rows[i]
	return "%s | %s | %s | %d/%d" % [(r.name as Label).text, (r.spec as Label).text, (r.hp_text as Label).text,
		roundi((r.res as ProgressBar).value), roundi((r.res as ProgressBar).max_value)]
