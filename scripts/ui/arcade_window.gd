class_name ArcadeWindow
extends CanvasLayer
## A Gambit Lounge cabinet's screen (O42Places "arcade"): the game (ArcadeGames) in the shared frame -- A/D or the
## arrows to move, Space to jump / fire, Enter to play again, Esc to walk away -- and its high-score table beside it.
## A score that makes the table goes in with the player's initials (their name's first three letters).

static var _instance: ArcadeWindow

var panel: Control
var game: ArcadeGames.Game
var game_name := ""
var _screen: Control
var _table: VBoxContainer
var _title: Label
var _submitted := false
## Tests drive it with their own keys (and no real input).
var keys_override: Variant = null


static func instance() -> ArcadeWindow:
	if _instance == null or not is_instance_valid(_instance):
		_instance = ArcadeWindow.new()
		_instance.name = "ArcadeWindow"
		(Engine.get_main_loop() as SceneTree).root.add_child(_instance)
	return _instance


func _ready() -> void:
	layer = 8
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.size = Vector2(1100, 640)
	panel.position = (Vector2(1920, 1080) - panel.size) * 0.5
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "arcade", "ARCADE", "", Color(1.0, 0.45, 0.85), close)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 16)
	content.add_child(row)
	_screen = Control.new()
	_screen.name = "Screen"
	_screen.custom_minimum_size = Vector2(760, 540)
	_screen.clip_contents = true
	_screen.draw.connect(_draw_screen)
	row.add_child(_screen)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(side)
	_title = UIKit.label("", 22, UIKit.CYAN, "head_bold")
	side.add_child(_title)
	side.add_child(UIKit.label("HIGH SCORES", 18, UIKit.AMBER, "head_bold"))
	_table = VBoxContainer.new()
	_table.name = "HighScores"
	side.add_child(_table)
	var help := UIKit.label("A / D or arrows: move\nSpace: jump / fire\nEnter: play again\nEsc: leave", 15, UIKit.TEXT_DIM, "medium")
	side.add_child(help)


func open(which: String) -> void:
	game_name = which
	game = ArcadeGames.make(which)
	_submitted = false
	_title.text = which
	_fill_table()
	panel.visible = true
	QuestLog.instance().record_secret("o42_arcade")


func is_open() -> bool:
	return panel.visible


func close() -> void:
	panel.visible = false


func _fill_table() -> void:
	for c in _table.get_children():
		c.queue_free()
	for i_e in ArcadeGames.scores(game_name).size():
		var e: Array = ArcadeGames.scores(game_name)[i_e]
		_table.add_child(UIKit.label("%d.  %s   %d" % [i_e + 1, String(e[0]), int(e[1])], 18, UIKit.TEXT, "medium"))


func _keys() -> Dictionary:
	if keys_override is Dictionary:
		return keys_override
	return {"left": Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT),
		"right": Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT),
		"action": Input.is_key_pressed(KEY_SPACE)}


func _process(delta: float) -> void:
	if not panel.visible or game == null:
		return
	game.step(minf(delta, 0.05), _keys())
	if game.over and not _submitted:
		_submitted = true
		var who := String(CharacterStore.active.get("name", "")).strip_edges()
		var place := ArcadeGames.submit(game_name, who if who != "" else "YOU", game.score)
		QuestLog.instance().notify.emit("%s: %d points%s" % [game_name, game.score, " -- NEW HIGH SCORE (#%d)!" % (place + 1) if place >= 0 else "."], "system")
		if place == 0 and not QuestLog.instance().flags.get("egg:O42_ArcadeKSL", false):
			Secrets.inspect_egg("O42_ArcadeKSL")          # (top of a table: above KSL -- an easter egg)
			QuestLog.instance().notify.emit("KSL = KESSLER SYSTEMS LAB. CONGRATULATIONS, EMPLOYEE.", "story")
		_fill_table()
	_screen.queue_redraw()


func _draw_screen() -> void:
	_screen.draw_rect(Rect2(Vector2.ZERO, _screen.size), Color(0.02, 0.02, 0.05))
	if game:
		game.draw(_screen, Rect2(Vector2.ZERO, _screen.size))


func _unhandled_input(event: InputEvent) -> void:
	if not panel.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			close()
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and game and game.over:
			open(game_name)
		get_viewport().set_input_as_handled()
