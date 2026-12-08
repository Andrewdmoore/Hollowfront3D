class_name ChessMatch
extends RefCounted
## One game of chess between two players (docs/CHESS.md). The game state lives here and changes ONLY through
## submit_move() (and resign / the draw offer / the clock): it checks who is moving, whose turn it is and that the move
## is legal, then plays it. That one validated entry is the server-authority path: a client asks (ChessNet's
## request_move RPC, or the window directly in local play), the authority's ChessMatch decides, and the result is sent
## back out (move_made). Nothing else may touch the board.
## Players are ids (Strings): a peer id online, "white" / "black" in hot-seat, "ai" for the computer. In hot-seat both
## sides belong to the one local player ("local"), who may move for whichever side is to move.

signal move_made(info: Dictionary)          # {uci, san, by, side, fen, captured (piece or 0), check, ply}
signal game_over(result: String, reason: String)
signal draw_offered(by: String)
signal draw_declined(by: String)
signal changed

const REASONS := {"checkmate": "checkmate", "stalemate": "stalemate", "fifty": "the 50-move rule",
	"threefold": "threefold repetition", "material": "insufficient material", "resign": "resignation",
	"agreed": "agreement", "time": "time"}

var id := ""
var white := ""
var black := ""
## "ai", "hotseat" or "online"
var mode := "ai"
## "*" while playing, else "1-0", "0-1" or "1/2-1/2"
var result := "*"
var reason := ""
var moves: Array[Dictionary] = []
## Pieces taken by each side: {1: [black pieces White took], -1: [...]}
var captured := {1: [], -1: []}
## Who offered a draw (to the other side), "" if none is open.
var draw_offer := ""
## Clocks (ms) per side; clock_ms 0 = untimed.
var clock_ms := 0
var increment_ms := 0
var time_left := {1: 0, -1: 0}
var _board: ChessBoard


func _init(white_id := "white", black_id := "black", match_mode := "hotseat", fen := ChessBoard.START_FEN) -> void:
	white = white_id
	black = black_id
	mode = match_mode
	_board = ChessBoard.new(fen)
	id = "m%d_%d" % [Time.get_ticks_usec(), randi() % 100000]


func set_clock(minutes: float, increment_s := 0.0) -> void:
	clock_ms = int(minutes * 60000.0)
	increment_ms = int(increment_s * 1000.0)
	time_left = {1: clock_ms, -1: clock_ms}


# ------------------------------------------------------------------ reading the game (never changes it)

## A copy of the position (the AI searches it; the window draws it).
func board() -> ChessBoard:
	return _board.copy()


func fen() -> String:
	return _board.fen()


func piece_at(s: int) -> int:
	return _board.sq[s]


func turn() -> int:
	return _board.side


func is_over() -> bool:
	return result != "*"


func in_check() -> bool:
	return _board.in_check()


func king_square(side: int) -> int:
	return _board.kings[0 if side == ChessBoard.WHITE else 1]


## The side `player` plays (1 White, -1 Black), 0 if neither. In hot-seat "local" plays whoever is to move.
func side_of(player: String) -> int:
	if mode == "hotseat" and player == "local":
		return _board.side
	if player == white:
		return ChessBoard.WHITE
	if player == black:
		return ChessBoard.BLACK
	return 0


func player_of(side: int) -> String:
	return white if side == ChessBoard.WHITE else black


## The legal moves (UCI) from square `s` for whoever is to move.
func targets_from(s: int) -> Array[String]:
	var out: Array[String] = []
	for m in _board.legal_moves():
		if ChessBoard.m_from(m) == s:
			out.append(ChessBoard.uci(m))
	return out


func legal_uci() -> Array[String]:
	var out: Array[String] = []
	for m in _board.legal_moves():
		out.append(ChessBoard.uci(m))
	return out


func last_move() -> Dictionary:
	return moves[moves.size() - 1] if not moves.is_empty() else {}


## The move list as "1. e4 e5 2. Nf3 ..." rows.
func move_rows() -> Array[String]:
	var rows: Array[String] = []
	var start_black := not moves.is_empty() and int(moves[0].side) == ChessBoard.BLACK
	var i := 0
	var n := 1
	while i < moves.size():
		if i == 0 and start_black:
			rows.append("%d. ... %s" % [n, moves[0].san])
			i += 1
		else:
			var w: String = moves[i].san
			var b: String = moves[i + 1].san if i + 1 < moves.size() else ""
			rows.append("%d. %s %s" % [n, w, b])
			i += 2
		n += 1
	return rows


# ------------------------------------------------------------------ the one way to move

