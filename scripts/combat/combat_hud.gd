extends CanvasLayer
## Combat HUD (1080p base, scales with the window; Hollowfront frontier style, see UIKit):
##   top left   player frame: portrait slot, level badge, name, health bar, class resource bar (Focus / Rage / Energy,
##              in the class's resource colour; follows a class switch); below it the active buffs, HoTs and shield
##              (time left, tooltip)
##   next to it target frame: portrait slot, name, level badge in the difficulty colour, category, health with percent,
##              gold / silver corner trim for bosses / elites; under it the target's cast bar while it casts (red
##              "INTERRUPTED" when stopped), then the debuffs you put on it (DoTs, slow / root / freeze), or on a friendly
##              target your HoTs and its shield
##   bottom     (WoW's bottom bar) the action bar in the centre with the XP bar under it, the micro-menu (MicroMenu:
##              Character .. Help) to its right and the bag slots (BagBar: backpack + 3 bags) at the far right;
##              above the action bar the cast bar (ability colour; "Interrupted" in red), under it the auto-attack swing timer (while
##              auto-attack is on; GameSettings show_swing_timer, on by default; dimmed while a cast pauses it), the
##              9-slot action bar (the Attack slot glows and pulses while auto-attack is on) in a metal frame (keybinds,
##              cooldown + GCD sweeps, out-of-range / no-resource tints, a glow while its buff / DoT runs; click to use,
##              drag to rearrange, drop spellbook abilities on it, drag off to clear; icons from UIIcons), and below it
##              the XP bar (20 segments; hover for "Level X — current/needed (percent)")
##   bottom left  the chat box (ChatBox) just above the XP bar: say / emotes, system, the combat log (the ability
##              warnings -- "Out of range"... --, hits, kills and XP) and loot
## plus a small crosshair while the mouse is captured, the settings window (SettingsPanel, O), the talent window
## (TalentsWindow, N), the class trainers' window (TrainerWindow) and the Social (Y) and Help (H) windows (SimpleWindow).

const SLOT := 64.0
const SLOT_GAP := 6.0
const XP_HEIGHT := 14.0
## gap under the XP bar, and between the XP bar and the action bar
const BOTTOM_GAP := 6.0
const FRAME_SIZE := Vector2(440, 112)
const CAST_W := 380.0
const SWING_W := 240.0
const AURA := 40.0

var _player: Node
var _p_level: Label
var _p_name: Label
var _p_bar: ProgressBar
var _p_text: Label
var _p_res: ProgressBar
var _p_res_text: Label
var _p_res_name: Label
var _t_panel: Control
var _t_frame: HudFrame
var _t_portrait: PortraitSlot
var _t_name: Label
var _t_level: Label
var _t_kind: Label
var _t_bar: ProgressBar
var _t_text: Label
var _t_pct: Label
var _slots: Array[ActionSlot] = []
var _xp_bar: XpBar
## "RESTED" over the XP bar's right end while rested XP is banked ("RESTING" while it builds) -- Rested.
var _rested_tag: Label
## The title chosen in the achievements panel, beside the name (Achievements.title_text()).
var _p_title: Label
var chat_box: ChatBox
var _crosshair: Control
var _cast: Control
var _cast_bar: ProgressBar
var _cast_name: Label
var _cast_time: Label
## The target's cast bar (a casting enemy), under the target frame.
var _t_cast: Control
var _t_cast_bar: ProgressBar
var _t_cast_name: Label
var _swing: Control
var _swing_bar: ProgressBar
var _buff_row: HBoxContainer
var _debuff_row: HBoxContainer


