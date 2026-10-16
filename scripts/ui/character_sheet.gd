class_name CharacterSheet
extends CanvasLayer
## Character sheet (ported from the 2D character_sheet.gd character tab), toggled with C ("toggle_character"; Esc
## closes):
##   doll     a WoW-style paper doll: the character large in the middle (CharacterPreview: its creator look wearing the
##            equipped gear, weapon in hand; drag to turn it), Headgear .. Gloves down the left, Belt .. Augment down
##            the right, Weapon / Offhand / Tool under it (GearSlot: icon, tooltip, right-click unequips, drop bag gear
##            on its slot to equip)
##   stats    beside it: class and level; the primary attributes with what they do (Might +% damage, Reflex +% crit,
##            Vitality +5 HP each, Synapse), gear bonuses in green; Health, the class resource, crit chance and the
##            weapon; secondary stats; XP progress and Credits
##   right    the bags (the Inventory's slots: right-click uses a consumable or equips gear, drag gear onto a slot)
##            and quest items
## Equipping or unequipping updates the attributes and everything derived from them (PlayerStats.recompute()).

const BAG_COLUMNS := 5
const SLOT := 60.0
const GEAR := 64.0
## the paper doll's character stage and the stats column (px)
const DOLL_W := 330.0
const STATS_W := 440.0

var panel: Control
var _title: Label
var _attrs: VBoxContainer
var _derived: VBoxContainer
var _secondary: VBoxContainer
var _preview: CharacterPreview
## What the preview shows now (rebuilt only when it changes).
var _preview_key := ""
## The bag item being hovered: every row shows what equipping it would change (green better, red worse).
var _compare: Item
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
	panel.offset_left = -710
	panel.offset_right = 710
	panel.offset_top = -380
	panel.offset_bottom = 380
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

	# ---- paper doll (WoW-style): gear down both sides of the character, the weapons under it
	var doll := VBoxContainer.new()
	doll.add_theme_constant_override("separation", 10)
	cols.add_child(doll)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	doll.add_child(top)
	top.add_child(_gear_column(Equipment.LEFT))
	var stage := Panel.new()
	stage.name = "Stage"
	stage.custom_minimum_size = Vector2(DOLL_W, 0)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := UIKit.box(Color(0.025, 0.03, 0.035, 0.9), UIKit.METAL_DARK, 1, 8.0, 0.0)
	stage.add_theme_stylebox_override("panel", sb)
	top.add_child(stage)
	# the character itself (its look, equipped gear and weapon): drag to turn it
	_preview = CharacterPreview.new()
	_preview.name = "Preview"
	_preview.turn_speed = 0.0
	_preview.draggable = true
	_preview.set_camera_distance(3.95)
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(_preview)
	var hint := UIKit.label("drag to turn", 14, UIKit.TEXT_DIM, "medium", HORIZONTAL_ALIGNMENT_CENTER)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	hint.offset_top = -26
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(hint)
	top.add_child(_gear_column(Equipment.RIGHT))
	var weapons := HBoxContainer.new()
	weapons.alignment = BoxContainer.ALIGNMENT_CENTER
	weapons.add_theme_constant_override("separation", 12)
	doll.add_child(weapons)
	for t in Equipment.BOTTOM:
		weapons.add_child(_gear_slot(t))

	# ---- stats beside the doll: attributes, derived, secondary; experience and Credits below them
	cols.add_child(VSeparator.new())
	var centre := VBoxContainer.new()
	centre.name = "Stats"
	centre.custom_minimum_size.x = STATS_W
	centre.add_theme_constant_override("separation", 4)
	cols.add_child(centre)
	centre.add_child(UIKit.label("ATTRIBUTES", 17, UIKit.CYAN, "head"))
	_attrs = VBoxContainer.new()
	_attrs.add_theme_constant_override("separation", 1)
	centre.add_child(_attrs)
	centre.add_child(HSeparator.new())
	_derived = VBoxContainer.new()
	_derived.add_theme_constant_override("separation", 1)
	centre.add_child(_derived)
	centre.add_child(HSeparator.new())
	centre.add_child(UIKit.label("SECONDARY", 17, UIKit.CYAN, "head"))
	_secondary = VBoxContainer.new()
	_secondary.name = "Secondary"
	_secondary.add_theme_constant_override("separation", 1)
	centre.add_child(_secondary)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	centre.add_child(spacer)
	centre.add_child(UIKit.label("EXPERIENCE", 17, UIKit.CYAN, "head"))
	_xp_bar = UIKit.bar(UIKit.AMBER)
	_xp_bar.custom_minimum_size.y = 16
	centre.add_child(_xp_bar)
	_xp = UIKit.label("", 17, UIKit.TEXT, "mono")
	centre.add_child(_xp)
	var cr := HBoxContainer.new()
	centre.add_child(cr)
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