## Plays `uci` for `player` if the game is on, it's their turn and the move is legal. Returns {ok, reason, san,
## fen}. Every move in every mode comes through here.
func submit_move(player: String, uci_move: String) -> Dictionary:
	if is_over():
		return {"ok": false, "reason": "the game is over"}
	var me := side_of(player)
	if me == 0:
		return {"ok": false, "reason": "%s isn't playing this game" % player}
	if me != _board.side:
		return {"ok": false, "reason": "not your turn"}
	var m := _board.parse_uci(uci_move)
	if m < 0:
		return {"ok": false, "reason": "illegal move %s" % uci_move}
	var san := _board.san(m)
	var cap := _board.sq[ChessBoard.m_to(m)]
	if ChessBoard.m_flag(m) == ChessBoard.FLAG_EP:
		cap = -ChessBoard.PAWN * me
	_board.make(m)
	if cap != 0:
		(captured[me] as Array).append(cap)
	if clock_ms > 0:
		time_left[me] = int(time_left[me]) + increment_ms
	draw_offer = ""
	var info := {"uci": ChessBoard.uci(m), "san": san, "by": player, "side": me, "fen": _board.fen(), "captured": cap,
		"check": _board.in_check(), "ply": moves.size() + 1, "from": ChessBoard.m_from(m), "to": ChessBoard.m_to(m)}
	moves.append(info)
	move_made.emit(info)
	var st := _board.status()
	match st:
		"checkmate":
			_end("1-0" if me == ChessBoard.WHITE else "0-1", "checkmate")
		"stalemate", "fifty", "threefold", "material":
			_end("1/2-1/2", st)
	changed.emit()
	return {"ok": true, "reason": "", "san": san, "fen": info.fen}


func resign(player: String) -> bool:
	var me := side_of(player) if mode != "hotseat" else _board.side
	if is_over() or me == 0:
		return false
	_end("0-1" if me == ChessBoard.WHITE else "1-0", "resign")
	changed.emit()
	return true


## Offers a draw to the other side (one open offer at a time; a move withdraws it).
func offer_draw(player: String) -> bool:
	if is_over() or side_of(player) == 0 or draw_offer != "":
		return false
	draw_offer = player
	draw_offered.emit(player)
	changed.emit()
	return true


## The other side's answer to the open offer.
func answer_draw(player: String, accept: bool) -> bool:
	if draw_offer == "" or is_over():
		return false
	if mode != "hotseat" and (player == draw_offer or side_of(player) == 0):
		return false
	var by := draw_offer
	draw_offer = ""
	if accept:
		_end("1/2-1/2", "agreed")
	else:
		draw_declined.emit(by)
	changed.emit()
	return true


## The clock, run by the authority (the window locally): the side to move loses time; at zero they lose, unless the
## other side can't mate (a draw).
func tick(delta_ms: int) -> void:
	if clock_ms <= 0 or is_over() or moves.is_empty():
		return
	var s := _board.side
	time_left[s] = int(time_left[s]) - delta_ms
	if int(time_left[s]) <= 0:
		time_left[s] = 0
		var b := _board.copy()
		# (no mating material for the other side: a draw on time)
		var other_can := false
		for q in 64:
			var p := b.sq[q]
			if p * -s > 0 and absi(p) != ChessBoard.KING:
				other_can = other_can or absi(p) != ChessBoard.KNIGHT and absi(p) != ChessBoard.BISHOP or _count(b, -s) > 1
		if other_can:
			_end("0-1" if s == ChessBoard.WHITE else "1-0", "time")
		else:
			_end("1/2-1/2", "time")
		changed.emit()


static func _count(b: ChessBoard, side: int) -> int:
	var n := 0
	for q in 64:
		if b.sq[q] * side > 0 and absi(b.sq[q]) != ChessBoard.KING:
			n += 1
	return n


func _end(res: String, why: String) -> void:
	result = res
	reason = why
	draw_offer = ""
	game_over.emit(res, why)


## "White wins by checkmate", "Drawn by threefold repetition"...
func result_text() -> String:
	if result == "*":
		return ""
	var why: String = REASONS.get(reason, reason)
	if result == "1/2-1/2":
		return "Drawn by %s" % why
	return "%s wins by %s" % ["White" if result == "1-0" else "Black", why]


## A snapshot for the wire / a late joiner: the start position and the moves replay to the same state.
func to_dict() -> Dictionary:
	return {"id": id, "white": white, "black": black, "mode": mode, "moves": moves.map(func(m: Dictionary) -> String: return m.uci),
		"result": result, "reason": reason, "fen": _board.fen()}
