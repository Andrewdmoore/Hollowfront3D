class_name VoiceOver
extends Node
## The game's voice-over: every voiced line is an OGG at assets/audio/voice/<voice>/<key>.ogg, where key is the line's
## shown text hashed (key()), so a line plays wherever it's shown -- the dialogue box, the shop's greeting, an Ash Echo,
## the ceremony -- with no table to keep in step (the files are made by tools/voice/generate.py from the lines
## tools/voice_lines.gd extracts; assets/audio/voice/manifest.json lists them by line id).
##   say(voice, text)        plays the line (stops the one before); false if it has no file or auto-play is off
##   say_for_npc(npc, text)  the same in that roster NPC's voice (VoiceCast.for_section)
##   bark(npc, text)         a line said in the world, from the NPC (3D, positional), with a subtitle
##   say_all(voice, texts)   several lines one after another (the quest log's Replay: a quest's offer)
##   stop()                  stops it (a window closing, the next line)
## While a voice plays the "Music" bus is ducked (an Amplify effect eased down DUCK_DB and back). Settings
## (GameSettings): voice_volume (the "Voice" bus), voice_autoplay (off: lines play only from a replay button: say(...,
## true)), subtitles (barks and lines said outside a window show at the bottom of the screen).
## Barks: an NPC with greeting_one_of lines (data/npc_dialogue.json) greets you once when you come within BARK_RANGE,
## then not again for BARK_COOLDOWN s; no two barks within BARK_GAP s, none while a dialogue is open or a voice plays.
## A line that is only a stage direction -- "(Mira takes the logs and reads them in silence.)" -- is the narrator's.

signal line_started(voice: String, text: String)
signal line_finished

const DIR := "res://assets/audio/voice/"
const DUCK_DB := -11.0
const BARK_RANGE := 5.5
const BARK_COOLDOWN := 180.0
const BARK_GAP := 8.0
const DIALOGUE := "res://data/npc_dialogue.json"

static var _instance: VoiceOver

var current_voice := ""
var current_text := ""
var _player: AudioStreamPlayer
var _player3d: AudioStreamPlayer3D
var _duck: AudioEffectAmplify
var _duck_tween: Tween
var _sub_layer: CanvasLayer
var _sub: Label
var _sub_left := 0.0
var _barked := {}               # npc instance id -> time it last barked (s)
var _last_bark := -1000.0
var _bark_t := 0.0
var _greetings := {}            # dialogue id -> greeting_one_of
var _queue: Array = []          # [voice, text] still to say (say_all)
var _queue_force := false


static func instance() -> VoiceOver:
	if _instance == null or not is_instance_valid(_instance):
		_instance = VoiceOver.new()
		_instance.name = "VoiceOver"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)
	return _instance


# ------------------------------------------------------------------ the files

## A line's file name: its shown text (trimmed), hashed.
static func key(text: String) -> String:
	return text.strip_edges().md5_text().substr(0, 12)


static func path_for(voice: String, text: String) -> String:
	return DIR + voice + "/" + key(text) + ".ogg"


## True if `text` is all stage direction (in brackets, nothing said): the narrator reads it.
static func is_direction(text: String) -> bool:
	var t := text.strip_edges()
	return t.begins_with("(") and t.ends_with(")") and t.count("(") == 1


## The voice that says `text` for a speaker whose voice is `voice`: the narrator for a stage direction; whoever a
## leading direction hands over to -- "(Rowe has Wren raise the station. Mira, on the radio:) ..." is Mira's.
static func line_voice(voice: String, text: String) -> String:
	if is_direction(text):
		return VoiceCast.NARRATOR
	var v := handover(text)
	return v if v != "" else voice


## The voice a leading stage direction hands over to ("(... Mira, on the radio:)" -> mira), or "".
static func handover(text: String) -> String:
	var m := RegEx.create_from_string("^\\(([^()]*):\\)").search(text.strip_edges())
	if m == null:
		return ""
	var d := m.get_string(1)
	var who := d.get_slice(". ", d.get_slice_count(". ") - 1).get_slice(",", 0).strip_edges()
	return VoiceCast.for_name(who) if who.split(" ").size() <= 3 else ""


## The voice of each line of a conversation `voice` speaks: line_voice, and after a line that is only a handover --
## "(Wren patches you through to the station. Mira:)" -- the lines after it are Mira's, up to the next stage direction.
static func conversation_voices(voice: String, lines: Array) -> Array:
	var out: Array = []
	var cur := voice
	for l: Variant in lines:
		var t := String(l).strip_edges()
		if t.begins_with("("):
			cur = voice
		out.append(line_voice(cur, t))
		if is_direction(t) and handover(t) != "":
			cur = handover(t)
	return out


