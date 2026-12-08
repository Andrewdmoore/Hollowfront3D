class_name ChessAI
extends RefCounted
## The computer opponent (docs/CHESS.md): negamax minimax with alpha-beta pruning, iterative deepening, captures
## searched to quiet (quiescence), a transposition table and capture-first move ordering; the evaluation is material
## plus piece-square tables. It works on its own copy of the board and only ever answers with a move from the
## position's legal list, which ChessMatch.submit_move checks again.
## Levels:
##   easy     1 ply, no quiescence; a third of its moves are blunders on purpose (a random legal move, or the
##            worst of a few) and the rest are picked with a lot of noise
##   medium   3 plies (iterative deepening, ~1 s), quiescence, a little noise between moves of equal worth
##   hard     up to 5 plies in ~2.5 s, quiescence, no noise

const LEVELS := {
	"easy": {"depth": 1, "quiesce": false, "blunder": 0.33, "noise": 160, "time": 0.4, "label": "Easy"},
	"medium": {"depth": 3, "quiesce": true, "blunder": 0.0, "noise": 12, "time": 1.2, "label": "Medium"},
	"hard": {"depth": 5, "quiesce": true, "blunder": 0.0, "noise": 0, "time": 2.5, "label": "Hard"},
}
const VALUE := [0, 100, 320, 330, 500, 900, 0]
const MATE := 100000
const INF := 1000000

## Piece-square tables (White's view, a8 first row as written; mirrored for Black).
const PST := {
	1: [0, 0, 0, 0, 0, 0, 0, 0, 50, 50, 50, 50, 50, 50, 50, 50, 10, 10, 20, 30, 30, 20, 10, 10, 5, 5, 10, 25, 25, 10, 5, 5,
		0, 0, 0, 20, 20, 0, 0, 0, 5, -5, -10, 0, 0, -10, -5, 5, 5, 10, 10, -20, -20, 10, 10, 5, 0, 0, 0, 0, 0, 0, 0, 0],
	2: [-50, -40, -30, -30, -30, -30, -40, -50, -40, -20, 0, 0, 0, 0, -20, -40, -30, 0, 10, 15, 15, 10, 0, -30,
		-30, 5, 15, 20, 20, 15, 5, -30, -30, 0, 15, 20, 20, 15, 0, -30, -30, 5, 10, 15, 15, 10, 5, -30,
		-40, -20, 0, 5, 5, 0, -20, -40, -50, -40, -30, -30, -30, -30, -40, -50],
	3: [-20, -10, -10, -10, -10, -10, -10, -20, -10, 0, 0, 0, 0, 0, 0, -10, -10, 0, 5, 10, 10, 5, 0, -10,
		-10, 5, 5, 10, 10, 5, 5, -10, -10, 0, 10, 10, 10, 10, 0, -10, -10, 10, 10, 10, 10, 10, 10, -10,
		-10, 5, 0, 0, 0, 0, 5, -10, -20, -10, -10, -10, -10, -10, -10, -20],
	4: [0, 0, 0, 0, 0, 0, 0, 0, 5, 10, 10, 10, 10, 10, 10, 5, -5, 0, 0, 0, 0, 0, 0, -5, -5, 0, 0, 0, 0, 0, 0, -5,
		-5, 0, 0, 0, 0, 0, 0, -5, -5, 0, 0, 0, 0, 0, 0, -5, -5, 0, 0, 0, 0, 0, 0, -5, 0, 0, 0, 5, 5, 0, 0, 0],
	5: [-20, -10, -10, -5, -5, -10, -10, -20, -10, 0, 0, 0, 0, 0, 0, -10, -10, 0, 5, 5, 5, 5, 0, -10, -5, 0, 5, 5, 5, 5, 0, -5,
		0, 0, 5, 5, 5, 5, 0, -5, -10, 5, 5, 5, 5, 5, 0, -10, -10, 0, 5, 0, 0, 0, 0, -10, -20, -10, -10, -5, -5, -10, -10, -20],
	6: [-30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30,
		-30, -40, -40, -50, -50, -40, -40, -30, -20, -30, -30, -40, -40, -30, -30, -20, -10, -20, -20, -20, -20, -20, -20, -10,
		20, 20, 0, 0, 0, 0, 20, 20, 20, 30, 10, 0, 0, 10, 30, 20],
}
## The king in the endgame: to the middle.
const KING_END := [-50, -40, -30, -20, -20, -30, -40, -50, -30, -20, -10, 0, 0, -10, -20, -30, -30, -10, 20, 30, 30, 20, -10, -30,
	-30, -10, 30, 40, 40, 30, -10, -30, -30, -10, 30, 40, 40, 30, -10, -30, -30, -10, 20, 30, 30, 20, -10, -30,
	-30, -30, 0, 0, 0, 0, -30, -30, -50, -30, -30, -30, -30, -30, -30, -50]

var level := "medium"
var rng := RandomNumberGenerator.new()
var nodes := 0
var _deadline := 0
var _stop := false
var _tt := {}
var _b: ChessBoard


func _init(lvl := "medium", seed_value := -1) -> void:
	level = lvl if LEVELS.has(lvl) else "medium"
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


static func label(lvl: String) -> String:
	return String(LEVELS.get(lvl, LEVELS.medium).label)


