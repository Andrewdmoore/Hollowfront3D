class_name ChessWindow
extends CanvasLayer
## The chess board view (docs/CHESS.md): sit at one of the Gambit Lounge's tables (Outpost-42's Chess_Table_n, F) and
## this opens over the game. Choose a game:
##   the computer   Easy / Medium / Hard (ChessAI), your colour, an optional clock
##   hot-seat       two players at one screen, taking turns
##   a player       a 1 v 1 challenge (ChessLobby's invite / accept), when there is anyone to challenge -- online play
##                  goes through ChessNet's RPCs; offline there's nobody, and the list says so
## Then the board: click a piece, then a square (dots show where it can go); promotion asks for the piece. The side
## panel has the players and their clocks, the pieces each side has taken, the move list, and Offer draw / Resign /
## Flip / New game. Every move goes through the transport to ChessMatch.submit_move -- the window never moves a piece.
## Access: ChessWindow.instance(); open(table, seat) / close() (Esc). Closing stands you up from the table.

signal closed

const SIZE := Vector2(1180, 760)
const AI_ID := "ai"
const ME := "local"

static var _instance: ChessWindow

var match_ref: ChessMatch
var transport: ChessTransport
var lobby := ChessLobby.new()
var ai: ChessAI
var table := ""
var seat: Node
var level := "medium"
var my_colour := "white"
var minutes := 0.0
var _panel: Panel
var _board: ChessBoardView
var _setup: VBoxContainer
var _game: VBoxContainer
var _status: Label
var _players: Array[Label] = []
var _clocks: Array[Label] = []
var _taken: Array[Control] = []
var _moves: RichTextLabel
var _draw_row: HBoxContainer
var _draw_label: Label
var _promo: HBoxContainer
var _pending_promo := ""
var _thread: Thread
var _thinking := false
var _ai_delay := 0.0
var _level_btns := {}
var _colour_btns := {}
var _clock_btns := {}
var _invite_list: VBoxContainer
var _resign: Button
var _offer: Button


static func instance() -> ChessWindow:
	if _instance == null or not is_instance_valid(_instance):
		_instance = ChessWindow.new()
		_instance.name = "ChessWindow"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)
	return _instance


func _init() -> void:
	layer = 12
	transport = ChessTransport.new(lobby, ME)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)
	_panel = Panel.new()
	_panel.name = "Panel"
	_panel.position = (Vector2(1920, 1080) - SIZE) * 0.5
	_panel.size = SIZE
	_panel.visible = false
	root.add_child(_panel)


func _ready() -> void:
	var content := UIWindow.frame(_panel, "chess", "CHESS  ·  THE GAMBIT LOUNGE", "", UIKit.AMBER, close)
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.add_theme_constant_override("separation", 18)
	content.add_child(h)
	_board = ChessBoardView.new()
	_board.custom_minimum_size = Vector2(680, 680)
	_board.square_clicked.connect(_on_square)
	h.add_child(_board)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(side)
	_build_setup(side)
	_build_game(side)
	_promo = HBoxContainer.new()
	_promo.visible = false
	_promo.add_theme_constant_override("separation", 8)
	_board.add_child(_promo)
	for t in [ChessBoard.QUEEN, ChessBoard.ROOK, ChessBoard.BISHOP, ChessBoard.KNIGHT]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(86, 86)
		b.focus_mode = Control.FOCUS_NONE
		b.name = "Promo_%s" % "nbrq"[t - 2]
		var pic := _PieceIcon.new()
		pic.type = t
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pic)
		b.pressed.connect(_on_promo.bind("nbrq"[t - 2]))
		_promo.add_child(b)
	_show_setup()


# ------------------------------------------------------------------ building the panels

func _button(text: String, cb: Callable, w := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, 38)
	b.pressed.connect(cb)
	return b


