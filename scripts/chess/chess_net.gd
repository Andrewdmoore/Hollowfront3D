class_name ChessNet
extends Node
## Online chess, ready for when the game has a multiplayer session (docs/CHESS.md). Not in the game's tree yet: the
## stub is the protocol. The server (peer 1) owns the ChessLobby and every ChessMatch; clients only ask.
##   client -> server   rpc_invite(to, colour, minutes), rpc_answer_invite(invite id, accept), rpc_cancel_invite(id),
##                      rpc_move(match id, uci), rpc_resign(match id), rpc_offer_draw(match id), rpc_answer_draw(id, ok)
##   server -> client   on_invite(invite), on_invite_closed(invite), on_match(match id, white, black),
##                      on_move(match id, uci, fen), on_reject(match id, uci, reason), on_over(match id, result, reason)
## A move is played only by the server's ChessMatch.submit_move(sender, uci) -- the sender is the RPC's peer id,
## never something the client says about itself -- and then sent to both players, who replay it on their copy.
## Peer ids are the player ids (as Strings).

var lobby := ChessLobby.new()
## Clients: their copies of the matches they're in (match id -> ChessMatch), replayed from on_move.
var mirrors := {}
var transport: Transport
## Tests only: who "sent" the RPC being handled (no session in a headless check).
var fake_sender := ""


func _init() -> void:
	name = "ChessNet"
	transport = Transport.new(self)


func _sender() -> String:
	return fake_sender if fake_sender != "" else str(multiplayer.get_remote_sender_id())


func _is_server() -> bool:
	return fake_sender != "" or (multiplayer.has_multiplayer_peer() and multiplayer.is_server())


func _to(peer: String, method: StringName, args: Array) -> void:
	if fake_sender != "" or not multiplayer.has_multiplayer_peer() or not peer.is_valid_int():
		transport.deliver(peer, method, args)       # (in-process: the test's clients)
		return
	callv("rpc_id", [int(peer), method] + args)


# ------------------------------------------------------------------ client -> server

@rpc("any_peer", "call_remote", "reliable")
func rpc_invite(to: String, colour: String, minutes: float) -> void:
	if not _is_server():
		return
	var iid := lobby.invite(_sender(), to, colour, "", minutes)
	if iid != "":
		_to(to, &"on_invite", [lobby.invites[iid]])
		_to(_sender(), &"on_invite", [lobby.invites[iid]])


@rpc("any_peer", "call_remote", "reliable")
func rpc_answer_invite(iid: String, accept: bool) -> void:
	if not _is_server():
		return
	var by := _sender()
	var inv: Dictionary = lobby.invites.get(iid, {})
	if inv.is_empty():
		return
	if accept:
		var m := lobby.accept(iid, by)
		if m:
			m.game_over.connect(func(r: String, w: String) -> void:
				for p in [m.white, m.black]:
					_to(p, &"on_over", [m.id, r, w]))
			for p in [m.white, m.black]:
				_to(p, &"on_match", [m.id, m.white, m.black])
	elif lobby.decline(iid, by):
		_to(String(inv.from), &"on_invite_closed", [inv])


@rpc("any_peer", "call_remote", "reliable")
func rpc_cancel_invite(iid: String) -> void:
	if _is_server():
		var inv: Dictionary = lobby.invites.get(iid, {})
		if lobby.cancel(iid, _sender()):
			_to(String(inv.to), &"on_invite_closed", [inv])


@rpc("any_peer", "call_remote", "reliable")
func rpc_move(match_id: String, uci: String) -> void:
	if not _is_server():
		return
	var m := lobby.match_by_id(match_id)
	if m == null:
		_to(_sender(), &"on_reject", [match_id, uci, "no such game"])
		return
	var r := m.submit_move(_sender(), uci)
	if r.ok:
		for p in [m.white, m.black]:
			_to(p, &"on_move", [match_id, uci, String(r.fen)])
	else:
		_to(_sender(), &"on_reject", [match_id, uci, String(r.reason)])


@rpc("any_peer", "call_remote", "reliable")
func rpc_resign(match_id: String) -> void:
	var m := lobby.match_by_id(match_id)
	if _is_server() and m:
		m.resign(_sender())


