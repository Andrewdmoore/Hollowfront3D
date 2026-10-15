class_name CharacterSheet
extends CanvasLayer
## Character sheet (ported from the 2D character_sheet.gd character tab), toggled with C ("toggle_character"; Esc
## closes):
##   gear     the 2D paper doll: Headgear .. Gloves down the left, Belt .. Augment down the right, Weapon / Offhand /
##            Tool along the bottom (GearSlot: tooltip, right-click unequips, drop bag gear on its slot to equip)
##   centre   class and level; the primary attributes with what they do (Might +% damage, Reflex +% crit, Vitality
##            +5 HP each, Synapse), gear bonuses in green; Health, the class resource, crit chance and the weapon;
##            XP progress and Credits
##   right    the bags (the Inventory's slots: right-click uses a consumable or equips gear, drag gear onto a slot)
##            and quest items
## Equipping or unequipping updates the attributes and everything derived from them (PlayerStats.recompute()).

const BAG_COLUMNS := 5
const SLOT := 60.0
const GEAR := 64.0

var panel: Control
var _title: Label
var _attrs: VBoxContainer
var _derived: VBoxContainer
var _xp: Label
var _xp_bar: ProgressBar
var _credits: Label
var _bags: GridContainer
var _gear: Array[GearSlot] = []


