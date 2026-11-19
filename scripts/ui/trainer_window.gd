class_name TrainerWindow
extends CanvasLayer
## A class trainer's window (Kael: Soldier, Cyrus: Operator, Iri: Corpsman), opened by the Train button of their
## dialogue (DialogueBox). Left of the screen, in the shared window frame (UIWindow, the trainer's name in the header):
##   the class's own abilities and their ranks (data/classes.json abilities past level 1, and every rank past the
##   first, Classic-style: each rank bought on its own, higher ranks stronger and dearer; learning one replaces the rank
##   before it on the bar), the ones still to learn ("Show learned" lists the rest too)
##   one section per spec of the trainer's class (data/talents.json trees): its trainer abilities (data/classes.json
##   spec_abilities with source "trainer")
##   each row: icon, name (and rank), the level it's taught at and its price in Credits, and Learn, or why not (learned
##   already, level too low, no talent point in that spec's tree yet, not enough Credits); hover for the tooltip
##   Reset Talents: every talent point back for Talents.respec_cost(level) Credits (the talent window's Respec does
##   the same while this window is open)
## Only the trainer's own class can train with them. Closes with Esc, the X, or walking away; closing ends the
## conversation. Group "trainer_window".

const ROW_H := 60.0
## Ashfall's trainers teach the ranks up to this level; the master trainers of Outpost-42 (Talents.is_master) all of them.
const ASHFALL_CAP := 20
## The open trainer's cap (0: none -- a master, or no window: tests training directly).
static var rank_cap := 0

var panel: Control
var npc: Node
var class_id := ""
var _window: UIWindow
var _greeting: Label
var _rows: VBoxContainer
var _credits: Label
var _status: Label
var _respec: Button
var _show_learned: CheckBox


func _ready() -> void:
	layer = 7
	add_to_group(&"trainer_window")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = Vector2(60, 150)
	panel.size = Vector2(720, 780)
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "trainer", "TRAINER", "", UIKit.AMBER, close)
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
	foot.add_theme_constant_override("separation", 8)
	vb.add_child(foot)
	_show_learned = CheckBox.new()
	_show_learned.name = "ShowLearned"
	_show_learned.text = "Show learned"
	_show_learned.focus_mode = Control.FOCUS_NONE
	_show_learned.toggled.connect(func(_on: bool) -> void: _rebuild())
	foot.add_child(_show_learned)
	_respec = Button.new()
	_respec.name = "Respec"
	_respec.focus_mode = Control.FOCUS_NONE
	_respec.pressed.connect(respec)
	foot.add_child(_respec)
	var talents := Button.new()
	talents.name = "OpenTalents"
	talents.text = "TALENTS (N)"
	talents.focus_mode = Control.FOCUS_NONE
	talents.pressed.connect(func() -> void:
		var w := get_tree().get_first_node_in_group(&"talents_window")
		if w and not w.is_open():
			w.toggle())
	foot.add_child(talents)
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
	var ql := QuestLog.instance()
	ql.stats_changed.connect(_on_changed)
	ql.talents_changed.connect(_on_changed)


func is_open() -> bool:
	return panel.visible


## Opens `who`'s training (a trainer NPC: Talents.trainer_class()). False if they don't train anyone.
func open(who: Node, greeting := "") -> bool:
	var cls := Talents.trainer_class(String(who.npc_id))
	if cls == "":
		return false
	npc = who
	class_id = cls
	rank_cap = 0 if Talents.is_master(String(who.npc_id)) else ASHFALL_CAP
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


## The player this window serves (null outside a level).
func _player() -> Node:
	return get_tree().get_first_node_in_group(&"player")


## Is the window open on a trainer of `cls` (the talent window's Respec button)?
func training(cls: String) -> bool:
	return panel.visible and class_id == cls


