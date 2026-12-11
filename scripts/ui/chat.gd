class_name Chat
extends Node
## The chat: every message the player sees in the chat box (ChatBox) and the slash commands typed into it.
## Messages are plain dictionaries, so they can go over the network unchanged later (message() builds one, valid()
## checks one that came in, receive() takes it): {"v": 1, "id", "channel", "sender", "sender_id", "text", "time"}.
## post() is local delivery; a network layer would send what submit() makes and call receive() with what arrives.
## Channels (CHANNELS: the chat box tab each shows in, its colour): say and emote (players), boss (a boss's emotes),
## system (quests, story,
## bags, levels), combat (the combat log: "Out of range" and the other ability warnings, hits, kills and XP), loot.
## QuestLog.notify is routed in by kind (system / story -> system, loot -> loot, xp -> combat).
## Slash commands (submit()): /say (/s), /emote (/e, /me), /wave, /sit, /dance [n], /cheer, /point, /clear, /help;
## plain text is /say. Emotes play on the local player (play_emote); moving cancels them.

signal message_added(msg: Dictionary)
signal cleared

const VERSION := 1
const MAX_HISTORY := 300
const MAX_TEXT := 255
## channel -> the tab it shows in and its colour
const CHANNELS := {
	"say": {"tab": "say", "color": Color(1.0, 1.0, 1.0)},
	"emote": {"tab": "say", "color": Color(1.0, 0.55, 0.28)},
	"system": {"tab": "system", "color": Color(1.0, 0.82, 0.3)},
	"combat": {"tab": "combat", "color": Color(1.0, 0.45, 0.4)},
	"loot": {"tab": "loot", "color": Color(0.45, 0.9, 0.55)},
	"boss": {"tab": "say", "color": Color(1.0, 0.36, 0.18)},
}
## QuestLog.notify kinds -> channels
const NOTIFY_CHANNELS := {"system": "system", "story": "system", "loot": "loot", "xp": "combat"}
## The emotes: the text the emote channel shows (the speaker's name first) and how the player plays it
const EMOTES := {"wave": "waves.", "sit": "sits down.", "dance": "bursts into dance.", "cheer": "cheers!", "point": "points."}
const HELP := ["/say <text> (or just type): speak -- a bubble over your head", "/emote <text> (/e, /me): act it out",
	"/wave, /sit, /dance [n], /cheer, /point: emotes (moving cancels them)", "/clear: empty the chat", "/help: this list",
	"Enter opens the chat, Enter sends, Esc cancels"]

## The AI companion party (CompanionParty): in every build, release too, so friends can run the dungeon before
## multiplayer exists.
const PARTY_HELP := ["/party: fill your group with AI companions (Vanguard, Biosmith, damage dealers at your level)",
	"/party dismiss: send them home; /party focus <enemy name>: they all hit that one (no name: your target again)"]
## Dev commands: debug builds and tester builds (project setting hollowfront/build/tester_build); a public release
## answers "Unknown command", like any other. One line each for /help: what it does, an example.
const DEV_HELP := [
	"[tester] /tp <area>: teleport to a zone area -- /tp the_breach (/tp alone lists the areas)",
	"[tester] /tp outpost42: to Outpost-42's Docks (the city loads) -- /tp outpost42",
	"[tester] /tp underdeep: into a fresh Underdeep instance (the dungeon, levels 12-14) -- /tp underdeep",
	"[tester] /level <n>: set your level -- /level 20",
	"[tester] /gear [set]: equip a generated gear set for your level: field (fills empty slots), dungeon or best (replace) -- /gear dungeon",
	"[tester] /credits <n>: add Credits -- /credits 5000",
	"[tester] /quest complete <quest_id>: hand in a quest and everything before it -- /quest complete up_the_well",
	"[tester] /god: take no damage (again to turn off) -- /god",
	"[tester] /angling <n>: set your Angling level -- /angling 10",
	"[tester] /reset: wipe this character's progress (asks first; /reset confirm to do it) -- /reset",
]
const DEV_COMMANDS := ["level", "gear", "tp", "god", "credits", "reset", "angling", "quest"]
## /gear sets: [rarity, replace what's worn]
const GEAR_SETS := {"field": [Item.Rarity.FIELD_TESTED, false], "dungeon": [Item.Rarity.RECLAIMED, true],
	"best": [Item.Rarity.PROTOTYPE, true]}