## A buff / debuff icon: the ability's (or the state's) icon -- UIIcons; a chamfered plate in the ability colour with its
## initials if there is none --, seconds left below; tooltip.
class AuraIcon extends Control:
	var color := Color.WHITE
	var texture: Texture2D
	var _glyph: Label
	var _time: Label

	func _init() -> void:
		custom_minimum_size = Vector2(AURA, AURA + 16)
		mouse_filter = Control.MOUSE_FILTER_STOP
		_glyph = UIKit.label("", 17, Color(1, 1, 1, 0.95), "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
		_glyph.position = Vector2.ZERO
		_glyph.size = Vector2(AURA, AURA)
		add_child(_glyph)
		_time = UIKit.label("", 14, UIKit.TEXT, "mono", HORIZONTAL_ALIGNMENT_CENTER)
		_time.position = Vector2(0, AURA)
		_time.size = Vector2(AURA, 16)
		add_child(_time)

	func show_aura(aura_name: String, c: Color, seconds: float, tip: String) -> void:
		if c != color:
			color = c
			queue_redraw()
		var tex := UIIcons.aura(aura_name)
		if tex != texture:
			texture = tex
			queue_redraw()
		var initials := ""
		if texture == null:
			for w in aura_name.replace("-", " ").split(" ", false):
				initials += w.substr(0, 1)
		_glyph.text = initials.substr(0, 2).to_upper()
		_time.text = "%d" % ceili(seconds) if seconds < 60.0 else "%dm" % ceili(seconds / 60.0)
		tooltip_text = tip

	func _draw() -> void:
		if texture:
			draw_texture_rect(texture, Rect2(0, 0, AURA, AURA), false)
			return
		var c := 5.0
		var pts := PackedVector2Array([Vector2(c, 0), Vector2(AURA - c, 0), Vector2(AURA, c), Vector2(AURA, AURA - c),
				Vector2(AURA - c, AURA), Vector2(c, AURA), Vector2(0, AURA - c), Vector2(0, c)])
		draw_colored_polygon(pts, color.darkened(0.35))
		pts.append(pts[0])
		draw_polyline(pts, UIKit.METAL_DARK, 3.0)
		draw_polyline(pts, color.lightened(0.3), 1.0)


## Portrait well: a texture when there is one, otherwise a head-and-shoulders silhouette in the frame's tint.
class PortraitSlot extends Control:
	var texture: Texture2D
	var tint := UIKit.CYAN_DIM

	func _draw() -> void:
		var c := 6.0
		var pts := PackedVector2Array([Vector2(c, 0), Vector2(size.x - c, 0), Vector2(size.x, c), Vector2(size.x, size.y - c),
				Vector2(size.x - c, size.y), Vector2(c, size.y), Vector2(0, size.y - c), Vector2(0, c)])
		draw_colored_polygon(pts, Color(0.02, 0.025, 0.03, 0.96))
		if texture:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, size).grow(-4), false)
		else:
			var cx := size.x * 0.5
			draw_circle(Vector2(cx, size.y * 0.4), size.x * 0.17, tint)
			draw_colored_polygon(PackedVector2Array([Vector2(cx - size.x * 0.32, size.y - 4), Vector2(cx - size.x * 0.22, size.y * 0.66),
					Vector2(cx + size.x * 0.22, size.y * 0.66), Vector2(cx + size.x * 0.32, size.y - 4)]), tint)
		for y in range(3, int(size.y) - 3, 3):
			draw_line(Vector2(3, y), Vector2(size.x - 3, y), Color(1, 1, 1, 0.03), 1.0)
		pts.append(pts[0])
		draw_polyline(pts, UIKit.METAL_DARK, 3.0)
		draw_polyline(pts, UIKit.METAL, 1.0)


