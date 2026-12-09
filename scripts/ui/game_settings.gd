class_name GameSettings
extends RefCounted
## Player-facing options, kept in user://settings.cfg ([ui] section), separate from the save file so they survive a
## new game. Read with GameSettings.instance().get_bool(key); setting a value saves it and emits `changed`.
## Options (key: default):
##   show_swing_timer: true    the auto-attack swing timer bar under the cast bar (CombatHud)
##   chat_size: (440, 190)     the chat box's size (ChatBox; its resize grip)
##   music_volume: 0.8         0..1, the "Music" audio bus (Kassius' song: KassiusMusic)
##   voice_volume: 0.9         0..1, the "Voice" audio bus (VoiceOver: quest and dialogue voices, barks)
##   voice_autoplay: true      voices play by themselves when a dialogue opens (off: only the replay button plays them)
##   subtitles: true           voiced lines said outside a dialogue window (barks, echoes, the ceremony) show as text
##   window:<id>               where a window was dragged to (UIWindow)

signal changed(key: String, value: Variant)

const DEFAULTS := {"show_swing_timer": true, "chat_size": Vector2(440, 190), "music_volume": 0.8, "voice_volume": 0.9,
	"voice_autoplay": true, "subtitles": true}
const MUSIC_BUS := "Music"
const VOICE_BUS := "Voice"

## Where it's stored; verify scripts point it at a scratch file.
static var path := "user://settings.cfg"
static var _instance: GameSettings

var _cfg := ConfigFile.new()


static func instance() -> GameSettings:
	if _instance == null:
		_instance = GameSettings.new()
		_instance._cfg.load(path)
	return _instance


func get_value(key: String) -> Variant:
	if not _cfg.has_section_key("ui", key):
		return DEFAULTS.get(key)
	return _cfg.get_value("ui", key)


func get_bool(key: String) -> bool:
	return bool(get_value(key))


func set_value(key: String, value: Variant) -> void:
	if get_value(key) == value:
		return
	_cfg.set_value("ui", key, value)
	_cfg.save(path)
	if key == "music_volume":
		apply_music_volume()
	elif key == "voice_volume":
		apply_voice_volume()
	changed.emit(key, value)


## The "Music" bus (made on first use, under Master) at the music_volume setting. Returns its index.
static func apply_music_volume() -> int:
	var i := AudioServer.get_bus_index(MUSIC_BUS)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, MUSIC_BUS)
		AudioServer.set_bus_send(i, &"Master")
	var v := clampf(float(instance().get_value("music_volume")), 0.0, 1.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(i, v <= 0.001)
	return i


## The "Voice" bus (made on first use, under Master) at the voice_volume setting. Returns its index.
static func apply_voice_volume() -> int:
	var i := AudioServer.get_bus_index(VOICE_BUS)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, VOICE_BUS)
		AudioServer.set_bus_send(i, &"Master")
	var v := clampf(float(instance().get_value("voice_volume")), 0.0, 1.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
	AudioServer.set_bus_mute(i, v <= 0.001)
	return i