## /reset waits this long for /reset confirm.
const RESET_WINDOW_MS := 30000

static var _instance: Chat
static var _count := 0
static var _reset_armed := -1

var history: Array[Dictionary] = []


static func instance() -> Chat:
	if _instance == null or not is_instance_valid(_instance):
		_instance = Chat.new()
		_instance.name = "Chat"
		QuestLog.instance().notify.connect(_instance.notify)
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)
	return _instance


## A chat message (see the class doc). sender_id: the speaker's character id ("" for the game itself).
static func message(channel: String, text: String, sender := "", sender_id := "") -> Dictionary:
	_count += 1
	return {"v": VERSION, "id": "%d-%d" % [Time.get_ticks_usec(), _count], "channel": channel, "sender": sender,
		"sender_id": sender_id, "text": text.strip_edges().left(MAX_TEXT), "time": Time.get_unix_time_from_system()}


## A message that came from elsewhere (the network) is well formed: every field, a known channel, text in bounds.
static func valid(d: Variant) -> bool:
	if not d is Dictionary:
		return false
	for k in ["v", "id", "channel", "sender", "sender_id", "text", "time"]:
		if not d.has(k):
			return false
	return CHANNELS.has(String(d.channel)) and String(d.text).length() <= MAX_TEXT and String(d.text) != ""


## The local player's id on messages (their character's, or "local" in a scene run on its own) and name.
static func local_id() -> String:
	return String(CharacterStore.active.get("id", "local"))


static func local_name() -> String:
	return String(CharacterStore.active.get("name", "You"))


## Local delivery: into the history, out to the chat box.
func post(msg: Dictionary) -> void:
	history.append(msg)
	while history.size() > MAX_HISTORY:
		history.pop_front()
	message_added.emit(msg)


## A message from the network: delivered if well formed. Returns whether it was.
func receive(d: Variant) -> bool:
	if not valid(d):
		return false
	post(d)
	return true


func system(text: String) -> void:
	post(message("system", text))


## A boss's emote (a dungeon fight: "The Maw inhales deeply..."): shown with the say tab, in boss orange.
func boss(text: String) -> void:
	post(message("boss", text))


func combat(text: String) -> void:
	post(message("combat", text))


func loot(text: String) -> void:
	post(message("loot", text))


func clear() -> void:
	history.clear()
	cleared.emit()


## The history shown in a chat box tab ("general": everything).
func for_tab(tab: String) -> Array[Dictionary]:
	if tab == "general":
		return history
	var out: Array[Dictionary] = []
	for m in history:
		if String(CHANNELS.get(String(m.channel), {}).get("tab", "")) == tab:
			out.append(m)
	return out


## How a message reads in the chat box: [Name]: text, the emote's "Name waves.", a system line as it is.
static func line(m: Dictionary) -> String:
	match String(m.channel):
		"say":
			return "[%s]: %s" % [m.sender, m.text]
		"emote":
			return "%s %s" % [m.sender, m.text]
	return String(m.text)


## What the player typed (the chat box sends it): plain text is said; a slash command does its thing. Returns the
## message it posted ({} for none).
func submit(text: String) -> Dictionary:
	text = text.strip_edges()
	if text == "":
		return {}
	if not text.begins_with("/"):
		return _say(text)
	var parts := text.substr(1).split(" ", false, 1)
	var cmd := parts[0].to_lower() if parts.size() > 0 else ""
	var arg := parts[1].strip_edges() if parts.size() > 1 else ""
	match cmd:
		"say", "s":
			return _say(arg)
		"emote", "e", "me":
			if arg == "":
				return {}
			var m := message("emote", arg, local_name(), local_id())
			post(m)
			return m
		"wave", "sit", "dance", "cheer", "point":
			var player := _player()
			var ok := true
			if player and player.has_method("play_emote"):
				ok = player.play_emote(cmd, int(arg) if arg.is_valid_int() else 0)
			if not ok:
				system("You can't do that right now.")
				return {}
			var m := message("emote", EMOTES[cmd], local_name(), local_id())
			post(m)
			return m
		"clear":
			clear()
			return {}
		"help", "?":
			for h in HELP + PARTY_HELP:
				system(h)
			if dev_enabled():
				for h in DEV_HELP:
					system(h)
			return {}
		"party":
			_party(arg)
			return {}
	if cmd in DEV_COMMANDS and dev_enabled():
		_dev(cmd, arg)
		return {}
	system("Unknown command: /%s. Type /help for the list." % cmd)
	return {}