## The preview: the player's creator look with its equipped gear and weapon, or its roster model.
func _refresh_preview() -> void:
	var player := get_tree().get_first_node_in_group(&"player")
	if player == null:
		return
	var ql := QuestLog.instance()
	var gear_ids := ql.gear.slots.values().map(func(it: Variant) -> String: return "%s:%d" % [it.gear_id, it.rarity] if it else "-")
	var app: CharacterAppearance = player.get("appearance")
	var key := "%s|%s" % [JSON.stringify(app.to_dict()) if app else str(player.get("character_section")), ",".join(gear_ids)]
	if key == _preview_key:
		return
	_preview_key = key
	var m: Node3D
	if app:
		m = CharacterBuilder.build(app)
		CharacterGear.apply(m, ql.gear)
	else:
		m = CharacterCatalog.instantiate_for(String(player.get("character_section")))
	var w := ql.gear.get_item("primary_weapon")
	if m and w and GearCatalog.has_model(w.gear_id):
		GearCatalog.attach(m, w.gear_id, GearCatalog.tier_for_rarity(w.rarity))
	_preview.show_model(m)


## The paper doll's turntable (tests).
func preview() -> CharacterPreview:
	return _preview


## The model the preview shows (tests).
func preview_model() -> Node3D:
	return _preview.model


## Shows on every stat row what equipping `item` (a bag item) would change; null clears it.
func compare_with(item: Item) -> void:
	_compare = item if item and item.is_gear() else null
	if panel.visible:
		_fill_stat_rows()
	_refresh_preview()


## The rows' changes for the item being compared: stat name -> difference ({} when not comparing), for tests.
func compare_deltas() -> Dictionary:
	var out := {}
	for box in [_attrs, _derived, _secondary]:
		for row in box.get_children():
			if row.has_meta(&"delta") and not row.is_queued_for_deletion():
				out[String(row.get_meta(&"row")).get_slice("|", 0)] = float(row.get_meta(&"delta"))
	return out


## The attribute / derived / secondary stat rows as shown ("Might|12|+1", "Haste|4.0%|" ...), for tests.
func stat_rows() -> PackedStringArray:
	var out := PackedStringArray()
	for box in [_attrs, _derived, _secondary]:
		for row in box.get_children():
			if not row.is_queued_for_deletion():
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

	_fill_stat_rows()
	_refresh_preview()

	for c in _bags.get_children():
		c.queue_free()
	var quest_names := ql.quest_items.keys()
	var total := ceili(float(Inventory.BAG_SIZE + quest_names.size()) / BAG_COLUMNS) * BAG_COLUMNS
	for i in total:
		var s := ItemSlot.new(SLOT)
		if i < Inventory.BAG_SIZE:
			s.set_item(ql.bags.get_item(i), i)
			s.pressed.connect(_on_slot_pressed)
			s.mouse_entered.connect(func() -> void: compare_with(s.item))
			s.mouse_exited.connect(func() -> void: compare_with(null))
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


## The attribute, derived and secondary rows for the player's stats now, each with the change equipping `_compare` would
## make (stats recomputed with it in its slot).
func _fill_stat_rows() -> void:
	for box in [_attrs, _derived, _secondary]:
		for c in box.get_children():
			c.queue_free()
	var player := get_tree().get_first_node_in_group(&"player")
	var stats: PlayerStats = player.get("stats") if player else null
	if stats == null:
		return
	var ql := QuestLog.instance()
	_title.text = "%s  ·  LEVEL %d" % [String(stats.class_data.get("display_name", "Operator")).to_upper(), stats.level]
	var buff_crit: float = (player.abilities.crit_chance() - stats.crit_chance()) if player.get("abilities") else 0.0
	var now := _values(stats, ql.gear, buff_crit)
	var alt: Array = []
	if _compare:
		var g := Equipment.new()
		g.slots = ql.gear.slots.duplicate()
		g.slots[_compare.slot_type] = _compare
		var alt_stats := PlayerStats.new(stats.class_id)
		alt_stats.recompute(ql.xp, g)
		alt = _values(alt_stats, g, buff_crit)
	for i in now.size():
		var v: Dictionary = now[i]
		var row := _row(v.name, v.text, v.effect, v.bonus)
		if not alt.is_empty() and i < alt.size():
			var d: float = float(alt[i].num) - float(v.num)
			row.set_meta(&"delta", d)
			if absf(d) > 0.0001:
				var dl := UIKit.label(("%+.1f%%" if v.pct else "%+.0f") % d if not v.get("fine", false) else "%+.1f" % d, 16,
					UIKit.HEALTH if (d > 0.0) == (not v.get("lower_better", false)) else UIKit.HEALTH_ENEMY, "mono")
				dl.name = "Delta"
				row.add_child(dl)
				row.move_child(dl, 3)
		({"attrs": _attrs, "derived": _derived, "secondary": _secondary}[v.box] as VBoxContainer).add_child(row)


