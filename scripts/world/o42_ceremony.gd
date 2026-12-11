extends Node
## The honour ceremony on Outpost-42's Arrival Docks stage (the quest "A Hero's Welcome": data/quests.json), the
## first time the shuttle brings the player up:
##   on arrival   a seated audience on the ceremony benches (Sit_Ceremony_*), a standing crowd round the stage and the
##                dignitaries on it -- Director Halvard Voss of Kessler Deepworks at the podium (NPC_CeremonySpeaker),
##                Councillor Holt and Envoy Marrow beside him; the objective: step up onto the stage
##   the ceremony walking onto the honoree's spot (Ceremony_HonoreeSpot) starts it: the player is held there facing the
##                podium while the speeches play (LINES: subtitles and Say), applause twice (the crowd cheering, a
##                synthesized clapping); Voss thanks you for Ashfall, the Council too -- and Kessler's envoy is a little
##                too interested in what you found below. Voss gives you a Recall Beacon (RecallBeacon.grant).
##   after        the quest completes (QuestLog.record_talk with Voss: auto turn-in), the audience stays, you're free
## Esc / Space skip a line; skip() ends it at once (the beacon and the quest still come). Flag o42_ceremony_done.

const QUEST := "a_heros_welcome"
const SPEAKER := "Director Halvard Voss"
const TRIGGER := 3.2
## [speaker, line, applause after]
const LINES := [
	["Director Halvard Voss", "Citizens of Outpost-42! Honoured members of the Council! Today we welcome someone who walked into the dark beneath Ashfall -- and walked back out.", false],
	["Director Halvard Voss", "The Maw is dead. The Brood is broken. Ashfall Station endures -- because of the person standing before you.", true],
	["Councillor Amara Holt", "On behalf of the Station Council: Ashfall's lamps are still burning tonight. Thank you. All of us.", false],
	["Envoy Ilse Marrow", "Kessler Deepworks lost a survey team down there. You must have passed their annex... Did anything of theirs survive? Logs, samples -- a recording, perhaps? The company would be so grateful.", false],
	["Director Halvard Voss", "Ilse. Not here. (He turns back to you, smiling.) Forgive my colleague's enthusiasm. Please -- accept this Recall Beacon, keyed to Ashfall. You need never be far from home.", true],
	["Director Halvard Voss", "Outpost-42 is yours. Explore, rest, spend your well-earned Credits. You'll find our people very... attentive.", false],
]
const LINE_TIME := 6.0

var city: Outpost42City
var running := false
var done := false
var line_index := -1
var _guests: Array[Node3D] = []
var _staged := false
var _subs: CanvasLayer
var _who: Label
var _text: Label
var _player: Node3D
var _skip := false
var _applause: AudioStreamPlayer3D


func _ready() -> void:
	name = "O42Ceremony"
	city = get_parent() as Outpost42City
	done = QuestLog.instance().flags.get("o42_ceremony_done", false)
	city.chunk_loaded.connect(func(k: String, _n: Node3D) -> void:
		if k == "ArrivalDocks" and pending():
			_stage())


## Is the ceremony still to come (A Hero's Welcome taken, not done)?
func pending() -> bool:
	return not done and QuestLog.instance().get_state(QUEST) == QuestLog.STATE_ACTIVE


func on_arrival() -> void:
	if not pending():
		return
	if city.is_loaded("ArrivalDocks"):
		_stage()
	QuestLog.instance().notify.emit("Objective: step onto the ceremony stage, east of the landing pad.", "system")