func _ready() -> void:
	layer = 4
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)

	# ---- player frame (top left)
	var pf := _panel(root, "PlayerFrame", Vector2(20, 20), FRAME_SIZE, UIKit.AMBER)
	var pp := PortraitSlot.new()
	pp.name = "Portrait"
	pp.position = Vector2(14, 14)
	pp.size = Vector2(84, 84)
	pp.tint = Color(0.32, 0.42, 0.48)
	pf.add_child(pp)
	_p_level = _badge(pf, Vector2(4, 78), UIKit.AMBER)
	_p_name = _put(pf, UIKit.label("Operator", 24, UIKit.AMBER, "head"), Vector2(110, 8), Vector2(316, 30))
	_p_title = _put(pf, UIKit.label("", 14, Color(0.95, 0.8, 0.45), "bold", HORIZONTAL_ALIGNMENT_RIGHT), Vector2(110, 14), Vector2(316, 22))
	_p_title.name = "Title"
	_p_bar = _put(pf, UIKit.bar(UIKit.HEALTH), Vector2(110, 42), Vector2(316, 28))
	_p_text = _put(_p_bar, UIKit.label("", 18, Color(1, 1, 1), "mono", HORIZONTAL_ALIGNMENT_CENTER), Vector2.ZERO, Vector2(316, 28))
	_p_res = _put(pf, UIKit.bar(UIKit.RESOURCE_COLORS["focus"]), Vector2(110, 76), Vector2(316, 18))
	_p_res_name = _put(_p_res, UIKit.label("FOCUS", 13, Color(1, 1, 1, 0.85), "bold"), Vector2(8, 0), Vector2(120, 18))
	_p_res_text = _put(_p_res, UIKit.label("", 13, Color(1, 1, 1, 0.9), "mono", HORIZONTAL_ALIGNMENT_RIGHT), Vector2.ZERO, Vector2(308, 18))

	# ---- target frame (next to it), portrait on the right
	_t_panel = _panel(root, "TargetFrame", Vector2(480, 20), FRAME_SIZE, UIKit.CYAN)
	_t_frame = _t_panel.get_node("HudFrame")
	_t_portrait = PortraitSlot.new()
	_t_portrait.name = "Portrait"
	_t_portrait.position = Vector2(FRAME_SIZE.x - 98, 14)
	_t_portrait.size = Vector2(84, 84)
	_t_panel.add_child(_t_portrait)
	_t_level = _badge(_t_panel, Vector2(FRAME_SIZE.x - 50, 78), UIKit.METAL_LIGHT)
	_t_name = _put(_t_panel, UIKit.label("", 22, UIKit.TEXT, "head"), Vector2(16, 8), Vector2(220, 30))
	_t_name.clip_text = true
	_t_kind = _put(_t_panel, UIKit.label("", 13, UIKit.CYAN, "bold", HORIZONTAL_ALIGNMENT_RIGHT), Vector2(16, 10), Vector2(314, 26))
	_t_bar = _put(_t_panel, UIKit.bar(UIKit.HEALTH_ENEMY), Vector2(14, 42), Vector2(316, 28))
	_t_text = _put(_t_bar, UIKit.label("", 18, Color(1, 1, 1), "mono", HORIZONTAL_ALIGNMENT_CENTER), Vector2.ZERO, Vector2(316, 28))
	_t_pct = _put(_t_panel, UIKit.label("", 15, UIKit.TEXT_DIM, "mono", HORIZONTAL_ALIGNMENT_RIGHT), Vector2(14, 74), Vector2(316, 20))
	_t_panel.visible = false
	_buff_row = HBoxContainer.new()
	_buff_row.name = "Buffs"
	_buff_row.position = Vector2(24, 20 + FRAME_SIZE.y + 6)
	_buff_row.add_theme_constant_override("separation", 6)
	root.add_child(_buff_row)
	_debuff_row = HBoxContainer.new()
	_debuff_row.name = "Debuffs"
	_debuff_row.position = Vector2(484, 20 + FRAME_SIZE.y + 6)
	_debuff_row.add_theme_constant_override("separation", 6)
	root.add_child(_debuff_row)
	_t_cast = Control.new()
	_t_cast.name = "TargetCastBar"
	_t_cast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_t_cast.position = Vector2(480, 20 + FRAME_SIZE.y + 4)
	_t_cast.size = Vector2(FRAME_SIZE.x, 30)
	root.add_child(_t_cast)
	_t_cast_bar = _put(_t_cast, UIKit.bar(UIKit.AMBER), Vector2(4, 2), Vector2(FRAME_SIZE.x - 8, 26))
	_t_cast_name = _put(_t_cast_bar, UIKit.label("", 16, Color(1, 1, 1), "bold"), Vector2(8, 0), Vector2(FRAME_SIZE.x - 24, 26))
	_t_cast.visible = false

	# ---- action bar (bottom centre) and the XP bar below it
	var count := AbilitySystem.SLOT_COUNT
	var bar_w := count * SLOT + (count - 1) * SLOT_GAP + 32.0
	var bar_h := SLOT + 30.0
	var ab := Control.new()
	ab.name = "AbilityBar"
	ab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ab.anchor_left = 0.5
	ab.anchor_right = 0.5
	ab.anchor_top = 1.0
	ab.anchor_bottom = 1.0
	ab.offset_left = -bar_w * 0.5
	ab.offset_right = bar_w * 0.5
	ab.offset_top = -bar_h - XP_HEIGHT - BOTTOM_GAP * 2.0
	ab.offset_bottom = -XP_HEIGHT - BOTTOM_GAP * 2.0
	root.add_child(ab)
	UIKit.decorate(ab, UIKit.AMBER).chamfer = 12.0
	for i in count:
		var s := ActionSlot.new()
		s.name = "Slot%d" % (i + 1)
		s.index = i
		s.key_text = str(i + 1)
		s.position = Vector2(16 + i * (SLOT + SLOT_GAP), 15)
		s.size = Vector2(SLOT, SLOT)
		ab.add_child(s)
		_slots.append(s)
	_xp_bar = XpBar.new()
	_xp_bar.name = "XpBar"
	_xp_bar.anchor_left = 0.5
	_xp_bar.anchor_right = 0.5
	_xp_bar.anchor_top = 1.0
	_xp_bar.anchor_bottom = 1.0
	_xp_bar.offset_left = -bar_w * 0.5
	_xp_bar.offset_right = bar_w * 0.5
	_xp_bar.offset_top = -XP_HEIGHT - BOTTOM_GAP
	_xp_bar.offset_bottom = -BOTTOM_GAP
	root.add_child(_xp_bar)
	_rested_tag = UIKit.label("RESTED", 13, XpBar.RESTED_COLOR.lightened(0.3), "bold", HORIZONTAL_ALIGNMENT_RIGHT)
	_rested_tag.name = "RestedTag"
	_rested_tag.anchor_left = 1.0
	_rested_tag.anchor_right = 1.0
	_rested_tag.offset_left = -160.0
	_rested_tag.offset_right = -4.0
	_rested_tag.offset_top = -20.0
	_rested_tag.offset_bottom = -2.0
	_rested_tag.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	_rested_tag.add_theme_constant_override(&"outline_size", 4)
	_rested_tag.visible = false
	_xp_bar.add_child(_rested_tag)
	# micro-menu right of the action bar, the bag slots at the far right (both centred on the action bar's height)
	var micro := MicroMenu.new()
	micro.name = "MicroMenu"
	micro.anchor_left = 0.5
	micro.anchor_right = 0.5
	micro.anchor_top = 1.0
	micro.anchor_bottom = 1.0
	micro.offset_left = bar_w * 0.5 + 18.0
	micro.offset_right = micro.offset_left + MicroMenu.width()
	micro.offset_top = ab.offset_top + (bar_h - MicroMenu.BUTTON) * 0.5
	micro.offset_bottom = micro.offset_top + MicroMenu.BUTTON
	root.add_child(micro)
	var bag_bar := BagBar.new()
	bag_bar.name = "BagBar"
	bag_bar.anchor_left = 1.0
	bag_bar.anchor_right = 1.0
	bag_bar.anchor_top = 1.0
	bag_bar.anchor_bottom = 1.0
	bag_bar.offset_right = -18.0
	bag_bar.offset_left = bag_bar.offset_right - BagBar.width()
	bag_bar.offset_top = ab.offset_top + (bar_h - BagBar.SLOT) * 0.5
	bag_bar.offset_bottom = bag_bar.offset_top + BagBar.SLOT
	root.add_child(bag_bar)

	# ---- cast bar (above the action bar)
	_cast = Control.new()
	_cast.name = "CastBar"
	_cast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cast.anchor_left = 0.5
	_cast.anchor_right = 0.5
	_cast.anchor_top = 1.0
	_cast.anchor_bottom = 1.0
	_cast.offset_left = -CAST_W * 0.5
	_cast.offset_right = CAST_W * 0.5
	_cast.offset_top = ab.offset_top - 58.0
	_cast.offset_bottom = ab.offset_top - 18.0
	root.add_child(_cast)
	var cf := UIKit.decorate(_cast, UIKit.AMBER, false)
	cf.chamfer = 6.0
	_cast_bar = _put(_cast, UIKit.bar(UIKit.AMBER), Vector2(8, 8), Vector2(CAST_W - 16, 24))
	_cast_name = _put(_cast_bar, UIKit.label("", 17, Color(1, 1, 1), "bold"), Vector2(8, 0), Vector2(CAST_W - 100, 24))
	_cast_time = _put(_cast_bar, UIKit.label("", 15, Color(1, 1, 1, 0.9), "mono", HORIZONTAL_ALIGNMENT_RIGHT), Vector2.ZERO, Vector2(CAST_W - 24, 24))
	_cast.visible = false

	# ---- swing timer (under the cast bar)
	_swing = Control.new()
	_swing.name = "SwingTimer"
	_swing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swing.anchor_left = 0.5
	_swing.anchor_right = 0.5
	_swing.anchor_top = 1.0
	_swing.anchor_bottom = 1.0
	_swing.offset_left = -SWING_W * 0.5
	_swing.offset_right = SWING_W * 0.5
	_swing.offset_top = _cast.offset_bottom + 3.0
	_swing.offset_bottom = _cast.offset_bottom + 13.0
	root.add_child(_swing)
	_swing_bar = UIKit.bar(UIKit.METAL_LIGHT)
	_swing_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_swing_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swing.add_child(_swing_bar)
	_swing.visible = false
	add_child(SettingsPanel.new())
	var talents := TalentsWindow.new()
	talents.name = "TalentsWindow"
	add_child(talents)
	var trainer := TrainerWindow.new()
	trainer.name = "TrainerWindow"
	add_child(trainer)
	var prof_trainer := ProfessionTrainerWindow.new()
	prof_trainer.name = "ProfessionTrainerWindow"
	add_child(prof_trainer)
	var crafting := CraftingWindow.new()
	crafting.name = "CraftingWindow"
	add_child(crafting)
	# the MMO systems' windows (docs/MMO_SYSTEMS.md)
	for w: Node in [ReputationPanel.new(), AchievementsPanel.new(), QuartermasterWindow.new(), BankWindow.new(), AchievementToast.new()]:
		w.name = String(w.get_script().get_global_name())
		add_child(w)
	add_child(SimpleWindow.make("social", "SOCIAL / PARTY", "Y", "toggle_social", UIKit.CYAN, Vector2(560, 360), [
		["Party", UIKit.CYAN, 22, true],
		["Not in a party.", UIKit.TEXT, 17],
		["Friends, party invites and the party frames come with multiplayer.", UIKit.TEXT_DIM, 16]]))
	var help: Array = [["Keybinds", UIKit.AMBER, 22, true]]
	for row in [["W A S D", "move (Shift: walk)"], ["Right / left mouse", "turn the camera; click to target, right-click to attack / talk"],
			["1 - 9", "action bar"], ["Tab", "next target"], ["F", "interact"], ["Esc", "close the newest window, then clear the target"],
			["C", "character"], ["P", "spellbook"], ["N", "talents"], ["L", "quest log"], ["J", "collections"], ["U", "reputation"], ["I", "achievements"], ["Z", "summon / dismiss your mount"],
			["K", "professions (crafting)"], ["M", "map"],
			["B", "bags"], ["Y", "social / party"], ["O", "settings"], ["H", "help"]]:
		help.append(["%-20s %s" % [row[0], row[1]], UIKit.TEXT, 17])
	add_child(SimpleWindow.make("help", "HELP", "H", "toggle_help", UIKit.CYAN, Vector2(640, 640), help))

	# ---- chat (bottom left, over the XP bar) + crosshair
	chat_box = ChatBox.new()
	chat_box.name = "ChatBox"
	root.add_child(chat_box)
	var chat_size := chat_box.size                   # (the saved size, set in its _ready)
	chat_box.anchor_top = 1.0
	chat_box.anchor_bottom = 1.0
	chat_box.offset_left = 16.0
	chat_box.offset_right = 16.0 + chat_size.x
	chat_box.offset_bottom = -BOTTOM_GAP
	chat_box.offset_top = chat_box.offset_bottom - chat_size.y
	_crosshair = Control.new()
	_crosshair.anchor_left = 0.5
	_crosshair.anchor_top = 0.5
	_crosshair.anchor_right = 0.5
	_crosshair.anchor_bottom = 0.5
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for r in [Rect2(-1.5, -9, 3, 6), Rect2(-1.5, 3, 3, 6), Rect2(-9, -1.5, 6, 3), Rect2(3, -1.5, 6, 3)]:
		var c := ColorRect.new()
		c.color = Color(1, 0.9, 0.75, 0.8)
		c.position = r.position
		c.size = r.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(c)
	root.add_child(_crosshair)

	Targeting.instance().target_changed.connect(_on_target_changed)
	QuestLog.instance().stats_changed.connect(_refresh_xp)
	_refresh_xp()


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player")
		if _player == null or _player.get("abilities") == null:
			_player = null
			return
		_player.abilities.combat_warning.connect(show_warning)
		_player.class_changed.connect(_on_class_changed)
		for s in _slots:
			s.system = _player.abilities
		_on_class_changed()
		_player.abilities.bar_changed.connect(_refresh_slots)
		_player.abilities.cast_interrupted.connect(_on_cast_interrupted)
		_refresh_xp()
	_p_level.text = str(_player.stats.level)
	_p_bar.max_value = _player.max_health
	_p_bar.value = _player.health
	_p_text.text = "%d / %d" % [ceili(_player.health), int(_player.max_health)]
	var res: ResourcePool = _player.resource
	_p_res.max_value = res.maximum
	_p_res.value = res.current
	_p_res_text.text = "%d / %d" % [int(res.current), int(res.maximum)]
	var t := Targeting.instance().current_target
	var has_t := Targeting.is_hostile(t)          # (a selected NPC: friendly, fixed frame set in _on_target_changed)
	if has_t:
		_t_bar.max_value = t.max_health
		_t_bar.value = t.health
		_t_text.text = "%d / %d" % [ceili(t.health), int(t.max_health)]
		_t_pct.text = "%.0f%%" % (100.0 * t.health / maxf(t.max_health, 1.0))
		_t_level.add_theme_color_override("font_color", DifficultyColors.get_color(t.level, _player.stats.level))
	_sync_target_cast(t if has_t else null)
	var ab: AbilitySystem = _player.abilities
	for i in _slots.size():
		var ability: Ability = ab.slots[i]
		var cd := float(ab.cooldowns[i]) if ability else 0.0
		var frac := clampf(cd / maxf(ability.cooldown, 0.01), 0.0, 1.0) if ability else 0.0
		if ability and ab.gcd_remaining > cd:
			frac = ab.gcd_remaining / ab.gcd_duration()
		var tint := ""
		if ability:
			if not ability.is_unlocked(_player.stats.level):
				tint = "locked"
			elif ability.cost > res.current:
				tint = "resource"
			elif ability.target_type == "enemy" and has_t \
					and (_player as Node3D).global_position.distance_to((t as Node3D).global_position) > ability.cast_range:
				tint = "range"
		_slots[i].set_state(frac, ("%.0f" % ceilf(cd)) if cd > 0.0 else "", tint)
		var attacking := ability != null and ability.type == "auto_attack" and ab.auto_attack_enabled
		_slots[i].set_glow(attacking or ab.active_slot_buffs.has(i) or (ab.is_casting() and ab.active_cast.index == i), attacking)
	# swing timer
	var sw := ab.swing_timer()
	_swing.visible = ab.auto_attack_enabled and float(sw.duration) > 0.0 and GameSettings.instance().get_bool("show_swing_timer")
	if _swing.visible:
		_swing_bar.max_value = sw.duration
		_swing_bar.value = sw.elapsed
		_swing.modulate.a = 0.45 if sw.paused else 1.0
	# cast bar
	if ab.is_casting():
		var a: Ability = ab.active_cast.ability
		_cast.modulate.a = 1.0
		_cast.visible = true
		(_cast_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = a.icon_color.lerp(UIKit.AMBER, 0.35)
		_cast_bar.max_value = ab.cast_duration(a)
		_cast_bar.value = ab.active_cast.elapsed
		_cast_name.text = a.ability_name
		_cast_time.text = "%.1f / %.1f" % [minf(ab.active_cast.elapsed, ab.cast_duration(a)), ab.cast_duration(a)]
	elif _cast.visible and _cast.get_meta(&"interrupted", 0.0) <= 0.0:
		_cast.visible = false
	if _cast.get_meta(&"interrupted", 0.0) > 0.0:
		_cast.set_meta(&"interrupted", float(_cast.get_meta(&"interrupted")) - delta)
		_cast.modulate.a = clampf(float(_cast.get_meta(&"interrupted")) / 0.4, 0.0, 1.0)
	# buffs on you, debuffs you put on the target
	var buffs: Array = []
	for b in ab.buffs:
		var ba: Ability = b.ability
		buffs.append([ba.ability_name, ba.icon_color, b.remaining, "%s\n%s" % [ba.ability_name, ba.description]])
	buffs.append_array(_support_auras(_player))
	_sync_auras(_buff_row, buffs)
	var debuffs: Array = []
	if t and is_instance_valid(t) and not has_t:
		debuffs = _support_auras(t)
	if has_t:
		for d in ab.get_dots_on_target(t):
			debuffs.append([d.ability.ability_name, d.ability.icon_color, d.remaining, "%s\nBurning: damage every %.1fs" % [d.ability.ability_name, d.tick_interval]])
		if t.has_method("control_state"):
			var cs: Dictionary = t.control_state()
			if cs.freeze > 0.0:
				debuffs.append(["Frozen", Color(0.45, 0.7, 1.0), cs.freeze, "Frozen\nCan't move or attack"])
			if cs.root > 0.0:
				debuffs.append(["Rooted", Color(0.45, 0.75, 0.55), cs.root, "Rooted\nCan't move"])
			if cs.slow > 0.0:
				debuffs.append(["Slowed", Color(0.55, 0.8, 1.0), cs.slow, "Slowed\nMove speed -%.0f%%" % (cs.slow_amount * 100.0)])
	_sync_auras(_debuff_row, debuffs)
	_crosshair.visible = false           # free cursor (WoW-style): the mouse is only captured while a button turns the camera


## HoTs (from the player's AbilitySystem) and the absorb shield on `who`, as aura entries.
func _support_auras(who: Node) -> Array:
	var out: Array = []
	for h in _player.abilities.get_hots_on_target(who):
		var ha: Ability = h.ability
		out.append([ha.ability_name, ha.icon_color, h.remaining, "%s\n%s" % [ha.ability_name, ha.description]])
	var sh = who.get("shield")
	if sh is AbsorbShield and sh.is_active():
		out.append(["Shield", Color(0.45, 0.75, 1.0), sh.remaining, "Absorb shield\nAbsorbs %d more damage" % roundi(sh.amount)])
	return out


func _on_class_changed() -> void:
	_p_name.text = String(_player.stats.class_data.get("display_name", "Operator"))
	_p_res_name.text = _player.resource.display_name.to_upper()
	(_p_res.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = _player.resource.color
	_refresh_slots()


## The cast bar's text while it shows ("" when hidden).
## Is the swing timer bar showing (verify scripts)?
func swing_visible() -> bool:
	return _swing.visible


func cast_text() -> String:
	return _cast_name.text if _cast.visible else ""


## Names of the buff / debuff icons shown.
func aura_names(debuffs := false) -> PackedStringArray:
	var out := PackedStringArray()
	for c in (_debuff_row if debuffs else _buff_row).get_children():
		if c.visible:
			out.append(String(c.get_meta(&"aura")))
	return out


func _on_cast_interrupted(ability: Ability, reason: String) -> void:
	_cast.visible = true
	_cast.modulate.a = 1.0
	_cast.set_meta(&"interrupted", 0.9)
	(_cast_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UIKit.HEALTH_ENEMY
	_cast_bar.value = _cast_bar.max_value
	_cast_name.text = "%s: %s" % [ability.ability_name, reason.to_upper()]
	_cast_time.text = ""


## Shows `entries` ([name, colour, seconds left, tooltip]) in `row`, reusing its icons.
func _sync_auras(row: HBoxContainer, entries: Array) -> void:
	while row.get_child_count() < entries.size():
		row.add_child(AuraIcon.new())
	for i in row.get_child_count():
		var icon: AuraIcon = row.get_child(i)
		icon.visible = i < entries.size()
		if icon.visible:
			var e: Array = entries[i]
			icon.show_aura(e[0], e[1], e[2], e[3])
			icon.set_meta(&"aura", e[0])


## The target's cast bar: amber while it casts, red "INTERRUPTED" for a moment after; the debuffs move down under it.
func _sync_target_cast(t: Node) -> void:
	var c: Dictionary = t.cast_progress() if t and t.has_method("cast_progress") else {}
	var casting: bool = c.get("casting", false)
	_t_cast.visible = casting or float(c.get("interrupted", 0.0)) > 0.0
	if _t_cast.visible:
		(_t_cast_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UIKit.AMBER if casting else UIKit.HEALTH_ENEMY
		_t_cast_bar.max_value = maxf(float(c.time), 0.01)
		_t_cast_bar.value = float(c.elapsed) if casting else _t_cast_bar.max_value
		_t_cast_name.text = String(c.name) if casting else "%s: INTERRUPTED" % String(c.name)
	_debuff_row.position.y = 20 + FRAME_SIZE.y + (40 if _t_cast.visible else 6)


## The target cast bar's text while it shows ("" when hidden).
func target_cast_text() -> String:
	return _t_cast_name.text if _t_cast.visible else ""


## An ability warning ("Out of range", "Not ready yet"...): a line in the chat's combat log.
func show_warning(text: String) -> void:
	Chat.instance().combat(text)


## "<Name> [L<level>] | <health>" while a target is shown.
func target_frame_text() -> String:
	return "%s [L%s] | %s" % [_t_name.text, _t_level.text, _t_text.text] if _t_panel.visible else ""


## The XP bar's hover text ("Level X — current/needed (percent)").
func xp_text() -> String:
	return _xp_bar.text()


func _on_target_changed(target: Node) -> void:
	_t_panel.visible = target != null
	if target == null:
		return
	if not Targeting.is_hostile(target):           # an NPC / terminal selected with a left-click
		_t_name.text = String(target.get("display_name"))
		_t_level.text = "--"
		_t_level.add_theme_color_override("font_color", UIKit.TEXT_DIM)
		_t_kind.text = String(target.get("role") if target.get("role") else "terminal").to_upper()
		_t_kind.add_theme_color_override("font_color", UIKit.HEALTH)
		_t_frame.set_trim("")
		(_t_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UIKit.HEALTH
		_t_bar.max_value = 1.0
		_t_bar.value = 1.0
		_t_text.text = ""
		_t_pct.text = ""
		_t_portrait.tint = Color(0.3, 0.5, 0.28)
		_t_portrait.queue_redraw()
		return
	(_t_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UIKit.HEALTH_ENEMY
	_t_name.text = String(target.enemy_name)
	_t_level.text = str(target.level)
	var data := EnemyTypes.get_enemy_data(String(target.get("enemy_type")))
	var category := String(data.get("category", "drone"))
	var rank := "boss" if data.get("boss", false) else ("elite" if data.get("elite", false) else "")
	_t_kind.text = (rank.to_upper() + "  " if rank != "" else "") + category.to_upper()
	_t_kind.add_theme_color_override("font_color", UIKit.BOSS_TRIM if rank == "boss" else (UIKit.ELITE_TRIM if rank == "elite" else UIKit.CYAN))
	_t_frame.set_trim(rank)
	_t_portrait.tint = {"brood": Color(0.45, 0.55, 0.2), "wildlife": Color(0.5, 0.38, 0.26)}.get(category, UIKit.CYAN_DIM)
	_t_portrait.queue_redraw()


func _refresh_slots() -> void:
	if _player == null:
		return
	for i in _slots.size():
		_slots[i].set_ability(_player.abilities.slots[i])


func _refresh_xp() -> void:
	var ql := QuestLog.instance()
	var prog := PlayerStats.xp_progress(ql.xp)
	_xp_bar.set_progress(PlayerStats.level_for_xp(ql.xp), prog.x, prog.y)
	_xp_bar.set_rested(Rested.pool())
	if _rested_tag:
		_rested_tag.visible = Rested.is_rested() or Rested.is_resting()
		_rested_tag.text = "RESTED" if Rested.is_rested() else "RESTING"
	if _p_title:
		_p_title.text = Achievements.title_text()


func _panel(parent: Control, node_name: String, pos: Vector2, size: Vector2, accent: Color) -> Control:
	var p := Control.new()
	p.name = node_name
	p.position = pos
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	UIKit.decorate(p, accent)
	return p


## A small chamfered level plate overlapping the portrait's corner; returns its label.
func _badge(parent: Control, pos: Vector2, color: Color) -> Label:
	var b := Control.new()
	b.name = "LevelBadge"
	b.position = pos
	b.size = Vector2(46, 30)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	var f := UIKit.decorate(b, color, false)
	f.chamfer = 6.0
	f.fill = UIKit.GUNMETAL_DARK
	f.scanlines = false
	f.accent_strip = false
	var l := UIKit.label("1", 20, color, "mono", HORIZONTAL_ALIGNMENT_CENTER)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(l)
	return l


func _put(parent: Control, c: Control, pos: Vector2, size: Vector2) -> Control:
	c.position = pos
	c.size = size
	parent.add_child(c)
	return c