@rpc("any_peer", "call_remote", "reliable")
func rpc_offer_draw(match_id: String) -> void:
	var m := lobby.match_by_id(match_id)
	if _is_server() and m and m.offer_draw(_sender()):
		_to(m.player_of(-m.side_of(_sender())), &"on_draw_offer", [match_id, _sender()])


@rpc("any_peer", "call_remote", "reliable")
func rpc_answer_draw(match_id: String, accept: bool) -> void:
	var m := lobby.match_by_id(match_id)
	if _is_server() and m:
		m.answer_draw(_sender(), accept)


# ------------------------------------------------------------------ server -> client

@rpc("authority", "call_remote", "reliable")
func on_invite(inv: Dictionary) -> void:
	transport.invite_received.emit(inv)


@rpc("authority", "call_remote", "reliable")
func on_invite_closed(inv: Dictionary) -> void:
	transport.invite_answered.emit(inv)


@rpc("authority", "call_remote", "reliable")
func on_match(match_id: String, white: String, black: String) -> void:
	var m := ChessMatch.new(white, black, "online")
	m.id = match_id
	mirrors[match_id] = m
	transport.match_started.emit(match_id, white, black)


@rpc("authority", "call_remote", "reliable")
func on_move(match_id: String, uci: String, fen: String) -> void:
	var m: ChessMatch = mirrors.get(match_id)
	if m:
		m.submit_move(m.player_of(m.turn()), uci)
		if m.fen() != fen:
			push_warning("ChessNet: %s out of step after %s" % [match_id, uci])
	transport.move_applied.emit(match_id, uci, fen)


@rpc("authority", "call_remote", "reliable")
func on_reject(match_id: String, uci: String, why: String) -> void:
	transport.move_rejected.emit(match_id, uci, why)


@rpc("authority", "call_remote", "reliable")
func on_draw_offer(match_id: String, by: String) -> void:
	var m: ChessMatch = mirrors.get(match_id)
	if m:
		m.draw_offer = by


@rpc("authority", "call_remote", "reliable")
func on_over(match_id: String, result: String, why: String) -> void:
	var m: ChessMatch = mirrors.get(match_id)
	if m and not m.is_over():
		m._end(result, why)


## The client's side of the wire as a ChessTransport: the same requests as the local one, sent as RPCs to the server.
class Transport:
	extends ChessTransport
	var net: ChessNet
	## In-process delivery for the headless check: peer id -> ChessNet (each test client's own).
	var peers := {}

	func _init(n: ChessNet) -> void:
		super(ChessLobby.new(), "")
		net = n

	func kind() -> String:
		return "rpc"

	func deliver(peer: String, method: StringName, args: Array) -> void:
		var target: ChessNet = peers.get(peer)
		if target:
			target.callv(method, args)

	func _ask(method: StringName, args: Array) -> void:
		if net.multiplayer.has_multiplayer_peer() and not net.multiplayer.is_server():
			net.callv("rpc_id", [1, method] + args)
		else:
			net.callv(method, args)                 # (the server, or the in-process check)

	func send_invite(to: String, colour := "random", minutes := 0.0) -> String:
		_ask(&"rpc_invite", [to, colour, minutes])
		return ""

	func send_accept(iid: String) -> bool:
		_ask(&"rpc_answer_invite", [iid, true])
		return true

	func send_decline(iid: String) -> bool:
		_ask(&"rpc_answer_invite", [iid, false])
		return true

	func send_cancel(iid: String) -> bool:
		_ask(&"rpc_cancel_invite", [iid])
		return true

	func send_move(m: ChessMatch, uci: String, _as_player := "") -> Dictionary:
		_ask(&"rpc_move", [m.id, uci])
		return {"ok": true, "pending": true}

	func send_resign(m: ChessMatch, _as_player := "") -> bool:
		_ask(&"rpc_resign", [m.id])
		return true

	func send_offer_draw(m: ChessMatch, _as_player := "") -> bool:
		_ask(&"rpc_offer_draw", [m.id])
		return true

	func send_answer_draw(m: ChessMatch, accept: bool, _as_player := "") -> bool:
		_ask(&"rpc_answer_draw", [m.id, accept])
		return true
