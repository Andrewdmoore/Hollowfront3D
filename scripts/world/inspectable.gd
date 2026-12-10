class_name Inspectable
extends Node3D
## Something in the Ashen Reaches you walk up to and press F on (tools/build_outpost_test.gd puts one at each marker
## of tools/blender/zone_buildings.py):
##   echo    an Ash Echo datapad (index: the echo lying there, Secrets.echo_for_marker): Secrets.find_echo(n), the log in
##           the reader (re-readable)
##   verse   one of Kassius' verse fragments (index: the verse, Secrets.verse_for_marker): Secrets.find_verse(n), the lines
##   cache   a hidden cache (Cache_<n>): Secrets.open_cache(n) -- Credits and good items into the bags, once
##   egg     an easter egg (key: its zone mesh): its funny text in the reader
##   lore    a trace of Kessler Deepworks (key: Lore_<key>: the drone-core stash, the relay screen): its text
##   ledger  Vex's ledger in his office: counts for Who's Buying? (QuestLog.record_collect("vex_ledger")) while that
##           quest is active, and its text in the reader
## Reachable only from about the same height (a rooftop cache can't be opened from the street below): the
## interact range drops to 0 when the player is more than MAX_HEIGHT above or below.

const MAX_HEIGHT := 1.6

@export_enum("echo", "verse", "cache", "egg", "ledger", "lore", "o42cache") var kind := "echo"
@export var index := 0
@export var key := ""
## Dropped onto the ground below at startup (an egg high on a wall: you inspect it from the foot of the wall).
@export var snap_to_ground := false

var npc_id := "inspectable"
var display_name := ""
var interact_range := 2.2
var conversation_range := 4.0
var _range := 2.2
var _hint: Label3D


func _ready() -> void:
	npc_id = "%s_%s" % [kind, index if key == "" else key]
	_range = 2.6 if kind == "egg" else 2.2
	_hint = Label3D.new()
	_hint.no_depth_test = true          # (over the world: never cut by the wall or rock next to it; shown up close only)
	_hint.render_priority = 10
	_hint.name = "Hint"
	_hint.text = {"echo": "[F] Read the datapad", "verse": "[F] Read the scratched plate", "cache": "[F] Open the cache",
		"egg": "[F] Inspect", "ledger": "[F] Read the ledger", "lore": "[F] Look closer", "o42cache": "[F] Open the stash"}[kind]
	_hint.position.y = 0.9
	_hint.font_size = 26
	_hint.outline_size = 10
	_hint.pixel_size = 0.004
	_hint.modulate = Color(0.6, 0.9, 1.0) if not kind in ["cache", "o42cache"] else Color(1, 0.85, 0.3)
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.visible = false
	add_child(_hint)
	add_to_group(&"interactable")
	add_to_group(&"inspectable")
	if kind == "ledger":                  # Vex's ledger lies on his desk as itself (data/quest_items.json vex_ledger)
		var book := QuestItems.instantiate("vex_ledger")
		if book:
			add_child(book)
	if snap_to_ground:
		await get_tree().physics_frame
		var hit := get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 30.0, 1))
		if not hit.is_empty():
			global_position = hit.position


func _process(_delta: float) -> void:
	var player := Interaction.instance().get_player()
	if player == null:
		return
	var level := absf(player.global_position.y - global_position.y) <= MAX_HEIGHT
	interact_range = _range if level and not used() else 0.0
	_hint.visible = interact_range > 0.0 and Interaction.flat_distance(self, player) <= interact_range \
		and not Interaction.instance().dialogue_active


## Done with: an opened cache (the others can be read again).
func used() -> bool:
	return (kind == "cache" and Secrets.cache_opened(index)) or (kind == "o42cache" and Secrets.cache_opened(index, "o42cache"))


func interact() -> void:
	var reader := ReaderPanel.instance()
	match kind:
		"echo":
			Secrets.find_echo(index)
			var e := Secrets.echo(index)
			reader.open(String(e.get("title", "")), "Ash Echo %d of %d  —  %s" % [index, Secrets.echo_count(), String(e.get("by", ""))],
				String(e.get("text", "")), self)
			VoiceLore.play_once("echo.%d" % int(e.get("marker", index)))      # (once per character: the journal replays it)
		"verse":
			Secrets.find_verse(index)
			reader.open("The Song Beneath the Ash", "Kassius Vol's verse, fragment %d of %d" % [index, Secrets.verse_count()],
				"\"%s\"" % Secrets.verse(index), self)
			VoiceLore.play_once("verse.%d" % index)
		"cache":
			var got := Secrets.open_cache(index)
			if got.is_empty():
				return
			var lines: Array[String] = ["%d Credits" % int(got.credits)]
			for it: Item in got.items:
				lines.append("%s (%s)" % [it.item_name, Item.RARITY_NAMES[it.rarity]])
			reader.open("Cache %d" % index, "Hidden cache", "Inside, wrapped in oilcloth:\n\n" + "\n".join(lines), self)
		"o42cache":
			var got2 := Secrets.open_cache(index, "o42cache")
			if got2.is_empty():
				return
			var lines2: Array[String] = ["%d Credits" % int(got2.credits)]
			for it: Item in got2.items:
				lines2.append("%s (%s)" % [it.item_name, Item.RARITY_NAMES[it.rarity]])
			reader.open("Smuggler's Stash %d" % index, "The Underdecks", "Behind a loose grate, wrapped in a Kessler tarp:

" + "
".join(lines2), self)
		"egg":
			Secrets.inspect_egg(key)
			var e := Secrets.egg(key)
			reader.open(String(e[0]), "", String(e[1]), self)
		"lore":
			Secrets.inspect_lore(key)
			var l := Secrets.lore(key)
			reader.open(String(l[0]), "", String(l[1]), self)
			VoiceLore.play_once("lore." + key)
		"ledger":
			QuestLog.instance().record_collect("vex_ledger")
			var l: Array = Secrets.data().get("ledger", ["", ""])
			reader.open(String(l[0]), "Ashwright Workers' Block, the office", String(l[1]), self)
