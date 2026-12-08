extends SceneTree
## Chess (docs/CHESS.md): the rules, the computer, the match's one validated entry, the invite flow, the RPC protocol
## (in-process) and the window.
##   perft        leaf counts on the standard test positions (start, "Kiwipete", positions 3-5): castling, en passant,
##                promotions, checks and pins all counted right
##   edge cases   castling through / out of / into check refused, rights lost by king / rook moves and a taken rook;
##                en passant only straight after the double step, and refused when it exposes the king; promotion to
##                all four pieces; fool's mate, a stalemate, the 50-move rule, threefold repetition, dead positions;
##                SAN (disambiguation, checks, mate, castling, promotion)
##   the match    wrong player, wrong turn, illegal moves and moves after the end are refused; resign, draw offers;
##                clocks run out
##   the AI       every level plays only legal moves (each goes through submit_move) and Hard finds a mate in one;
##                a whole game, computer v computer, runs to its end
##   multiplayer  invite / decline / cancel / accept; the server's ChessNet takes a move only from the player whose
##                turn it is (by sender id), sends it to both clients, whose copies stay in step
##   the window   hot-seat through clicks, a promotion through the picker, a game against Easy
## Run: godot --headless --path . -s res://tools/verify_chess.gd    (exit 1 on a FAIL)

const TestEnv := preload("res://tools/test_env.gd")

var _ok := true
var _fails := 0


func _initialize() -> void:
	if not TestEnv.start(self, "verify_chess", ""):
		return
	_run()