## True if the line has a voice file.
static func has_line(voice: String, text: String) -> bool:
	return voice != "" and ResourceLoader.exists(path_for(line_voice(voice, text), text))


## What the voice actually says for a shown line: stage directions dropped (said by the narrator when they're all
## there is), the player's name spoken around ("recruit"), dashes as pauses, shouted words said rather than spelled.
static func spoken(text: String) -> String:
	var t := text.strip_edges()
	if is_direction(t):
		return t.substr(1, t.length() - 2).strip_edges()
	var re := RegEx.create_from_string("\\{(player|player_name|name_player|playername|character|character_name)\\}")
	t = re.sub(t, "recruit", true)
	var dir := RegEx.create_from_string("\\([^)]*\\)")
	t = dir.sub(t, "", true).strip_edges()
	t = t.replace("\"", "").replace("“", "").replace("”", "")
	t = t.replace(" -- ", ", ").replace("--", ", ").replace(" — ", ", ").replace("—", ", ")
	var caps := RegEx.create_from_string("\\b[A-Z][A-Z']{3,}\\b")
	for m in caps.search_all(t):
		var w := m.get_string()
		t = t.replace(w, w.to_lower())
	var spaces := RegEx.create_from_string("\\s{2,}")
	return spaces.sub(t, " ", true).strip_edges()


# ------------------------------------------------------------------ playing

## Built when made (not on entering the tree: instance() adds it a frame later, and a line can be said before then).
func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.bus = GameSettings.VOICE_BUS
	add_child(_player)
	_player.finished.connect(_on_finished)
	_player3d = AudioStreamPlayer3D.new()
	_player3d.bus = GameSettings.VOICE_BUS
	_player3d.unit_size = 6.0
	_player3d.max_distance = 30.0
	add_child(_player3d)
	_player3d.finished.connect(_on_finished)
	GameSettings.apply_voice_volume()
	var music := GameSettings.apply_music_volume()
	for i in AudioServer.get_bus_effect_count(music):
		if AudioServer.get_bus_effect(music, i) is AudioEffectAmplify and AudioServer.get_bus_effect(music, i).resource_name == "VoiceDuck":
			_duck = AudioServer.get_bus_effect(music, i)
	if _duck == null:
		_duck = AudioEffectAmplify.new()
		_duck.resource_name = "VoiceDuck"
		AudioServer.add_bus_effect(music, _duck, 0)
	_duck.volume_db = 0.0
	_sub_layer = CanvasLayer.new()
	_sub_layer.layer = 9
	add_child(_sub_layer)
	_sub = Label.new()
	_sub.name = "Subtitle"
	_sub.theme = load("res://assets/ui/ui_theme.tres")
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.add_theme_font_size_override("font_size", 22)
	_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_sub.add_theme_constant_override("outline_size", 6)
	_sub.anchor_left = 0.2
	_sub.anchor_right = 0.8
	_sub.anchor_top = 0.80
	_sub.anchor_bottom = 0.80
	_sub.visible = false
	_sub_layer.add_child(_sub)
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIALOGUE))
	if d is Dictionary:
		for k: String in d:
			if d[k] is Dictionary and (d[k] as Dictionary).has("greeting_one_of"):
				_greetings[k] = d[k].greeting_one_of


func is_speaking() -> bool:
	return _player.playing or _player3d.playing


## Plays `text` in `voice` (stops whatever was playing). `force`: even with auto-play off (a replay button).
## `subtitle`: a speaker name to show the line under (a line said outside a window); "" shows none.
func say(voice: String, text: String, force := false, subtitle := "") -> bool:
	stop()
	return _play(voice, text, force, subtitle)


## Says `texts` in `voice` one after another (those with a voice file). False if none could be played.
func say_all(voice: String, texts: Array, force := false) -> bool:
	stop()
	_queue = texts.filter(func(t: Variant) -> bool: return has_line(voice, String(t))).map(
		func(t: Variant) -> Array: return [voice, String(t)])
	_queue_force = force
	return _next()


func _next() -> bool:
	while not _queue.is_empty():
		var l: Array = _queue.pop_front()
		if _play(l[0], l[1], _queue_force, ""):
			return true
	return false


func _play(voice: String, text: String, force: bool, subtitle: String) -> bool:
	if voice == "" or text.strip_edges() == "":
		return false
	if not force and not GameSettings.instance().get_bool("voice_autoplay"):
		return false
	var v := line_voice(voice, text)
	var path := path_for(v, text)
	if not ResourceLoader.exists(path):
		return false
	_player.stream = load(path)
	if is_inside_tree():
		_player.play()
	else:
		_player.play.call_deferred()                    # (said in its first frame: it's added to the tree deferred too)
	_started(v, text, subtitle)
	return true


