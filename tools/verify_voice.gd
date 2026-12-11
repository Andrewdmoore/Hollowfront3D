extends SceneTree
## Voice-over check (VoiceOver, VoiceCast, tools/voice_lines.gd, tools/voice/generate.py).
## Run: godot --headless --path . -s res://tools/verify_voice.gd
##  - the cast: every voice the lines use is in data/voice_cast.json, every named roster NPC has its voice, every voice
##    type has both bodies (or a fallback), generic NPCs resolve to a type by role
##  - the files: every spoken line (tools/voice_lines.gd) has its OGG and a manifest entry that matches it (same voice,
##    same text, same key = hash of the text), each loads and has sound in it; no manifest entry or OGG that no line
##    uses; each voice's reference clip matches its description (the manifest's voice signature)
##  - playback, through the dialogue box's real entry point on outpost_test: talking to Mira starts her line in her
##    voice (and ducks the music), Continue moves the voice on to the next line, closing stops it; auto-play off: silent
##    until Replay; the quest log's Replay says the quest's offer; an NPC greets you once when you walk up (positional,
##    subtitled) and not again within the cooldown; Settings has the voice volume slider and it sets the Voice bus

const TestEnv := preload("res://tools/test_env.gd")
const VoiceLines := preload("res://tools/voice_lines.gd")

var _all_ok := true
var _scene: Node3D


func _initialize() -> void:
	if not TestEnv.start(self, "verify_voice"):
		return
	_run()


func _run() -> void:
	var lines: Array = VoiceLines.Lines.new().collect()
	_cast(lines)
	_files(lines)
	await _playback()
	print("[voice] %s" % ("ALL PASS" if _all_ok else "SOME CHECKS FAILED"))
	quit(0 if _all_ok else 1)


func _check(ok: bool, what: String) -> void:
	print("[voice] %s %s" % ["PASS" if ok else "FAIL", what])
	_all_ok = _all_ok and ok


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _secs(s: float) -> void:
	var t := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < t:
		await process_frame


# ------------------------------------------------------------------ the cast

func _cast(lines: Array) -> void:
	var used := {}
	for l: Dictionary in lines:
		used[l.voice] = true
	var missing := used.keys().filter(func(v: String) -> bool: return not VoiceCast.has_voice(v))
	_check(missing.is_empty(), "every voice the %d lines use is in the cast (%d voices) %s" % [lines.size(), used.size(), missing])
	var cfg := CharacterCatalog.config()
	var named: Dictionary = VoiceCast.data().named
	var bad := named.keys().filter(func(s: String) -> bool:
		return not cfg.has_section(s) or not VoiceCast.has_voice(String(named[s])))
	_check(bad.is_empty(), "every named voice is a roster NPC with a voice in the cast (%d) %s" % [named.size(), bad])
	var unvoiced: Array = []
	var by_type := {}
	for s in cfg.get_sections():
		if not cfg.has_section_key(s, "display_name"):
			continue
		var v := VoiceCast.for_section(s)
		if not VoiceCast.has_voice(v):
			unvoiced.append(s)
		elif not named.has(s):
			by_type[v] = int(by_type.get(v, 0)) + 1
	_check(unvoiced.is_empty(), "every roster NPC has a voice %s" % [unvoiced])
	_check(by_type.size() >= 6, "the unnamed NPCs spread over the voice types: %s" % JSON.stringify(by_type))
	var types: Array = VoiceCast.voices().keys().filter(func(v: String) -> bool: return bool(VoiceCast.voices()[v].get("type", false)))
	_check(types.size() >= 12 and types.size() <= 16, "12-16 voice types (%d)" % types.size())
	_check(VoiceCast.for_section("O42_Guard_Commerce_1") in ["guard_m", "guard_f"],
		"a city guard speaks in a guard voice (%s)" % VoiceCast.for_section("O42_Guard_Commerce_1"))
	_check(VoiceCast.for_name("Tech-Adept Mira Sennit") == "mira" and VoiceCast.for_name("Pip") == "pip"
		and VoiceCast.for_name("KASSIUS") == "kassius", "speakers by name: a quest giver, a talk objective, the intro's")
	_check(VoiceOver.spoken("(Cole looks you over.) \"Wren sent you? Good -- he doesn't send the SOFT ones.\"")
		== "Wren sent you? Good, he doesn't send the soft ones.", "what's said: stage direction out, dash a pause, shouting said")
	_check(VoiceOver.spoken("Good work, {player}.") == "Good work, recruit.", "the player's name is said as \"recruit\"")
	_check(VoiceOver.line_voice("rowe", "(Rowe has Wren raise the station. Mira, on the radio:) \"Ours.\"") == "mira"
		and VoiceOver.line_voice("wren", "(Wren looks up.)") == VoiceCast.NARRATOR,
		"a handover is the named speaker's, a bare stage direction the narrator's")


