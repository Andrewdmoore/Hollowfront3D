class_name ChessBoard
extends RefCounted
## Chess rules (docs/CHESS.md): the position, every legal move, and the game's end. Pure data, no nodes: ChessMatch
## owns one and is the only thing that moves its pieces in play; ChessAI searches on copies.
##   squares    0..63, a1 = 0, h1 = 7, a8 = 56; a piece is +type for White, -type for Black (PAWN..KING), 0 empty
##   moves      ints: from | to << 6 | promotion type << 12 | flag << 16 (FLAG_DOUBLE, FLAG_EP, FLAG_CASTLE)
##   the rules  castling (not out of, through or into check; rights lost when the king or that rook moves or the rook
##              is taken), en passant (only the move straight after the double step, never exposing the king),
##              promotion (to Q, R, B or N), check, checkmate, stalemate, the 50-move rule (100 plies without a pawn
##              move or a capture: drawn at once), threefold repetition (same position, same side to move, same
##              castling and en passant rights: drawn at once), dead positions (K v K, K+minor v K, K+B v K+B same
##              colour squares)
## position_key() is a Zobrist hash (repetition, and ChessAI's transposition table).

const PAWN := 1
const KNIGHT := 2
const BISHOP := 3
const ROOK := 4
const QUEEN := 5
const KING := 6
const WHITE := 1
const BLACK := -1
const FLAG_DOUBLE := 1
const FLAG_EP := 2
const FLAG_CASTLE := 3
const START_FEN := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
const LETTERS := ["", "P", "N", "B", "R", "Q", "K"]
const FILES := "abcdefgh"

## castling rights: bits
const WK := 1
const WQ := 2
const BK := 4
const BQ := 8

static var _ready_tables := false
static var _rays: Array = []          # [square][direction 0..7] -> PackedInt32Array, rook directions 0..3
static var _knight: Array = []        # [square] -> PackedInt32Array
static var _king: Array = []
static var _pawn_from: Array = []     # [0 white / 1 black][square] -> squares a pawn of that colour attacks it from
static var _castle_keep := PackedInt32Array()   # [square] -> rights kept when a piece leaves / lands there
static var _zob := PackedInt64Array()
static var _zob_side := 0
static var _zob_castle := PackedInt64Array()
static var _zob_ep := PackedInt64Array()

var sq := PackedInt32Array()
var side := WHITE
var castling := 15
var ep := -1                          # the square a pawn may capture onto en passant, -1 none
var halfmove := 0
var fullmove := 1
var kings := PackedInt32Array([4, 60])
var key := 0
var history := PackedInt64Array()     # position keys, the current one last
var _undo: Array = []


func _init(fen := START_FEN) -> void:
	_tables()
	load_fen(fen)


# ------------------------------------------------------------------ tables

