class_name VoiceLore
extends RefCounted
## Voiced lore: what a place says once. Voice is for characters and lore only -- no place names are spoken (the zone
## label shows those). Every entry plays ONCE per character, the first time it's found, then never by itself again;
## each one heard goes into the journal's HEARD LORE tab (CollectionsPanel), grouped by zone, to replay any time.
## Entries (from data/secrets.json):
##   echo.<marker>    an Ash Echo, in its author's voice
##   verse.<n>        one of Kassius's verses
##   lore.<key>       a Kessler Deepworks trace or an Underdeep log (the narrator)
##   landmark.<key>   a landmark's story or a Kessler broadcast, on first discovering it (landmarks: its voice)
## Heard: the character's flag "heard:<id>" (QuestLog: saved per character).

const ZONES := ["Ashen Reaches", "The Underdeep", "Outpost-42"]

static var _entries: Array = []


## Every voiced lore entry: {id, zone, title, speaker, voice, text}.
static func entries() -> Array:
	if not _entries.is_empty():
		return _entries
	var s := Secrets.data()
	var out: Array = []
	for e: Dictionary in s.get("echoes", []):
		var by := String(e.get("by", ""))
		out.append({"id": "echo.%d" % int(e.get("marker", 0)), "zone": "Ashen Reaches",
			"title": String(e.get("title", "Ash Echo")), "speaker": by, "voice": VoiceCast.for_name(by), "text": String(e.get("text", ""))})
	var n := 0
	for v: Dictionary in s.get("verses", []):
		n += 1
		out.append({"id": "verse.%d" % n, "zone": "Ashen Reaches", "title": "The Song Beneath the Ash, %d" % n,
			"speaker": "Kassius Vol", "voice": "kassius", "text": String(v.get("text", ""))})
	var lore: Dictionary = s.get("lore", {})
	for k: String in lore:
		var l: Array = lore[k]
		out.append({"id": "lore.%s" % k, "zone": "The Underdeep" if k.begins_with("UD_") else "Ashen Reaches",
			"title": String(l[0]), "speaker": "Narrator", "voice": VoiceCast.NARRATOR, "text": String(l[1])})
	var lm: Dictionary = s.get("landmarks", {})
	for k: String in lm:
		var d: Dictionary = lm[k]
		out.append({"id": "landmark.%s" % k, "zone": "Outpost-42" if k.begins_with("O42_") else "Ashen Reaches",
			"title": String(d.get("title", "")), "speaker": String(d.get("by", "Narrator")),
			"voice": String(d.get("voice", VoiceCast.NARRATOR)), "text": String(d.get("text", ""))})
	_entries = out
	return _entries


static func entry(id: String) -> Dictionary:
	for e: Dictionary in entries():
		if e.id == id:
			return e
	return {}


static func heard(id: String) -> bool:
	return bool(QuestLog.instance().flags.get("heard:" + id, false))


## Every entry this character has heard, in order.
static func heard_entries() -> Array:
	return entries().filter(func(e: Dictionary) -> bool: return heard(String(e.id)))


## The first time this character finds `id`: say it and mark it heard (true). After that: nothing (false) -- the
## journal replays it.
static func play_once(id: String) -> bool:
	var e := entry(id)
	if e.is_empty() or heard(id):
		return false
	QuestLog.instance().set_flag("heard:" + id)
	VoiceOver.instance().say(String(e.voice), String(e.text))
	return true


## Says a heard entry again (the journal's play button: plays even with auto-play off).
static func replay(id: String) -> bool:
	var e := entry(id)
	if e.is_empty() or not heard(id):
		return false
	return VoiceOver.instance().say(String(e.voice), String(e.text), true)
