class_name ReputationPanel
extends MmoWindow
## Reputation, U ("toggle_reputation"; the micro-menu's Reputation button): a card per faction (Reputation) -- its name
## and blurb, your rank in the rank's colour, a bar through the rank (standing / the rank's width) and where its
## quartermaster stands with the next reward's rank. The Cinder Rats' card says they never get past Hostile.

const W := 900.0
const H := 820.0          # (all five factions without scrolling)
var _list: VBoxContainer
var _summary: Label


func _ready() -> void:
	add_to_group(&"reputation_panel")
	var c := build("reputation", "REPUTATION", "U", "toggle_reputation", Vector2(W, H), UIKit.CYAN)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 10)
	c.add_child(vb)
	_summary = UIKit.label("", 16, UIKit.TEXT_DIM, "medium")
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_summary)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_list = VBoxContainer.new()
	_list.name = "Factions"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)
	QuestLog.instance().changed.connect(func() -> void:
		if is_open():
			refresh.call_deferred())


func refresh() -> void:
	MmoWindow.clear(_list)
	_summary.text = "Quests, kills and the city's odd-jobs raise your standing. Friendly and above opens each faction's quartermaster; NPCs remember how you stand."
	for id: String in Reputation.ids():
		_list.add_child(_row(id))


func _row(id: String) -> Control:
	var info := Reputation.info(id)
	var ri := Reputation.rank_index(id)
	var rc := Reputation.rank_color(ri)
	var card := MmoWindow.card(96.0, Color(rc, 0.6))
	card.name = "Faction_" + id
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)
	var top := HBoxContainer.new()
	vb.add_child(top)
	var nm := UIKit.label(Reputation.faction_name(id), 22, _col(info.get("color", [1, 1, 1])), "head_bold")
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	var rank := UIKit.label(Reputation.rank_name(id).to_upper(), 20, rc, "head_bold", HORIZONTAL_ALIGNMENT_RIGHT)
	rank.name = "Rank"
	top.add_child(rank)
	var bar := UIKit.bar(rc)
	bar.name = "Bar"
	bar.custom_minimum_size = Vector2(0, 20)
	var prog := Reputation.progress(id)
	bar.max_value = prog.y
	bar.value = prog.x
	vb.add_child(bar)
	var t := UIKit.label("%d / %d" % [int(prog.x), int(prog.y)], 13, Color(1, 1, 1, 0.9), "mono", HORIZONTAL_ALIGNMENT_CENTER)
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bar.add_child(t)
	var blurb := UIKit.label(String(info.get("blurb", "")), 15, UIKit.TEXT_DIM, "medium")
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(blurb)
	var qm := String(info.get("quartermaster", ""))
	var foot := ""
	if bool(info.get("hostile", false)):
		foot = "Hostile, always: the best you'll manage with the Rats is a grudging truce. Killing them sinks it further."
	elif qm != "":
		var where := String(CharacterCatalog.get_value(qm, "location", ""))
		var next := _next_reward(id)
		foot = "Quartermaster: %s%s.%s" % [String(CharacterCatalog.get_value(qm, "display_name", qm)), (" (%s)" % where) if where != "" else "",
			("  Next reward at %s." % next) if next != "" else "  Every reward is open to you."]
	var f := UIKit.label(foot, 14, UIKit.AMBER_DIM.lightened(0.3), "medium")
	f.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(f)
	return card


static func _col(a: Variant) -> Color:
	var arr: Array = a if a is Array else [1, 1, 1]
	return Color(float(arr[0]), float(arr[1]), float(arr[2]))


func _next_reward(id: String) -> String:
	var have := Reputation.rank_index(id)
	var best := 99
	for e: Dictionary in Reputation.info(id).get("rewards", []):
		var r := Reputation.rank_index_named(String(e.get("rank", "Neutral")))
		if r > have and r < best:
			best = r
	return String(Reputation.ranks()[best][0]) if best < 99 else ""


## The rank shown on a faction's card (tests).
func rank_text(id: String) -> String:
	var row := _list.get_node_or_null("Faction_" + id)
	var l := row.find_child("Rank", true, false) as Label if row else null
	return l.text if l else ""
