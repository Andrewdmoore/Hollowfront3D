class_name HoloCardsWindow
extends CanvasLayer
## A holo-cards table (HoloCards): pick a stake, then Draw / Stand against the dealer. The hands as glowing cards.

static var _instance: HoloCardsWindow

var panel: Control
var cards := HoloCards.new()
var dealer_name := "The Dealer"
var _you: HBoxContainer
var _dealer: HBoxContainer
var _status: Label
var _stakes: HBoxContainer
var _play: HBoxContainer

const COLOURS := {"cyan": Color(0.3, 0.9, 1.0), "amber": Color(1.0, 0.75, 0.25), "magenta": Color(1.0, 0.4, 0.85), "green": Color(0.45, 1.0, 0.55)}
const DEALERS := ["Lucky Ferro", "Madame Quill", "Dex the Dealer", "Old Sorrel"]


static func instance() -> HoloCardsWindow:
	if _instance == null or not is_instance_valid(_instance):
		_instance = HoloCardsWindow.new()
		_instance.name = "HoloCardsWindow"
		(Engine.get_main_loop() as SceneTree).root.add_child(_instance)
	return _instance


func _ready() -> void:
	layer = 8
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.size = Vector2(760, 520)
	panel.position = (Vector2(1920, 1080) - panel.size) * 0.5
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "holocards", "HOLO-CARDS", "", Color(0.3, 0.9, 1.0), close)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 12)
	content.add_child(col)
	col.add_child(UIKit.label("Nearer 21 than the dealer wins. Over 21, you're out. The dealer draws to 17. 21 on the deal pays 3 to 2.", 15, UIKit.TEXT_DIM, "medium"))
	col.add_child(UIKit.label("DEALER", 17, UIKit.AMBER, "head_bold"))
	_dealer = HBoxContainer.new()
	_dealer.name = "DealerHand"
	_dealer.custom_minimum_size.y = 110
	col.add_child(_dealer)
	col.add_child(UIKit.label("YOU", 17, UIKit.CYAN, "head_bold"))
	_you = HBoxContainer.new()
	_you.name = "YourHand"
	_you.custom_minimum_size.y = 110
	col.add_child(_you)
	_status = UIKit.label("", 20, UIKit.TEXT, "head_bold")
	_status.name = "Status"
	col.add_child(_status)
	_stakes = HBoxContainer.new()
	_stakes.add_theme_constant_override("separation", 10)
	col.add_child(_stakes)
	for b: int in HoloCards.BETS:
		var stake := b
		_stakes.add_child(_button("Bet_%d" % b, "DEAL  ·  %d CR" % b, func() -> void: deal(stake)))
	_play = HBoxContainer.new()
	_play.add_theme_constant_override("separation", 10)
	col.add_child(_play)
	_play.add_child(_button("Hit", "DRAW", func() -> void: cards.hit(); _show()))
	_play.add_child(_button("Stand", "STAND", func() -> void: cards.stand(); _show()))


func _button(n: String, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.name = n
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(180, 44)
	b.pressed.connect(cb)
	return b


func open(table: String) -> void:
	dealer_name = DEALERS[(int(table.trim_prefix("HoloCard_Table_")) - 1) % DEALERS.size()] if table.trim_prefix("HoloCard_Table_").is_valid_int() else DEALERS[0]
	cards = HoloCards.new()
	panel.visible = true
	_show()


func is_open() -> bool:
	return panel.visible


func close() -> void:
	panel.visible = false


func deal(stake: int, seed_value := 0) -> bool:
	if not cards.deal(stake, seed_value):
		QuestLog.instance().notify.emit("You need %d Credits to sit in." % stake, "system")
		return false
	_show()
	return true


func _show() -> void:
	var playing := cards.state == "yours"
	_fill(_you, cards.you, false)
	_fill(_dealer, cards.dealer, playing)
	_stakes.visible = not playing
	_play.visible = playing
	var msg := {"idle": "%s shuffles. \"Place your stake.\"" % dealer_name, "yours": "You have %d. Draw or stand?" % HoloCards.total(cards.you),
		"won": "You win %d Credits! (%d against %d)" % [cards.payout, HoloCards.total(cards.you), HoloCards.total(cards.dealer)],
		"blackjack": "21 on the deal! You win %d Credits." % cards.payout,
		"push": "A tie at %d: your stake back." % HoloCards.total(cards.you),
		"lost": ("Bust at %d. " % HoloCards.total(cards.you) if HoloCards.total(cards.you) > HoloCards.TARGET else "%d beats your %d. " % [HoloCards.total(cards.dealer), HoloCards.total(cards.you)]) + "%s takes the pot." % dealer_name}
	_status.text = String(msg.get(cards.state, ""))


func _fill(box: HBoxContainer, hand: Array, hide_second: bool) -> void:
	for c in box.get_children():
		c.queue_free()
	for i in hand.size():
		var p := PanelContainer.new()
		var col: Color = COLOURS.get(String(hand[i][1]), Color.WHITE)
		p.add_theme_stylebox_override("panel", UIKit.box(Color(0.03, 0.05, 0.07, 0.95), col if not (hide_second and i == 1) else UIKit.METAL_DARK, 2, 8.0, 6.0))
		p.custom_minimum_size = Vector2(72, 100)
		var l := UIKit.label("?" if hide_second and i == 1 else str(int(hand[i][0])), 40, col, "head_bold")
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		p.add_child(l)
		box.add_child(p)


func _unhandled_input(event: InputEvent) -> void:
	if panel.visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