## The audience, the crowd and the dignitaries.
func _stage() -> void:
	if _staged:
		return
	_staged = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 2042
	var fams := ["strider", "envoy", "scav_jacket", "vacsuit", "vacsuit2"]
	for n in city.marker_names("Sit_Ceremony"):
		var w := O42Walker.new()
		w.city = city
		w.mode = "sit"
		w.seat_marker = n
		if w.setup(O42People_dress(rng, fams[rng.randi() % fams.size()], "", null), rng.randi()):
			w.name = "Audience_" + n
			city.add_child(w)
			_guests.append(w)
	var spot: Vector3 = (city.markers["Ceremony_HonoreeSpot"].xform as Transform3D).origin
	var speaker: Transform3D = city.markers["NPC_CeremonySpeaker"].xform
	var to_honoree := (spot - speaker.origin) * Vector3(1, 0, 1)
	var side := to_honoree.normalized().cross(Vector3.UP)
	for i in 2:                                  # the Councillor and the envoy flank the podium
		var w := O42Walker.new()
		w.city = city
		w.mode = "sit"
		w.seat_marker = ""
		var look := O42People_dress(rng, "envoy", "f", [[0.12, 0.20, 0.38, 0.85], [0.8, 0.8, 0.82, 0.85], [0.75, 0.62, 0.3, 0.85]] if i == 0 \
			else [[0.30, 0.31, 0.34, 0.85], [0.78, 0.55, 0.18, 0.85], [0.85, 0.62, 0.20, 0.85]])
		if w.setup(look, 77 + i):
			w.name = "Dignitary_%d" % i
			w.mode = "stand"
			city.add_child(w)
			w.position = speaker.origin + side * (2.6 if i == 0 else -2.6) - to_honoree.normalized() * 0.8
			w.rotation.y = atan2(-to_honoree.x, -to_honoree.z)
			_guests.append(w)
	for i in 14:                                  # a standing crowd round the front of the stage
		var a := PI * (0.15 + 0.7 * float(i) / 13.0)
		var at := spot + to_honoree.normalized() * (7.0 + rng.randf_range(0.0, 3.0)) + side * cos(a) * 9.0 - Vector3.UP * 1.6
		var w := O42Walker.new()
		w.city = city
		w.mode = "stand"
		if w.setup(O42People_dress(rng, fams[rng.randi() % fams.size()], "", null), rng.randi()):
			w.name = "Crowd_%d" % i
			city.add_child(w)
			w.position = at
			var face := spot - at
			w.rotation.y = atan2(-face.x, -face.z)
			_guests.append(w)
	for i in 2:                                   # the stage lit warm: the podium and the honoree's spot
		var sl := SpotLight3D.new()
		sl.name = "StageLight_%d" % i
		sl.light_color = Color(1.0, 0.86, 0.62)
		sl.light_energy = 6.0
		sl.spot_range = 22.0
		sl.spot_angle = 24.0
		sl.spot_attenuation = 0.8
		sl.shadow_enabled = false
		city.add_child(sl)
		var target := spot if i == 0 else speaker.origin
		sl.position = target + to_honoree.normalized() * 9.0 + Vector3.UP * 11.0 + side * (3.0 if i == 0 else -3.0)
		sl.look_at(city.to_global(target + Vector3.UP * 1.0), Vector3.UP)
		_guests.append(sl)
	_applause = AudioStreamPlayer3D.new()
	_applause.stream = Synth.applause(5.5, 50, 0.6)
	_applause.max_distance = 80.0
	_applause.unit_size = 14.0
	city.add_child(_applause)
	_applause.position = spot + to_honoree.normalized() * 8.0


static func O42People_dress(rng: RandomNumberGenerator, family: String, body: String, cols: Variant) -> Dictionary:
	return (load("res://scripts/world/o42_people.gd") as GDScript).dress(rng, family, body, cols)


func _process(_d: float) -> void:
	if running or not pending() or not city.inside:
		return
	var p := Interaction.instance().get_player()
	if p == null or not city.has_marker("Ceremony_HonoreeSpot"):
		return
	var spot := city.marker_pos("Ceremony_HonoreeSpot")
	if Vector2(p.global_position.x - spot.x, p.global_position.z - spot.z).length() < TRIGGER and absf(p.global_position.y - spot.y) < 1.5:
		start(p)


