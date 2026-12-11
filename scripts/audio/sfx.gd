class_name Sfx
extends Node
## Sound effects: one pooled player for every combat / footstep / loot / UI sound. Events and their files come from
## data/sfx.json (tools/audio/import_sfx.py writes it; docs/CREDITS.md lists every file). Usage:
##   Sfx.play(&"hit_flesh", enemy)            positional: at a Node3D (or a Vector3); falloff over the event's range
##   Sfx.play(&"ui_click")                    flat (range 0 events, or no position given)
## Rules (game-feel / audio-design):
##  - pools, never new nodes in a fight: POOL_3D positional and POOL_2D flat players, made once;
##  - voice limits: an event plays at most its "voices" at once (the oldest of it is cut), and when a pool is full the
##    oldest sound overall is cut -- a 5-player fight stays a mix, not a wall;
##  - a sound further from the listener than its range is not played at all (culled: no voice spent);
##  - the same event twice within DEDUPE s and DEDUPE_DIST m is one sound (an AoE hitting 6 mobs is one thump, a bit
##    louder), and the file is never the same as the last one, pitch +- the event's spread;
##  - buses: each event names one (SFX / UI); GameSettings' sliders set them.
## stats (played / culled / stolen / deduped) is for verify_combat_juice.

const DATA := "res://data/sfx.json"
const POOL_3D := 28
const POOL_2D := 10
const DEDUPE := 0.035
const DEDUPE_DIST := 2.5

static var _instance: Sfx
## Turned off by tools that must stay silent (contact sheets are fine with it on: the dummy driver plays nothing).
static var enabled := true

var events: Dictionary = {}                  # name -> {streams: Array[AudioStream], bus, db, pitch, range, voices}
var stats := {"played": 0, "culled": 0, "stolen": 0, "deduped": 0}
var _free3d: Array[AudioStreamPlayer3D] = []
var _free2d: Array[AudioStreamPlayer] = []
var _busy: Array[Dictionary] = []            # {p, event, t, pos}  oldest first
var _last_file: Dictionary = {}              # event -> index of the stream played last
var _rng := RandomNumberGenerator.new()


static func instance() -> Sfx:
	if _instance == null or not is_instance_valid(_instance):
		_instance = Sfx.new()
		_instance.name = "Sfx"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)   # (sounds start next frame)
	return _instance


## Plays `event` (at a Node3D or Vector3 if it is positional). Returns true if a sound started.
static func play(event: StringName, at: Variant = null, db_offset := 0.0) -> bool:
	if not enabled:
		return false
	return instance()._play(event, at, db_offset)


func _init() -> void:
	_rng.randomize()
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if not d is Dictionary:
		push_warning("[sfx] %s missing: no sound effects" % DATA)
		return
	for ev: String in (d as Dictionary).get("events", {}):
		var e: Dictionary = d.events[ev]
		var streams: Array[AudioStream] = []
		for path: String in e.get("streams", []):
			var s := load(path) as AudioStream
			if s:
				streams.append(s)
		if streams.is_empty():
			continue
		events[StringName(ev)] = {"streams": streams, "bus": StringName(e.get("bus", "SFX")), "db": float(e.get("db", 0)),
			"pitch": float(e.get("pitch", 0)), "range": float(e.get("range", 0)), "voices": int(e.get("voices", 4))}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameSettings.apply_bus("sfx_volume")
	GameSettings.apply_bus("ui_volume")
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.name = "S3D_%d" % i
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.panning_strength = 0.8
		p.finished.connect(_release.bind(p))
		add_child(p)
		_free3d.append(p)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.name = "S2D_%d" % i
		p.finished.connect(_release.bind(p))
		add_child(p)
		_free2d.append(p)


func has_event(event: StringName) -> bool:
	return events.has(event)


## Sounds playing now (for the verify and the perf overlay).
func active() -> int:
	return _busy.size()


func active_of(event: StringName) -> int:
	var n := 0
	for b in _busy:
		if b.event == event:
			n += 1
	return n


func _play(event: StringName, at: Variant, db_offset: float) -> bool:
	if not is_inside_tree() or not events.has(event):
		return false
	var e: Dictionary = events[event]
	var pos := Vector3.ZERO
	var positional := false
	if at is Node3D and is_instance_valid(at) and (at as Node3D).is_inside_tree():
		pos = (at as Node3D).global_position
		positional = true
	elif at is Vector3:
		pos = at
		positional = true
	positional = positional and float(e.range) > 0.0
	if positional:
		var cam := get_viewport().get_camera_3d()
		if cam and cam.global_position.distance_to(pos) > float(e.range):
			stats.culled += 1
			return false
	var now := Time.get_ticks_msec() / 1000.0
	var same := 0
	for b in _busy:                                       # dedupe + this event's voice count
		if b.event != event:
			continue
		same += 1
		if now - float(b.t) < DEDUPE and (not positional or (b.pos as Vector3).distance_to(pos) < DEDUPE_DIST):
			stats.deduped += 1
			var bp: Node = b.p
			bp.set("volume_db", minf(float(bp.get("volume_db")) + 1.5, float(e.db) + db_offset + 4.0))
			return false
	if same >= int(e.voices):
		for b in _busy:
			if b.event == event:
				_cut(b.p)
				stats.stolen += 1
				break
	var p: Node = _take(positional)
	if p == null:
		return false
	var streams: Array[AudioStream] = e.streams
	var idx := _rng.randi() % streams.size()
	if streams.size() > 1 and idx == int(_last_file.get(event, -1)):
		idx = (idx + 1 + _rng.randi() % (streams.size() - 1)) % streams.size()
	_last_file[event] = idx
	p.set("stream", streams[idx])
	p.set("bus", e.bus)
	p.set("volume_db", float(e.db) + db_offset)
	p.set("pitch_scale", 1.0 + _rng.randf_range(-float(e.pitch), float(e.pitch)))
	if positional:
		var p3 := p as AudioStreamPlayer3D
		p3.max_distance = float(e.range)
		p3.unit_size = maxf(float(e.range) / 6.0, 1.5)
		p3.global_position = pos
	p.call("play")
	_busy.append({"p": p, "event": event, "t": now, "pos": pos})
	stats.played += 1
	return true


## A free player of the kind wanted; when the pool is empty the oldest sound of that kind is cut for it.
func _take(positional: bool) -> Node:
	if positional and not _free3d.is_empty():
		return _free3d.pop_back()
	if not positional and not _free2d.is_empty():
		return _free2d.pop_back()
	for b in _busy:
		if (b.p is AudioStreamPlayer3D) == positional:
			var p: Node = b.p
			_cut(p)
			stats.stolen += 1
			return (_free3d.pop_back() if positional else _free2d.pop_back())
	return null


func _cut(p: Node) -> void:
	p.call("stop")
	_release(p)


func _release(p: Node) -> void:
	for i in _busy.size():
		if _busy[i].p == p:
			_busy.remove_at(i)
			if p is AudioStreamPlayer3D:
				_free3d.append(p)
			else:
				_free2d.append(p)
			return