func _choice(parent: Control, title: String, opts: Array, store: Dictionary, cb: Callable) -> void:
	parent.add_child(UIKit.label(title, 16, UIKit.TEXT_DIM, "medium"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	for o: Array in opts:
		var b := _button(String(o[1]), cb.bind(o[0]), 110)
		b.toggle_mode = true
		store[o[0]] = b
		row.add_child(b)


func _build_setup(side: VBoxContainer) -> void:
	_setup = VBoxContainer.new()
	_setup.add_theme_constant_override("separation", 10)
	_setup.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_setup)
	_setup.add_child(UIKit.label("PLAY THE COMPUTER", 20, UIKit.AMBER, "head_bold"))
	_choice(_setup, "Difficulty", [["easy", "Easy"], ["medium", "Medium"], ["hard", "Hard"]], _level_btns, _set_level)
	_choice(_setup, "Your pieces", [["white", "White"], ["black", "Black"], ["random", "Random"]], _colour_btns, _set_colour)
	_choice(_setup, "Clock", [[0.0, "None"], [5.0, "5 min"], [10.0, "10 min"]], _clock_btns, _set_clock)
	_setup.add_child(_button("Play the computer", start_ai))
	_setup.add_child(HSeparator.new())
	_setup.add_child(UIKit.label("HOT-SEAT", 20, UIKit.AMBER, "head_bold"))
	var hs := UIKit.label("Two players at this table, taking turns at one screen.", 16, UIKit.TEXT_DIM, "medium")
	hs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_setup.add_child(hs)
	_setup.add_child(_button("Play hot-seat", start_hotseat))
	_setup.add_child(HSeparator.new())
	_setup.add_child(UIKit.label("CHALLENGE A PLAYER", 20, UIKit.AMBER, "head_bold"))
	_invite_list = VBoxContainer.new()
	_setup.add_child(_invite_list)
	_set_level(level)
	_set_colour(my_colour)
	_set_clock(minutes)


func _build_game(side: VBoxContainer) -> void:
	_game = VBoxContainer.new()
	_game.add_theme_constant_override("separation", 8)
	_game.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_game)
	_status = UIKit.label("", 22, UIKit.AMBER, "head_bold")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_game.add_child(_status)
	for i in 2:
		var row := HBoxContainer.new()
		var who := UIKit.label("", 18, UIKit.TEXT, "medium")
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(who)
		var clock := UIKit.label("", 20, UIKit.CYAN, "mono")
		row.add_child(clock)
		_players.append(who)
		_clocks.append(clock)
		var taken := _Taken.new()
		taken.custom_minimum_size = Vector2(0, 30)
		_taken.append(taken)
		_game.add_child(row)
		_game.add_child(taken)
		if i == 0:
			_game.add_child(HSeparator.new())
	_moves = RichTextLabel.new()
	_moves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_moves.scroll_following = true
	_moves.add_theme_font_size_override("normal_font_size", 17)
	_game.add_child(_moves)
	_draw_row = HBoxContainer.new()
	_draw_label = UIKit.label("", 16, UIKit.CYAN, "medium")
	_draw_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_draw_row.add_child(_draw_label)
	_draw_row.add_child(_button("Accept", _answer_draw.bind(true), 90))
	_draw_row.add_child(_button("Decline", _answer_draw.bind(false), 90))
	_game.add_child(_draw_row)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	_offer = _button("Offer draw", offer_draw, 110)
	_resign = _button("Resign", resign, 90)
	row2.add_child(_offer)
	row2.add_child(_resign)
	row2.add_child(_button("Flip", func() -> void:
		_board.flipped = not _board.flipped
		_board.queue_redraw(), 70))
	row2.add_child(_button("New game", _show_setup, 110))
	_game.add_child(row2)


func _set_level(v: String) -> void:
	level = v
	for k: String in _level_btns:
		(_level_btns[k] as Button).button_pressed = k == v


