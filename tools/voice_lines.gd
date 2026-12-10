extends SceneTree
## Every line the game speaks, with its voice: the input of tools/voice/generate.py (and of verify_voice).
##   godot --headless --path . -s res://tools/voice_lines.gd -- [out.json]     (default user://voice_lines.json)
## A line: {id, group, voice, speaker, text (as shown), say (what the voice says: VoiceOver.spoken), key (the file's
## name: VoiceOver.key(text))}. Its file is assets/audio/voice/<voice>/<key>.ogg. The same text said by two voices (a
## line every guard says) is one line per voice. Groups:
##   intro      data/intro.json, the intro cinematic (its speakers by name: Kassius, Mira, the pilot)
##   quest      data/quests.json: offer (available), in progress, turn-in (ready) in the giver's voice (turn_in_to's
##              for the turn-in when it's someone else); talk objectives in that NPC's; story_lines by the narrator.
##              Wanted Board bounties aren't spoken (a terminal).
##   npc        data/npc_dialogue.json: greetings, lines (day / night), repeats, Pip's first meeting and hints, the cook
##              line, optional lines; a shared entry (Guard, O42_Guard, O42_Customs ...) in every voice that uses it
##   fishing    Pip's reactions at his pool (data/fishing.json pip, teach.regift); lines with a catch's name aren't
##   echo       the Ash Echoes (data/secrets.json echoes) in their author's voice
##   verse      Kassius' verses
##   ceremony   Outpost-42's arrival ceremony (O42Ceremony.LINES)
##   boss       the Underdeep bosses' intro / aggro / death narration (scripts/combat/*_fight.gd), the narrator's
##   chatter    Outpost-42's street chatter (data/city_life.json: a conversation's first line) and its announcements
##   lore       a Kessler trace or Underdeep log (the narrator); landmark: a landmark's story or Kessler broadcast
## A runtime-only placeholder ({name}, {level}, %s) can't be pre-voiced: such lines are left out and listed.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := String(args[0]) if args.size() > 0 else "user://voice_lines.json"
	var c := Lines.new()
	c.collect()
	var _lines := c.lines
	var _skipped := c.skipped
	var by_group := {}
	var by_voice := {}
	for l: Dictionary in _lines:
		by_group[l.group] = int(by_group.get(l.group, 0)) + 1
		by_voice[l.voice] = int(by_voice.get(l.voice, 0)) + 1
	var missing := by_voice.keys().filter(func(v: String) -> bool: return not VoiceCast.has_voice(v))
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"lines": _lines, "skipped": _skipped}, "\t"))
	f.close()
	print("[voice_lines] %d lines -> %s" % [_lines.size(), ProjectSettings.globalize_path(out)])
	print("[voice_lines] by group: %s" % JSON.stringify(by_group))
	print("[voice_lines] %d voices: %s" % [by_voice.size(), JSON.stringify(by_voice)])
	print("[voice_lines] %d left out (runtime placeholders / no voice)" % _skipped.size())
	if not missing.is_empty():
		print("[voice_lines] FAIL voices not in the cast: %s" % [missing])
	quit(0 if missing.is_empty() else 1)


