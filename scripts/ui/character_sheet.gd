class_name CharacterSheet
extends CanvasLayer
## The character window, toggled with C ("toggle_character"; the micro-menu's Character button; Esc closes), in the
## shared window frame (UIWindow). Tabs along the top:
##   Character      the paper doll -- the character large in the middle (CharacterPreview: its creator look wearing
##                  the equipped gear, weapon in hand; drag to turn it), Headgear .. Gloves evenly down the left,
##                  Belt .. Augment evenly down the right, Weapon / Offhand / Tool under it (GearSlot: icon, tooltip,
##                  right-click unequips, drop bag gear on its slot to equip) -- and the stats to the right in
##                  collapsible groups: Attributes (Might +% damage, Reflex +% crit, Vitality +5 HP each, Synapse),
##                  Offense (weapon, DPS, crit, Potency, Haste), Defense (Health, Armor), Secondary (the class
##                  resource, Healing Power, Recovery); each row its name, value (gear bonus in green) and what it
##                  does underneath; experience and Credits at the bottom. Hovering a bag item (BagsPanel) shows on
##                  every row what equipping it would change (green better, red worse).
##   Proficiencies  the class: role, resource, main attribute, its weapon and attack, armour; professions (skill bars
##                  out of each rank's cap: Professions); Angling (fishing at
##                  Pip's pool): its level, XP towards the next with a bar, the fishing log's count and a line of Pip's
##                  Under the Credits: FEATS -- achievement points, earned / total, your title, rested XP and the
##                  newest Feats of Strength (Achievements, Rested).
##   Reputation     your standing with each faction (Reputation): rank and a bar through it; the full panel is U
##   PvP            placeholder
## Equipping or unequipping updates the attributes and everything derived from them (PlayerStats.recompute()).

const GEAR := 64.0
const W := 1260.0
const H := 800.0
## the model's stage between the gear columns, and the stats column (px)
const STAGE_W := 380.0
const STATS_W := 600.0
const TABS := ["Character", "Proficiencies", "Reputation", "PvP"]
## stat group -> its rows (by name; anything else goes to Secondary)
const GROUPS := {"attributes": "ATTRIBUTES", "offense": "OFFENSE", "defense": "DEFENSE", "secondary": "SECONDARY"}
## A line under the Angling level (2D character_sheet FISHING_FLAVORS), by level.
const ANGLING_FLAVORS := ["The pool remembers every line you've cast.", "Pip says you're a natural. That might be a lie.",
	"Something always bites eventually.", "The water hums when nobody's watching."]

var panel: Control
var _window: UIWindow
var _pages := {}
var _tab_buttons := {}
var _boxes := {}
var _preview: CharacterPreview
## What the preview shows now (rebuilt only when it changes).
var _preview_key := ""
## The bag item being hovered: every row shows what equipping it would change (green better, red worse).
var _compare: Item
var _xp: Label
var _xp_bar: ProgressBar
var _credits: Label
var _gear: Array[GearSlot] = []
var _prof: VBoxContainer
## The Feats summary under the Credits (Achievements).
var _feats: Label
var _rep_rows: VBoxContainer


func _ready() -> void:
	layer = 6
	add_to_group(&"character_sheet")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = (Vector2(1920, 1080) - Vector2(W, H)) * 0.5
	panel.size = Vector2(W, H)
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "character", "CHARACTER", "C", UIKit.AMBER, close)
	_window = UIWindow.of(panel)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	content.add_child(vb)
	var tabs := HBoxContainer.new()
	tabs.name = "Tabs"
	tabs.add_theme_constant_override("separation", 6)
	vb.add_child(tabs)
	for t: String in TABS:
		var b := UIKit.tab_button(t.to_upper())
		b.name = "Tab" + t
		b.pressed.connect(show_tab.bind(t))
		tabs.add_child(b)
		_tab_buttons[t] = b
	var pages := Control.new()
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(pages)
	for t: String in TABS:
		var pg := Control.new()
		pg.name = "Page" + t
		pg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pages.add_child(pg)
		_pages[t] = pg
	_build_character(_pages["Character"])
	_build_proficiencies(_pages["Proficiencies"])
	_build_reputation(_pages["Reputation"])
	_build_placeholder(_pages["PvP"], "PLAYER VS PLAYER", [], "No PvP yet. Honour, ranks and duels come with multiplayer.")
	show_tab("Character")

	var ql := QuestLog.instance()
	ql.stats_changed.connect(_refresh)
	ql.quest_state_changed.connect(func(_id: String) -> void: _refresh())
	ql.inventory_changed.connect(_refresh)
	ql.equipment_changed.connect(_refresh, CONNECT_DEFERRED)      # after the player has recomputed its stats


