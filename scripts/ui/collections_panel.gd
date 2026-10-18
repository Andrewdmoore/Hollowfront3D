class_name CollectionsPanel
extends CanvasLayer
## The Ashen Reaches collection journal, J ("toggle_collections") toggles, Esc closes: the twelve Ash Echoes (the
## Foundry Collapse logs -- found ones open in the reader again, the rest stay "???"), the reward for all twelve,
## Kassius' verse fragments, caches opened and locations discovered (Secrets).

const WIDTH := 980.0
const HEIGHT := 700.0

var panel: Panel
var _content: VBoxContainer


func _ready() -> void:
	layer = 6
	panel = Panel.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -WIDTH * 0.5
	panel.offset_right = WIDTH * 0.5
	panel.offset_top = -HEIGHT * 0.5
	panel.offset_bottom = HEIGHT * 0.5
	panel.visible = false
	add_child(panel)
	UIKit.decorate(panel, UIKit.CYAN)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 28.0
	v.offset_right = -28.0
	v.offset_top = 20.0
	v.offset_bottom = -20.0
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	v.add_child(UIKit.label("ASHEN REACHES  —  COLLECTIONS", 28, UIKit.AMBER, "head_bold", HORIZONTAL_ALIGNMENT_CENTER))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_content)
	var close := Button.new()
	close.text = "Close  [J / Esc]"
	close.custom_minimum_size = Vector2(220, 38)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(self.close)
	v.add_child(close)
	QuestLog.instance().notify.connect(func(_t: String, _k: String) -> void:
		if panel.visible:
			refresh())


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		panel.visible = true
		refresh()


func close() -> void:
	panel.visible = false


func _input(event: InputEvent) -> void:
	if panel.visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_collections") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


## Rebuilds the lists from the saved progress.
func refresh() -> void:
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	# Ash Echoes
	_header("ASH ECHOES  %d / %d" % [Secrets.echoes_found(), Secrets.echo_count()], "The story of the Foundry Collapse, in twelve recovered logs.")
	var grid := GridContainer.new()
	grid.name = "Echoes"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_content.add_child(grid)
	for n in range(1, Secrets.echo_count() + 1):
		var b := Button.new()
		b.name = "Echo_%d" % n
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2((WIDTH - 90.0) / 3.0, 46)
		b.clip_text = true
		if Secrets.has_echo(n):
			var e := Secrets.echo(n)
			b.text = "%d. %s" % [n, String(e.title)]
			b.tooltip_text = "%s  (found at %s)" % [String(e.get("by", "")), String(e.get("where", ""))]
			b.pressed.connect(func() -> void:
				ReaderPanel.instance().open(String(e.title), "Ash Echo %d of %d  —  %s" % [n, Secrets.echo_count(), String(e.get("by", ""))],
					String(e.text)))
		else:
			b.text = "%d. ???" % n
			b.disabled = true
		grid.add_child(b)
	var reward: Dictionary = Secrets.data().get("echoes_reward", {})
	var reward_name := String(reward.get("item", {}).get("item_name", ""))
	_line("Reward claimed: %s." % reward_name if QuestLog.instance().flags.get("echoes_complete", false)
		else "Find all twelve: %s (cosmetic) and a large XP reward." % reward_name, UIKit.AMBER)
	# Kassius' verses
	_header("THE SONG BENEATH THE ASH  %d / %d" % [Secrets.verses_found(), Secrets.verse_count()], "Kassius Vol's verses: scratched, painted, wired into broadcast loops.")
	for n in range(1, Secrets.verse_count() + 1):
		_line("\"%s\"" % Secrets.verse(n) if Secrets.has_verse(n) else "%d. ..." % n, UIKit.TEXT if Secrets.has_verse(n) else UIKit.TEXT_DIM)
	# caches and discoveries
	_header("HIDDEN CACHES  %d / 6" % Secrets.caches_opened(), "")
	_header("LOCATIONS DISCOVERED  %d / %d" % [Secrets.discovered_count(), Secrets.discovery_keys().size()], "")
	var names: Array[String] = []
	for key in Secrets.discovery_keys():
		names.append(Secrets.discovery_name(key) if Secrets.is_discovered(key) else "???")
	_line(",   ".join(names), UIKit.TEXT)


func _header(text: String, sub: String) -> void:
	var l := UIKit.label(text, 20, UIKit.CYAN, "head_bold")
	_content.add_child(l)
	if sub != "":
		_line(sub, UIKit.TEXT_DIM)


func _line(text: String, color: Color) -> void:
	var l := UIKit.label(text, 16, color, "medium")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(l)
