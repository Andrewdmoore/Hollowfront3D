class_name KassiusMusic
extends Node3D
## Kassius Vol's song at The Last Light: while he is on the cantina's band corner (NPC_Kassius_Night is present: night,
## NpcSpawner's schedule), "The Song Beneath the Ash" plays as positional audio from the stage
## (LastLight_Stage_PerformerSpot), on the "Music" bus (Settings: music volume). When the instrumental version is
## there too, it loops between full plays: song, instrumental, song... Without the song's file nothing plays (the
## files are optional: drop them into assets/audio/music/). Atmosphere adds it.

const SONG := "res://assets/audio/music/kassius_song_beneath_the_ash.mp3"
const INSTRUMENTAL := "res://assets/audio/music/kassius_song_beneath_the_ash_instrumental.mp3"
const PERFORMER := "NPC_Kassius_Night"
const STAGE := "LastLight_Stage_PerformerSpot"
## heard across the cantina, faint out on the plaza (m)
const UNIT_SIZE := 7.0
const MAX_DISTANCE := 38.0
const CHECK_EVERY := 0.5

var player: AudioStreamPlayer3D
var _song: AudioStream
var _instrumental: AudioStream
var _spawner: Node
var _t := 0.0
## what plays next after the current track: "song" / "instrumental"
var _next := "instrumental"


func _ready() -> void:
	_song = _load(SONG)
	_instrumental = _load(INSTRUMENTAL)
	if _song == null:
		set_process(false)
		return
	var root := get_tree().current_scene
	var stage := root.find_child(STAGE, true, false) as Node3D if root else null
	_spawner = root.get_node_or_null("Npcs") if root else null
	if stage == null or _spawner == null or not _spawner.has_method("is_present"):
		set_process(false)
		return
	player = AudioStreamPlayer3D.new()
	player.name = "KassiusSong"
	player.bus = StringName(GameSettings.MUSIC_BUS)
	player.unit_size = UNIT_SIZE
	player.max_distance = MAX_DISTANCE
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.attenuation_filter_cutoff_hz = 9000.0
	add_child(player)
	player.global_position = stage.global_position + Vector3.UP * 1.3
	player.finished.connect(_on_finished)
	GameSettings.apply_music_volume()


static func _load(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStream
	if s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = false
	return s


## Is he on stage now?
func performing() -> bool:
	return _spawner != null and bool(_spawner.is_present(PERFORMER))


func playing() -> bool:
	return player != null and player.playing


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = CHECK_EVERY
	var on := performing()
	if on and not player.playing:
		player.stream = _song
		_next = "instrumental"
		player.play()
	elif not on and player.playing:
		player.stop()


func _on_finished() -> void:
	if not performing():
		return
	if _next == "instrumental" and _instrumental:
		player.stream = _instrumental
		_next = "song"
	else:
		player.stream = _song
		_next = "instrumental"
	player.play()