## The ceremony itself (also tests: start(player)).
func start(player: Node3D) -> void:
	if running or done:
		return
	running = true
	_player = player
	if not _staged:
		_stage()
	var spot := city.marker_xform("Ceremony_HonoreeSpot")
	var sp := city.marker_pos("NPC_CeremonySpeaker")
	var face := (sp - spot.origin) * Vector3(1, 0, 1)
	Outpost42City._put(player, Transform3D(Basis(Vector3.UP, atan2(-face.x, -face.z)), spot.origin))
	player.set_physics_process(false)
	_build_subs()
	for i in LINES.size():
		line_index = i
		var l: Array = LINES[i]
		_who.text = String(l[0])
		_text.text = String(l[1])
		Chat.instance().post(Chat.message("say", String(l[1]), String(l[0]), "npc:o42_ceremony"))
		var vo := VoiceOver.instance()
		var hold := LINE_TIME
		if vo.say(VoiceCast.for_name(String(l[0])), String(l[1])):      # (spoken: as long as the voice takes)
			hold = maxf(3.0, vo.length() + 0.8)
		var t := 0.0
		_skip = false
		while t < hold and not _skip and running:
			await get_tree().process_frame
			t += get_process_delta_time()
		vo.stop()
		if not running:
			break
		if bool(l[2]):
			applaud()
			if i == 4:
				RecallBeacon.grant()
	finish()


## The crowd cheers and the hall claps.
func applaud() -> void:
	if _applause:
		_applause.play()
	for g in _guests:
		if is_instance_valid(g) and g.has_method("cheer"):
			g.cheer()


## Ends it now (Esc, or the last line): the beacon, the quest, the player free.
func finish() -> void:
	if done:
		return
	running = false
	done = true
	RecallBeacon.grant()
	QuestLog.instance().set_flag("o42_ceremony_done")
	QuestLog.instance().record_talk(SPEAKER)
	if _subs:
		_subs.queue_free()
		_subs = null
	if _player and is_instance_valid(_player):
		_player.set_physics_process(true)
	QuestLog.instance().notify.emit("The applause fades. Outpost-42 is yours to explore.", "story")


func skip() -> void:
	running = false
	finish()


func _unhandled_input(event: InputEvent) -> void:
	if not running:
		return
	if event.is_action_pressed("ui_cancel"):
		skip()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_SPACE:
		_skip = true
		get_viewport().set_input_as_handled()


func _build_subs() -> void:
	_subs = CanvasLayer.new()
	_subs.layer = 40
	_subs.name = "CeremonySubtitles"
	add_child(_subs)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bg.offset_left = -560
	bg.offset_right = 560
	bg.offset_top = -230
	bg.offset_bottom = -110
	_subs.add_child(bg)
	_who = UIKit.label("", 22, UIKit.AMBER, "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
	_who.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_who.offset_top = 10
	_who.offset_bottom = -80
	bg.add_child(_who)
	_text = UIKit.label("", 19, UIKit.TEXT, "medium", HORIZONTAL_ALIGNMENT_CENTER)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_text.offset_top = 40
	_text.offset_left = 20
	_text.offset_right = -20
	bg.add_child(_text)
	var hint := UIKit.label("[Space] next   [Esc] skip", 14, UIKit.TEXT_DIM, "label", HORIZONTAL_ALIGNMENT_RIGHT)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.offset_left = -260
	hint.offset_top = -26
	hint.offset_right = -12
	hint.offset_bottom = -4
	bg.add_child(hint)


## The screenshot (tools/o42_shots.gd): the audience in, the player on the spot, a line up, the crowd cheering.
func stage_for_shot() -> void:
	_stage()
	var p := Interaction.instance().get_player()
	if p and not running:
		done = false
		running = false
		start(p)
		await get_tree().create_timer(0.5).timeout
		_skip = true
		await get_tree().create_timer(0.5).timeout
		applaud()