func _set_colour(v: String) -> void:
	my_colour = v
	for k: String in _colour_btns:
		(_colour_btns[k] as Button).button_pressed = k == v


func _set_clock(v: float) -> void:
	minutes = v
	for k: float in _clock_btns:
		(_clock_btns[k] as Button).button_pressed = is_equal_approx(k, v)


# ------------------------------------------------------------------ opening and closing

func is_open() -> bool:
	return _panel.visible


## Opens at table `table_name` (a Chess_Table_n marker), the player sitting on `seat_node` (or null).
func open(table_name := "", seat_node: Node = null) -> void:
	table = table_name
	seat = seat_node
	_panel.visible = true
	_refresh_invites()
	if match_ref == null or match_ref.is_over():
		_show_setup()


func close() -> void:
	if not _panel.visible:
		return
	_panel.visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _panel.visible and event.is_action_pressed("interact"):
		close()
		get_viewport().set_input_as_handled()


func _show_setup() -> void:
	_setup.visible = true
	_game.visible = false
	_promo.visible = false
	_board.selected = -1
	_board.targets.clear()
	_board.queue_redraw()


func _refresh_invites() -> void:
	for c in _invite_list.get_children():
		c.queue_free()
	var others: Array = []
	if Engine.get_main_loop() is SceneTree:
		others = (Engine.get_main_loop() as SceneTree).get_nodes_in_group(&"chess_players")
	var pending := lobby.open_invites_for(ME)
	for inv: Dictionary in pending:
		var row := HBoxContainer.new()
		row.add_child(UIKit.label("%s challenges you" % inv.from, 16, UIKit.CYAN, "medium"))
		row.add_child(_button("Accept", accept_invite.bind(String(inv.id)), 90))
		row.add_child(_button("Decline", func() -> void:
			transport.send_decline(String(inv.id))
			_refresh_invites(), 90))
		_invite_list.add_child(row)
	if others.is_empty() and pending.is_empty():
		var l := UIKit.label("No other players are in the lounge. (Online challenges come with multiplayer.)", 16, UIKit.TEXT_DIM, "medium")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_invite_list.add_child(l)
	for o in others:
		var pid := String(o.get_meta(&"chess_id", o.name))
		_invite_list.add_child(_button("Challenge %s" % pid, func() -> void: transport.send_invite(pid, my_colour, minutes)))


# ------------------------------------------------------------------ starting games

func start_ai(lvl := "", colour := "") -> void:
	if lvl != "":
		level = lvl
	var c := colour if colour != "" else my_colour
	if c == "random":
		c = "white" if randi() % 2 == 0 else "black"
	var m := ChessMatch.new(ME if c == "white" else AI_ID, AI_ID if c == "white" else ME, "ai")
	if minutes > 0.0:
		m.set_clock(minutes)
	ai = ChessAI.new(level)
	_begin(m)
	_board.flipped = c == "black"


func start_hotseat() -> void:
	var m := ChessMatch.new("white", "black", "hotseat")
	if minutes > 0.0:
		m.set_clock(minutes)
	ai = null
	_begin(m)
	_board.flipped = false


func accept_invite(iid: String) -> void:
	var m := lobby.accept(iid, ME)
	if m:
		ai = null
		_begin(m)


func _begin(m: ChessMatch) -> void:
	_wait_thread()
	match_ref = m
	_board.match_ref = m
	m.changed.connect(_refresh)
	m.game_over.connect(_on_over)
	_setup.visible = false
	_game.visible = true
	_promo.visible = false
	_board.selected = -1
	_board.targets.clear()
	_ai_delay = 0.6
	_refresh()


func _on_over(res: String, _why: String) -> void:
	if match_ref and match_ref.mode == "ai" and QuestLog.instance():
		var me := match_ref.side_of(ME)
		if (res == "1-0" and me == 1) or (res == "0-1" and me == -1):
			QuestLog.instance().set_flag("o42_chess_won_" + level)
	_refresh()