static func _tables() -> void:
	if _ready_tables:
		return
	_ready_tables = true
	var dirs := [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	var kn := [Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2), Vector2i(-1, -2), Vector2i(-2, -1),
		Vector2i(-2, 1), Vector2i(-1, 2)]
	_pawn_from = [[], []]
	_castle_keep.resize(64)
	for s in 64:
		var f := s % 8
		var r := s / 8
		var rays := []
		for d: Vector2i in dirs:
			var ray := PackedInt32Array()
			var x := f + d.x
			var y := r + d.y
			while x >= 0 and x < 8 and y >= 0 and y < 8:
				ray.append(y * 8 + x)
				x += d.x
				y += d.y
			rays.append(ray)
		_rays.append(rays)
		var k := PackedInt32Array()
		for d: Vector2i in kn:
			if f + d.x >= 0 and f + d.x < 8 and r + d.y >= 0 and r + d.y < 8:
				k.append((r + d.y) * 8 + f + d.x)
		_knight.append(k)
		var kg := PackedInt32Array()
		for d: Vector2i in dirs:
			if f + d.x >= 0 and f + d.x < 8 and r + d.y >= 0 and r + d.y < 8:
				kg.append((r + d.y) * 8 + f + d.x)
		_king.append(kg)
		# a white pawn attacks s from one rank below, a black one from one above
		for c in 2:
			var dy := -1 if c == 0 else 1
			var from := PackedInt32Array()
			for dx in [-1, 1]:
				if f + dx >= 0 and f + dx < 8 and r + dy >= 0 and r + dy < 8:
					from.append((r + dy) * 8 + f + dx)
			(_pawn_from[c] as Array).append(from)
		_castle_keep[s] = 15
	_castle_keep[0] = 15 & ~WQ
	_castle_keep[7] = 15 & ~WK
	_castle_keep[4] = 15 & ~(WK | WQ)
	_castle_keep[56] = 15 & ~BQ
	_castle_keep[63] = 15 & ~BK
	_castle_keep[60] = 15 & ~(BK | BQ)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5EED_C4E55
	var r64 := func() -> int: return (rng.randi() << 32) ^ rng.randi() ^ (rng.randi() << 16)
	_zob.resize(13 * 64)
	for i in 13 * 64:
		_zob[i] = r64.call()
	_zob_side = r64.call()
	_zob_castle.resize(16)
	for i in 16:
		_zob_castle[i] = r64.call()
	_zob_ep.resize(8)
	for i in 8:
		_zob_ep[i] = r64.call()


static func _z(p: int, s: int) -> int:
	return _zob[(p + 6) * 64 + s]


# ------------------------------------------------------------------ FEN

func load_fen(fen: String) -> bool:
	var parts := fen.strip_edges().split(" ", false)
	if parts.size() < 4:
		return false
	sq = PackedInt32Array()
	sq.resize(64)
	var rank := 7
	var file := 0
	for ch in parts[0]:
		if ch == "/":
			rank -= 1
			file = 0
		elif ch.is_valid_int():
			file += int(ch)
		else:
			var t := "pnbrqk".find(ch.to_lower()) + 1
			if t == 0 or rank < 0 or file > 7:
				return false
			sq[rank * 8 + file] = t if ch == ch.to_upper() else -t
			if t == KING:
				kings[0 if ch == ch.to_upper() else 1] = rank * 8 + file
			file += 1
	side = WHITE if parts[1] == "w" else BLACK
	castling = 0
	for ch in parts[2]:
		castling |= {"K": WK, "Q": WQ, "k": BK, "q": BQ}.get(ch, 0)
	ep = -1 if parts[3] == "-" else square(parts[3])
	halfmove = int(parts[4]) if parts.size() > 4 else 0
	fullmove = int(parts[5]) if parts.size() > 5 else 1
	_undo.clear()
	key = _full_key()
	history = PackedInt64Array([key])
	return true


func fen() -> String:
	var rows := []
	for r in range(7, -1, -1):
		var row := ""
		var empty := 0
		for f in 8:
			var p := sq[r * 8 + f]
			if p == 0:
				empty += 1
				continue
			if empty:
				row += str(empty)
				empty = 0
			var l: String = "pnbrqk"[absi(p) - 1]
			row += l.to_upper() if p > 0 else l
		if empty:
			row += str(empty)
		rows.append(row)
	var c := ""
	for pair in [[WK, "K"], [WQ, "Q"], [BK, "k"], [BQ, "q"]]:
		if castling & int(pair[0]):
			c += String(pair[1])
	return "%s %s %s %s %d %d" % ["/".join(rows), "w" if side == WHITE else "b", c if c != "" else "-",
		name_of(ep) if ep >= 0 else "-", halfmove, fullmove]


static func square(s: String) -> int:
	if s.length() != 2:
		return -1
	var f := FILES.find(s[0])
	var r := int(s[1]) - 1
	return r * 8 + f if f >= 0 and r >= 0 and r < 8 and s[1].is_valid_int() else -1


static func name_of(s: int) -> String:
	return FILES[s % 8] + str(s / 8 + 1)


func piece_at(s: int) -> int:
	return sq[s]


func copy() -> ChessBoard:
	var b := ChessBoard.new(fen())
	b.history = history.duplicate()
	return b


