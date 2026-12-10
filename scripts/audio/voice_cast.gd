class_name VoiceCast
extends RefCounted
## Who speaks with which voice (data/voice_cast.json). Shared by the game (VoiceOver: which file to play) and the line
## extractor (tools/voice_lines.gd: which voice to generate), so a line is always made and looked up the same way.
##   for_section(section)   a roster NPC (data/npc_roster.cfg section, Npc3D.npc_id): its named voice, else a voice
##                          type by its role and body (types.rules; "_m" / "_f" from the body the game builds)
##   for_name(name)         a speaker by name: the cast's `names`, else the roster NPC with that display name (or one
##                          containing it: quest givers are written "Tech-Adept Mira Sennit", talk objectives "Pip")
##   gender(section)        "m" / "f": the roster appearance's body, or O42People.look()'s seeded one

const DATA := "res://data/voice_cast.json"
const NARRATOR := "narrator"
const PEOPLE := preload("res://scripts/world/o42_people.gd")     # (O42People: the city's seeded citizens)

static var _data: Dictionary
static var _by_name: Dictionary


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return _data


static func voices() -> Dictionary:
	return data().get("voices", {})


static func has_voice(id: String) -> bool:
	return voices().has(id)


## The voice a roster NPC speaks with ("" for a section the roster doesn't have).
static func for_section(section: String) -> String:
	var named: Dictionary = data().get("named", {})
	if named.has(section):
		return String(named[section])
	var cfg := CharacterCatalog.config()
	if not cfg.has_section(section):
		return ""
	var dialogue := String(cfg.get_value(section, "dialogue", section))
	var role := String(cfg.get_value(section, "role", ""))
	var display := String(cfg.get_value(section, "display_name", ""))
	var types: Dictionary = data().get("types", {})
	var type: Variant = types.get("default", "worker")
	for r: Dictionary in types.get("rules", []):
		if dialogue in r.get("dialogue", []) or role in r.get("role", []) or display in r.get("display_name", []) \
				or (r.get("section_prefix", []) as Array).any(func(p: String) -> bool: return section.begins_with(p)):
			type = r.type
			break
	if type is Array:                                    # (one per NPC: picked from its section name, stable)
		type = (type as Array)[absi(hash(section)) % (type as Array).size()]
	var id := "%s_%s" % [type, gender(section)]
	if not has_voice(id):
		id = String((types.get("missing_gender", {}) as Dictionary).get(id, id))
	return id if has_voice(id) else "worker_" + gender(section)


## The voice of a speaker by name ("" if nobody by that name speaks).
static func for_name(speaker: String) -> String:
	var names: Dictionary = data().get("names", {})
	if names.has(speaker):
		return String(names[speaker])
	if _by_name.is_empty():
		var cfg := CharacterCatalog.config()
		for s in cfg.get_sections():
			var dn := String(cfg.get_value(s, "display_name", ""))
			if dn != "" and not _by_name.has(dn):
				_by_name[dn] = s
	if _by_name.has(speaker):
		return for_section(String(_by_name[speaker]))
	for dn: String in _by_name:                          # ("Pip", "Hesketh Rowe": part of a display name)
		if speaker.length() >= 3 and (dn.contains(speaker) or speaker.contains(dn)):
			return for_section(String(_by_name[dn]))
	return ""


## A voice's gender ("m" / "f", "" if it isn't in the cast): O42Life matches its chatter's people to their voices.
static func gender_of(voice: String) -> String:
	return String((voices().get(voice, {}) as Dictionary).get("gender", ""))


## "m" or "f": the body the game builds for this roster NPC.
static func gender(section: String) -> String:
	var cfg := CharacterCatalog.config()
	var app: Variant = cfg.get_value(section, "appearance", {})
	if app is Dictionary and (app as Dictionary).has("body_type"):
		return "f" if String(app.body_type) == "feminine" else "m"
	var body := String(cfg.get_value(section, "look_body", ""))
	if body != "":
		return body
	if cfg.has_section_key(section, "look_seed") or cfg.has_section_key(section, "look_families"):
		return "f" if String(PEOPLE.look(section).get("body_type", "masculine")) == "feminine" else "m"
	return "m"