func _ready() -> void:
	layer = 6
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -560
	panel.offset_right = 560
	panel.offset_top = -330
	panel.offset_bottom = 330
	panel.visible = false
	add_child(panel)
	UIKit.decorate(panel, UIKit.AMBER)

	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 22)
	panel.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	m.add_child(vb)
	var header := HBoxContainer.new()
	vb.add_child(header)
	_title = UIKit.label("CHARACTER", 26, UIKit.AMBER, "head_bold")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	header.add_child(UIKit.label("[C]", 16, UIKit.TEXT_DIM, "mono"))
	vb.add_child(HSeparator.new())

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	vb.add_child(cols)

	# ---- paper doll: left gear column | attributes + weapons row | right gear column
	var doll := VBoxContainer.new()
	doll.add_theme_constant_override("separation", 10)
	cols.add_child(doll)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	doll.add_child(top)
	top.add_child(_gear_column(Equipment.LEFT))
	var centre := VBoxContainer.new()
	centre.custom_minimum_size.x = 380
	centre.add_theme_constant_override("separation", 4)
	top.add_child(centre)
	centre.add_child(UIKit.label("ATTRIBUTES", 17, UIKit.CYAN, "head"))
	_attrs = VBoxContainer.new()
	_attrs.add_theme_constant_override("separation", 1)
	centre.add_child(_attrs)
	centre.add_child(HSeparator.new())
	_derived = VBoxContainer.new()
	_derived.add_theme_constant_override("separation", 1)
	centre.add_child(_derived)
	top.add_child(_gear_column(Equipment.RIGHT))
	var weapons := HBoxContainer.new()
	weapons.alignment = BoxContainer.ALIGNMENT_CENTER
	weapons.add_theme_constant_override("separation", 12)
	doll.add_child(weapons)
	for t in Equipment.BOTTOM:
		weapons.add_child(_gear_slot(t))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	doll.add_child(spacer)
	doll.add_child(UIKit.label("EXPERIENCE", 17, UIKit.CYAN, "head"))
	_xp_bar = UIKit.bar(UIKit.AMBER)
	_xp_bar.custom_minimum_size.y = 16
	doll.add_child(_xp_bar)
	_xp = UIKit.label("", 17, UIKit.TEXT, "mono")
	doll.add_child(_xp)
	var cr := HBoxContainer.new()
	doll.add_child(cr)
	var cl := UIKit.label("CREDITS", 20, UIKit.TEXT_DIM, "bold")
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(cl)
	_credits = UIKit.label("0", 24, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	_credits.name = "Credits"
	cr.add_child(_credits)

	# ---- bags
	cols.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	right.add_child(UIKit.label("BAGS", 17, UIKit.CYAN, "head"))
	_bags = GridContainer.new()
	_bags.name = "Bags"
	_bags.columns = BAG_COLUMNS
	_bags.add_theme_constant_override("h_separation", 6)
	_bags.add_theme_constant_override("v_separation", 6)
	right.add_child(_bags)
	right.add_child(UIKit.label("Right-click: use / equip", 15, UIKit.TEXT_DIM, "medium"))

	var ql := QuestLog.instance()
	ql.stats_changed.connect(_refresh)
	ql.quest_state_changed.connect(func(_id: String) -> void: _refresh())
	ql.inventory_changed.connect(_refresh)
	ql.equipment_changed.connect(_refresh, CONNECT_DEFERRED)      # after the player has recomputed its stats


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		panel.visible = true
		_refresh()


func close() -> void:
	panel.visible = false


## The Credits figure as shown.
func credits_text() -> String:
	return _credits.text


## The attribute / derived stat rows as shown ("Might|12|+1" ...), for tests.
func stat_rows() -> PackedStringArray:
	var out := PackedStringArray()
	for box in [_attrs, _derived]:
		for row in box.get_children():
			out.append(String(row.get_meta(&"row", "")))
	return out


func gear_slot(slot_type: String) -> GearSlot:
	for g in _gear:
		if g.slot_type == slot_type:
			return g
	return null


func _input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_character") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


func _refresh() -> void:
	if not panel.visible:
		return
	var ql := QuestLog.instance()
	var lvl := PlayerStats.level_for_xp(ql.xp)
	var prog := PlayerStats.xp_progress(ql.xp)
	_xp_bar.max_value = prog.y
	_xp_bar.value = prog.x
	_xp.text = "Level %d — %d/%d (%.1f%%)" % [lvl, int(prog.x), int(prog.y), 100.0 * prog.x / prog.y]
	_credits.text = str(ql.credits)
	for g in _gear:
		g.refresh()

	for box in [_attrs, _derived]:
		for c in box.get_children():
			c.queue_free()
	var player := get_tree().get_first_node_in_group(&"player")
	var stats: PlayerStats = player.get("stats") if player else null
	if stats:
		_title.text = "%s  ·  LEVEL %d" % [String(stats.class_data.get("display_name", "Operator")).to_upper(), stats.level]
		var effect := {"power": "+%.0f%% damage" % stats.power, "precision": "+%.1f%% crit" % (stats.precision / 5.0),
			"vitality": "+%.0f health" % (stats.vitality * 5.0), "synapse": ("+%.0f %s" % [stats.synapse, stats.resource_name()])
				if stats.resource_data().get("scales_with_synapse", false) else ""}
		for s in PlayerStats.STATS:
			_attrs.add_child(_row(PlayerStats.attribute_name(s), "%d" % roundi(stats.stat(s)), effect[s], float(stats.gear_bonus.get(s, 0.0))))
		var w := ql.gear.get_item("primary_weapon")
		_derived.add_child(_row("Health", "%d" % int(stats.max_health), "", 0.0))
		_derived.add_child(_row(stats.resource_name(), "%d" % int(stats.resource_max), "", 0.0))
		var crit: float = player.abilities.crit_chance() if player.get("abilities") else stats.crit_chance()
		_derived.add_child(_row("Crit chance", "%.1f%%" % (crit * 100.0), "", 0.0))
		var aa_mult := 1.0 + stats.stat(String(stats.class_data.get("auto_attack_scaling", "power"))) / 100.0
		if w and w.weapon_speed > 0.0:
			var r := w.damage_range() * aa_mult
			_derived.add_child(_row("Weapon", "%.0f-%.0f dmg / %.2fs" % [r.x, r.y, w.weapon_speed], "", 0.0))
			_derived.add_child(_row("Weapon DPS", "%.1f" % (w.dps() * aa_mult), "x%.2f %s" % [aa_mult,
				PlayerStats.attribute_name(String(stats.class_data.get("auto_attack_scaling", "power")))], 0.0))
		else:
			_derived.add_child(_row("Weapon", "none", "", 0.0))
		if stats.healing_power > 0.0:
			_derived.add_child(_row("Healing Power", "+%d" % roundi(stats.healing_power), "added to every heal", stats.healing_power))

	for c in _bags.get_children():
		c.queue_free()
	var quest_names := ql.quest_items.keys()
	var total := ceili(float(Inventory.BAG_SIZE + quest_names.size()) / BAG_COLUMNS) * BAG_COLUMNS
	for i in total:
		var s := ItemSlot.new(SLOT)
		if i < Inventory.BAG_SIZE:
			s.set_item(ql.bags.get_item(i), i)
			s.pressed.connect(_on_slot_pressed)
		elif i - Inventory.BAG_SIZE < quest_names.size():
			var item_name := String(quest_names[i - Inventory.BAG_SIZE])
			s.set_quest_item(item_name, int(ql.quest_items[item_name]))
		_bags.add_child(s)


func _gear_column(types: Array) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	for t in types:
		col.add_child(_gear_slot(t))
	return col


func _gear_slot(slot_type: String) -> GearSlot:
	var g := GearSlot.new(slot_type, GEAR)
	g.name = "Gear_" + slot_type
	_gear.append(g)
	return g


## "Might   12 (+1)   +12% damage": name, value (gear bonus in green), what it does.
func _row(stat_name: String, value: String, effect: String, bonus: float) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	var n := UIKit.label(stat_name, 20, UIKit.TEXT, "medium")
	n.custom_minimum_size.x = 120
	h.add_child(n)
	var v := UIKit.label(value, 20, UIKit.AMBER, "mono")
	v.custom_minimum_size.x = 64
	h.add_child(v)
	var b := UIKit.label("(+%d)" % roundi(bonus) if bonus != 0.0 else "", 16, UIKit.HEALTH, "mono")
	b.custom_minimum_size.x = 44
	h.add_child(b)
	var e := UIKit.label(effect, 16, UIKit.TEXT_DIM, "medium")
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.clip_text = true
	h.add_child(e)
	h.set_meta(&"row", "%s|%s|%s" % [stat_name, value, "+%d" % roundi(bonus) if bonus != 0.0 else ""])
	return h


func _on_slot_pressed(s: ItemSlot, button: MouseButton) -> void:
	if button == MOUSE_BUTTON_RIGHT and s.index >= 0:
		ItemSlot.activate(s.index, get_tree().get_first_node_in_group(&"player"))