## Why the player can't learn `a` here now ("" if they can).
static func train_problem(a: Ability, player_class: String, level: int, credits: int) -> String:
	if (a.spec_id != "" and a.source != "trainer") or (a.spec_id == "" and a.is_free()):
		return "Not taught by a trainer"
	var ql := QuestLog.instance()
	if ql.has_trained(player_class, a.train_key()):
		return "Already learned"
	if rank_cap > 0 and a.unlock_level > rank_cap:
		return "Taught by the master trainers of Outpost-42"
	if level < a.unlock_level:
		return "Requires level %d" % a.unlock_level
	if a.spec_id != "" and not ql.talents_for(player_class).invested(a.spec_id):
		return "Requires a talent point in %s" % String(Talents.tree(a.spec_id).get("display_name", a.spec_id))
	if credits < a.train_cost:
		return "Not enough Credits"
	return ""


## Learns `ability_name` (a class ability or rank -- its train key, "Crush (Rank 2)" -- or a spec trainer ability of
## the player's class). Returns "" or the reason it couldn't.
func learn(ability_name: String) -> String:
	var p := _player()
	if p == null:
		return "No player"
	if String(p.stats.class_id) != class_id:
		return _report("I only train %ss." % _class_name(class_id))
	for a: Ability in p.stats.class_abilities() + p.stats.spec_abilities():
		if a.train_key() == ability_name:
			var err := train_problem(a, class_id, p.stats.level, QuestLog.instance().credits)
			if err == "" and not QuestLog.instance().train(class_id, a.train_key(), a.train_cost):
				err = "Can't learn that now"
			if err == "":
				if a.rank > 1:
					QuestLog.instance().notify.emit("%s (Rank %d) takes the place of the rank before it on your bar." % [a.ability_name, a.rank], "system")
				else:
					QuestLog.instance().notify.emit("Drag %s from your spellbook (P) onto your bar." % a.ability_name, "system")
			_rebuild()
			return _report(err)
	return _report("Unknown ability")


## Resets the player's talents for the respec price.
func respec() -> String:
	var p := _player()
	if p == null:
		return "No player"
	if String(p.stats.class_id) != class_id:
		return _report("I only train %ss." % _class_name(class_id))
	var t := QuestLog.instance().talents_for(class_id)
	if t.spent() == 0:
		return _report("You have no talent points spent.")
	if not QuestLog.instance().respec(class_id, p.stats.level):
		return _report("Not enough Credits (%d needed)." % Talents.respec_cost(p.stats.level))
	_rebuild()
	return _report("")


func _report(err: String) -> String:
	_status.text = err
	if err != "":
		QuestLog.instance().notify.emit(err, "system")
	return err


func _on_changed() -> void:
	if panel.visible:
		_rebuild()


static func _class_name(cls: String) -> String:
	return String(PlayerStats.class_table().get(cls, {}).get("display_name", cls.capitalize()))


## The rows (tests): one per trainer ability or rank shown, {ability (its train key), problem}.
func rows() -> Array:
	var out := []
	for r in _rows.get_children():
		if r.has_meta(&"ability"):
			out.append({"ability": r.get_meta(&"ability"), "problem": r.get_meta(&"problem")})
	return out


