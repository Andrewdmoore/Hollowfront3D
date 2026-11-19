class_name ProfessionTrainerWindow
extends CanvasLayer
## A profession trainer's window (Tamsin: Cooking; Grit Malloy: Salvaging; Sage Okafor: Botany and Chemistry;
## Tess Varga: Field Engineering), opened by the Professions button of their dialogue (DialogueBox). In the shared
## window frame, left of the screen, one section per profession they teach:
##   its name, what it is, your skill / cap, and the next rank (Apprentice: learn it; Journeyman: up to 150) with its
##   price, or why not (two major professions already, skill or level too low, Credits); Unlearn for one you know
##   the recipes they sell (Professions.trainer_recipes): name, skill needed (in its difficulty colour), price, Learn
## Closes with Esc, the X, or walking away (ends the conversation). Group "profession_trainer".

var panel: Control
var npc: Node
var _window: UIWindow
var _greeting: Label
var _rows: VBoxContainer
var _credits: Label
var _status: Label


func _ready() -> void:
	layer = 7
	add_to_group(&"profession_trainer")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = Vector2(60, 150)
	panel.size = Vector2(700, 780)
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "profession_trainer", "TRAINER", "", UIKit.AMBER, close)
	_window = UIWindow.of(panel)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 8)
	content.add_child(vb)
	_greeting = UIKit.label("", 16, UIKit.TEXT_DIM, "medium")
	_greeting.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_greeting)
	vb.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	scroll.add_child(_rows)
	_status = UIKit.label("", 15, UIKit.HEALTH_ENEMY, "medium")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_status)
	vb.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	vb.add_child(foot)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	foot.add_child(UIKit.label("CREDITS  ", 18, UIKit.TEXT_DIM, "bold"))
	_credits = UIKit.label("0", 22, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	_credits.name = "Credits"
	foot.add_child(_credits)
	Interaction.instance().force_close.connect(func() -> void:
		if panel.visible:
			_hide())
	QuestLog.instance().stats_changed.connect(func() -> void:
		if panel.visible:
			_rebuild())


func is_open() -> bool:
	return panel.visible


## Opens `who`'s training (a profession trainer: Professions.taught_by()). False if they teach none.
func open(who: Node, greeting := "") -> bool:
	if Professions.taught_by(String(who.npc_id)).is_empty():
		return false
	npc = who
	Professions.teaching_master = Professions.ids().any(func(p: String) -> bool: return Professions.master_of(p) == String(who.npc_id))
	_window.set_title(String(who.display_name).to_upper())
	_greeting.text = greeting
	_greeting.visible = greeting != ""
	_status.text = ""
	panel.visible = true
	_rebuild()
	return true


func close() -> void:
	if not panel.visible:
		return
	_hide()
	Interaction.instance().close()


func _hide() -> void:
	panel.visible = false
	npc = null


func _player() -> Node:
	return get_tree().get_first_node_in_group(&"player")


func _level() -> int:
	var p := _player()
	return int(p.stats.level) if p and p.get("stats") else 1


## Learns profession `id`'s next rank (pays for it). Returns "" or why not.
func learn(id: String) -> String:
	var ql := QuestLog.instance()
	var err := Professions.learn_problem(id, _level(), ql.credits)
	if err == "":
		ql.credits -= int(Professions.ranks()[Professions.rank(id)].cost)
		Professions.learn(id)
		ql.stats_changed.emit()
	return _report(err)


func unlearn(id: String) -> String:
	if not Professions.knows(id):
		return _report("You don't know %s." % Professions.display_name(id))
	Professions.unlearn(id)
	QuestLog.instance().stats_changed.emit()
	return _report("")


## Buys recipe `id`. Returns "" or why not.
func buy_recipe(id: String) -> String:
	var ql := QuestLog.instance()
	var err := Professions.recipe_problem(id, ql.credits)
	if err == "":
		ql.credits -= int(Professions.recipe(id).get("cost", 0))
		Professions.learn_recipe(id)
		ql.stats_changed.emit()
	return _report(err)


func _report(err: String) -> String:
	_status.text = err
	if err != "":
		QuestLog.instance().notify.emit(err, "system")
	if panel.visible:
		_rebuild()
	return err


## The rows (tests): {kind: "rank" / "recipe", id, problem}.
func rows() -> Array:
	var out := []
	for r in _rows.get_children():
		if r.has_meta(&"id"):
			out.append({"kind": r.get_meta(&"kind"), "id": r.get_meta(&"id"), "problem": r.get_meta(&"problem")})
	return out


func _rebuild() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	if npc == null or not is_instance_valid(npc):
		return
	var ql := QuestLog.instance()
	_credits.text = str(ql.credits)
	for id: String in Professions.taught_by(String(npc.npc_id)):
		var known := Professions.knows(id)
		var head := UIKit.label("%s  ·  %s" % [Professions.display_name(id).to_upper(), "MAJOR" if Professions.is_major(id) else "SECONDARY"],
			19, UIKit.AMBER, "head_bold")
		_rows.add_child(head)
		var blurb := UIKit.label(String(Professions.info(id).get("blurb", "")), 15, UIKit.TEXT_DIM, "medium")
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rows.add_child(blurb)
		if known:
			_rows.add_child(UIKit.label("Skill %d / %d  (%s)" % [Professions.skill(id), Professions.cap(id), String(Professions.ranks()[Professions.rank(id) - 1].name)],
				17, UIKit.CYAN, "bold"))
		var r := Professions.rank(id)
		if r < Professions.ranks().size():
			var next: Dictionary = Professions.ranks()[r]
			var problem := Professions.learn_problem(id, _level(), ql.credits)
			_rows.add_child(_row("rank", id, "%s %s" % [String(next.name), Professions.display_name(id)],
				"Skill up to %d%s" % [int(next.cap), "" if int(next.min_skill) == 0 else "  ·  needs %d" % int(next.min_skill)],
				int(next.cost), problem, "LEARN" if not known else "TRAIN", Color(1, 0.9, 0.6)))
		if known:
			var ub := Button.new()
			ub.name = "Unlearn_" + id
			ub.text = "UNLEARN %s" % Professions.display_name(id).to_upper()
			ub.focus_mode = Control.FOCUS_NONE
			ub.size_flags_horizontal = Control.SIZE_SHRINK_END
			ub.pressed.connect(func() -> void: unlearn(id))
			_rows.add_child(ub)
		var recipes := Professions.trainer_recipes(id)
		if not recipes.is_empty():
			_rows.add_child(UIKit.label("RECIPES", 15, UIKit.TEXT_DIM, "head_bold"))
		for rid: String in recipes:
			var rec := Professions.recipe(rid)
			var problem := Professions.recipe_problem(rid, ql.credits)
			var col := Professions.color_value(Professions.color(Professions.skill(id), int(rec.skill))) if known else UIKit.TEXT_DIM
			_rows.add_child(_row("recipe", rid, Professions.recipe_name(rid), "%s %d  ·  %s" % [Professions.display_name(id), int(rec.skill), _materials_text(rid)],
				int(rec.get("cost", 0)), problem, "LEARNED" if problem == "Already known." else "LEARN", col))
		_rows.add_child(HSeparator.new())


static func _materials_text(rid: String) -> String:
	var parts := []
	var m: Dictionary = Professions.recipe(rid).get("materials", {})
	for k: String in m:
		parts.append("%d %s" % [int(m[k]), Professions.material_name(k)])
	return ", ".join(parts)


func _row(kind: String, id: String, title: String, sub: String, cost: int, problem: String, verb: String, col: Color) -> Control:
	var row := PanelContainer.new()
	row.name = "%s_%s" % [kind.capitalize(), id]
	row.set_meta(&"kind", kind)
	row.set_meta(&"id", id)
	row.set_meta(&"problem", problem)
	var done := problem == "Already known."
	row.add_theme_stylebox_override("panel", UIKit.box(Color(0.05, 0.055, 0.06, 0.95), UIKit.CYAN_DIM if problem == "" else UIKit.METAL_DARK, 1, 5.0, 6.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	v.add_child(UIKit.label(title, 17, col if problem == "" or done else UIKit.TEXT_DIM, "bold"))
	var s := UIKit.label(sub + ("" if problem == "" or done else "  ·  " + problem), 13, UIKit.TEXT_DIM if problem == "" or done else UIKit.HEALTH_ENEMY.lightened(0.25), "medium")
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(s)
	var price := UIKit.label("" if done else "%d cr" % cost, 17, UIKit.AMBER if QuestLog.instance().credits >= cost else UIKit.HEALTH_ENEMY, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	price.custom_minimum_size.x = 80
	price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(price)
	var b := Button.new()
	b.name = "Learn"
	b.text = verb
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(104, 40)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = problem != ""
	b.pressed.connect(func() -> void:
		if kind == "rank":
			learn(id)
		else:
			buy_recipe(id))
	h.add_child(b)
	return row
