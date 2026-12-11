class_name HoloCards
extends RefCounted
## Holo-cards at the Gambit Lounge's tables (HoloCards_Table_n; HoloCardsWindow): you against the table's dealer, for
## Credits. A deck of 40 holo-cards, 1-10 in four colours. Both get two; you draw (hit) as long as you like -- go past
## 21 and you've lost; then the dealer draws to 17. Nearer 21 wins; a tie gives your stake back; 21 with your first two
## cards pays 3 to 2. Plain logic: tests deal with a seed.

const BETS := [5, 10, 25]
const TARGET := 21
const DEALER_STANDS := 17
const COLOURS := ["cyan", "amber", "magenta", "green"]

var rng := RandomNumberGenerator.new()
var deck: Array = []
var you: Array = []
var dealer: Array = []
var bet := 0
var state := "idle"           # idle / yours / won / lost / push / blackjack
var payout := 0


static func total(hand: Array) -> int:
	var t := 0
	for c: Array in hand:
		t += int(c[0])
	return t


## Takes the stake and deals. False if you can't pay it.
func deal(stake: int, seed_value := 0) -> bool:
	var ql := QuestLog.instance()
	if ql.credits < stake or stake <= 0:
		return false
	ql.credits -= stake
	ql.stats_changed.emit()
	bet = stake
	payout = 0
	rng.seed = seed_value if seed_value != 0 else randi()
	deck = []
	for col in COLOURS:
		for v in range(1, 11):
			deck.append([v, col])
	for i in range(deck.size() - 1, 0, -1):          # (shuffled with our own rng: a seed deals the same hands)
		var j := rng.randi_range(0, i)
		var tmp: Variant = deck[i]
		deck[i] = deck[j]
		deck[j] = tmp
	you = [deck.pop_back(), deck.pop_back()]
	dealer = [deck.pop_back(), deck.pop_back()]
	state = "yours"
	if total(you) == TARGET:
		_settle("blackjack")
	return true


func hit() -> void:
	if state != "yours":
		return
	you.append(deck.pop_back())
	if total(you) > TARGET:
		_settle("lost")
	elif total(you) == TARGET:
		stand()


func stand() -> void:
	if state != "yours":
		return
	while total(dealer) < DEALER_STANDS:
		dealer.append(deck.pop_back())
	var y := total(you)
	var d := total(dealer)
	_settle("won" if d > TARGET or y > d else ("push" if y == d else "lost"))


func _settle(how: String) -> void:
	state = how
	match how:
		"blackjack":
			payout = bet + int(bet * 1.5)
		"won":
			payout = bet * 2
		"push":
			payout = bet
		_:
			payout = 0
	if payout > 0:
		var ql := QuestLog.instance()
		ql.credits += payout
		ql.stats_changed.emit()
	QuestLog.instance().record_secret("o42_holocards")
	if how in ["won", "blackjack"]:
		QuestLog.instance().set_flag("o42_holocards_won", int(QuestLog.instance().flags.get("o42_holocards_won", 0)) + 1)


func hand_text(hand: Array, hide_second := false) -> String:
	var parts: Array[String] = []
	for i in hand.size():
		parts.append("??" if hide_second and i == 1 else "%d %s" % [int(hand[i][0]), String(hand[i][1]).to_upper()])
	return "  ".join(parts)