## Dev commands work in debug builds and tester builds (tests can turn them off to check a release's behaviour).
static var dev_override := -1


static func dev_enabled() -> bool:
	return (OS.is_debug_build() or tester_build()) if dev_override < 0 else dev_override == 1


## A tester build (project setting hollowfront/build/tester_build): the dev commands in a release, the TESTER BUILD tag.
static func tester_build() -> bool:
	return bool(ProjectSettings.get_setting("hollowfront/build/tester_build", false))


func _ready() -> void:
	if tester_build():                                 # (the small tag in the corner, over everything)
		var layer := CanvasLayer.new()
		layer.layer = 120
		var tag := Label.new()
		tag.text = "TESTER BUILD v%s" % ProjectSettings.get_setting("application/config/version", "0")
		tag.add_theme_font_size_override("font_size", 14)
		tag.add_theme_color_override("font_color", Color(1.0, 0.75, 0.25, 0.85))
		tag.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		tag.position = Vector2(-190, 6)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(tag)
		add_child(layer)


## /party (every build): summon the AI companions, "dismiss" them, "focus <name>" their damage on an enemy.
func _party(arg: String) -> void:
	var t := get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	var words := arg.split(" ", false, 1)
	var sub := words[0].to_lower() if words.size() > 0 else ""
	match sub:
		"":
			var p := CompanionParty.summon(t)
			if p == null:
				system("No one to lead the party.")
				return
			system("Your party: %s." % ", ".join(PackedStringArray(p.members.map(func(c: Companion) -> String: return "%s (%s)" % [c.display_name, c.spec_name()]))))
			if Underdeep.current(t):
				system("The Underdeep re-sizes for your party: enemies not already fighting you grow to match.")
		"dismiss":
			system("Your companions head back to the station." if CompanionParty.dismiss(t) else "You have no companions with you.")
		"focus":
			var p := CompanionParty.instance(t)
			if p == null:
				system("You have no companions with you.")
				return
			var who := p.set_focus(words[1] if words.size() > 1 else "")
			if words.size() < 2:
				system("Party focus cleared: they fight your target.")
			elif who == "":
				system("No enemy called \"%s\" near you." % words[1])
			else:
				system("Party focus: %s." % who)
		_:
			for h in PARTY_HELP:
				system(h)