func _rebuild() -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var p := _player()
	if p == null:
		return
	var ql := QuestLog.instance()
	_credits.text = str(ql.credits)
	var level: int = p.stats.level
	var mine := String(p.stats.class_id) == class_id
	var cost := Talents.respec_cost(level)
	_respec.text = "RESET TALENTS  (%d cr)" % cost
	_respec.disabled = not mine or ql.talents_for(class_id).spent() == 0 or ql.credits < cost
	if not mine:
		var l := UIKit.label("%s trains %ss only. Find your own class's trainer." % [String(npc.display_name) if npc else "This trainer", _class_name(class_id)],
				17, UIKit.TEXT_DIM, "medium")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rows.add_child(l)
	var stats := PlayerStats.new(class_id)
	var cc: Color = Color(stats.class_data.get("color", [1, 1, 1])[0], stats.class_data.get("color", [1, 1, 1])[1], stats.class_data.get("color", [1, 1, 1])[2])
	_rows.add_child(UIKit.label("%s  ·  CLASS ABILITIES" % _class_name(class_id).to_upper(), 18, cc, "head_bold"))
	var kit: Array = stats.class_abilities().filter(func(a: Ability) -> bool: return not a.is_free())
	kit.sort_custom(func(x: Ability, y: Ability) -> bool: return x.unlock_level < y.unlock_level or (x.unlock_level == y.unlock_level and x.ability_name < y.ability_name))
	var shown := 0
	for a: Ability in kit:
		var problem := train_problem(a, class_id, level, ql.credits) if mine else "Wrong class"
		if problem == "Already learned" and not _show_learned.button_pressed:
			continue
		_rows.add_child(_row(a, problem))
		shown += 1
	if shown == 0:
		_rows.add_child(UIKit.label("You know everything I can teach you for now.", 14, UIKit.TEXT_DIM, "medium"))
	var by_spec := {}
	for a: Ability in stats.spec_abilities():
		if a.source == "trainer":
			if not by_spec.has(a.spec_id):
				by_spec[a.spec_id] = []
			by_spec[a.spec_id].append(a)
	for spec in Talents.trees_for(class_id):
		var tr := Talents.tree(spec)
		var c: Array = tr.get("color", [1, 1, 1])
		var col := Color(c[0], c[1], c[2])
		var head := UIKit.label("%s  ·  %s" % [String(tr.get("display_name", spec)).to_upper(), String(tr.get("role", ""))], 18, col, "head_bold")
		_rows.add_child(head)
		if mine and not ql.talents_for(class_id).invested(spec):
			_rows.add_child(UIKit.label("Spend a talent point in %s (N) to train these." % String(tr.get("display_name", spec)), 14, UIKit.TEXT_DIM, "medium"))
		var list: Array = by_spec.get(spec, [])
		list.sort_custom(func(x: Ability, y: Ability) -> bool: return x.unlock_level < y.unlock_level)
		for a: Ability in list:
			var problem := train_problem(a, class_id, level, ql.credits) if mine else "Wrong class"
			_rows.add_child(_row(a, problem))
	if not mine:
		_respec.disabled = true


func _row(a: Ability, problem: String) -> Control:
	var row := PanelContainer.new()
	row.name = "Row_" + UIIcons.slug(a.ability_name) + ("_r%d" % a.rank if a.rank > 1 else "")
	row.set_meta(&"ability", a.train_key())
	row.set_meta(&"problem", problem)
	var learned := problem == "Already learned"
	row.add_theme_stylebox_override("panel", UIKit.box(Color(0.05, 0.055, 0.06, 0.95), UIKit.CYAN_DIM if problem == "" else UIKit.METAL_DARK, 1, 5.0, 6.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var icon := ActionSlot.new()
	icon.custom_minimum_size = Vector2(ROW_H - 10, ROW_H - 10)
	icon.key_text = ""
	icon.mouse_filter = Control.MOUSE_FILTER_PASS
	h.add_child(icon)
	icon.ready.connect(icon.set_ability.bind(a))
	if problem != "" and not learned:
		icon.ready.connect(icon.set_state.bind(0.0, "", "locked"))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 8)
	v.add_child(title)
	title.add_child(UIKit.label(a.ability_name, 18, a.icon_color.lightened(0.2) if problem == "" or learned else UIKit.TEXT_DIM, "bold"))
	if a.rank_text() != "":
		title.add_child(UIKit.label(a.rank_text(), 14, UIKit.TEXT_DIM, "medium"))
	var sub := "Level %d" % a.unlock_level
	if learned:
		sub += "  ·  Learned"
	elif problem != "":
		sub += "  ·  " + problem
	v.add_child(UIKit.label(sub, 13, UIKit.HEALTH if learned else (UIKit.TEXT_DIM if problem == "" else UIKit.HEALTH_ENEMY.lightened(0.25)), "medium"))
	var price := UIKit.label("" if learned else "%d cr" % a.train_cost, 17,
			UIKit.AMBER if QuestLog.instance().credits >= a.train_cost else UIKit.HEALTH_ENEMY, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	price.custom_minimum_size.x = 80
	price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(price)
	var b := Button.new()
	b.name = "Learn"
	b.text = "LEARNED" if learned else "LEARN"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(104, ROW_H - 16)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = problem != ""
	b.pressed.connect(func() -> void: learn(a.train_key()))
	h.add_child(b)
	return row
