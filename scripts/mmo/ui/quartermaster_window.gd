class_name QuartermasterWindow
extends MmoWindow
## A faction quartermaster's rewards (Reputation): opened from their conversation's REWARDS button. Your standing at
## the top; a row per reward -- its kind, name (in its rarity's colour for gear), the rank it needs (green when you have
## it, red when not), the price and BUY (disabled until you can). Hovering a gear row shows its tooltip.

const W := 760.0
const H := 640.0
var faction := ""
var _who: Node3D
var _head: Label
var _list: VBoxContainer
var _msg: Label


func _ready() -> void:
	add_to_group(&"quartermaster_window")
	var c := build("quartermaster", "QUARTERMASTER", "", "", Vector2(W, H), UIKit.CYAN)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 8)
	c.add_child(vb)
	_head = UIKit.label("", 18, UIKit.TEXT, "head")
	_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "Rewards"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_list)
	_msg = UIKit.label("", 16, UIKit.AMBER, "medium")
	vb.add_child(_msg)
	Interaction.instance().force_close.connect(close)


func open(who: Node3D, f: String) -> void:
	_who = who
	faction = f
	UIWindow.of(panel).set_title("%s  ·  %s" % [String(who.get("display_name")).to_upper(), Reputation.faction_name(f).to_upper()])
	_msg.text = ""
	show_window()


func close() -> void:
	super.close()
	if Interaction.instance().dialogue_active and _who and Interaction.instance().current == _who:
		Interaction.instance().close()


func refresh() -> void:
	if faction == "":
		return
	var ql := QuestLog.instance()
	_head.text = "Your standing: %s (%d)   ·   %d Credits" % [Reputation.rank_name(faction), Reputation.standing(faction), ql.credits]
	MmoWindow.clear(_list)
	var list: Array = Reputation.info(faction).get("rewards", [])
	for i in list.size():
		_list.add_child(_row(i, list[i]))


func _row(i: int, e: Dictionary) -> Control:
	var card := MmoWindow.card(58.0)
	card.name = "Reward_%d" % i
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	card.add_child(hb)
	var kind := String(e.get("kind", ""))
	var it := Reputation.reward_item(e)
	var label := String(e.get("title", "")) if kind == "title" else (it.item_name if it else String(e.get("name", "?")))
	var col := UIKit.AMBER if kind == "title" else (it.get_rarity_color() if it and it.has_method("get_rarity_color") else UIKit.TEXT)
	var kl := UIKit.label(kind.to_upper(), 13, UIKit.TEXT_DIM, "mono")
	kl.custom_minimum_size = Vector2(80, 0)
	hb.add_child(kl)
	var nm := UIKit.label(("Title: " + label) if kind == "title" else label, 18, col, "head")
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.mouse_filter = Control.MOUSE_FILTER_STOP
	if it:
		nm.tooltip_text = it.item_name
		nm.set_meta(&"item", it)
	hb.add_child(nm)
	var need := String(e.get("rank", "Neutral"))
	var ok := Reputation.rank_index(faction) >= Reputation.rank_index_named(need)
	hb.add_child(UIKit.label(need, 15, Color(0.4, 0.9, 0.4) if ok else Color(0.95, 0.35, 0.3), "bold"))
	var price := int(e.get("price", 0))
	hb.add_child(UIKit.label("%d cr" % price, 15, UIKit.AMBER, "mono"))
	var b := Button.new()
	b.name = "Buy"
	b.text = "BUY"
	b.custom_minimum_size = Vector2(80, 34)
	b.disabled = not ok or QuestLog.instance().credits < price or (kind == "title" and Achievements.has_title(label))
	b.pressed.connect(func() -> void:
		var err := Reputation.buy_reward(faction, i)
		_msg.text = err if err != "" else "Bought: %s." % label
		refresh())
	hb.add_child(b)
	return card