# ------------------------------------------------------------------ keys

## The hash of everything that makes a position the same for repetition: pieces, side, castling rights, and an en
## passant square only when a capture there is actually on (a pawn of the side to move beside the pawn).
func _full_key() -> int:
	var k := 0
	for s in 64:
		if sq[s] != 0:
			k ^= _z(sq[s], s)
	if side == BLACK:
		k ^= _zob_side
	k ^= _zob_castle[castling]
	if _ep_live():
		k ^= _zob_ep[ep % 8]
	return k


func _ep_live() -> bool:
	if ep < 0:
		return false
	for f: int in _pawn_from[0 if side == WHITE else 1][ep]:
		if sq[f] == PAWN * side:
			return true
	return false


func position_key() -> int:
	return key


# ------------------------------------------------------------------ moves

static func encode(from: int, to: int, promo := 0, flag := 0) -> int:
	return from | (to << 6) | (promo << 12) | (flag << 16)


static func m_from(m: int) -> int:
	return m & 63


static func m_to(m: int) -> int:
	return (m >> 6) & 63


static func m_promo(m: int) -> int:
	return (m >> 12) & 15


static func m_flag(m: int) -> int:
	return (m >> 16) & 15


static func uci(m: int) -> String:
	var s := name_of(m_from(m)) + name_of(m_to(m))
	if m_promo(m):
		s += "nbrq"[m_promo(m) - 2]
	return s


## Is square `s` attacked by side `by`?
func attacked(s: int, by: int) -> bool:
	for f: int in _pawn_from[0 if by == WHITE else 1][s]:
		if sq[f] == PAWN * by:
			return true
	for f: int in _knight[s]:
		if sq[f] == KNIGHT * by:
			return true
	for f: int in _king[s]:
		if sq[f] == KING * by:
			return true
	var rays: Array = _rays[s]
	for d in 8:
		for t: int in rays[d]:
			var p := sq[t]
			if p == 0:
				continue
			if p * by > 0:
				var a := absi(p)
				if a == QUEEN or (a == ROOK and d < 4) or (a == BISHOP and d >= 4):
					return true
			break
	return false


func in_check(who := 0) -> bool:
	var c := side if who == 0 else who
	return attacked(kings[0 if c == WHITE else 1], -c)


## Every move by the side to move, ignoring checks.
func pseudo_moves(captures_only := false) -> PackedInt32Array:
	var out := PackedInt32Array()
	var me := side
	for s in 64:
		var p := sq[s]
		if p * me <= 0:
			continue
		var a := absi(p)
		match a:
			PAWN:
				var fwd := 8 * me
				var r := s / 8
				var last := 7 if me == WHITE else 0
				var home := 1 if me == WHITE else 6
				var t := s + fwd
				if not captures_only and t >= 0 and t < 64 and sq[t] == 0:
					if t / 8 == last:
						for pr in [QUEEN, ROOK, BISHOP, KNIGHT]:
							out.append(encode(s, t, pr))
					else:
						out.append(encode(s, t))
						if r == home and sq[t + fwd] == 0:
							out.append(encode(s, t + fwd, 0, FLAG_DOUBLE))
				elif captures_only and t >= 0 and t < 64 and sq[t] == 0 and t / 8 == last:
					out.append(encode(s, t, QUEEN))
				for df in [-1, 1]:
					var f: int = s % 8 + df
					if f < 0 or f > 7:
						continue
					var c: int = s + fwd + df
					if c < 0 or c >= 64:
						continue
					if sq[c] * me < 0:
						if c / 8 == last:
							for pr in [QUEEN, ROOK, BISHOP, KNIGHT]:
								out.append(encode(s, c, pr))
						else:
							out.append(encode(s, c))
					elif c == ep:
						out.append(encode(s, c, 0, FLAG_EP))
			KNIGHT:
				for t: int in _knight[s]:
					if sq[t] * me <= 0 and (not captures_only or sq[t] != 0):
						out.append(encode(s, t))
			KING:
				for t: int in _king[s]:
					if sq[t] * me <= 0 and (not captures_only or sq[t] != 0):
						out.append(encode(s, t))
				if not captures_only:
					_castles(s, out)
			_:
				var rays: Array = _rays[s]
				var d0 := 4 if a == BISHOP else 0
				var d1 := 4 if a == ROOK else 8
				for d in range(d0, d1):
					for t: int in rays[d]:
						var q := sq[t]
						if q == 0:
							if not captures_only:
								out.append(encode(s, t))
							continue
						if q * me < 0:
							out.append(encode(s, t))
						break
	return out


