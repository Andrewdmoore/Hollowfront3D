class_name CraftingWindow
extends CanvasLayer
## The crafting window, K ("toggle_crafting"): a tab per crafting profession you know (Chemistry, Field Engineering,
## Cooking), in the shared window frame (UIWindow).
##   left   your recipes (Professions.known_recipes), each in its difficulty colour against your skill (orange / yellow
##          / green / grey: Professions.color) with how many you can make from your bags now
##   right  the selected recipe: what it makes (its description), the materials (have / need, red when short), the skill
##          it needs, a count (- / +), Craft and Craft All
## Crafting runs a queue: each one is a cast ("Mixing...", AbilitySystem.start_action; moving or a hit interrupts and
## clears the queue), then Professions.craft() -- the materials out of the bags, the product in, a skill-up roll.
## Esc / the X / K close it. Group "crafting_window".

var panel: Control
var tab := ""
var selected := ""
## Crafts still to make after the one casting now.
var queue_left := 0
var _window: UIWindow
var _tabs: HBoxContainer
var _list: VBoxContainer
var _detail: VBoxContainer
var _skill: Label
var _status: Label
var _count := 1
var _count_label: Label
var _cast: Ability
var _crafting := ""


func _ready() -> void:
	layer = 6
	add_to_group(&"crafting_window")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = Vector2(420, 150)
	panel.size = Vector2(900, 700)
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "crafting", "PROFESSIONS", "K", UIKit.CYAN, close)
	_window = UIWindow.of(panel)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 8)
	content.add_child(vb)
	_tabs = HBoxContainer.new()
	_tabs.name = "Tabs"
	_tabs.add_theme_constant_override("separation", 6)
	vb.add_child(_tabs)
	_skill = UIKit.label("", 17, UIKit.CYAN, "bold")
	vb.add_child(_skill)
	vb.add_child(HSeparator.new())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	vb.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 380
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "Recipes"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 3)
	scroll.add_child(_list)
	_detail = VBoxContainer.new()
	_detail.name = "Detail"
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 6)
	body.add_child(_detail)
	_status = UIKit.label("", 15, UIKit.HEALTH_ENEMY, "medium")
	vb.add_child(_status)
	var ql := QuestLog.instance()
	ql.inventory_changed.connect(_on_changed)
	ql.stats_changed.connect(_on_changed)
	ql.bags.changed.connect(_on_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_crafting") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		open()


## The crafting professions you know, in data order.
static func crafting_known() -> Array:
	return Professions.ids().filter(func(p: String) -> bool:
		return Professions.knows(p) and String(Professions.info(p).get("kind", "")) == "crafting")


## Opens on `prof` (or the current / first known crafting profession). False if you know none.
func open(prof := "") -> bool:
	var known := crafting_known()
	if known.is_empty():
		QuestLog.instance().notify.emit("You know no crafting profession yet: find a trainer.", "system")
		return false
	tab = prof if prof in known else (tab if tab in known else String(known[0]))
	panel.visible = true
	_rebuild()
	return true


func close() -> void:
	panel.visible = false


func show_tab(prof: String) -> void:
	tab = prof
	selected = ""
	_rebuild()


func select(rid: String) -> void:
	selected = rid
	_count = 1
	_rebuild()


func _player() -> Node:
	return get_tree().get_first_node_in_group(&"player")


## Crafts `count` of recipe `rid` (the queue: one cast each). Returns "" or why not.
func craft(rid: String, count := 1) -> String:
	var err := Professions.craft_problem(rid)
	var p := _player()
	if err == "" and (p == null or p.get("abilities") == null):
		err = "Nobody to craft."
	if err == "" and p.abilities.is_casting():
		err = "You're busy."
	if err != "":
		_status.text = err
		QuestLog.instance().notify.emit(err, "system")
		return err
	_status.text = ""
	queue_left = maxi(0, mini(count, Professions.craftable_count(rid)) - 1)
	_start(rid)
	return ""


func _start(rid: String) -> void:
	var p := _player()
	_crafting = rid
	var prof := String(Professions.recipe(rid).profession)
	if not p.abilities.cast_finished.is_connected(_on_cast_finished):
		p.abilities.cast_finished.connect(_on_cast_finished)
		p.abilities.cast_interrupted.connect(_on_cast_interrupted)
	_cast = p.abilities.start_action(String(Professions.info(prof).get("verb", "Crafting...")), Professions.cast_time(rid), Color(0.55, 0.85, 1.0))


## Is a craft casting now?
func crafting() -> bool:
	return _crafting != ""


func _on_cast_finished(a: Ability) -> void:
	if a != _cast or _crafting == "":
		return
	var rid := _crafting
	_crafting = ""
	_cast = null
	Professions.craft(rid)
	if queue_left > 0 and Professions.craft_problem(rid) == "":
		queue_left -= 1
		_start(rid)
	else:
		queue_left = 0
	_on_changed()


func _on_cast_interrupted(a: Ability, _reason: String) -> void:
	if a != _cast:
		return
	_crafting = ""
	_cast = null
	queue_left = 0
	_on_changed()


func _on_changed() -> void:
	if panel.visible:
		_rebuild()


## The recipe rows (tests): {id, color, can}.
func rows() -> Array:
	var out := []
	for r in _list.get_children():
		if r.has_meta(&"id"):
			out.append({"id": r.get_meta(&"id"), "color": r.get_meta(&"color"), "can": r.get_meta(&"can")})
	return out


func _rebuild() -> void:
	for c in _tabs.get_children() + _list.get_children() + _detail.get_children():
		c.get_parent().remove_child(c)
		c.queue_free()
	for p: String in crafting_known():
		var b := Button.new()
		b.name = "Tab_" + p
		b.text = Professions.display_name(p).to_upper()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(p == tab)
		b.pressed.connect(func() -> void: show_tab(p))
		_tabs.add_child(b)
	if not Professions.knows(tab):
		return
	_skill.text = "%s  %d / %d" % [Professions.display_name(tab), Professions.skill(tab), Professions.cap(tab)]
	var recipes := Professions.known_recipes(tab)
	if selected == "" or not selected in recipes:
		selected = String(recipes[0]) if not recipes.is_empty() else ""
	for rid: String in recipes:
		var col := Professions.color(Professions.skill(tab), int(Professions.recipe(rid).skill))
		var n := Professions.craftable_count(rid)
		var b := Button.new()
		b.name = "Recipe_" + rid
		b.set_meta(&"id", rid)
		b.set_meta(&"color", col)
		b.set_meta(&"can", n)
		b.text = "%s%s" % [Professions.recipe_name(rid), "  [%d]" % n if n > 0 else ""]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.set_pressed_no_signal(rid == selected)
		b.add_theme_color_override("font_color", Professions.color_value(col))
		b.add_theme_color_override("font_pressed_color", Professions.color_value(col).lightened(0.3))
		b.pressed.connect(func() -> void: select(rid))
		_list.add_child(b)
	if selected == "":
		return
	var rec := Professions.recipe(selected)
	_detail.add_child(UIKit.label(Professions.recipe_name(selected), 22, UIKit.AMBER, "head_bold"))
	var desc := ""
	if rec.has("gear"):
		desc = "A %s piece of the %s line (item level %d): rolled when you make it." % [String(rec.gear.rarity).replace("_", "-").capitalize(),
			String(rec.gear.family).replace("_", " ").capitalize(), int(rec.gear.level)]
	else:
		for k: String in rec.get("makes", {}):
			desc = String(Professions.item_spec(k).get("description", "")) + ("  (makes %d)" % int(rec.makes[k]) if int(rec.makes[k]) > 1 else "")
	var d := UIKit.label(desc, 16, UIKit.TEXT, "medium")
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(d)
	_detail.add_child(UIKit.label("Requires %s %d" % [Professions.display_name(tab), int(rec.skill)], 15, UIKit.TEXT_DIM, "medium"))
	_detail.add_child(HSeparator.new())
	_detail.add_child(UIKit.label("MATERIALS", 15, UIKit.TEXT_DIM, "head_bold"))
	var bags := QuestLog.instance().bags
	for k: String in rec.get("materials", {}):
		var have := bags.count_of(Professions.material_name(k))
		var need := int(rec.materials[k])
		var row := HBoxContainer.new()
		row.name = "Mat_" + UIIcons.slug(Professions.material_name(k))
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(34, 34)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = UIIcons.ui(Professions.material_name(k))
		row.add_child(icon)
		row.add_child(UIKit.label("%s  %d / %d" % [Professions.material_name(k), have, need], 16, UIKit.TEXT if have >= need else UIKit.HEALTH_ENEMY, "medium"))
		_detail.add_child(row)
	_detail.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	_detail.add_child(foot)
	var minus := Button.new()
	minus.text = "-"
	minus.focus_mode = Control.FOCUS_NONE
	minus.pressed.connect(func() -> void:
		_count = maxi(1, _count - 1)
		_count_label.text = str(_count))
	foot.add_child(minus)
	_count_label = UIKit.label(str(_count), 18, UIKit.TEXT, "mono", HORIZONTAL_ALIGNMENT_CENTER)
	_count_label.custom_minimum_size.x = 40
	foot.add_child(_count_label)
	var plus := Button.new()
	plus.text = "+"
	plus.focus_mode = Control.FOCUS_NONE
	plus.pressed.connect(func() -> void:
		_count = mini(99, _count + 1)
		_count_label.text = str(_count))
	foot.add_child(plus)
	var problem := Professions.craft_problem(selected)
	var cb := Button.new()
	cb.name = "Craft"
	cb.text = "CRAFT"
	cb.focus_mode = Control.FOCUS_NONE
	cb.disabled = problem != "" or crafting()
	cb.pressed.connect(func() -> void: craft(selected, _count))
	foot.add_child(cb)
	var ca := Button.new()
	ca.name = "CraftAll"
	ca.text = "CRAFT ALL"
	ca.focus_mode = Control.FOCUS_NONE
	ca.disabled = problem != "" or crafting()
	ca.pressed.connect(func() -> void: craft(selected, 99))
	foot.add_child(ca)
	if crafting():
		_detail.add_child(UIKit.label("Crafting... %d more queued" % queue_left if queue_left > 0 else "Crafting...", 15, UIKit.CYAN, "medium"))