## The line list (verify_voice uses it too): Lines.new().collect(), then .lines / .skipped.
class Lines:
	extends RefCounted
	var lines: Array = []
	var skipped: Array = []
	var _seen := {}

	func collect() -> Array:
		_intro()
		_quests()
		_npcs()
		_fishing()
		_secrets()
		_ceremony()
		_bosses()
		_city()
		return lines

	## Outpost-42's street life (data/city_life.json): each chatter conversation's first line in its speaker's voice
	## type (the rest are bubbles), and the Kessler announcement.
	func _city() -> void:
		var c := _json("res://data/city_life.json")
		for cv: Dictionary in c.get("chatter", []):
			var l: Array = cv.lines[0]
			var vs: Array = cv.get("voices", [])
			if not vs.is_empty():
				_add("chatter.%s" % cv.id, "chatter", String(vs[mini(int(l[0]), vs.size() - 1)]), "Citizen", String(l[1]))
		var an: Dictionary = (c.get("events", {}) as Dictionary).get("announce", {})
		for i in (an.get("lines", []) as Array).size():
			_add("event.announce.%d" % i, "chatter", String(an.get("voice", "corporate_f")), "Kessler Deepworks", String(an.lines[i]))

	func _add(id: String, group: String, voice: String, speaker: String, text: String) -> void:
		text = text.strip_edges()
		if text == "":
			return
		if voice == "":
			skipped.append({"id": id, "why": "no voice for '%s'" % speaker, "text": text})
			return
		if RegEx.create_from_string("\\{(name|level|item|count)\\}|%[sd]").search(text):
			skipped.append({"id": id, "why": "runtime placeholder", "text": text})
			return
		var v := VoiceOver.line_voice(voice, text)
		var k := VoiceOver.key(text)
		if _seen.has(v + "/" + k):
			return
		_seen[v + "/" + k] = true
		lines.append({"id": id, "group": group, "voice": v, "speaker": speaker, "text": text, "say": VoiceOver.spoken(text),
			"key": k})


	func _json(path: String) -> Dictionary:
		return JSON.parse_string(FileAccess.get_file_as_string(path))


	# ------------------------------------------------------------------ sources

	func _intro() -> void:
		var n := 0
		for s: Dictionary in _json("res://data/intro.json").get("shots", []):
			n += 1
			var sp := String(s.get("speaker", ""))
			_add("intro.%d" % n, "intro", VoiceCast.for_name(sp), sp, String(s.get("text", "")))


	func _quests() -> void:
		for q: Dictionary in _json("res://data/quests.json").get("quests", []):
			var id := String(q.id)
			var giver := String(q.get("giver", ""))
			if giver == "Wanted Board":
				continue
			var gv := VoiceCast.for_name(giver)
			var tv := gv
			if String(q.get("turn_in_to", "")) != "":
				tv = VoiceCast.for_name(String(q.turn_in_to))
			var d: Dictionary = q.get("dialogue", {})
			for part in ["available", "in_progress", "ready"]:
				var i := 0
				var vs := VoiceOver.conversation_voices(tv if part == "ready" else gv, d.get(part, []))
				for l in d.get(part, []):
					_add("quest.%s.%s.%d" % [id, part, i], "quest", vs[i],
						String(q.get("turn_in_to", giver)) if part == "ready" else giver, String(l))
					i += 1
			var objs: Array = q.get("objectives", [])
			if q.has("objective"):
				objs = [q.objective] + objs
			var oi := 0
			for o: Dictionary in objs:
				var npc := String(o.get("npc", ""))
				var i := 0
				var vs := VoiceOver.conversation_voices(VoiceCast.for_name(npc), o.get("lines", []))
				for l in o.get("lines", []):
					_add("quest.%s.talk%d.%d" % [id, oi, i], "quest", vs[i], npc, String(l))
					i += 1
				i = 0
				for l in o.get("story_lines", []):
					_add("quest.%s.story%d.%d" % [id, oi, i], "quest", VoiceCast.NARRATOR, "Narrator", String(l))
					i += 1
				oi += 1


	func _npcs() -> void:
		var d := _json("res://data/npc_dialogue.json")
		var cfg := CharacterCatalog.config()
		var users := {}                                     # dialogue entry -> the roster sections that use it
		for s in cfg.get_sections():
			if cfg.has_section_key(s, "display_name"):
				var e := String(cfg.get_value(s, "dialogue", s))
				if not users.has(e):
					users[e] = []
				users[e].append(s)
		for entry: String in d:
			if not d[entry] is Dictionary:
				continue
			var e: Dictionary = d[entry]
			var voices := {}
			for s: String in users.get(entry, [entry]):
				var v := VoiceCast.for_section(s)
				if v != "":
					voices[v] = String(cfg.get_value(s, "display_name", entry))
			if voices.is_empty():
				skipped.append({"id": "npc." + entry, "why": "no roster NPC uses it", "text": ""})
				continue
			var texts: Array = []
			for field in ["greeting_one_of", "first_meeting", "lines_day", "lines_night", "lines", "repeat_one_of", "hint_one_of"]:
				var i := 0
				for l in e.get(field, []):
					texts.append(["%s.%d" % [field, i], String(l)])
					i += 1
			if e.has("cook_line"):
				texts.append(["cook_line", String(e.cook_line)])
			var oi := 0
			for o: Dictionary in e.get("optional", []):
				var i := 0
				for l in o.get("lines", []):
					texts.append(["optional%d.%d" % [oi, i], String(l)])
					i += 1
				oi += 1
			for v: String in voices:
				for t: Array in texts:
					_add("npc.%s.%s%s" % [entry, t[0], "" if voices.size() == 1 else "@" + v], "npc", v, voices[v], t[1])


	func _fishing() -> void:
		var f := _json("res://data/fishing.json")
		var pip := VoiceCast.for_section("NPC_Pip")
		var pd: Dictionary = f.get("pip", {})
		for k: String in pd:
			if pd[k] is Array:
				var i := 0
				for l in pd[k]:
					_add("fishing.%s.%d" % [k, i], "fishing", pip, "Pip", String(l))
					i += 1
		if (f.get("teach", {}) as Dictionary).has("regift"):
			_add("fishing.regift", "fishing", pip, "Pip", String(f.teach.regift))


	func _secrets() -> void:
		var s := _json("res://data/secrets.json")
		for e: Dictionary in s.get("echoes", []):
			var by := String(e.get("by", ""))
			_add("echo.%d" % int(e.get("marker", 0)), "echo", VoiceCast.for_name(by), by, String(e.get("text", "")))
		var n := 0
		for v: Dictionary in s.get("verses", []):
			n += 1
			_add("verse.%d" % n, "verse", "kassius", "Kassius Vol", String(v.get("text", "")))
		# (no place names: the zone label shows them. Lore notes and landmarks, voiced once each: VoiceLore)
		var lore: Dictionary = s.get("lore", {})
		for k: String in lore:
			_add("lore.%s" % k, "lore", VoiceCast.NARRATOR, "Narrator", String((lore[k] as Array)[1]))
		var lm: Dictionary = s.get("landmarks", {})
		for k: String in lm:
			var d: Dictionary = lm[k]
			_add("landmark.%s" % k, "landmark", String(d.get("voice", VoiceCast.NARRATOR)), String(d.get("by", "Narrator")), String(d.text))


	func _ceremony() -> void:
		var i := 0
		var lines: Array = (load("res://scripts/world/o42_ceremony.gd") as GDScript).get_script_constant_map().get("LINES", [])
		for l: Array in lines:
			_add("ceremony.%d" % i, "ceremony", VoiceCast.for_name(String(l[0])), String(l[0]), String(l[1]))
			i += 1


	func _bosses() -> void:
		var re := RegEx.create_from_string("(intro_line|aggro_line|death_line)\\s*=\\s*\"((?:[^\"\\\\]|\\\\.)*)\"")
		for f in DirAccess.get_files_at("res://scripts/combat"):
			if not f.ends_with("_fight.gd"):
				continue
			var src := FileAccess.get_file_as_string("res://scripts/combat/" + f)
			for m in re.search_all(src):
				_add("boss.%s.%s" % [f.trim_suffix("_fight.gd"), m.get_string(1)], "boss", VoiceCast.NARRATOR, "Narrator",
					m.get_string(2).c_unescape())