# ------------------------------------------------------------------ the files

func _files(lines: Array) -> void:
	var mpath := VoiceOver.DIR + "manifest.json"
	_check(FileAccess.file_exists(mpath), "the manifest is there")
	if not FileAccess.file_exists(mpath):
		return
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(mpath))
	var entries: Dictionary = manifest.get("lines", {})
	var no_file: Array = []
	var mismatch: Array = []
	var silent: Array = []
	var files := {}
	var seconds := 0.0
	for l: Dictionary in lines:
		var path := VoiceOver.path_for(String(l.voice), String(l.text))
		files[path.trim_prefix(VoiceOver.DIR)] = true
		if not ResourceLoader.exists(path):
			no_file.append(l.id)
			continue
		var e: Dictionary = entries.get(l.id, {})
		if e.get("voice") != l.voice or e.get("text") != l.text or e.get("key") != VoiceOver.key(l.text) \
				or e.get("file") != "%s/%s.ogg" % [l.voice, l.key]:
			mismatch.append(l.id)
		var s := load(path) as AudioStream
		if s == null or s.get_length() < 0.3:
			silent.append(l.id)
		else:
			seconds += s.get_length()
	_check(no_file.is_empty(), "every line has a voice file (%d of %d) %s" % [lines.size() - no_file.size(), lines.size(), no_file.slice(0, 8)])
	_check(mismatch.is_empty(), "the manifest matches every line's voice, text and hash %s" % [mismatch.slice(0, 8)])
	_check(silent.is_empty(), "every file loads and has sound (%.1f min in all) %s" % [seconds / 60.0, silent.slice(0, 8)])
	var ids := {}
	for l: Dictionary in lines:
		ids[l.id] = true
	var stale := entries.keys().filter(func(k: String) -> bool: return not ids.has(k))
	_check(stale.is_empty(), "no manifest entry without a line %s" % [stale.slice(0, 8)])
	var orphans: Array = []
	for d in DirAccess.get_directories_at(VoiceOver.DIR):
		for f in DirAccess.get_files_at(VoiceOver.DIR + d):
			if f.ends_with(".ogg") and not files.has(d + "/" + f):
				orphans.append(d + "/" + f)
	_check(orphans.is_empty(), "no voice file without a line %s" % [orphans.slice(0, 8)])
	var sigs: Dictionary = manifest.get("voices", {})
	var stale_refs: Array = []
	for v: String in (lines.map(func(l: Dictionary) -> String: return l.voice) as Array):
		var ref := "res://tools/voice/refs/%s.json" % v
		var r: Variant = JSON.parse_string(FileAccess.get_file_as_string(ref)) if FileAccess.file_exists(ref) else null
		if not r is Dictionary or r.get("sig") != sigs.get(v) and not stale_refs.has(v):
			stale_refs.append(v)
	_check(stale_refs.is_empty(), "every voice's reference clip is from its current description %s" % [stale_refs])


# ------------------------------------------------------------------ playback

