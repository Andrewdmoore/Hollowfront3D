class_name ChessTransport
extends RefCounted
## How a chess client's requests reach the authority's ChessLobby / ChessMatch, and the authority's answers come back
## (docs/CHESS.md). The window only ever talks to a transport:
##   ChessTransport (this, "local")   same process: hot-seat and the computer; calls the lobby and the match directly
##   ChessNet.Transport ("rpc")       online: the same requests as RPCs to the server (ChessNet), answers as RPCs back
## Requests: invite / accept / decline / cancel, move, resign, offer_draw, answer_draw. Answers arrive as the signals
## below (and the match's own move_made / game_over locally).

signal invite_received(invite: Dictionary)
signal invite_answered(invite: Dictionary)
signal match_started(match_id: String, white: String, black: String)
signal move_applied(match_id: String, uci: String, fen: String)
signal move_rejected(match_id: String, uci: String, reason: String)

var lobby: ChessLobby
var me := "local"


func _init(l: ChessLobby = null, player := "local") -> void:
	lobby = l if l else ChessLobby.new()
	me = player
	lobby.invited.connect(func(i: Dictionary) -> void:
		if i.to == me:
			invite_received.emit(i))
	lobby.invite_closed.connect(func(i: Dictionary) -> void: invite_answered.emit(i))
	lobby.match_started.connect(func(m: ChessMatch) -> void: match_started.emit(m.id, m.white, m.black))


func kind() -> String:
	return "local"


func send_invite(to: String, colour := "random", minutes := 0.0) -> String:
	return lobby.invite(me, to, colour, "", minutes)


func send_accept(iid: String) -> bool:
	return lobby.accept(iid, me) != null


func send_decline(iid: String) -> bool:
	return lobby.decline(iid, me)


func send_cancel(iid: String) -> bool:
	return lobby.cancel(iid, me)


## A move request: the authority's match decides (submit_move); the answer comes back as move_applied or move_rejected.
func send_move(m: ChessMatch, uci: String, as_player := "") -> Dictionary:
	var r := m.submit_move(as_player if as_player != "" else me, uci)
	if r.ok:
		move_applied.emit(m.id, uci, String(r.fen))
	else:
		move_rejected.emit(m.id, uci, String(r.reason))
	return r


func send_resign(m: ChessMatch, as_player := "") -> bool:
	return m.resign(as_player if as_player != "" else me)


func send_offer_draw(m: ChessMatch, as_player := "") -> bool:
	return m.offer_draw(as_player if as_player != "" else me)


func send_answer_draw(m: ChessMatch, accept: bool, as_player := "") -> bool:
	return m.answer_draw(as_player if as_player != "" else me, accept)