## The dev commands (debug builds): /level <n> (XP set to the start of that level), /gear (a generated Field-Tested set
## for your level, equipped where a slot is free), /tp <area> (data/leveling.json areas; no name lists them), /god (take
## no damage), /credits <n>, /reset confirm (wipe this character's progress), /angling <n> (Angling level).
func _dev(cmd: String, arg: String) -> void:
	var ql := QuestLog.instance()
	var player := _player()
	match cmd:
		"level":
			if not arg.is_valid_int():
				system("[dev] Usage: /level <1-%d>" % PlayerStats.max_level())
				return
			var lvl := clampi(int(arg), 1, PlayerStats.max_level())
			ql.xp = PlayerStats.xp_for_level(lvl)
			ql.stats_changed.emit()
			ql._queue_save()
			system("[dev] Level set to %d." % lvl)
		"gear":
			var set_name := arg if arg != "" else "field"
			if not GEAR_SETS.has(set_name):
				system("[dev] Usage: /gear [%s]" % "|".join(PackedStringArray(GEAR_SETS.keys())))
				return
			var rarity: int = GEAR_SETS[set_name][0]
			var replace: bool = GEAR_SETS[set_name][1]
			var lvl := ql.player_level()
			var n := 0
			for slot in ["headgear", "shoulders", "chestplate", "gloves", "belt", "legs", "boots", "neural_link", "implant", "augment"]:
				var it := LootGenerator.generate_item(lvl, rarity, slot, "", rarity)
				if it == null:
					continue
				if replace and ql.gear.slots.get(slot) != null:
					ql.gear.slots[slot] = null
				if ql.gear.equip_new(it):
					n += 1
			ql.gear.changed.emit()
			system("[dev] Equipped %d generated %s pieces for level %d%s." % [n, set_name, lvl,
				" (replacing what you wore)" if replace else " (filled the empty slots)"])
		"tp":
			var areas := Leveling.areas().keys()
			if arg == "outpost42":                       # (the city loaded, the player at Spawn_Arrival)
				if player is Node3D:
					_tp_outpost42(player as Node3D)
				return
			if arg == "underdeep":                       # (a fresh instance; leaving brings you back here)
				if player is Node3D:
					Underdeep.enter_instance(get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree),
						player as Node3D, (player as Node3D).global_transform)
					system("[dev] Into the Underdeep.")
				return
			if arg == "" or not Leveling.areas().has(arg):
				system("[dev] Usage: /tp <area>: outpost42, underdeep, %s" % ", ".join(PackedStringArray(areas)))
				return
			if player is Node3D:
				var c := Leveling.centre(arg)
				(player as Node3D).global_position = Vector3(c.x, c.y + 40.0, c.z)
				system("[dev] Teleported to %s." % String(Leveling.area(arg).get("name", arg)))
		"god":
			if player and player.get("god_mode") != null:
				player.god_mode = not bool(player.god_mode)
				system("[dev] God mode %s." % ("on" if player.god_mode else "off"))
		"credits":
			if not arg.is_valid_int():
				system("[dev] Usage: /credits <n>")
				return
			ql.grant(0.0, int(arg))
			system("[dev] +%d Credits." % int(arg))
		"reset":
			if arg != "confirm" or _reset_armed < 0 or Time.get_ticks_msec() - _reset_armed > RESET_WINDOW_MS:
				_reset_armed = Time.get_ticks_msec()
				system("[dev] Are you sure? This wipes this character's progress (level, quests, gear, Credits). Type /reset confirm within 30 s to do it.")
				return
			_reset_armed = -1
			ql.reset()
			system("[dev] Progress reset.")
		"quest":
			var w := arg.split(" ", false)
			if w.size() != 2 or w[0] != "complete" or QuestData.get_quest_data(w[1]).is_empty():
				system("[dev] Usage: /quest complete <quest_id>")
				return
			var done := complete_quest(w[1])
			system("[dev] Completed %s." % ", ".join(PackedStringArray(done)))
		"angling":
			if not arg.is_valid_int():
				system("[dev] Usage: /angling <1-%d>" % Angling.max_level())
				return
			Angling.set_level(int(arg))
			system("[dev] Angling set to %d." % Angling.level())


func _say(text: String) -> Dictionary:
	if text == "":
		return {}
	var m := message("say", text, local_name(), local_id())
	post(m)
	return m


func _player() -> Node:
	var t := get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	return t.get_first_node_in_group(&"player")


## A QuestLog.notify line, into the channel its kind maps to.
func notify(text: String, kind: String) -> void:
	post(message(String(NOTIFY_CHANNELS.get(kind, "system")), text))


## /quest complete: the quest and every prerequisite before it handed in, in order (follow-ups that come over the radio
## are taken; handing in Up the Well unlocks -- and launches -- the shuttle). Returns the ids completed.
func complete_quest(id: String) -> Array[String]:
	var ql := QuestLog.instance()
	var chain: Array[String] = []
	var q := id
	while q != "" and not QuestData.get_quest_data(q).is_empty() and not q in chain:
		chain.push_front(q)
		q = String(QuestData.get_quest_data(q).get("prerequisite", ""))
	var done: Array[String] = []
	for c in chain:
		if ql.get_state(c) == QuestLog.STATE_TURNED_IN:
			continue
		ql._set_state(c, QuestLog.STATE_COMPLETE, int(QuestData.get_quest_data(c).get("objective", {}).get("count", 1)))
		ql.turn_in(c)
		done.append(c)
	ql._queue_save()
	return done


## /tp outpost42: the city loaded (behind a loading screen) and the player at Spawn_Arrival.
func _tp_outpost42(player: Node3D) -> void:
	var t := get_tree() if is_inside_tree() else (Engine.get_main_loop() as SceneTree)
	var city := Outpost42City.current(t)
	if city and city.inside:
		Outpost42City._put(player, city.marker_xform("Spawn_Arrival"))
	else:
		var screen := LoadingScreen.show_for(t, Outpost42City.DISPLAY_NAME, "[dev] teleport", "", "")
		city = Outpost42City.instance(t)
		await city.prepare((city.markers["Spawn_Arrival"].xform as Transform3D).origin, func(f: float) -> void: screen.set_progress(f))
		city.enter(player, "Spawn_Arrival")
		screen.finish()
	system("[dev] Teleported to Outpost-42.")

