class_name DroneRace
extends Node
## Drone races over the Grand Concourse (Outpost42City; docs/OUTPOST42.md "Things to do"): every RACE_EVERY s four
## racing drones fly LAPS laps of a ring over the Concourse. A betting terminal on the floor takes a bet on one until
## the race starts (BET_CLOSE s before); odds by the drones' form; the winner pays the odds on the stake.
## The result is drawn when the race starts (finish times from each drone's pace and a little luck) and the drones
## fly it out, so what you watch is what you bet on. race_result(seed) is plain logic for tests.

const RACE_EVERY := 150.0
const BET_CLOSE := 10.0
const LAPS := 3
const RADIUS := 22.0
const HEIGHT := 9.0
const BETS := [10, 25, 50]
## name, colour, pace (lap seconds, lower is faster), odds (pays stake x)
const DRONES := [["Red Comet", Color(1.0, 0.25, 0.2), 9.6, 2], ["Blue Shift", Color(0.25, 0.55, 1.0), 9.9, 3],
	["Gold Rush", Color(1.0, 0.8, 0.2), 10.2, 4], ["Green Ghost", Color(0.35, 1.0, 0.45), 10.5, 6]]

var city: Outpost42City
var center := Vector3.ZERO
var terminal: Node3D
var nodes: Array[Node3D] = []
var t_next := 40.0
var racing := false
var race_t := 0.0
var times: Array = []          # each drone's finish time this race
var bet := {}                  # {drone, stake}
var last_winner := -1
var races_run := 0


func _ready() -> void:
	name = "DroneRace"
	city = get_parent() as Outpost42City
	if city.has_marker("District_GrandConcourse"):
		center = (city.markers["District_GrandConcourse"].xform as Transform3D).origin
	for i in DRONES.size():
		var d := _drone(DRONES[i][1])
		d.name = "RaceDrone_%d" % i
		city.add_child(d)
		nodes.append(d)
		_place(i, 0.0, 0.0)
	terminal = Terminal.new()
	terminal.set("race", self)
	terminal.name = "DroneRace_Terminal"
	city.add_child(terminal)
	terminal.position = _terminal_spot()


static func instance(tree: SceneTree) -> DroneRace:
	var c := Outpost42City.current(tree)
	return c.get_node_or_null("DroneRace") as DroneRace if c else null


func _terminal_spot() -> Vector3:
	var r := Outpost42City._json(Outpost42City.DIR + "routes.json")
	var best := center + Vector3(0.0, 0.0, 14.0)
	var best_d := INF
	for q: Array in (r.get("chatter", {}) as Dictionary).get("GrandConcourse", []):
		var p := Vector3(float(q[0]), float(q[1]), float(q[2]))
		if absf(p.distance_to(center) - 18.0) < best_d:
			best_d = absf(p.distance_to(center) - 18.0)
			best = p
	return best


## Finish times for a race (seconded by rng): pace x laps, give or take a few seconds of luck.
static func race_result(rng: RandomNumberGenerator) -> Array:
	var out := []
	for d: Array in DRONES:
		out.append(float(d[2]) * LAPS + rng.randf_range(-2.2, 2.2))
	return out


static func winner_of(t: Array) -> int:
	var w := 0
	for i in t.size():
		if float(t[i]) < float(t[w]):
			w = i
	return w


func seconds_to_start() -> float:
	return t_next


func betting_open() -> bool:
	return not racing and t_next > BET_CLOSE and bet.is_empty()


## A bet on drone `i`. False if betting's closed or you can't pay.
func place_bet(i: int, stake: int) -> bool:
	var ql := QuestLog.instance()
	if not betting_open() or i < 0 or i >= DRONES.size() or ql.credits < stake:
		return false
	ql.credits -= stake
	ql.stats_changed.emit()
	bet = {"drone": i, "stake": stake}
	ql.notify.emit("Bet placed: %d Credits on %s (pays %d to 1). Race in %d s." % [stake, DRONES[i][0], int(DRONES[i][3]), int(t_next)], "system")
	return true