func show_tab(t: String) -> void:
	for k in _pages:
		(_pages[k] as Control).visible = k == t
		(_tab_buttons[k] as Button).set_pressed_no_signal(k == t)
	if t == "Proficiencies":
		_fill_proficiencies()
	elif t == "Reputation":
		_fill_reputation()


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
	compare_with(null)


## The Credits figure as shown.
func credits_text() -> String:
	return _credits.text


# ------------------------------------------------------------------ the Character tab
func _build_character(page: Control) -> void:
	var cols := HBoxContainer.new()
	cols.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cols.add_theme_constant_override("separation", 22)
	page.add_child(cols)
	# the paper doll: gear evenly down both sides of the character, the weapons under it
	var doll := VBoxContainer.new()
	doll.add_theme_constant_override("separation", 12)
	cols.add_child(doll)
	var top := HBoxContainer.new()
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.add_theme_constant_override("separation", 18)
	doll.add_child(top)
	top.add_child(_gear_column(Equipment.LEFT))
	var stage := Panel.new()
	stage.name = "Stage"
	stage.custom_minimum_size = Vector2(STAGE_W, 0)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.add_theme_stylebox_override("panel", UIKit.box(Color(0.025, 0.03, 0.035, 0.9), UIKit.METAL_DARK, 1, 8.0, 0.0))
	top.add_child(stage)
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
	stage.add_child(hint)
	top.add_child(_gear_column(Equipment.RIGHT))
	var weapons := HBoxContainer.new()
	weapons.alignment = BoxContainer.ALIGNMENT_CENTER
	weapons.add_theme_constant_override("separation", 14)
	doll.add_child(weapons)
	for t in Equipment.BOTTOM:
		weapons.add_child(_gear_slot(t))

	# the stats: grouped, collapsible; experience and Credits under them
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = STATS_W
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	var scroll := ScrollContainer.new()
	scroll.name = "Stats"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var groups := VBoxContainer.new()
	groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groups.add_theme_constant_override("separation", 6)
	scroll.add_child(groups)
	for g: String in GROUPS:
		var head := UIKit.section_button(GROUPS[g])
		head.name = "Group_" + g
		groups.add_child(head)
		var box := VBoxContainer.new()
		box.name = "Rows_" + g
		box.add_theme_constant_override("separation", 2)
		groups.add_child(box)
		head.toggled.connect(func(on: bool) -> void:
			box.visible = on
			head.text = ("▾  " if on else "▸  ") + String(GROUPS[g]))
		_boxes[g] = box
	right.add_child(HSeparator.new())
	var xp_head := HBoxContainer.new()
	right.add_child(xp_head)
	var xl := UIKit.label("EXPERIENCE", 16, UIKit.CYAN, "head")
	xl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_head.add_child(xl)
	_xp = UIKit.label("", 16, UIKit.TEXT, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	xp_head.add_child(_xp)
	_xp_bar = UIKit.bar(UIKit.AMBER)
	_xp_bar.custom_minimum_size.y = 14
	right.add_child(_xp_bar)
	var cr := HBoxContainer.new()
	right.add_child(cr)
	var cl := UIKit.label("CREDITS", 18, UIKit.TEXT_DIM, "bold")
	cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cr.add_child(cl)
	_credits = UIKit.label("0", 22, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	_credits.name = "Credits"
	cr.add_child(_credits)
	var fh := UIKit.label("FEATS", 16, UIKit.CYAN, "head")
	right.add_child(fh)
	_feats = UIKit.label("", 15, UIKit.TEXT, "medium")
	_feats.name = "Feats"
	_feats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_feats)


## A gear column: the slots spread evenly over the stage's height.
func _gear_column(types: Array) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	for i in types.size():
		if i > 0:
			var sp := Control.new()
			sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
			col.add_child(sp)
		col.add_child(_gear_slot(types[i]))
	return col


func _gear_slot(slot_type: String) -> GearSlot:
	var g := GearSlot.new(slot_type, GEAR)
	g.name = "Gear_" + slot_type
	_gear.append(g)
	return g


# ------------------------------------------------------------------ the other tabs
func _build_proficiencies(page: Control) -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_prof = VBoxContainer.new()
	_prof.name = "Proficiencies"
	_prof.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_prof.add_theme_constant_override("separation", 6)
	scroll.add_child(_prof)


func _fill_proficiencies() -> void:
	for c in _prof.get_children():
		c.queue_free()
	var player := get_tree().get_first_node_in_group(&"player")
	var stats: PlayerStats = player.get("stats") if player else null
	if stats == null:
		return
	var cd := stats.class_data
	var rng := float(cd.get("auto_attack_range", 0.0)) / 12.0
	var w := QuestLog.instance().gear.get_item("primary_weapon")
	var starter: Dictionary = cd.get("starter_weapon", {})
	var rows := [
		["CLASS", ""],
		["Class", String(cd.get("display_name", ""))],
		["Resource", "%s (%s)" % [stats.resource_name(), String(stats.resource_data().get("refill_type", "regen"))]],
		["Main attribute", PlayerStats.attribute_name(String(cd.get("auto_attack_scaling", "power")))],
		["COMBAT", ""],
		["Attack", ("Melee" if rng < 4.0 else "Ranged, %.0f m" % rng)],
		["Weapon", w.item_name if w else String(starter.get("item_name", "none"))],
		["Animation", String(cd.get("attack_animation", "shoot")).capitalize()],
		["Abilities known", "%d" % (_distinct_known(player) if player.get("abilities") else 0)],
		["ARMOUR", ""],
		["Armour", "Any (Standard-Issue to Relic)"],
		["Gear slots", "%d" % (Equipment.LEFT.size() + Equipment.RIGHT.size() + Equipment.BOTTOM.size())],
	]
	for r: Array in rows:
		if r[1] == "":
			_prof.add_child(UIKit.label(String(r[0]), 18, UIKit.CYAN, "head"))
			continue
		var h := HBoxContainer.new()
		var n := UIKit.label(String(r[0]), 19, UIKit.TEXT, "medium")
		n.custom_minimum_size.x = 260
		h.add_child(n)
		h.add_child(UIKit.label(String(r[1]), 19, UIKit.AMBER, "bold"))
		_prof.add_child(h)
	_fill_professions()
	_fill_angling()


## Professions (Professions): the majors you know (of Professions.max_major()), then each profession's skill as a bar
## out of its rank's cap -- or where to learn it.
func _fill_professions() -> void:
	var head := UIKit.label("PROFESSIONS  (%d / %d major)" % [Professions.majors_known().size(), Professions.max_major()], 18, UIKit.CYAN, "head")
	head.name = "ProfessionsHeader"
	_prof.add_child(head)
	for id: String in Professions.ids():
		var box := VBoxContainer.new()
		box.name = "Prof_" + id
		box.add_theme_constant_override("separation", 2)
		_prof.add_child(box)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var n := UIKit.label("%s%s" % [Professions.display_name(id), "" if Professions.is_major(id) else " (secondary)"], 19, UIKit.TEXT, "medium")
		n.custom_minimum_size.x = 260
		h.add_child(n)
		if Professions.knows(id):
			var bar := UIKit.bar(Color(0.45, 0.85, 1.0))
			bar.name = "SkillBar"
			bar.custom_minimum_size = Vector2(240, 16)
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.max_value = Professions.cap(id)
			bar.value = Professions.skill(id)
			h.add_child(bar)
			var sl := UIKit.label("%d / %d  %s" % [Professions.skill(id), Professions.cap(id), String(Professions.ranks()[Professions.rank(id) - 1].name)],
				17, UIKit.AMBER, "bold")
			sl.name = "Skill"
			h.add_child(sl)
			box.add_child(h)
		else:
			h.add_child(UIKit.label("Not learned", 17, UIKit.TEXT_DIM, "bold"))
			box.add_child(h)
			var t := String(Professions.trainer_of(id))
			var who := String(CharacterCatalog.get_value(t, "display_name", t.trim_prefix("NPC_")))
			box.add_child(UIKit.label("Trainer: %s." % who, 15, UIKit.TEXT_DIM, "medium"))


## A profession's skill line in the Proficiencies tab (tests): "12 / 75  Apprentice", "" if not shown / not known.
func profession_text(id: String) -> String:
	var box := _prof.get_node_or_null("Prof_" + id)
	var l := box.find_child("Skill", true, false) as Label if box else null
	return l.text if l else ""


## Angling: level and XP (a bar), the log, a line of Pip's -- or how to learn it.
func _fill_angling() -> void:
	var head := UIKit.label("ANGLING", 18, UIKit.CYAN, "head")
	head.name = "AnglingHeader"
	_prof.add_child(head)
	var box := VBoxContainer.new()
	box.name = "Angling"
	box.add_theme_constant_override("separation", 4)
	_prof.add_child(box)
	var h := HBoxContainer.new()
	var n := UIKit.label("Angling", 19, UIKit.TEXT, "medium")
	n.custom_minimum_size.x = 260
	h.add_child(n)
	var lv := UIKit.label("Level %d / %d" % [Angling.level(), Angling.max_level()] if Angling.knows() else "Not yet learned", 19,
		UIKit.AMBER if Angling.knows() else UIKit.TEXT_DIM, "bold")
	lv.name = "Level"
	h.add_child(lv)
	box.add_child(h)
	if not Angling.knows():
		box.add_child(UIKit.label("Talk to Pip at his pool, the station's north-west corner.", 17, UIKit.TEXT_DIM, "medium"))
		return
	var xh := HBoxContainer.new()
	xh.add_theme_constant_override("separation", 12)
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 260
	xh.add_child(spacer)
	var bar := UIKit.bar(Color(0.45, 1.0, 0.35))
	bar.name = "XPBar"
	bar.custom_minimum_size = Vector2(360, 16)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var maxed := Angling.level() >= Angling.max_level()
	bar.max_value = 1.0 if maxed else Angling.threshold()
	bar.value = 1.0 if maxed else Angling.xp()
	xh.add_child(bar)
	var xl := UIKit.label("Mastered" if maxed else "%.0f / %.0f XP" % [Angling.xp(), Angling.threshold()], 17, UIKit.TEXT, "bold")
	xl.name = "XP"
	xh.add_child(xl)
	box.add_child(xh)
	for r: Array in [["Fishing log", "%d / %d (Collections, J)" % [Angling.log_size(), Angling.log_total()]],
			["Rod", Angling.rod().item_name if Angling.rod() else "none in your Tool slot"]]:
		var rh := HBoxContainer.new()
		var rn := UIKit.label(String(r[0]), 19, UIKit.TEXT, "medium")
		rn.custom_minimum_size.x = 260
		rh.add_child(rn)
		rh.add_child(UIKit.label(String(r[1]), 19, UIKit.AMBER, "bold"))
		box.add_child(rh)
	var fl := UIKit.label(ANGLING_FLAVORS[Angling.level() % ANGLING_FLAVORS.size()], 17, Color(0.6, 1.0, 0.55), "medium")
	fl.name = "Flavor"
	box.add_child(fl)


## The Angling section's level line (tests).
func angling_text() -> String:
	var l := _prof.find_child("Level", true, false) as Label
	var x := _prof.find_child("XP", true, false) as Label
	return (l.text if l else "") + ("  " + x.text if x else "")


## The Feats summary: points, earned / total, title, rested, the newest Feats of Strength.
static func feats_text() -> String:
	var feats := Achievements.in_category("Feats of Strength").filter(func(e: Dictionary) -> bool: return Achievements.has(String(e.id)))
	var t := Achievements.current_title()
	return "%d achievement points  ·  %d / %d earned  ·  Title: %s\nRested: %s\nFeats of Strength: %s" % [Achievements.points(),
		Achievements.earned_count(), Achievements.all().size(), t if t != "" else "none",
		("%d XP banked (kills give double)" % int(Rested.pool())) if Rested.is_rested() else ("building (you're resting)" if Rested.is_resting() else "no"),
		", ".join(PackedStringArray(feats.map(func(e: Dictionary) -> String: return String(e.name)))) if not feats.is_empty() else "none yet"]


func _build_reputation(page: Control) -> void:
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	page.add_child(vb)
	vb.add_child(UIKit.label("REPUTATION", 20, UIKit.CYAN, "head_bold"))
	_rep_rows = VBoxContainer.new()
	_rep_rows.name = "RepRows"
	_rep_rows.add_theme_constant_override("separation", 10)
	vb.add_child(_rep_rows)
	var nl := UIKit.label("Quests, kills and the city's odd-jobs raise your standing; each faction's quartermaster sells rewards from Friendly up. The full panel: U.", 17, UIKit.TEXT_DIM, "medium")
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(nl)


func _fill_reputation() -> void:
	for c in _rep_rows.get_children():
		c.queue_free()
	for id: String in Reputation.ids():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var n := UIKit.label(Reputation.faction_name(id), 19, UIKit.TEXT, "medium")
		n.custom_minimum_size.x = 300
		h.add_child(n)
		var rc := Reputation.rank_color(Reputation.rank_index(id))
		var b := UIKit.bar(rc)
		b.custom_minimum_size = Vector2(380, 18)
		var prog := Reputation.progress(id)
		b.max_value = prog.y
		b.value = prog.x
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
		h.add_child(UIKit.label("%s  (%d / %d)" % [Reputation.rank_name(id), int(prog.x), int(prog.y)], 17, rc, "bold"))
		_rep_rows.add_child(h)


func _build_placeholder(page: Control, title: String, rows: Array, note: String) -> void:
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	page.add_child(vb)
	vb.add_child(UIKit.label(title, 20, UIKit.CYAN, "head_bold"))
	for r: Array in rows:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var n := UIKit.label(String(r[0]), 19, UIKit.TEXT, "medium")
		n.custom_minimum_size.x = 260
		h.add_child(n)
		var b := UIKit.bar(UIKit.HEALTH_ENEMY if r[1] == "Hostile" else UIKit.AMBER_DIM)
		b.custom_minimum_size = Vector2(360, 18)
		b.max_value = 1.0
		b.value = 0.15 if r[1] == "Hostile" else 0.5
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
		h.add_child(UIKit.label(String(r[1]), 17, UIKit.TEXT_DIM, "bold"))
		vb.add_child(h)
	var nl := UIKit.label(note, 17, UIKit.TEXT_DIM, "medium")
	nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(nl)


# ------------------------------------------------------------------ data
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


## The rows' changes for the item being compared: stat name -> difference ({} when not comparing), for tests.
func compare_deltas() -> Dictionary:
	var out := {}
	for box in _boxes.values():
		for row in box.get_children():
			if row.has_meta(&"delta") and not row.is_queued_for_deletion():
				out[String(row.get_meta(&"row")).get_slice("|", 0)] = float(row.get_meta(&"delta"))
	return out


## The stat rows as shown ("Might|12|+1", "Haste|4.0%|" ...), for tests.
func stat_rows() -> PackedStringArray:
	var out := PackedStringArray()
	for box in _boxes.values():
		for row in box.get_children():
			if not row.is_queued_for_deletion():
				out.append(String(row.get_meta(&"row", "")))
	return out


func gear_slot(slot_type: String) -> GearSlot:
	for g in _gear:
		if g.slot_type == slot_type:
			return g
	return null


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
	_xp.text = "Level %d  ·  %d / %d  (%.1f%%)" % [lvl, int(prog.x), int(prog.y), 100.0 * prog.x / prog.y]
	_credits.text = str(ql.credits)
	_feats.text = feats_text()
	if _rep_rows and _pages["Reputation"].visible:
		_fill_reputation()
	for g in _gear:
		g.refresh()
	_fill_stat_rows()
	_refresh_preview()


## The stat rows for the player's stats now, each with the change equipping `_compare` would make (stats recomputed
## with it in its slot).
## Abilities the player knows, each counted once whatever its ranks.
static func _distinct_known(player: Node) -> int:
	var names := {}
	for a: Ability in player.abilities.known:
		names[a.ability_name] = true
	return names.size()


func _fill_stat_rows() -> void:
	for box in _boxes.values():
		for c in box.get_children():
			c.queue_free()
	var player := get_tree().get_first_node_in_group(&"player")
	var stats: PlayerStats = player.get("stats") if player else null
	if stats == null:
		return
	var ql := QuestLog.instance()
	_window.set_title("%s  ·  LEVEL %d" % [String(stats.class_data.get("display_name", "Operator")).to_upper(), stats.level])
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
		var d := 0.0
		if not alt.is_empty() and i < alt.size():
			d = float(alt[i].num) - float(v.num)
		var row := _row(v, d, not alt.is_empty())
		(_boxes[v.box] as VBoxContainer).add_child(row)


## The sheet's rows for `stats` with `gear` equipped: [{box, name, text, effect, bonus, num, pct}].
func _values(stats: PlayerStats, gear: Equipment, buff_crit: float) -> Array:
	var out: Array = []
	var effect := {"power": "+%.0f%% damage" % stats.power, "precision": "+%.1f%% critical strike chance" % (stats.precision / 5.0),
		"vitality": "+%.0f health" % (stats.vitality * 5.0), "synapse": ("+%.0f %s" % [stats.synapse, stats.resource_name()])
			if stats.resource_data().get("scales_with_synapse", false) else "no effect for this class"}
	for st in PlayerStats.STATS:
		out.append({"box": "attributes", "name": PlayerStats.attribute_name(st), "text": "%d" % roundi(stats.stat(st)), "effect": effect[st],
			"bonus": float(stats.gear_bonus.get(st, 0.0)), "num": stats.stat(st), "pct": false})
	var w := gear.get_item("primary_weapon")
	var scaling := String(stats.class_data.get("auto_attack_scaling", "power"))
	var aa_mult := 1.0 + stats.stat(scaling) / 100.0
	if w and w.weapon_speed > 0.0:
		var r := w.damage_range() * aa_mult
		var speed := w.weapon_speed / stats.haste_mult()
		out.append({"box": "offense", "name": "Weapon", "text": "%.0f-%.0f / %.2fs" % [r.x, r.y, speed], "effect": w.item_name, "bonus": 0.0,
			"num": (r.x + r.y) * 0.5, "pct": false})
		out.append({"box": "offense", "name": "Weapon DPS", "text": "%.1f" % ((r.x + r.y) * 0.5 / speed), "effect": "x%.2f from %s" % [aa_mult,
			PlayerStats.attribute_name(scaling)], "bonus": 0.0, "num": (r.x + r.y) * 0.5 / speed, "pct": false, "fine": true})
	else:
		out.append({"box": "offense", "name": "Weapon", "text": "none", "effect": "", "bonus": 0.0, "num": 0.0, "pct": false})
	var crit := (stats.crit_chance() + buff_crit) * 100.0
	var rows := [
		["offense", "Critical Strike", "%.1f%%" % crit, "rating %d + Reflex: damage and heals" % roundi(stats.crit_rating), 0.0, crit, true],
		["offense", "Potency", "+%d" % roundi(stats.potency), "added to tech / spell damage", stats.potency, stats.potency, false],
		["offense", "Haste", "%.1f%%" % stats.haste_pct(), "rating %d: faster casts, attacks, ticks, GCD" % roundi(stats.haste_rating), 0.0, stats.haste_pct(), true],
		["defense", "Health", "%d" % int(stats.max_health), "", 0.0, stats.max_health, false],
		["defense", "Armor", "%d" % roundi(stats.armor), "-%.1f%% physical damage taken" % (stats.armor_reduction() * 100.0), 0.0, stats.armor_reduction() * 100.0, true],
		["secondary", stats.resource_name(), "%d" % int(stats.resource_max), "the class resource", 0.0, stats.resource_max, false],
		["secondary", "Healing Power", "+%d" % roundi(stats.healing_power), "added to heals and shields", stats.healing_power, stats.healing_power, false],
		["secondary", "Recovery", "%.1f%%" % stats.recovery_pct(), "rating %d: faster %s regeneration" % [roundi(stats.recovery_rating), stats.resource_name()], 0.0, stats.recovery_pct(), true],
	]
	for rw in rows:
		out.append({"box": rw[0], "name": rw[1], "text": rw[2], "effect": rw[3], "bonus": rw[4], "num": rw[5], "pct": rw[6]})
	return out


## One stat row: "Might ............ (+1)  12" with what it does underneath, and the compared change (green / red).
func _row(v: Dictionary, d: float, comparing: bool) -> Control:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var n := UIKit.label(String(v.name), 20, UIKit.TEXT, "medium")
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(n)
	if comparing:
		row.set_meta(&"delta", d)
		if absf(d) > 0.0001:
			var dl := UIKit.label(("%+.1f%%" if v.pct else "%+.0f") % d if not v.get("fine", false) else "%+.1f" % d, 17,
				UIKit.HEALTH if (d > 0.0) == (not v.get("lower_better", false)) else UIKit.HEALTH_ENEMY, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
			dl.name = "Delta"
			h.add_child(dl)
	var bonus := float(v.bonus)
	var b := UIKit.label("(+%d)" % roundi(bonus) if bonus != 0.0 else "", 16, UIKit.HEALTH, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	b.custom_minimum_size.x = 52
	h.add_child(b)
	var val := UIKit.label(String(v.text), 20, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	val.custom_minimum_size.x = 150
	h.add_child(val)
	if String(v.effect) != "":
		var e := UIKit.label(String(v.effect), 14, UIKit.TEXT_DIM, "medium")
		e.clip_text = true
		row.add_child(e)
	row.set_meta(&"row", "%s|%s|%s" % [v.name, v.text, "+%d" % roundi(bonus) if bonus != 0.0 else ""])
	return row
