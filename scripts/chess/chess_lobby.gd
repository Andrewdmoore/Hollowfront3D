class_name ChessLobby
extends RefCounted
## Challenges and the matches they start (docs/CHESS.md). 1 v 1: A invites B, B accepts (or declines, or A cancels);
## accepting makes the ChessMatch, colours as the invite asked ("white", "black" or "random" for the inviter).
## The lobby is the authority's: online, every request reaches it through a ChessTransport (ChessNet's RPCs), and what
## it decides goes back out the same way. Locally (hot-seat, the computer) the window talks to it directly.

signal invited(invite: Dictionary)
signal invite_closed(invite: Dictionary)      # accepted / declined / cancelled
signal match_started(m: ChessMatch)

var invites := {}          # id -> {id, from, to, colour, state, table, minutes}
var matches := {}          # id -> ChessMatch
var _next := 1


## `from` challenges `to`; the invite id, or "" if either is already in a game or has an invite open between them.
func invite(from: String, to: String, colour := "random", table := "", minutes := 0.0) -> String:
	if from == to or from == "" or to == "" or in_game(from) or in_game(to):
		return ""
	for i: Dictionary in invites.values():
		if i.state == "open" and ((i.from == from and i.to == to) or (i.from == to and i.to == from)):
			return ""
	var iid := "inv%d" % _next
	_next += 1
	var inv := {"id": iid, "from": from, "to": to, "colour": colour, "state": "open", "table": table, "minutes": minutes}
	invites[iid] = inv
	invited.emit(inv)
	return iid


## Only the invited player can accept; the match, or null.
func accept(iid: String, by: String) -> ChessMatch:
	var inv: Dictionary = invites.get(iid, {})
	if inv.is_empty() or inv.state != "open" or inv.to != by or in_game(inv.from) or in_game(by):
		return null
	inv.state = "accepted"
	var white_first: bool = inv.colour == "white" or (inv.colour == "random" and randi() % 2 == 0)
	var m := ChessMatch.new(inv.from if white_first else by, by if white_first else inv.from, "online")
	if float(inv.minutes) > 0.0:
		m.set_clock(float(inv.minutes))
	matches[m.id] = m
	m.game_over.connect(func(_r: String, _w: String) -> void: matches.erase(m.id), CONNECT_ONE_SHOT)
	invite_closed.emit(inv)
	match_started.emit(m)
	return m


func decline(iid: String, by: String) -> bool:
	var inv: Dictionary = invites.get(iid, {})
	if inv.is_empty() or inv.state != "open" or inv.to != by:
		return false
	inv.state = "declined"
	invite_closed.emit(inv)
	return true


func cancel(iid: String, by: String) -> bool:
	var inv: Dictionary = invites.get(iid, {})
	if inv.is_empty() or inv.state != "open" or inv.from != by:
		return false
	inv.state = "cancelled"
	invite_closed.emit(inv)
	return true


func in_game(player: String) -> bool:
	for m: ChessMatch in matches.values():
		if not m.is_over() and (m.white == player or m.black == player):
			return true
	return false


func match_by_id(mid: String) -> ChessMatch:
	return matches.get(mid)


func open_invites_for(player: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i: Dictionary in invites.values():
		if i.state == "open" and i.to == player:
			out.append(i)
	return out
