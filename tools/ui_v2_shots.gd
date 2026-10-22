extends SceneTree
## Screenshots of the HUD overhaul (UI v2) in the outpost test scene, to assets/renders/ui_v2/:
##   hud_full.png              the whole HUD in the plaza: player + target frames (a drone, a buff and debuffs up),
##                             action bar with the ability icons, XP bar, micro-menu, bag slots, chat, minimap
##   window_<id>.png           every window in its shared frame: character (+ proficiencies), spellbook, talents,
##                             quest_log, collections (+ a log in the reading pane), map, bags (a bag equipped),
##                             vendor (Sol), loot, dialogue, wanted_board, settings, social, help, reader
##   icon_sheet.png            every icon tools/build_icons.gd makes, labelled, by folder
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/ui_v2_shots.gd [-- <out_dir>]

const OUT := "res://assets/renders/ui_v2"
const TestEnv := preload("res://tools/test_env.gd")

var _scene: Node3D
var _out := OUT
var _player: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "ui_v2_shots"):
		return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	var sun: DayNightCycle = _scene.get_node("Sun")
	sun.paused = true
	sun.set_hour(15.0)
	_player = _scene.get_node("TestPlayer3D")
	Guard3D.stand_down = true
	var ql := QuestLog.instance()
	# a few things to show: a bag equipped, gear and supplies in the bags, some progress
	ql.bags.add_item(Item.create_consumable("haulers_pack"))
	ql.bags.equip_bag(ql.bags.slots.find(ql.bags.slots.filter(func(s: Variant) -> bool: return s != null and s.effect_type == "bag")[0]))
	for id in ["health_stim", "ration_pack", "patched_satchel", "scrap_wire"]:
		ql.bags.add_item(Item.create_consumable(id))
	for r in [Item.Rarity.FIELD_TESTED, Item.Rarity.RECLAIMED, Item.Rarity.PROTOTYPE]:
		ql.bags.add_item(LootGenerator.generate_item(6, r))
	ql.grant(1800.0, 240)
	Secrets.find_echo(1)
	Secrets.find_echo(4)
	Secrets.find_verse(2)
	ql.accept_quest("lost_cargo")

	# ---- the full HUD: in the plaza, a drone targeted, a buff up and a DoT / slow on the drone
	_player.global_position = Vector3(-2.0, 0.2, -4.0)
	await _frames(20)
	var drone := EnemyDrone.new()
	drone.name = "ShotDrone"
	drone.enemy_type = "sentry_drone"
	drone.level = 3
	drone.position = _player.global_position + Vector3(0.0, 0.0, -9.0)
	_scene.get_node("Enemies").add_child(drone)
	await _frames(10)
	drone.max_health = 400.0
	drone.health = 290.0
	Targeting.instance().select_target(drone)
	var ab: AbilitySystem = _player.abilities
	for a: Ability in ab.known:
		if a.type == "buff":
			ab.add_buff(a)
			break
	if drone.has_method("apply_slow"):
		drone.apply_slow(0.5, 6.0)
	await _frames(30)
	await _shot("hud_full")
	Targeting.instance().clear_target()
	drone.queue_free()

	# ---- the windows
	var sheet = _scene.get_node("CharacterSheet")
	sheet.toggle()
	await _frames(30)
	await _shot("window_character")
	sheet.show_tab("Proficiencies")
	await _frames(5)
	await _shot("window_character_proficiencies")
	sheet.close()
	for pair in [["Spellbook", "window_spellbook"], ["QuestLogPanel", "window_quest_log"], ["ZoneMap", "window_map"]]:
		var w = _scene.get_node(pair[0])
		w.toggle()
		await _frames(10)
		await _shot(pair[1])
		w.close()
	var coll = _scene.get_node("Collections")
	coll.toggle()
	await _frames(5)
	(coll.panel.find_child("Echo_1", true, false) as Button).pressed.emit()
	await _frames(5)
	await _shot("window_collections")
	coll.show_tab("verses")
	await _frames(3)
	await _shot("window_collections_verses")
	coll.close()
	var hud := _scene.get_node("CombatHud")
	for wname in ["TalentsWindow", "SocialWindow", "HelpWindow"]:
		var w = hud.get_node(wname)
		w.toggle()
		await _frames(5)
		await _shot("window_" + String(wname).trim_suffix("Window").to_lower())
		w.close()
	var settings = hud.get_node("SettingsPanel")
	settings.toggle()
	await _frames(5)
	await _shot("window_settings")
	settings.toggle()
	var bags = _scene.get_node("Bags")
	bags.open()
	await _frames(10)
	await _shot("window_bags")
	bags.close()
	# Sol's shop (the bags open beside it)
	var spawner = _scene.get_node("Npcs")
	var sol: Node3D = spawner.spawned.get("NPC_Vendor")
	if sol:
		_player.global_position = sol.global_position - sol.global_basis.z * 1.6 + Vector3.UP * 0.05
		await _frames(10)
		_scene.get_node("ShopWindow").open(sol, "Sol looks up from her ledger.")
		await _frames(10)
		await _shot("window_vendor")
		_scene.get_node("ShopWindow").close()
		bags.close()
		await _frames(5)
	# a conversation
	var mira: Node3D = spawner.spawned.get("NPC_Mira")
	if mira:
		_player.global_position = mira.global_position - mira.global_basis.z * 1.6 + Vector3.UP * 0.05
		await _frames(10)
		Interaction.instance().npc_interacted.emit(mira)
		await _frames(10)
		await _shot("window_dialogue")
		Interaction.instance().close()
		Interaction.instance().force_close.emit()
		await _frames(5)
	var board: Node3D = spawner.spawned.get("NPC_WantedBoard")
	if board:
		_player.global_position = board.global_position - board.global_basis.z * 1.3 + Vector3.UP * 0.05
		await _frames(10)
		Interaction.instance().terminal_interacted.emit(board)
		await _frames(10)
		await _shot("window_wanted_board")
		Interaction.instance().force_close.emit()
		await _frames(5)
	# loot
	var lc := LootCorpse.new()
	lc.setup(Node3D.new(), {"credits": 14, "items": [LootGenerator.generate_item(5, Item.Rarity.RECLAIMED, "primary_weapon", "Blade"),
		Item.create_consumable("health_stim")]}, "Sentry Drone", 0.8, 1.0)
	_scene.add_child(lc)
	lc.global_position = _player.global_position + Vector3(1, 0, 0)
	await _frames(3)
	var lw = _scene.get_node("LootWindow")
	lw.open(lc)
	lw.panel.position = Vector2(760, 380)
	await _frames(5)
	await _shot("window_loot")
	lw.close()
	# the reader
	var e := Secrets.echo(1)
	ReaderPanel.instance().open(String(e.title), "Ash Echo 1 of 12  —  %s" % String(e.get("by", "")), String(e.text))
	await _frames(5)
	await _shot("window_reader")
	ReaderPanel.instance().close()

	# ---- the icon sheet
	await _icon_sheet()
	quit()