func _playback() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(30)
	var vo := VoiceOver.instance()
	await _frames(2)
	var gs := GameSettings.instance()
	gs.set_value("voice_autoplay", true)
	var boxes := _scene.find_children("*", "CanvasLayer", true, false).filter(func(n: Node) -> bool: return n.has_method("current_line"))
	_check(boxes.size() == 1, "the HUD has the dialogue box")
	if boxes.is_empty():
		return
	var box: CanvasLayer = boxes[0]
	var npcs: Dictionary = (_scene.get_node("Npcs") as NpcSpawner).spawned
	var mira: Node3D = npcs["NPC_Mira"]
	var player: Node3D = _scene.get_node("TestPlayer3D")
	player.global_position = mira.global_position + Vector3(1.5, 0, 0)
	vo._barked[mira.get_instance_id()] = Time.get_ticks_msec() / 1000.0    # (no greeting bark in the way)
	await _frames(2)
	Interaction.instance().npc_interacted.emit(mira)
	await _frames(3)
	var first := String(box.current_line())
	_check(vo.is_speaking() and vo.current_text == first and vo.current_voice in ["mira", VoiceCast.NARRATOR],
		"talking to Mira: her first line plays in her voice (%s: \"%s\")" % [vo.current_voice, first.left(50)])
	await _secs(0.6)
	var duck := _duck_db()
	_check(duck < -6.0, "the music ducks under the voice (%.1f dB)" % duck)
	var cont: Button = box.find_child("ContinueButton", true, false)
	if cont and cont.visible:
		cont.pressed.emit()
		await _frames(3)
		var second := String(box.current_line())
		_check(second != first and vo.current_text == second and vo.is_speaking(),
			"Continue: the voice moves on to the next line (\"%s\")" % second.left(50))
	var replay: Button = box.find_child("ReplayButton", true, false)
	_check(replay != null and replay.visible, "the dialogue window has a Replay button")
	Interaction.instance().force_close.emit()
	await _frames(3)
	_check(not vo.is_speaking(), "closing the window stops the voice")
	await _secs(1.2)
	_check(_duck_db() > -1.0, "the music comes back up (%.1f dB)" % _duck_db())

	gs.set_value("voice_autoplay", false)
	Interaction.instance().npc_interacted.emit(mira)
	await _frames(3)
	_check(not vo.is_speaking(), "auto-play off: the window opens silent")
	if replay:
		replay.pressed.emit()
		await _frames(3)
	_check(vo.is_speaking() and vo.current_text == String(box.current_line()), "auto-play off: Replay says the line")
	Interaction.instance().force_close.emit()
	await _frames(3)
	gs.set_value("voice_autoplay", true)

	var log := _scene.find_children("*", "CanvasLayer", true, false).filter(func(n: Node) -> bool: return n.has_method("replay"))
	if not log.is_empty():
		var ql := QuestLog.instance()
		ql.accept_quest("welcome_to_ashfall")
		log[0].toggle()
		await _frames(3)
		log[0]._select_quest("welcome_to_ashfall")
		var ok: bool = log[0].replay()
		await _frames(2)
		_check(ok and vo.is_speaking() and vo.current_voice == VoiceCast.for_name(String(QuestData.get_quest_data("welcome_to_ashfall").giver)),
			"the quest log's Replay says the quest's offer in its giver's voice (%s)" % vo.current_voice)
		log[0].close()
		await _frames(2)
		_check(not vo.is_speaking(), "closing the quest log stops it")

	# a greeting bark: walk up to an NPC that greets, once
	var greeter: Node3D = null
	for id: String in npcs:
		var n: Node3D = npcs[id]
		var did := String(n.get("dialogue_id")) if String(n.get("dialogue_id")) != "" else id
		if vo._greetings.has(did) and n != mira:
			greeter = n
			break
	_check(greeter != null, "an NPC with greetings is in the scene")
	if greeter:
		vo._last_bark = -1000.0
		vo._barked.clear()
		player.global_position = greeter.global_position + Vector3(2.0, 0, 0)
		await _secs(0.8)
		_check(vo.is_speaking() and vo._player3d.playing and vo._sub.visible,
			"walking up to %s: a greeting, from them, subtitled (\"%s\")" % [greeter.get("display_name"), vo.current_text.left(40)])
		vo.stop()
		vo._last_bark = -1000.0
		await _secs(0.8)
		_check(not vo.is_speaking(), "and not again within the cooldown")

	var panels := _scene.find_children("SettingsPanel", "", true, false)
	var slider: HSlider = panels[0].find_child("VoiceVolume", true, false) if not panels.is_empty() else null
	_check(slider != null and panels[0].find_child("VoiceAutoplay", true, false) != null
		and panels[0].find_child("Subtitles", true, false) != null, "Settings: voice volume, auto-play, subtitles")
	if slider:
		slider.value = 0.5
		var bus := AudioServer.get_bus_index(GameSettings.VOICE_BUS)
		_check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.5)) < 0.1, "the slider sets the Voice bus")
		slider.value = 0.9
	await _lore()


