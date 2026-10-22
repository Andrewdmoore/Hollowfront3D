class_name ShopWindow
extends CanvasLayer
## A vendor's shop window (WoW-style), opened by talking to a vendor (DialogueBox: straight away, or its Trade button
## when there's quest business first). Left of the screen, the bags open beside it:
##   BUY      the vendor's stock (Vendor) in filter tabs -- All, each gear level band, Consumables, Bags, Supplies:
##            icon, name in its rarity colour, its level band, the price (red when you can't afford it); click Buy
##            (shift: 5 of a stackable), or right-click the row; hover for the item tooltip
##   SELL     your bags' items with what they fetch; Sell, or right-click a bag slot while the shop is open (ItemSlot);
##            Sell Junk
##   BUYBACK  the last 12 things you sold, for what they sold for
## Your Credits at the bottom. Closes with Esc, the X, or walking away (Interaction.force_close); closing ends the
## conversation. Group "shop_window".

const ROW_H := 52.0

var panel: Control
var vendor: Vendor
var npc: Node
var tab := "buy"
var filter := ""
var _title: Label
var _greeting: Label
var _tabs := {}
var _filters: HFlowContainer
var _rows: VBoxContainer
var _credits: Label
var _status: Label
var _junk: Button


func _ready() -> void:
	layer = 7
	add_to_group(&"shop_window")
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.position = Vector2(60, 110)
	panel.size = Vector2(560, 780)
	panel.visible = false
	add_child(panel)
	UIKit.decorate(panel, UIKit.AMBER)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		m.add_theme_constant_override(side, 18)
	panel.add_child(m)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	m.add_child(vb)
	var header := HBoxContainer.new()
	vb.add_child(header)
	_title = UIKit.label("", 24, UIKit.AMBER, "head_bold")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var x := Button.new()
	x.name = "Close"
	x.text = "X"
	x.focus_mode = Control.FOCUS_NONE
	x.custom_minimum_size = Vector2(34, 30)
	x.pressed.connect(close)
	header.add_child(x)
	_greeting = UIKit.label("", 16, UIKit.TEXT_DIM, "medium")
	_greeting.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_greeting)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	vb.add_child(tabs)
	for t in [["buy", "BUY"], ["sell", "SELL"], ["buyback", "BUYBACK"]]:
		var b := Button.new()
		b.name = "Tab_" + t[0]
		b.text = t[1]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(120, 36)
		b.pressed.connect(show_tab.bind(t[0]))
		tabs.add_child(b)
		_tabs[t[0]] = b
	_filters = HFlowContainer.new()
	_filters.add_theme_constant_override("h_separation", 4)
	_filters.add_theme_constant_override("v_separation", 4)
	vb.add_child(_filters)
	vb.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	scroll.add_child(_rows)
	_status = UIKit.label("", 15, UIKit.HEALTH_ENEMY, "medium")
	vb.add_child(_status)
	vb.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	vb.add_child(foot)
	_junk = Button.new()
	_junk.name = "SellJunk"
	_junk.text = "SELL JUNK"
	_junk.focus_mode = Control.FOCUS_NONE
	_junk.pressed.connect(func() -> void:
		if vendor:
			vendor.sell_junk()
		_rebuild())
	foot.add_child(_junk)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)
	foot.add_child(UIKit.label("CREDITS  ", 18, UIKit.TEXT_DIM, "bold"))
	_credits = UIKit.label("0", 22, UIKit.AMBER, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	_credits.name = "Credits"
	foot.add_child(_credits)
	Interaction.instance().force_close.connect(func() -> void:
		if panel.visible:
			_hide())
	var ql := QuestLog.instance()
	ql.inventory_changed.connect(_on_changed)
	ql.stats_changed.connect(_on_changed)


func is_open() -> bool:
	return panel.visible


## Opens `npc`'s shop (its roster section's Vendor) on the Buy tab.
func open(who: Node, greeting := "") -> bool:
	var v := Vendor.for_npc(String(who.npc_id))
	if v == null:
		return false
	vendor = v
	npc = who
	_title.text = String(who.display_name).to_upper()
	_greeting.text = greeting
	_greeting.visible = greeting != ""
	_status.text = ""
	panel.visible = true
	var bags := get_tree().get_first_node_in_group(&"bags_panel")
	if bags == null:
		bags = get_tree().current_scene.get_node_or_null("Bags") if get_tree().current_scene else null
	if bags and bags.has_method("open"):
		bags.open()
	show_tab("buy")
	return true


func close() -> void:
	if not panel.visible:
		return
	_hide()
	Interaction.instance().close()


func _hide() -> void:
	panel.visible = false
	vendor = null
	npc = null


func show_tab(which: String) -> void:
	tab = which
	for t in _tabs:
		(_tabs[t] as Button).button_pressed = t == which
	if which != "buy":
		filter = ""
	_rebuild()


func set_filter(cat: String) -> void:
	filter = cat
	_rebuild()


func _input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _on_changed() -> void:
	if panel.visible:
		_rebuild.call_deferred()


## The rows of the current tab (also the tests' view of it): [{item, price, action}].
func rows() -> Array:
	var out := []
	for r in _rows.get_children():
		if r.has_meta(&"item"):
			out.append({"item": r.get_meta(&"item"), "price": int(r.get_meta(&"price")), "row": r})
	return out


func _rebuild() -> void:
	if vendor == null:
		return
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for c in _filters.get_children():
		_filters.remove_child(c)
		c.queue_free()
	var ql := QuestLog.instance()
	_credits.text = str(ql.credits)
	_filters.visible = tab == "buy"
	_junk.visible = tab == "sell"
	match tab:
		"buy":
			for cat in [""] + vendor.categories:
				var b := Button.new()
				b.text = "ALL" if cat == "" else String(cat).to_upper()
				b.toggle_mode = true
				b.button_pressed = cat == filter
				b.focus_mode = Control.FOCUS_NONE
				b.add_theme_font_size_override("font_size", 13)
				b.pressed.connect(set_filter.bind(cat))
				_filters.add_child(b)
			var last_cat := ""
			for i in vendor.stock.size():
				var e: Dictionary = vendor.stock[i]
				if filter != "" and e.category != filter:
					continue
				if e.category != last_cat:
					last_cat = e.category
					_rows.add_child(_heading(_band_title(e)))
				var it: Item = e.item
				var price := int(e.price)
				_rows.add_child(_row(it, price, "BUY", price <= ql.credits, func(shift: bool) -> void:
					_report(vendor.buy(i, 5 if shift and it.is_stackable() else 1))))
		"sell":
			var any := false
			for i in ql.bags.capacity():
				var it := ql.bags.get_item(i)
				if it == null:
					continue
				any = true
				_rows.add_child(_row(it, Vendor.sell_price(it), "SELL", true, func(_shift: bool) -> void:
					vendor.sell(i)))
			if not any:
				_rows.add_child(_heading("Your bags are empty."))
		"buyback":
			for i in vendor.buyback.size():
				var it: Item = vendor.buyback[i]
				var price := Vendor.sell_price(it)
				_rows.add_child(_row(it, price, "BUY BACK", price <= ql.credits, func(_shift: bool) -> void:
					_report(vendor.buy_back(i))))
			if vendor.buyback.is_empty():
				_rows.add_child(_heading("Nothing sold yet. The last %d things you sell can be bought back here." % vendor.buyback_size))


func _band_title(e: Dictionary) -> String:
	var band: Array = e.get("band", [])
	return "Levels %d-%d" % [band[0], band[1]] if not band.is_empty() else String(e.category)


## Called by ItemSlot.activate (a right-click in the bags while the shop is open).
func sell_from_bags(index: int) -> void:
	if vendor:
		vendor.sell(index)


func _report(err: String) -> void:
	_status.text = err
	if err != "":
		QuestLog.instance().notify.emit(err, "system")


func _heading(text: String) -> Label:
	var l := UIKit.label(text, 16, UIKit.CYAN, "head")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _row(it: Item, price: int, action: String, affordable: bool, on_press: Callable) -> Control:
	var row := PanelContainer.new()
	row.set_meta(&"item", it)
	row.set_meta(&"price", price)
	row.add_theme_stylebox_override("panel", UIKit.box(Color(0.05, 0.055, 0.06, 0.95), UIKit.METAL_DARK, 1, 5.0, 6.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	row.add_child(h)
	var slot := ItemSlot.new(ROW_H - 8)
	slot.set_item(it)
	slot.pressed.connect(func(_s: ItemSlot, button: MouseButton) -> void:
		if button == MOUSE_BUTTON_RIGHT:
			on_press.call(Input.is_key_pressed(KEY_SHIFT)))
	h.add_child(slot)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var name_l := UIKit.label(it.item_name + (" x%d" % it.stack_count if it.is_stackable() and it.stack_count > 1 else ""), 17, it.get_rarity_color(), "bold")
	name_l.clip_text = true
	v.add_child(name_l)
	var sub := it.get_slot_type_name()
	if it.item_level > 0:
		sub += "  ·  Item Level %d" % it.item_level
	v.add_child(UIKit.label(sub, 13, UIKit.TEXT_DIM, "medium"))
	var p := UIKit.label("%d cr" % price, 17, UIKit.AMBER if affordable else UIKit.HEALTH_ENEMY, "mono", HORIZONTAL_ALIGNMENT_RIGHT)
	p.custom_minimum_size.x = 80
	p.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(p)
	var b := Button.new()
	b.name = "Action"
	b.text = action
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(104, ROW_H - 12)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = not affordable
	b.pressed.connect(func() -> void: on_press.call(Input.is_key_pressed(KEY_SHIFT)))
	h.add_child(b)
	return row