func _castles(s: int, out: PackedInt32Array) -> void:
	var me := side
	var home := 4 if me == WHITE else 60
	if s != home or attacked(s, -me):
		return
	var k_right := WK if me == WHITE else BK
	var q_right := WQ if me == WHITE else BQ
	if castling & k_right and sq[s + 1] == 0 and sq[s + 2] == 0 and sq[s + 3] == ROOK * me \
			and not attacked(s + 1, -me) and not attacked(s + 2, -me):
		out.append(encode(s, s + 2, 0, FLAG_CASTLE))
	if castling & q_right and sq[s - 1] == 0 and sq[s - 2] == 0 and sq[s - 3] == 0 and sq[s - 4] == ROOK * me \
			and not attacked(s - 1, -me) and not attacked(s - 2, -me):
		out.append(encode(s, s - 2, 0, FLAG_CASTLE))


func legal_moves() -> PackedInt32Array:
	var out := PackedInt32Array()
	var me := side
	for m in pseudo_moves():
		make(m)
		if not attacked(kings[0 if me == WHITE else 1], -me):
			out.append(m)
		unmake()
	return out


func is_legal(m: int) -> bool:
	return m in legal_moves()


## The legal move a UCI string names ("e2e4", "e7e8q"), or -1.
func parse_uci(s: String) -> int:
	s = s.strip_edges().to_lower()
	if s.length() < 4:
		return -1
	var f := square(s.substr(0, 2))
	var t := square(s.substr(2, 2))
	var pr := "nbrq".find(s[4]) + 2 if s.length() > 4 else 0
	if s.length() > 4 and pr < 2:
		return -1
	for m in legal_moves():
		if m_from(m) == f and m_to(m) == t and m_promo(m) == pr:
			return m
	return -1


func make(m: int) -> void:
	var f := m_from(m)
	var t := m_to(m)
	var fl := m_flag(m)
	var p := sq[f]
	var cap := sq[t]
	var cap_sq := t
	_undo.append([m, cap, castling, ep, halfmove, key])
	var me := side
	sq[f] = 0
	if fl == FLAG_EP:
		cap_sq = t - 8 * me
		cap = sq[cap_sq]
		sq[cap_sq] = 0
		(_undo[_undo.size() - 1] as Array)[1] = cap
	sq[t] = m_promo(m) * me if m_promo(m) else p
	if fl == FLAG_CASTLE:
		if t > f:
			sq[f + 1] = sq[f + 3]
			sq[f + 3] = 0
		else:
			sq[f - 1] = sq[f - 4]
			sq[f - 4] = 0
	if absi(p) == KING:
		kings[0 if me == WHITE else 1] = t
	castling &= _castle_keep[f] & _castle_keep[t]
	ep = (f + t) / 2 if fl == FLAG_DOUBLE else -1
	halfmove = 0 if absi(p) == PAWN or cap != 0 else halfmove + 1
	if me == BLACK:
		fullmove += 1
	side = -me
	key = _full_key()
	history.append(key)