func _icon_sheet() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	_scene.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.075, 0.08)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var vb := VBoxContainer.new()
	vb.position = Vector2(40, 30)
	vb.size = Vector2(1840, 1020)
	vb.add_theme_constant_override("separation", 10)
	layer.add_child(vb)
	vb.add_child(UIKit.label("HOLLOWFRONT  ·  HUD ICONS  (tools/build_icons.gd, 64 x 64)", 28, UIKit.AMBER, "head_bold"))
	var BuildIcons = load("res://tools/build_icons.gd")
	for folder in [["abilities", "ABILITIES  ·  red / amber damage, green heal, cyan / blue control & utility, purple spec routes (placeholders)"],
			["status", "BUFFS / DEBUFFS"], ["ui", "MICRO-MENU  ·  BAGS  ·  COLLECTIONS"]]:
		vb.add_child(UIKit.label(String(folder[1]), 18, UIKit.CYAN, "head"))
		var grid := GridContainer.new()
		grid.columns = 14
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 6)
		vb.add_child(grid)
		for icon_name: String in BuildIcons.ICONS:
			var spec: Array = BuildIcons.ICONS[icon_name]
			if spec[2] != folder[0]:
				continue
			var cell := VBoxContainer.new()
			cell.custom_minimum_size = Vector2(118, 0)
			var tr := TextureRect.new()
			tr.texture = load("res://assets/icons/%s/%s.png" % [folder[0], UIIcons.slug(icon_name)])
			tr.custom_minimum_size = Vector2(64, 64)
			tr.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			cell.add_child(tr)
			var l := UIKit.label(icon_name, 14, UIKit.TEXT, "medium", HORIZONTAL_ALIGNMENT_CENTER)
			l.clip_text = true
			cell.add_child(l)
			grid.add_child(cell)
	await _frames(10)
	await _shot("icon_sheet")
	layer.queue_free()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := _out.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("[ui_v2] ", path)