# ------------------------------------------------------------------ playing

## Whose input the board takes now: the local player on their turn (hot-seat: always), never the computer.
func _my_turn() -> bool:
	if match_ref == null or match_ref.is_over() or _thinking:
		return false
	if match_ref.mode == "hotseat":
		return true
	return match_ref.side_of(ME) == match_ref.turn()


func _mover() -> String:
	return ME if match_ref.mode != "hotseat" else match_ref.player_of(match_ref.turn())


func _on_square(s: int) -> void:
	if not _my_turn() or _promo.visible:
		return
	var p := match_ref.piece_at(s)
	if _board.selected >= 0 and s in _board.targets:
		var from := _board.selected
		var uci := ChessBoard.name_of(from) + ChessBoard.name_of(s)
		var promo := absi(match_ref.piece_at(from)) == ChessBoard.PAWN and (s / 8 == 7 or s / 8 == 0)
		if promo:
			_pending_promo = uci
			_show_promo(s)
			return
		play(uci)
		return
	if p != 0 and signi(p) == match_ref.turn():
		_board.selected = s
		_board.targets.clear()
		for u in match_ref.targets_from(s):
			var t := ChessBoard.square(u.substr(2, 2))
			if t not in _board.targets:
				_board.targets.append(t)
	else:
		_board.selected = -1
		_board.targets.clear()
	_board.queue_redraw()


func _show_promo(s: int) -> void:
	var r := _board.square_rect(s)
	_promo.visible = true
	_promo.position = Vector2(clampf(r.position.x - 140.0, 0.0, _board.size.x - 380.0), clampf(r.position.y + (r.size.y if r.position.y < 300 else -96.0), 0.0, _board.size.y - 96.0))
	for b in _promo.get_children():
		(b.get_child(0) as _PieceIcon).white = match_ref.turn() == ChessBoard.WHITE
		(b.get_child(0) as Control).queue_redraw()


func _on_promo(letter: String) -> void:
	_promo.visible = false
	if _pending_promo != "":
		play(_pending_promo + letter)
	_pending_promo = ""


## Asks for a move (the local player's): through the transport to the match. Returns the match's answer.
func play(uci: String) -> Dictionary:
	if match_ref == null:
		return {"ok": false, "reason": "no game"}
	var r := transport.send_move(match_ref, uci, _mover())
	_board.selected = -1
	_board.targets.clear()
	if not bool(r.ok):
		_status.text = "Illegal: %s" % r.reason
	_ai_delay = 0.35
	_refresh()
	return r


func resign() -> void:
	if match_ref and not match_ref.is_over():
		transport.send_resign(match_ref, _mover())


func offer_draw() -> void:
	if match_ref == null or match_ref.is_over():
		return
	transport.send_offer_draw(match_ref, _mover())
	if match_ref.mode == "ai" and ai:
		# the computer takes a draw only when it's worse off
		var b := match_ref.board()
		var bal := 0
		for s in 64:
			var p := b.sq[s]
			if p != 0:
				bal += ChessAI.VALUE[absi(p)] * signi(p)
		var ai_side := match_ref.side_of(AI_ID)
		transport.send_answer_draw(match_ref, bal * ai_side < -150, AI_ID)
	_refresh()


func _answer_draw(accept: bool) -> void:
	if match_ref:
		var who := ME if match_ref.mode != "hotseat" else match_ref.player_of(-match_ref.side_of(match_ref.draw_offer))
		transport.send_answer_draw(match_ref, accept, who)


func _process(delta: float) -> void:
	if match_ref == null or match_ref.is_over():
		return
	if match_ref.clock_ms > 0:
		match_ref.tick(int(delta * 1000.0))
		_update_clocks()
	if match_ref.mode == "ai" and match_ref.turn() == match_ref.side_of(AI_ID):
		if _thinking:
			if _thread and not _thread.is_alive():
				var mv: int = _thread.wait_to_finish()
				_thread = null
				_thinking = false
				if mv >= 0 and not match_ref.is_over():
					transport.send_move(match_ref, ChessBoard.uci(mv), AI_ID)
				_refresh()
		else:
			_ai_delay -= delta
			if _ai_delay <= 0.0:
				think_now()