func unmake() -> void:
	if _undo.is_empty():
		return
	var u: Array = _undo.pop_back()
	var m: int = u[0]
	var f := m_from(m)
	var t := m_to(m)
	var fl := m_flag(m)
	side = -side
	var me := side
	var p := sq[t]
	if m_promo(m):
		p = PAWN * me
	sq[f] = p
	sq[t] = 0
	if fl == FLAG_EP:
		sq[t - 8 * me] = u[1]
	else:
		sq[t] = u[1]
	if fl == FLAG_CASTLE:
		if t > f:
			sq[f + 3] = sq[f + 1]
			sq[f + 1] = 0
		else:
			sq[f - 4] = sq[f - 1]
			sq[f - 1] = 0
	if absi(p) == KING:
		kings[0 if me == WHITE else 1] = f
	castling = u[2]
	ep = u[3]
	halfmove = u[4]
	key = u[5]
	if me == BLACK:
		fullmove -= 1
	history.resize(history.size() - 1)


## A null move for search (pass the turn); undo with unmake_null.
func make_null() -> void:
	_undo.append([-1, 0, castling, ep, halfmove, key])
	ep = -1
	side = -side
	key = _full_key()


func unmake_null() -> void:
	var u: Array = _undo.pop_back()
	side = -side
	ep = u[3]
	key = u[5]


# ------------------------------------------------------------------ the end of the game

## How many times the current position has stood (this occurrence included), since the last pawn move or capture.
func repetitions() -> int:
	var n := 0
	var i := history.size() - 1
	var stop := maxi(0, history.size() - 1 - halfmove)
	while i >= stop:
		if history[i] == key:
			n += 1
		i -= 2
	return n


## No sequence of legal moves can mate: K v K, K + one minor v K, K + bishops v K + bishops all on one colour.
func insufficient() -> bool:
	var minors := []
	for s in 64:
		var a := absi(sq[s])
		if a == PAWN or a == ROOK or a == QUEEN:
			return false
		if a == KNIGHT or a == BISHOP:
			minors.append([a, s])
	if minors.size() <= 1:
		return true
	for mn: Array in minors:
		if mn[0] != BISHOP:
			return false
	var colour := -1
	for mn: Array in minors:
		var c := (int(mn[1]) % 8 + int(mn[1]) / 8) % 2
		if colour >= 0 and c != colour:
			return false
		colour = c
	return true


## "play", or how the game ended: checkmate, stalemate, fifty (50 moves each without a pawn move or capture),
## threefold, material (a dead position).
func status() -> String:
	if legal_moves().is_empty():
		return "checkmate" if in_check() else "stalemate"
	if halfmove >= 100:
		return "fifty"
	if repetitions() >= 3:
		return "threefold"
	if insufficient():
		return "material"
	return "play"


# ------------------------------------------------------------------ notation

## Standard algebraic notation of legal move `m` in the current position ("Nbd7", "exd6", "e8=Q+", "O-O-O#").
func san(m: int) -> String:
	var f := m_from(m)
	var t := m_to(m)
	var p := absi(sq[f])
	var s := ""
	if m_flag(m) == FLAG_CASTLE:
		s = "O-O" if t > f else "O-O-O"
	else:
		var capture := sq[t] != 0 or m_flag(m) == FLAG_EP
		if p == PAWN:
			if capture:
				s = FILES[f % 8] + "x"
			s += name_of(t)
			if m_promo(m):
				s += "=" + LETTERS[m_promo(m)]
		else:
			s = LETTERS[p]
			var same_file := false
			var same_rank := false
			var other := false
			for o in legal_moves():
				if o != m and m_to(o) == t and absi(sq[m_from(o)]) == p:
					other = true
					if m_from(o) % 8 == f % 8:
						same_file = true
					if m_from(o) / 8 == f / 8:
						same_rank = true
			if other:
				if not same_file:
					s += FILES[f % 8]
				elif not same_rank:
					s += str(f / 8 + 1)
				else:
					s += name_of(f)
			if capture:
				s += "x"
			s += name_of(t)
	make(m)
	if in_check():
		s += "#" if legal_moves().is_empty() else "+"
	unmake()
	return s


## Leaf count to `depth` (move generation's standard check: tools/verify_chess.gd).
func perft(depth: int) -> int:
	if depth == 0:
		return 1
	var moves := legal_moves()
	if depth == 1:
		return moves.size()
	var n := 0
	for m in moves:
		make(m)
		n += perft(depth - 1)
		unmake()
	return n