## The voice `npc` (an Npc3D) says `text` in: its own (VoiceCast.for_section), or the narrator's for a line of
## narration in its conversation (a quest's story_lines); "" when the line has no voice file.
static func npc_line_voice(npc: Node, text: String) -> String:
	if npc == null or not is_instance_valid(npc):
		return ""
	for v in [VoiceCast.for_section(str(npc.get("npc_id"))), VoiceCast.NARRATOR]:
		if has_line(v, text):
			return v
	return ""


## Says the line only if nothing else is being said (a discovery's name: it mustn't cut a quest giver off).
func say_if_quiet(voice: String, text: String) -> bool:
	return false if is_speaking() else say(voice, text)


## The length of the line playing (s; 0 if none).
func length() -> float:
	for p: Node in [_player, _player3d]:
		if p.playing and p.stream:
			return p.stream.get_length()
	return 0.0


## `text` in the voice of roster NPC `npc` (npc_line_voice).
func say_for_npc(npc: Node, text: String, force := false) -> bool:
	var v := npc_line_voice(npc, text)
	if v == "":
		stop()
		return false
	return say(v, text, force)


## A line said in the world by `npc` (positional, subtitled with its name). Barks don't cut a playing line off.
func bark(npc: Node3D, text: String) -> bool:
	if is_speaking():
		return false
	var v := line_voice(VoiceCast.for_section(str(npc.get("npc_id"))), text)
	var path := path_for(v, text)
	if not ResourceLoader.exists(path):
		return false
	if _player3d.get_parent() != self:
		_player3d.reparent(self)
	_player3d.global_position = npc.global_position + Vector3.UP * 1.6
	_player3d.stream = load(path)
	_player3d.play()
	_started(v, text, str(npc.get("display_name")))
	return true


## A line said in the world at `at` (world space) in `voice` (O42Life's chatter, the city's announcements); subtitled
## with `who`. Like a bark: never cuts a playing line off. False if there's no file for it.
func say_at(voice: String, text: String, at: Vector3, who := "") -> bool:
	if is_speaking() or not GameSettings.instance().get_bool("voice_autoplay"):
		return false
	var path := path_for(voice, text)
	if not ResourceLoader.exists(path):
		return false
	if _player3d.get_parent() != self:
		_player3d.reparent(self)
	_player3d.global_position = at
	_player3d.stream = load(path)
	_player3d.play()
	_started(voice, text, who)
	return true


func stop() -> void:
	_queue.clear()
	var was := is_speaking()
	_player.stop()
	_player3d.stop()
	if was:
		_on_finished()


func _started(v: String, text: String, subtitle: String) -> void:
	current_voice = v
	current_text = text
	_set_duck(DUCK_DB)
	if subtitle != "" and GameSettings.instance().get_bool("subtitles"):
		_sub.text = "%s: %s" % [subtitle, text] if subtitle != "-" else text
		_sub.visible = true
	line_started.emit(v, text)


func _on_finished() -> void:
	if not _queue.is_empty() and not (_player.playing or _player3d.playing) and _next():
		return
	current_voice = ""
	current_text = ""
	_sub.visible = false
	_set_duck(0.0)
	line_finished.emit()


func _set_duck(db: float) -> void:
	if _duck == null:
		return
	if _duck_tween:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_property(_duck, "volume_db", db, 0.35 if db < 0.0 else 0.9)


# ------------------------------------------------------------------ barks

func _process(delta: float) -> void:
	_bark_t -= delta
	if _bark_t > 0.0:
		return
	_bark_t = 0.4
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_bark < BARK_GAP or is_speaking() or _greetings.is_empty():
		return
	var inter := Interaction.instance()
	if inter.dialogue_active or not GameSettings.instance().get_bool("voice_autoplay"):
		return
	var player := inter.get_player()
	if player == null:
		return
	for n in get_tree().get_nodes_in_group(&"interactable"):
		var npc := n as Node3D
		if npc == null or npc.get("npc_id") == null:
			continue
		var id := str(npc.get("dialogue_id")) if str(npc.get("dialogue_id")) != "" else str(npc.get("npc_id"))
		if not _greetings.has(id) or npc.global_position.distance_to(player.global_position) > BARK_RANGE:
			continue
		var iid := npc.get_instance_id()
		if now - float(_barked.get(iid, -1000.0)) < BARK_COOLDOWN:
			continue
		_barked[iid] = now
		var lines: Array = (_greetings[id] as Array).filter(func(l: String) -> bool:
			return has_line(VoiceCast.for_section(str(npc.get("npc_id"))), l))
		if not lines.is_empty() and bark(npc, String(lines.pick_random())):
			_last_bark = now
			return
