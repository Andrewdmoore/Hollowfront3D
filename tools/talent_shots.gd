extends SceneTree
## Screenshots of the talent window, spellbook and trainer, to assets/renders/talents/:
##   talents_<class>.png              both trees of each class: a level-40 build (22 points in the first tree, 7 in the
##                                    second) with the last 2 points previewed (unsaved)
##   spellbook_<class>_<tab>.png      every spellbook tab of each class (General, class, both specs, Passives)
##   tooltip_<what>.png               a multi-rank talent part-way (current + next rank), a locked capstone, an ability
##                                    talent, a spec ability in the spellbook (talents applied), Iron Stance
##   trainer_<npc>.png                each class trainer's window
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/talent_shots.gd [-- <out_dir>]

const OUT := "res://assets/renders/talents"
const TestEnv := preload("res://tools/test_env.gd")
const BUILDS := {"soldier": ["vanguard", "starblade"], "operator": ["marksman", "suppressor"], "corpsman": ["plaguebringer", "biosmith"]}
const TRAINERS := {"soldier": "NPC_Kael", "operator": "NPC_Cyrus", "corpsman": "NPC_Iri"}

var _scene: Node3D
var _out := OUT
var _player
var _ql: QuestLog
var _tip_layer: CanvasLayer


func _initialize() -> void:
	if not TestEnv.start(self, "talent_shots"):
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
	Guard3D.stand_down = true
	_ql = QuestLog.instance()
	_player = _scene.get_node("TestPlayer3D")
	_tip_layer = CanvasLayer.new()
	_tip_layer.layer = 120
	root.add_child(_tip_layer)
	var tw: TalentsWindow = get_first_node_in_group(&"talents_window")
	var book = _scene.get_node("Spellbook")
	for cls in BUILDS:
		await _build(cls)
		# the talent window: committed build + a few previewed points
		tw.open()
		await _frames(5)
		var second: String = BUILDS[cls][1]
		for i in 2:
			for n: Dictionary in Talents.tree(second).nodes:
				if tw.preview.can_add(second, String(n.id), 40):
					tw.add_point(second, String(n.id))
					break
		await _frames(5)
		await _shot("talents_%s" % cls)
		if cls == "soldier":
			tw.reset_preview()
			await _talent_tips(tw)
		tw.reset_preview()
		tw.close()
		# the spellbook, every tab
		book.toggle()
		await _frames(5)
		for tab in book.tab_ids():
			book.show_tab(tab)
			await _frames(4)
			await _shot("spellbook_%s_%s" % [cls, tab])
		if cls == "operator":
			book.show_tab("marksman")
			await _frames(3)
			var e = book.entry("Piercing Shot")
			await _tip(e._make_custom_tooltip(""), e, "tooltip_spellbook_piercing_shot")
		book.close()
		# the trainer
		var npc := (_scene.get_node("Npcs") as NpcSpawner).spawned.get(TRAINERS[cls]) as Node
		var trainer: TrainerWindow = get_first_node_in_group(&"trainer_window")
		trainer.open(npc, "Train with %s." % String(npc.display_name))
		await _frames(5)
		await _shot("trainer_%s" % String(TRAINERS[cls]).trim_prefix("NPC_").to_lower())
		trainer.close()
		Interaction.instance().close()
		await _frames(3)
	print("[talent shots] done")
	quit()


## `cls` at level 40: 22 points in its first tree, 9 in the second, every spec trainer ability bought, the class kit
## trained up to level 30 (the trainer still has its last ranks to sell).
func _build(cls: String) -> void:
	_ql.reset()
	_player.set_class(cls)
	_ql.grant(PlayerStats.xp_for_level(40), 5000)
	var t := _ql.talents_for(cls)
	t.reset()
	_fill(t, BUILDS[cls][0], 22)
	_fill(t, BUILDS[cls][1], 7)
	for a: Ability in _player.stats.spec_abilities():
		if a.source == "trainer":
			_ql.trained[cls] = Array(_ql.trained.get(cls, [])) + [a.ability_name]
	_ql.train_class_kit(cls, 30)
	_ql.talents_changed.emit()
	_ql.stats_changed.emit()
	await _frames(3)


## The deepest node open first, ability nodes first (a player chasing the capstone).
func _fill(t: Talents, spec: String, points: int) -> void:
	for i in points:
		var best: Dictionary = {}
		var score := -1
		for n: Dictionary in Talents.tree(spec).nodes:
			if t.can_add(spec, String(n.id), 40) and int(n.tier) * 10 + (5 if n.has("ability") else 0) > score:
				best = n
				score = int(n.tier) * 10 + (5 if n.has("ability") else 0)
		if best.is_empty():
			return
		t.add(spec, String(best.id), 40)


func _talent_tips(tw: TalentsWindow) -> void:
	# a multi-rank node part-way: current and next rank
	var t := tw.preview
	var partial: Dictionary = {}
	for spec in ["vanguard", "starblade"]:
		for n: Dictionary in Talents.tree(spec).nodes:
			if partial.is_empty() and int(n.max_rank) > 1 and t.rank(String(n.id)) == 0 and t.can_add(spec, String(n.id), 40):
				tw.add_point(spec, String(n.id))
				partial = n
	if not partial.is_empty():
		await _frames(2)
		var b := tw.node_button(String(partial.id))
		await _tip(tw.node_tooltip(b.spec, partial), b, "tooltip_talent_next_rank")
	var cap: Dictionary = {}
	for n: Dictionary in Talents.tree("starblade").nodes:
		if int(n.tier) == 8:
			cap = n
	var cb := tw.node_button(String(cap.id))
	await _tip(tw.node_tooltip("starblade", cap), cb, "tooltip_talent_capstone_locked")
	var fort: Dictionary = {}
	for n: Dictionary in Talents.tree("vanguard").nodes:
		if String(n.get("ability", "")) == "Guardian's Call":
			fort = n
	if not fort.is_empty():
		var fb := tw.node_button(String(fort.id))
		await _tip(tw.node_tooltip("vanguard", fort), fb, "tooltip_talent_ability")
	var st := Talents.stance("vanguard")
	var view := tw.tree_view("vanguard")
	await _tip(UIKit.tooltip("%s\n%s" % [st.name, Talents.describe(st, 1)]), view, "tooltip_iron_stance")


## Shows `content` as a tooltip panel beside `anchor`, takes the shot, removes it.
func _tip(content: Control, anchor: Control, name: String) -> void:
	var panel := PanelContainer.new()
	var theme: Theme = load("res://assets/ui/ui_theme.tres")
	panel.theme = theme
	var sb := theme.get_stylebox("panel", "TooltipPanel") if theme.has_stylebox("panel", "TooltipPanel") else UIKit.box(UIKit.GUNMETAL_DARK, UIKit.METAL, 1, 6.0, 10.0)
	panel.add_theme_stylebox_override("panel", sb)
	panel.add_child(content)
	_tip_layer.add_child(panel)
	await _frames(2)
	var r := anchor.get_global_rect()
	var pos := Vector2(r.end.x + 12.0, r.position.y)
	if pos.x + panel.size.x > 1910.0:
		pos.x = r.position.x - panel.size.x - 12.0
	pos.y = clampf(pos.y, 10.0, 1070.0 - panel.size.y)
	panel.position = pos
	await _frames(2)
	await _shot(name)
	panel.queue_free()
	await _frames(1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := _out.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	print("[talent shots] ", path)