## The sheet's rows for `stats` with `gear` equipped: [{box, name, text, effect, bonus, num, pct}].
func _values(stats: PlayerStats, gear: Equipment, buff_crit: float) -> Array:
	var out: Array = []
	var effect := {"power": "+%.0f%% damage" % stats.power, "precision": "+%.1f%% crit" % (stats.precision / 5.0),
		"vitality": "+%.0f health" % (stats.vitality * 5.0), "synapse": ("+%.0f %s" % [stats.synapse, stats.resource_name()])
			if stats.resource_data().get("scales_with_synapse", false) else ""}
	for st in PlayerStats.STATS:
		out.append({"box": "attrs", "name": PlayerStats.attribute_name(st), "text": "%d" % roundi(stats.stat(st)), "effect": effect[st],
			"bonus": float(stats.gear_bonus.get(st, 0.0)), "num": stats.stat(st), "pct": false})
	out.append({"box": "derived", "name": "Health", "text": "%d" % int(stats.max_health), "effect": "", "bonus": 0.0, "num": stats.max_health, "pct": false})
	out.append({"box": "derived", "name": stats.resource_name(), "text": "%d" % int(stats.resource_max), "effect": "", "bonus": 0.0, "num": stats.resource_max, "pct": false})
	var w := gear.get_item("primary_weapon")
	var scaling := String(stats.class_data.get("auto_attack_scaling", "power"))
	var aa_mult := 1.0 + stats.stat(scaling) / 100.0
	if w and w.weapon_speed > 0.0:
		var r := w.damage_range() * aa_mult
		var speed := w.weapon_speed / stats.haste_mult()
		out.append({"box": "derived", "name": "Weapon", "text": "%.0f-%.0f dmg / %.2fs" % [r.x, r.y, speed], "effect": "", "bonus": 0.0,
			"num": (r.x + r.y) * 0.5, "pct": false})
		out.append({"box": "derived", "name": "Weapon DPS", "text": "%.1f" % ((r.x + r.y) * 0.5 / speed), "effect": "x%.2f %s" % [aa_mult,
			PlayerStats.attribute_name(scaling)], "bonus": 0.0, "num": (r.x + r.y) * 0.5 / speed, "pct": false, "fine": true})
	else:
		out.append({"box": "derived", "name": "Weapon", "text": "none", "effect": "", "bonus": 0.0, "num": 0.0, "pct": false})
	var crit := (stats.crit_chance() + buff_crit) * 100.0
	var rows := [
		["Potency", "+%d" % roundi(stats.potency), "added to tech / spell damage", stats.potency, stats.potency, false],
		["Healing Power", "+%d" % roundi(stats.healing_power), "added to heals and shields", stats.healing_power, stats.healing_power, false],
		["Haste", "%.1f%%" % stats.haste_pct(), "rating %d: faster casts, attacks, ticks, GCD" % roundi(stats.haste_rating), 0.0, stats.haste_pct(), true],
		["Critical Strike", "%.1f%%" % crit, "rating %d + Reflex: damage and heals" % roundi(stats.crit_rating), 0.0, crit, true],
		["Recovery", "%.1f%%" % stats.recovery_pct(), "rating %d: faster %s regeneration" % [roundi(stats.recovery_rating), stats.resource_name()], 0.0, stats.recovery_pct(), true],
		["Armor", "%d" % roundi(stats.armor), "-%.1f%% physical damage taken" % (stats.armor_reduction() * 100.0), 0.0, stats.armor_reduction() * 100.0, true],
	]
	for rw in rows:
		out.append({"box": "secondary", "name": rw[0], "text": rw[1], "effect": rw[2], "bonus": rw[3], "num": rw[4], "pct": rw[5]})
	return out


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
