extends Node
## Outpost-42's sound (Outpost42City): ambient slots -- the game plays each file when it's there and runs fine without
## (assets/audio/ambient/README.md lists them):
##   o42_crowd.ogg          the crowd's murmur, everywhere people are (Synth.murmur stands in until the file comes)
##   o42_hum.ogg            the station's air handlers, everywhere (Synth.hum stands in)
##   o42_announcements.ogg  the public address, now and then (ANNOUNCE_EVERY s), from the nearest district's speakers
##   o42_tram.ogg           each maglev train's hum and whoosh (positional, on the middle car)
##   o42_bar_music.ogg      The Event Horizon's music, from its stage (positional)
##   o42_underdecks.ogg     the Underdecks' drips and steam (positional: the Steamworks)
## The Music bus carries the bar's music; the rest is on the master bus.

const DIR := "res://assets/audio/ambient/"
const ANNOUNCE_EVERY := 150.0

var city: Outpost42City
var _players: Array[Node] = []
var _announce: AudioStreamPlayer
var _t := 0.0
var missing: Array[String] = []


func _ready() -> void:
	name = "O42Audio"
	city = get_parent() as Outpost42City


func _stream(file: String) -> AudioStream:
	var p := DIR + file
	if ResourceLoader.exists(p):
		return load(p)
	if not file in missing:
		missing.append(file)
	return null


func start() -> void:
	stop()
	var crowd := _stream("o42_crowd.ogg")
	_flat("Crowd", crowd if crowd else Synth.murmur(6.0, 0.3), -14.0 if crowd else -22.0)
	var hum := _stream("o42_hum.ogg")
	_flat("Hum", hum if hum else Synth.hum(4.0, 0.25), -18.0 if hum else -26.0)
	_announce = AudioStreamPlayer.new()
	_announce.name = "Announcements"
	_announce.stream = _stream("o42_announcements.ogg")
	_announce.volume_db = -10.0
	add_child(_announce)
	_players.append(_announce)
	var tram := _stream("o42_tram.ogg")
	if tram and city.tram:
		for tr: Dictionary in city.tram.trains:
			var a := AudioStreamPlayer3D.new()
			a.name = "TramSound"
			a.stream = tram
			a.max_distance = 70.0
			a.unit_size = 12.0
			(tr.root as Node3D).add_child(a)
			a.play()
			_players.append(a)
	var bar := _stream("o42_bar_music.ogg")
	if bar and city.has_marker("Stage_EventHorizon"):
		var b := AudioStreamPlayer3D.new()
		b.name = "BarMusic"
		b.stream = bar
		b.bus = GameSettings.MUSIC_BUS
		b.max_distance = 45.0
		b.unit_size = 8.0
		city.add_child(b)
		b.position = (city.markers["Stage_EventHorizon"].xform as Transform3D).origin + Vector3.UP * 2.0
		b.play()
		_players.append(b)
	var deck := _stream("o42_underdecks.ogg")
	if deck and city.has_marker("Discovery_Steamworks"):
		var d := AudioStreamPlayer3D.new()
		d.name = "UnderdecksSound"
		d.stream = deck
		d.max_distance = 90.0
		d.unit_size = 20.0
		city.add_child(d)
		d.position = (city.markers["Discovery_Steamworks"].xform as Transform3D).origin
		d.play()
		_players.append(d)
	var amb := AudioServer.get_bus_name(GameSettings.apply_bus("ambience_volume"))   # (the bar's music stays on Music)
	for p: Node in _players:
		if p.get("bus") == &"Master":
			p.set("bus", amb)
	if not missing.is_empty():
		print("[o42_audio] ambient files not found (slots ready; add these to enable): %s" % ", ".join(missing))


func _flat(n: String, s: AudioStream, db: float) -> void:
	var a := AudioStreamPlayer.new()
	a.name = n
	a.stream = s
	a.volume_db = db
	add_child(a)
	a.play()
	_players.append(a)


func stop() -> void:
	for p in _players:
		if is_instance_valid(p):
			p.queue_free()
	_players.clear()


func _process(delta: float) -> void:
	if not city.inside or _announce == null or _announce.stream == null:
		return
	_t += delta
	if _t >= ANNOUNCE_EVERY:
		_t = 0.0
		_announce.play()