## Voice is for characters and lore: no place names; lore plays once per character, then from the journal.
func _lore() -> void:
	var vo := VoiceOver.instance()
	var ql := QuestLog.instance()
	vo.stop()
	# discovering a place says nothing unless it has a story -- and never its name
	var plain := "SupplyCamp"                         # (a place with no landmark story)
	ql.flags.erase("discovered:" + plain)
	Secrets.discover(plain)
	await _frames(3)
	_check(not vo.is_speaking(), "discovering a place doesn't speak its name (%s)" % Secrets.discovery_name(plain))
	var named := Secrets.data().get("discoveries", {}) as Dictionary
	var name_lines := 0
	for k: String in named:
		if VoiceOver.has_line(VoiceCast.NARRATOR, String(named[k])):
			name_lines += 1
	_check(name_lines == 0, "no place-name voice lines are left (%d)" % name_lines)
	# a landmark's story: once
	var lid := "landmark.Foundry"
	ql.flags.erase("heard:" + lid)
	ql.flags.erase("discovered:Foundry")
	Secrets.discover("Foundry")
	await _frames(3)
	var first := vo.is_speaking() and vo.current_text == String(VoiceLore.entry(lid).text)
	_check(first and VoiceLore.heard(lid), "a landmark's story plays the first time it's found, and is marked heard")
	vo.stop()
	_check(not VoiceLore.play_once(lid), "and never plays by itself again")
	await _frames(2)
	_check(not vo.is_speaking(), "(silent the second time)")
	# an Ash Echo read twice: voiced the first time only
	var eid := "echo.%d" % int(Secrets.echo(1).get("marker", 1))
	ql.flags.erase("heard:" + eid)
	_check(VoiceLore.play_once(eid) and not VoiceLore.play_once(eid), "an Ash Echo is voiced once, the first time it's read")
	vo.stop()
	# the journal: HEARD LORE, grouped by zone, PLAY replays
	var cps := _scene.find_children("*", "CollectionsPanel", true, false)
	_check(not cps.is_empty(), "the journal (Collections) is in the HUD")
	if cps.is_empty():
		return
	var cp: CollectionsPanel = cps[0]
	cp.toggle()
	cp.show_tab("heard")
	await _frames(2)
	var reaches := cp.find_child("Zone_AshenReaches", true, false)
	_check(reaches != null and reaches.find_child("Lore_landmark_Foundry", true, false) != null
		and reaches.find_child("Lore_" + eid.replace(".", "_"), true, false) != null,
		"HEARD LORE lists what was heard, grouped by zone (Ashen Reaches: the Foundry plaque, the echo)")
	var unheard := "landmark.O42_TheOrrery"
	ql.flags.erase("heard:" + unheard)
	cp.refresh()
	_check(cp.find_child("Lore_landmark_O42_TheOrrery", true, false) == null, "what wasn't heard isn't listed")
	cp.select_lore(lid)
	GameSettings.instance().set_value("voice_autoplay", false)
	_check(cp.play_selected(), "PLAY says the selected entry again (even with auto-play off)")
	await _frames(3)
	_check(vo.is_speaking() and vo.current_text == String(VoiceLore.entry(lid).text) and cp.find_child("PlayButton", true, false).visible,
		"the replay is the entry's own voice and text")
	GameSettings.instance().set_value("voice_autoplay", true)
	vo.stop()
	cp.close()


func _duck_db() -> float:
	var vo := VoiceOver.instance()
	return vo._duck.volume_db if vo._duck else 0.0