## Starts a race now (tests; else the clock does).
func start_race(seed_value := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else randi()
	times = race_result(rng)
	racing = true
	race_t = 0.0
	if _near():
		QuestLog.instance().notify.emit("DRONE RACE: they're off! %d laps of the Concourse." % LAPS, "system")


func finish_race() -> void:
	racing = false
	races_run += 1
	last_winner = winner_of(times)
	t_next = RACE_EVERY
	var ql := QuestLog.instance()
	if not bet.is_empty():
		var won := int(bet.drone) == last_winner
		if won:
			var pay := int(bet.stake) * int(DRONES[last_winner][3])
			ql.credits += pay
			ql.stats_changed.emit()
			ql.set_flag("o42_race_won", int(ql.flags.get("o42_race_won", 0)) + 1)
			ql.notify.emit("DRONE RACE: %s wins! Your bet pays %d Credits." % [DRONES[last_winner][0], pay], "system")
		else:
			ql.notify.emit("DRONE RACE: %s wins. Your %s didn't. Better luck next race." % [DRONES[last_winner][0], DRONES[int(bet.drone)][0]], "system")
		ql.record_secret("o42_race_bet")
		bet = {}
	elif _near():
		ql.notify.emit("DRONE RACE: %s wins!" % DRONES[last_winner][0], "system")


func _near() -> bool:
	var p := Interaction.instance().get_player()
	return p != null and city.to_local(p.global_position).distance_to(center) < 70.0


func _process(delta: float) -> void:
	if not city.inside:
		return
	if racing:
		race_t += delta
		var longest := 0.0
		for i in DRONES.size():
			var tt := float(times[i])
			longest = maxf(longest, tt)
			var laps := minf(race_t / tt, 1.0) * LAPS
			_place(i, laps * TAU, race_t)
		if race_t >= longest + 1.0:
			finish_race()
	else:
		t_next -= delta
		for i in DRONES.size():
			_place(i, -0.12 * i, race_t + i)               # (lined up at the start, bobbing)
		if t_next <= 0.0:
			start_race()


func _place(i: int, ang: float, t: float) -> void:
	if i >= nodes.size():
		return
	var r := RADIUS + (i - 1.5) * 1.2
	var p := center + Vector3(cos(ang) * r, HEIGHT + sin(t * 3.0 + i) * 0.25, sin(ang) * r)
	nodes[i].position = p
	nodes[i].rotation.y = -ang


func _drone(col: Color) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.2, 0.5)
	body.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 2.0
	body.material_override = m
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.visibility_range_end = 120.0
	root.add_child(body)
	return root


## The betting terminal: F -> the next race's odds and a bet.
class Terminal extends Node3D:
	var race: DroneRace
	var npc_id := "o42_drone_race"
	var display_name := "Drone Race Betting"
	var interact_range := 2.6
	var conversation_range := 6.0
	var low_priority := true
	var _hint: Label3D

	func _ready() -> void:
		add_to_group(&"interactable")
		_hint = Label3D.new()
		_hint.text = "DRONE RACES  ·  [F] Bet"
		_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hint.font_size = 30
		_hint.outline_size = 10
		_hint.pixel_size = 0.005
		_hint.position.y = 2.2
		_hint.modulate = Color(1.0, 0.8, 0.3)
		_hint.visibility_range_end = 35.0
		add_child(_hint)
		var post := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 1.3, 0.35)
		post.mesh = bm
		post.position.y = 0.65
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.12, 0.13, 0.15)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.7, 0.2)
		m.emission_energy_multiplier = 0.4
		post.material_override = m
		add_child(post)

	func _process(_d: float) -> void:
		_hint.text = ("DRONE RACE IN %d s  ·  [F] Bet" % int(race.t_next)) if not race.racing else "DRONE RACE: LIVE!"

	func interact() -> void:
		if not race.betting_open():
			QuestLog.instance().notify.emit("Betting's closed for this race." if race.bet.is_empty() else "Your bet's in. Watch the ring!", "system")
			return
		var opts: Array[String] = []
		for d: Array in DroneRace.DRONES:
			opts.append("%s  (pays %d to 1)" % [d[0], int(d[3])])
		ChoiceMenu.open(get_tree(), "Drone Races", "Next race in %d s. Who's your pick?" % int(race.t_next), opts, func(i: int) -> void:
			if i < 0:
				return
			var stakes: Array[String] = []
			for s: int in DroneRace.BETS:
				stakes.append("%d Credits" % s)
			ChoiceMenu.open(get_tree(), "Drone Races", "How much on %s?" % DroneRace.DRONES[i][0], stakes, func(j: int) -> void:
				if j >= 0 and not race.place_bet(i, DroneRace.BETS[j]):
					QuestLog.instance().notify.emit("You can't cover that bet.", "system"), self), self)