func _check(cond: bool, what: String) -> void:
	print("[chess]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
	if not cond:
		_fails += 1


func _run() -> void:
	_perft()
	_rules()
	_match()
	_ai()
	_net()
	await _window()
	print("[chess] %s (%d failed)" % ["ALL OK" if _ok else "FAILED", _fails])
	quit(0 if _ok else 1)


func _perft() -> void:
	print("[chess] perft")
	var cases := [
		[ChessBoard.START_FEN, [20, 400, 8902]],
		["r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", [48, 2039]],
		["8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", [14, 191, 2812]],
		["r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", [6, 264, 9467]],
		["rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", [44, 1486]],
	]
	for c: Array in cases:
		var b := ChessBoard.new(String(c[0]))
		var want: Array = c[1]
		var got := []
		for d in want.size():
			got.append(b.perft(d + 1))
		_check(got == want, "perft %s: %s (want %s)" % [String(c[0]).get_slice(" ", 0).left(22), got, want])
		_check(b.fen() == String(c[0]), "  the position is unchanged after the search")


func _legal(b: ChessBoard, uci: String) -> bool:
	return b.parse_uci(uci) >= 0


func _play(b: ChessBoard, ucis: Array) -> bool:
	for u: String in ucis:
		var m := b.parse_uci(u)
		if m < 0:
			print("[chess]     illegal in sequence: %s at %s" % [u, b.fen()])
			return false
		b.make(m)
	return true


func _rules() -> void:
	print("[chess] rules")
	# castling
	var b := ChessBoard.new("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	_check(_legal(b, "e1g1") and _legal(b, "e1c1"), "both castles open")
	b = ChessBoard.new("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	b.make(b.parse_uci("e1g1"))
	_check(b.sq[6] == ChessBoard.KING and b.sq[5] == ChessBoard.ROOK and b.sq[7] == 0, "O-O puts the rook on f1")
	b.unmake()
	_check(b.fen() == "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1", "and unmakes back")
	b = ChessBoard.new("4k3/8/8/8/8/8/5r2/R3K2R w KQ - 0 1")
	_check(not _legal(b, "e1g1"), "no castling through an attacked square (f1)")
	b = ChessBoard.new("4k3/8/8/8/8/8/6r1/R3K2R w KQ - 0 1")
	_check(not _legal(b, "e1g1") and _legal(b, "e1c1"), "no castling into check (g1); the other side still open")
	b = ChessBoard.new("4k3/8/8/8/8/8/4r3/R3K2R w KQ - 0 1")
	_check(not _legal(b, "e1g1") and not _legal(b, "e1c1"), "no castling out of check")
	b = ChessBoard.new("1r2k3/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	_check(_legal(b, "e1c1"), "queenside allowed with b1 attacked (the king never crosses it)")
	b = ChessBoard.new("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	_play(b, ["h1h2", "a8a7", "h2h1", "a7a8"])
	_check(not _legal(b, "e1g1") and _legal(b, "e1c1"), "a rook that moved loses its castle")
	b = ChessBoard.new("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	_play(b, ["a1a8"])
	_check(not (b.castling & ChessBoard.BQ) and not (b.castling & ChessBoard.WQ), "a taken rook loses its castle (both sides)")
	b = ChessBoard.new("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	_play(b, ["e1e2", "e8e7", "e2e1", "e7e8"])
	_check(not _legal(b, "e1g1") and not _legal(b, "e1c1"), "a king that moved can't castle")
	# en passant
	b = ChessBoard.new("4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1")
	_play(b, ["d7d5"])
	_check(_legal(b, "e5d6"), "en passant straight after the double step")
	b.make(b.parse_uci("e5d6"))
	_check(b.sq[ChessBoard.square("d5")] == 0 and b.sq[ChessBoard.square("d6")] == ChessBoard.PAWN, "the passed pawn is taken")
	b = ChessBoard.new("4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1")
	_play(b, ["d7d5", "e1e2", "e8e7"])
	_check(not _legal(b, "e5d6"), "not a move later")
	b = ChessBoard.new("8/8/8/K2pP2r/8/8/8/4k3 w - d6 0 1")
	_check(not _legal(b, "e5d6"), "not when it bares the king along the rank")
	# promotion
	b = ChessBoard.new("8/P3k3/8/8/8/8/8/4K3 w - - 0 1")
	var promos := 0
	for m in b.legal_moves():
		if ChessBoard.m_promo(m):
			promos += 1
	_check(promos == 4, "promotion offers Q, R, B, N (%d)" % promos)
	_play(b, ["a7a8n"])
	_check(b.sq[56] == ChessBoard.KNIGHT, "an underpromotion to a knight")
	_check(b.parse_uci("a7a8") < 0, "a promotion without its piece isn't a move")
	# the end of the game
	b = ChessBoard.new()
	var mate := ["f2f3", "e7e5", "g2g4", "d8h4"]
	var sans := []
	for u: String in mate:
		var m := b.parse_uci(u)
		sans.append(b.san(m))
		b.make(m)
	_check(b.status() == "checkmate" and sans[3] == "Qh4#", "fool's mate: %s, %s" % [b.status(), " ".join(sans)])
	b = ChessBoard.new("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
	_check(b.status() == "stalemate", "stalemate (%s)" % b.status())
	b = ChessBoard.new("4k3/8/8/8/8/8/R7/4K3 w - - 99 80")
	_check(b.status() == "play", "99 plies: play on")
	_play(b, ["a2a3"])
	_check(b.status() == "fifty", "the 100th quiet ply draws (%s)" % b.status())
	b = ChessBoard.new("6k1/5ppp/8/8/8/8/8/3R2K1 w - - 99 80")
	_play(b, ["d1d8"])
	_check(b.status() == "checkmate", "mate on the 100th ply is still mate (%s)" % b.status())
	b = ChessBoard.new()
	_play(b, ["g1f3", "g8f6", "f3g1", "f6g8", "g1f3", "g8f6", "f3g1"])
	_check(b.status() == "play" and b.repetitions() == 2, "twice: play on")
	_play(b, ["f6g8"])
	_check(b.status() == "threefold", "the third time draws (%s)" % b.status())
	for f: String in ["8/8/4k3/8/8/4K3/8/8 w - - 0 1", "8/8/4k3/8/8/4KN2/8/8 w - - 0 1", "8/8/4k1b1/8/8/4KB2/8/8 w - - 0 1"]:
		_check(ChessBoard.new(f).status() == "material", "dead position %s" % f.get_slice(" ", 0))
	_check(ChessBoard.new("8/8/4kb2/8/8/4KB2/8/8 w - - 0 1").status() == "play", "bishops on different colours play on")
	# SAN
	b = ChessBoard.new("4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	_check(b.san(b.parse_uci("e1c1")) == "O-O-O", "SAN O-O-O")
	b = ChessBoard.new("4k3/8/8/8/8/8/8/R6R w - - 0 1")
	_check(b.san(b.parse_uci("a1d1")) == "Rad1", "SAN Rad1 (%s)" % b.san(b.parse_uci("a1d1")))
	b = ChessBoard.new("4k3/8/R7/8/8/8/8/R3K3 w - - 0 1")
	_check(b.san(b.parse_uci("a1a3")) == "R1a3", "SAN R1a3 (%s)" % b.san(b.parse_uci("a1a3")))
	b = ChessBoard.new("3k4/1P6/8/8/8/8/8/4K3 w - - 0 1")
	_check(b.san(b.parse_uci("b7b8q")) == "b8=Q+", "SAN b8=Q+ (%s)" % b.san(b.parse_uci("b7b8q")))


func _match() -> void:
	print("[chess] the match")
	var m := ChessMatch.new("alice", "bob", "online")
	_check(not m.submit_move("bob", "e7e5").ok, "Black can't move first")
	_check(not m.submit_move("carol", "e2e4").ok, "a stranger can't move")
	_check(not m.submit_move("alice", "e2e5").ok, "an illegal move is refused")
	_check(m.fen() == ChessBoard.START_FEN, "refusals leave the board alone")
	_check(m.submit_move("alice", "e2e4").ok and m.submit_move("bob", "e7e5").ok, "legal moves are played")
	_check(m.offer_draw("alice") and not m.answer_draw("alice", true), "you can't accept your own draw offer")
	_check(m.answer_draw("bob", false) and not m.is_over(), "a declined draw plays on")
	m.offer_draw("bob")
	m.submit_move("alice", "g1f3")
	_check(m.draw_offer == "", "a move withdraws an open offer")
	_check(m.resign("bob") and m.result == "1-0" and m.result_text() == "White wins by resignation", "resigning (%s)" % m.result_text())
	_check(not m.submit_move("bob", "b8c6").ok, "no moves after the end")
	m = ChessMatch.new("a", "b", "online")
	m.offer_draw("a")
	m.answer_draw("b", true)
	_check(m.result == "1/2-1/2" and m.reason == "agreed", "a draw by agreement")
	m = ChessMatch.new("white", "black", "hotseat")
	_check(m.submit_move("local", "e2e4").ok and m.submit_move("local", "e7e5").ok, "hot-seat: the one player moves both sides")
	_check(m.captured[1].is_empty() and m.move_rows() == ["1. e4 e5"], "move list %s" % [m.move_rows()])
	m = ChessMatch.new("a", "b", "online")
	m.set_clock(0.01)
	m.submit_move("a", "e2e4")
	m.tick(700)
	_check(m.result == "1-0" and m.reason == "time", "Black's flag falls (%s %s)" % [m.result, m.reason])
	m = ChessMatch.new("a", "b", "online", "4k2q/8/8/8/8/8/8/4K3 w - - 0 1")
	m.set_clock(0.01)
	m.submit_move("a", "e1e2")
	m.tick(700)
	_check(m.result == "1/2-1/2", "Black (a queen up) out of time against a bare king: a draw (%s)" % m.result)


func _ai() -> void:
	print("[chess] the computer")
	for lvl in ["easy", "medium", "hard"]:
		var m := ChessMatch.new("ai_w", "ai_b", "ai")
		var ai_w := ChessAI.new(lvl, 7)
		var ai_b := ChessAI.new(lvl, 11)
		var bad := 0
		var t0 := Time.get_ticks_msec()
		for ply in 16:
			if m.is_over():
				break
			var who := "ai_w" if m.turn() == ChessBoard.WHITE else "ai_b"
			var mv := (ai_w if who == "ai_w" else ai_b).choose(m.board())
			if not m.submit_move(who, ChessBoard.uci(mv)).ok:
				bad += 1
		_check(bad == 0, "%s: 16 plies, every move legal (%d ms a move)" % [lvl, (Time.get_ticks_msec() - t0) / 16])
	var b := ChessBoard.new("6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1")
	var mv := ChessAI.new("hard", 1).choose(b)
	_check(ChessBoard.uci(mv) == "d1d8", "Hard finds the back-rank mate (%s)" % ChessBoard.uci(mv))
	b = ChessBoard.new("6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1")
	_check(ChessAI.new("medium", 1).choose(b) == mv, "so does Medium")
	var blunders := 0
	for i in 40:
		var e := ChessAI.new("easy", 100 + i)
		var q := ChessBoard.new("4k3/8/8/3q4/8/8/3R4/4K3 w - - 0 1")
		if ChessBoard.uci(e.choose(q)) != "d2d5":
			blunders += 1
	_check(blunders >= 4 and blunders <= 30, "Easy misses a free queen now and then on purpose (%d/40)" % blunders)
	# a whole game: Easy v Easy to the end (the 50-move rule and repetition end every game)
	var g := ChessMatch.new("w", "b", "ai")
	var aw := ChessAI.new("easy", 3)
	var ab := ChessAI.new("easy", 5)
	var plies := 0
	while not g.is_over() and plies < 1500:
		var who := "w" if g.turn() == 1 else "b"
		g.submit_move(who, ChessBoard.uci((aw if who == "w" else ab).choose(g.board())))
		plies += 1
	_check(g.is_over(), "a full game finishes: %s after %d plies" % [g.result_text(), plies])


func _net() -> void:
	print("[chess] invites and the RPC path")
	var lobby := ChessLobby.new()
	var i1 := lobby.invite("2", "3", "white")
	_check(i1 != "" and lobby.invite("3", "2") == "", "an invite; no second one between the same two")
	_check(lobby.accept(i1, "2") == null, "only the invited player accepts")
	_check(lobby.decline(i1, "3") and lobby.accept(i1, "3") == null, "declined: it can't be accepted")
	var i2 := lobby.invite("2", "3", "white")
	_check(lobby.cancel(i2, "2") and not lobby.decline(i2, "3"), "cancelled by the inviter")
	var server := ChessNet.new()
	var c2 := ChessNet.new()
	var c3 := ChessNet.new()
	server.transport.peers = {"2": c2, "3": c3}
	var seen := []
	c3.transport.invite_received.connect(func(inv: Dictionary) -> void: seen.append(inv.id))
	server.fake_sender = "2"
	server.rpc_invite("3", "white", 0.0)
	_check(seen.size() == 1, "player 3 gets the invite")
	server.fake_sender = "3"
	server.rpc_answer_invite(String(seen[0]), true)
	var mid := ""
	for k: String in server.lobby.matches:
		mid = k
	_check(mid != "" and c2.mirrors.has(mid) and c3.mirrors.has(mid), "accepted: the server's game, both clients' copies")
	var rejects := []
	c3.transport.move_rejected.connect(func(_m: String, u: String, why: String) -> void: rejects.append(why))
	server.fake_sender = "3"
	server.rpc_move(mid, "e7e5")
	_check(rejects.size() == 1, "out of turn: refused (%s)" % [rejects])
	server.fake_sender = "2"
	server.rpc_move(mid, "e2e4")
	server.fake_sender = "3"
	server.rpc_move(mid, "e7e5")
	var sm := server.lobby.match_by_id(mid)
	_check(sm.moves.size() == 2 and c2.mirrors[mid].fen() == sm.fen() and c3.mirrors[mid].fen() == sm.fen(), "moves by sender id; both copies in step")
	server.fake_sender = "3"
	server.rpc_resign(mid)
	_check((c2.mirrors[mid] as ChessMatch).result == "1-0", "the resignation reaches the clients")
	for n in [server, c2, c3]:
		n.free()


func _window() -> void:
	print("[chess] the window")
	var w := ChessWindow.instance()
	await process_frame
	await process_frame
	w.open("Chess_Table_1")
	_check(w.is_open(), "it opens")
	w.start_hotseat()
	var click := func(s: String) -> void: w._on_square(ChessBoard.square(s))
	click.call("e2")
	_check(w._board.targets.size() == 2, "a pawn shows its two squares")
	click.call("e4")
	for pair in [["d7", "d5"], ["e4", "d5"], ["c7", "c6"], ["d5", "c6"], ["g8", "f6"], ["c6", "b7"], ["f6", "e4"]]:
		click.call(pair[0])
		click.call(pair[1])
	_check(w.match_ref.moves.size() == 8, "hot-seat clicks played 8 moves (%d)" % w.match_ref.moves.size())
	click.call("b7")
	click.call("a8")
	_check(w._promo.visible, "the promotion picker opens")
	w._on_promo("n")
	_check(w.match_ref.piece_at(ChessBoard.square("a8")) == ChessBoard.KNIGHT, "and promotes to the knight picked")
	w.start_ai("easy", "white")
	click.call("e2")
	click.call("e4")
	for i in 600:
		await process_frame
		if w.match_ref.moves.size() >= 2:
			break
	_check(w.match_ref.moves.size() == 2, "the computer answers (%s)" % [w.match_ref.move_rows()])
	w.resign()
	_check(w.match_ref.result == "0-1", "resigning from the window")
	w.close()
	_check(not w.is_open(), "it closes")