## The computer's move, on a worker thread (its own copy of the board).
func think_now() -> void:
	if _thinking or ai == null:
		return
	_thinking = true
	_status.text = "%s is thinking..." % _name_of(AI_ID)
	var b := match_ref.board()
	_thread = Thread.new()
	_thread.start(ai.choose.bind(b))


func _wait_thread() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	_thinking = false


func _exit_tree() -> void:
	_wait_thread()


# ------------------------------------------------------------------ the side panel

func _name_of(pid: String) -> String:
	if pid == AI_ID:
		return "Computer (%s)" % ChessAI.label(level)
	if pid == ME:
		return "You"
	if pid == "white" or pid == "black":
		return "Player %d (%s)" % [1 if pid == "white" else 2, pid.capitalize()]
	return pid


func _refresh() -> void:
	if match_ref == null:
		return
	var m := match_ref
	if m.is_over():
		_status.text = m.result_text()
	elif not _thinking:
		var who := "White" if m.turn() == ChessBoard.WHITE else "Black"
		_status.text = "%s to move%s" % [who, "  ·  CHECK" if m.in_check() else ""]
	# top row: the side at the top of the board
	var top := ChessBoard.WHITE if _board.flipped else ChessBoard.BLACK
	for i in 2:
		var s := top if i == 0 else -top
		_players[i].text = "%s %s" % ["○" if s == ChessBoard.WHITE else "●", _name_of(m.player_of(s))]
		(_taken[i] as _Taken).pieces = m.captured[s]
		(_taken[i] as _Taken).queue_redraw()
	_update_clocks()
	var rows := m.move_rows()
	_moves.text = "\n".join(rows) + (("\n" + m.result) if m.is_over() else "")
	var offer_to_me := m.draw_offer != "" and (m.mode == "hotseat" or m.draw_offer != ME)
	_draw_row.visible = offer_to_me and not m.is_over()
	_draw_label.text = "%s offers a draw." % _name_of(m.draw_offer) if offer_to_me else ""
	_offer.disabled = m.is_over() or m.draw_offer != ""
	_resign.disabled = m.is_over()
	_board.queue_redraw()


func _update_clocks() -> void:
	if match_ref == null:
		return
	var top := ChessBoard.WHITE if _board.flipped else ChessBoard.BLACK
	for i in 2:
		var s := top if i == 0 else -top
		if match_ref.clock_ms <= 0:
			_clocks[i].text = ""
			continue
		var ms := int(match_ref.time_left[s])
		_clocks[i].text = "%d:%02d" % [ms / 60000, (ms / 1000) % 60]
		_clocks[i].add_theme_color_override("font_color", UIKit.AMBER if s == match_ref.turn() and not match_ref.is_over() else UIKit.TEXT_DIM)


## A piece drawn in a control (the promotion buttons).
class _PieceIcon:
	extends Control
	var type := ChessBoard.QUEEN
	var white := true

	func _draw() -> void:
		ChessBoardView.draw_piece(self, type, white, Rect2(Vector2.ZERO, size).grow(-6))


## The pieces one side has taken, small, in a row.
class _Taken:
	extends Control
	var pieces: Array = []

	func _draw() -> void:
		var sorted := pieces.duplicate()
		sorted.sort_custom(func(a: int, b: int) -> bool: return absi(a) > absi(b))
		var x := 0.0
		for p: int in sorted:
			ChessBoardView.draw_piece(self, absi(p), p > 0, Rect2(Vector2(x, 0), Vector2(28, 28)))
			x += 20.0