## The move to play in `board`'s position (an int from board.legal_moves()), or -1 if there is none. The board is
## copied: the caller's is never touched.
func choose(board: ChessBoard) -> int:
	_b = board.copy()
	var legal := _b.legal_moves()
	if legal.is_empty():
		return -1
	if legal.size() == 1:
		return legal[0]
	var cfg: Dictionary = LEVELS[level]
	nodes = 0
	_stop = false
	_tt.clear()
	_deadline = Time.get_ticks_msec() + int(float(cfg.time) * 1000.0)
	# Easy blunders on purpose: now and then any legal move, or the worst of a handful
	if rng.randf() < float(cfg.blunder):
		if rng.randf() < 0.5:
			return legal[rng.randi() % legal.size()]
		var worst := legal[0]
		var worst_v := INF
		for i in mini(4, legal.size()):
			var m := legal[rng.randi() % legal.size()]
			_b.make(m)
			var v := -_eval()
			_b.unmake()
			if v < worst_v:
				worst_v = v
				worst = m
		return worst
	var scored := {}
	var best := legal[0]
	for depth in range(1, int(cfg.depth) + 1):
		var ordered := _order(legal, best)
		var alpha := -INF
		var results := {}
		var exact := {}
		var complete := true
		for m in ordered:
			_b.make(m)
			var v := -_search(depth - 1, -INF, -alpha, 1, bool(cfg.quiesce))
			_b.unmake()
			if _stop:
				complete = false
				break
			results[m] = v
			if v > alpha:
				alpha = v
				exact[m] = true
		if not complete and depth > 1:
			break
		# (only moves that raised alpha have exact scores; the rest are upper bounds, kept out of the noise)
		scored = {}
		for m: int in results:
			if exact.has(m):
				scored[m] = results[m]
		var top := -INF
		for m: int in scored:
			if int(scored[m]) > top:
				top = scored[m]
				best = m
		if absi(top) >= MATE - 100:
			break
	# noise: among moves close to the best, pick one at random (Easy's noise is wide)
	var noise := int(cfg.noise)
	if noise > 0 and not scored.is_empty():
		var top := -INF
		var pick := best
		for m: int in scored:
			var v := int(scored[m]) + rng.randi_range(-noise, noise)
			if v > top:
				top = v
				pick = m
		best = pick
	return best if best in legal else legal[0]


func _order(moves: PackedInt32Array, first := -1) -> PackedInt32Array:
	var keyed := []
	for m in moves:
		var s := 0
		if m == first:
			s = 1000000
		else:
			var cap := absi(_b.sq[ChessBoard.m_to(m)])
			if cap:
				s = 10000 + VALUE[cap] * 10 - VALUE[absi(_b.sq[ChessBoard.m_from(m)])]
			if ChessBoard.m_promo(m):
				s += 9000 + VALUE[ChessBoard.m_promo(m)]
		keyed.append([s, m])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	var out := PackedInt32Array()
	for k: Array in keyed:
		out.append(int(k[1]))
	return out


func _search(depth: int, alpha: int, beta: int, ply: int, quiesce: bool) -> int:
	nodes += 1
	if nodes & 255 == 0 and Time.get_ticks_msec() > _deadline:
		_stop = true
	if _stop:
		return 0
	if _b.halfmove >= 100 or _b.repetitions() >= 2 and ply > 0:
		return 0
	var tt: Array = _tt.get(_b.key, [])
	if not tt.is_empty() and int(tt[0]) >= depth:
		var v: int = tt[1]
		var kind: int = tt[2]
		if kind == 0 or (kind == 1 and v >= beta) or (kind == -1 and v <= alpha):
			return v
	if depth <= 0:
		return _quiesce(alpha, beta, 0) if quiesce else _eval()
	var moves := _b.legal_moves()
	if moves.is_empty():
		return -(MATE - ply) if _b.in_check() else 0
	var a0 := alpha
	var best := -INF
	var best_m := -1
	for m in _order(moves, int(tt[3]) if not tt.is_empty() else -1):
		_b.make(m)
		var v := -_search(depth - 1, -beta, -alpha, ply + 1, quiesce)
		_b.unmake()
		if _stop:
			return 0
		if v > best:
			best = v
			best_m = m
		if v > alpha:
			alpha = v
		if alpha >= beta:
			break
	_tt[_b.key] = [depth, best, 1 if best >= beta else (-1 if best <= a0 else 0), best_m]
	return best


func _quiesce(alpha: int, beta: int, qd: int) -> int:
	nodes += 1
	var stand := _eval()
	if stand >= beta or qd >= 6:
		return stand
	var best := stand
	if stand > alpha:
		alpha = stand
	var me := _b.side
	for m in _order(_b.pseudo_moves(true)):
		_b.make(m)
		if _b.attacked(_b.kings[0 if me == ChessBoard.WHITE else 1], -me):
			_b.unmake()
			continue
		var v := -_quiesce(-beta, -alpha, qd + 1)
		_b.unmake()
		if v >= beta:
			return v
		if v > best:
			best = v
		if v > alpha:
			alpha = v
	return best


## The position's worth for the side to move (centipawns).
func _eval() -> int:
	var score := 0
	var heavy := 0
	for s in 64:
		var p := _b.sq[s]
		if p != 0 and absi(p) != ChessBoard.PAWN and absi(p) != ChessBoard.KING:
			heavy += VALUE[absi(p)]
	var endgame := heavy <= 1300
	for s in 64:
		var p := _b.sq[s]
		if p == 0:
			continue
		var a := absi(p)
		# the tables are written a8-first: White's square s is row (7 - rank), Black's is mirrored
		var idx := (7 - s / 8) * 8 + s % 8 if p > 0 else (s / 8) * 8 + s % 8
		var t: Array = KING_END if a == ChessBoard.KING and endgame else PST[a]
		var v: int = VALUE[a] + int(t[idx])
		score += v if p > 0 else -v
	return score * _b.side
