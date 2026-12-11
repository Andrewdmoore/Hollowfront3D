class_name CityJobs
extends Node
## Outpost-42's odd-jobs and neighbours (Outpost42City; data/city_life.json "jobs", "stories"):
##   the board   every notice board (NoticeBoard_*) shows today's JOBS_PER_DAY odd-jobs (QuestLog.today(): new ones
##               every day, the same for the whole day): a delivery between two shops, a public terminal to reset, a
##               lost thing to find and hand back, two neighbours to calm down. Take one, do it, get Credits and
##               reputation with the city (rep(): Stranger, Neighbour, Regular, Local Hero).
##   stories     three neighbours' short side stories (a few steps each, once per character): the florist's stolen seeds,
##               old Hallam's letters, the karaoke host's lost song. Their givers have a "!" over them.
## Every step is a spot in the city you press F at (a JobSpot: its label, a beacon over it, a mark on the map).
## Saved per character in QuestLog.flags: jobs_day, job:<id> (taken / step n / done), story:<id> (step / done), o42_rep.

const JOBS_PER_DAY := 4
const RANKS := [[0, "Stranger"], [40, "Neighbour"], [120, "Regular"], [260, "Local Hero"]]
const DATA := "res://data/city_life.json"
## The story givers: story -> [marker of the NPC it stands by, their name over the "!"]
const GIVERS := {"florist": "flowers", "letters": "books", "busker": "NPC_KaraokeHost"}

signal changed

var city: Outpost42City
var data := {}
var spots := {}                 # spot id -> JobSpot


func _ready() -> void:
	name = "CityJobs"
	city = get_parent() as Outpost42City
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	data = v if v is Dictionary else {}
	# (the spots are fixed city positions: they don't wait on chunks -- rebuilding the board on every chunk load cost
	# ~40 ms a district; they're refreshed when a job moves on, and once the doors are up)
	refresh_spots.call_deferred()


static func instance(tree: SceneTree) -> CityJobs:
	var c := Outpost42City.current(tree)
	return c.get_node_or_null("CityJobs") as CityJobs if c else null


# ------------------------------------------------------------------ reputation

static func rep() -> int:
	return int(QuestLog.instance().flags.get("o42_rep", 0))


static func add_rep(n: int) -> void:
	var before := rank()
	QuestLog.instance().set_flag("o42_rep", rep() + n)
	Reputation.on_odd_job(n)
	if rank() != before:
		QuestLog.instance().notify.emit("Outpost-42 reputation: you're a %s now." % rank(), "story")


static func rank() -> String:
	var r := String(RANKS[0][1])
	for e: Array in RANKS:
		if rep() >= int(e[0]):
			r = String(e[1])
	return r


# ------------------------------------------------------------------ today's board

## Today's odd-jobs: [{id, kind, title, text, credits, rep, steps: [{label, at (city space), kind}], state}]. The same
## all day (seeded by the day), new tomorrow.
func board() -> Array:
	var ql := QuestLog.instance()
	var day := QuestLog.today()
	if int(ql.flags.get("jobs_day", -1)) != day:          # a new day: yesterday's are gone
		for k: String in ql.flags.keys():
			if k.begins_with("job:"):
				ql.flags.erase(k)
		ql.set_flag("jobs_day", day)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("o42_jobs_%d" % day)
	var tpls: Array = data.get("jobs", [])
	var shops := _keepers()
	var out := []
	for i in JOBS_PER_DAY:
		var t: Dictionary = tpls[i % tpls.size()]
		var id := "%s_%d_%d" % [t.id, day, i]
		var job := {"id": id, "kind": String(t.kind), "title": String(t.title), "credits": int(t.credits), "rep": int(t.rep), "steps": []}
		match String(t.kind):
			"delivery":
				if shops.size() < 2:
					continue
				var a: Dictionary = shops[rng.randi() % shops.size()]
				var b: Dictionary = shops[rng.randi() % shops.size()]
				var tries := 0
				while b.name == a.name and tries < 8:
					b = shops[rng.randi() % shops.size()]
					tries += 1
				job.text = String(t.text) % [b.name, b.district, a.name]
				job.steps = [{"label": "Collect the parcel", "at": a.talk, "kind": "pick"}, {"label": "Hand over the parcel", "at": b.talk, "kind": "give"}]
			"fix":
				var ks := city.marker_names("Kiosk_") + city.marker_names("Wayfinding_")
				if ks.is_empty():
					continue
				var k := ks[rng.randi() % ks.size()]
				var at := _floor_spot(city.markers[k].xform.origin)
				job.text = String(t.text) % [_place(at)]
				job.steps = [{"label": "Reset the terminal", "at": at, "kind": "fix"}]
			"find":
				if shops.is_empty():
					continue
				var owner: Dictionary = shops[rng.randi() % shops.size()]
				var things: Array = data.get("lost_things", ["a lucky dice"])
				var thing := String(things[rng.randi() % things.size()])
				var at := _chat_spot(rng)
				job.text = String(t.text) % [owner.keeper, thing, _place(at)]
				job.thing = thing
				job.steps = [{"label": "Pick up %s" % thing, "at": at, "kind": "pick"}, {"label": "Give back %s" % thing, "at": owner.talk, "kind": "give"}]
			"calm":
				var at := _chat_spot(rng)
				job.text = String(t.text) % [_place(at)]
				job.steps = [{"label": "Calm the argument", "at": at, "kind": "calm"}]
		job.state = String(ql.flags.get("job:" + id, ""))
		out.append(job)
	return out


func job(id: String) -> Dictionary:
	for j: Dictionary in board():
		if j.id == id:
			return j
	return {}


## Takes job `id` from the board.
func take(id: String) -> bool:
	var j := job(id)
	if j.is_empty() or String(j.state) != "":
		return false
	QuestLog.instance().set_flag("job:" + id, "step0")
	QuestLog.instance().notify.emit("Odd-job taken: %s." % j.title, "system")
	refresh_spots()
	changed.emit()
	return true


## The job's current step's index (-1: not taken, -2: done).
func step_of(j: Dictionary) -> int:
	var s := String(j.get("state", ""))
	if s == "done":
		return -2
	if s.begins_with("step"):
		return int(s.trim_prefix("step"))
	return -1


## Does step `i` of job `id` (the player pressed F at its spot; tests call it straight). True if it moved on.
func do_step(id: String, i: int, choice := -1) -> bool:
	var j := job(id)
	if j.is_empty() or step_of(j) != i:
		return false
	var st: Dictionary = j.steps[i]
	var ql := QuestLog.instance()
	match String(st.kind):
		"calm":
			if choice != 1:                         # (the right word: split the difference)
				ql.notify.emit("That only makes them louder.", "system")
				return false
		"fix":
			pass
	if i + 1 < (j.steps as Array).size():
		ql.set_flag("job:" + id, "step%d" % (i + 1))
		ql.notify.emit("%s: done. Next: %s." % [st.label, String(j.steps[i + 1].label).to_lower()], "system")
	else:
		ql.set_flag("job:" + id, "done")
		ql.credits += int(j.credits)
		ql.stats_changed.emit()
		add_rep(int(j.rep))
		ql.record_secret("o42_job")
		ql.notify.emit("Odd-job done: %s. +%d Credits, +%d reputation." % [j.title, int(j.credits), int(j.rep)], "system")
	refresh_spots()
	changed.emit()
	return true


# ------------------------------------------------------------------ the stories

func stories() -> Dictionary:
	return data.get("stories", {})


## A story's step (-1 not started, -2 done).
func story_step(id: String) -> int:
	var s := String(QuestLog.instance().flags.get("story:" + id, ""))
	return -2 if s == "done" else (int(s) if s.is_valid_int() else -1)


## Where story `id`'s giver stands (city space) and their marker; {} if they're not in the city.
func giver(id: String) -> Dictionary:
	var g := String(GIVERS.get(id, ""))
	if g.begins_with("NPC_"):
		return {"marker": g, "talk": _talk_spot(g)} if city.has_marker(g) else {}
	for s: Dictionary in _keepers():
		if String(s.kind) == g:
			return {"marker": s.marker, "talk": s.talk}
	return {}


## The place step `i` of story `id` happens (city space), or INF.
func story_spot(id: String, i: int) -> Vector3:
	var st: Dictionary = stories()[id].steps[i]
	match String(st.kind):
		"find", "board":
			var area := String(st.get("area", ""))
			var near := Vector3.INF
			if city.has_marker("Discovery_" + area):
				near = city.markers["Discovery_" + area].xform.origin
			elif city.has_marker("District_" + area):
				near = city.markers["District_" + area].xform.origin
			if String(st.kind) == "board":
				var best := Vector3.INF
				for n in city.marker_names("NoticeBoard_") + city.marker_names("Kiosk_"):
					var p: Vector3 = city.markers[n].xform.origin
					if best == Vector3.INF or p.distance_to(near) < best.distance_to(near):
						best = p
				return _floor_spot(best)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(id + area)
			return _chat_spot(rng, near)
		"talk":
			for s: Dictionary in _keepers():
				if String(s.kind) == String(st.to):
					return s.talk
			return Vector3.INF
		"return":
			return giver(id).get("talk", Vector3.INF)
	return Vector3.INF


## Starts story `id` (at its giver) or does its current step. True if it moved on.
func story_do(id: String) -> bool:
	if not stories().has(id):
		return false
	var s: Dictionary = stories()[id]
	var ql := QuestLog.instance()
	var i := story_step(id)
	if i == -2:
		return false
	if i == -1:
		ql.set_flag("story:" + id, "0")
		ql.notify.emit("%s: %s" % [s.title, s.steps[0].text], "story")
	elif i + 1 < (s.steps as Array).size():
		ql.set_flag("story:" + id, str(i + 1))
		ql.notify.emit("%s: %s" % [s.title, s.steps[i + 1].text], "story")
	else:
		ql.set_flag("story:" + id, "done")
		ql.credits += int(s.credits)
		ql.stats_changed.emit()
		add_rep(int(s.rep))
		ql.notify.emit("%s -- %s (+%d Credits, +%d reputation)" % [s.title, s.done, int(s.credits), int(s.rep)], "story")
	refresh_spots()
	changed.emit()
	return true


# ------------------------------------------------------------------ the spots in the world

## Rebuilds the F-spots for what's active: the jobs' current steps, the stories' givers and current steps.
func refresh_spots() -> void:
	if not is_inside_tree():
		return
	var want := {}
	for j: Dictionary in board():
		var i := step_of(j)
		if i >= 0:
			var st: Dictionary = j.steps[i]
			want["job_" + String(j.id)] = {"label": String(st.label), "at": st.at, "job": j.id, "step": i, "kind": String(st.kind)}
	for id: String in stories():
		var i := story_step(id)
		if i == -2:
			continue
		var at: Vector3 = giver(id).get("talk", Vector3.INF) if i == -1 else story_spot(id, i)
		if at == Vector3.INF:
			continue
		var s: Dictionary = stories()[id]
		var label := ("Talk to %s" % s.giver) if i == -1 else ("Back to %s" % s.giver if String(s.steps[i].kind) == "return" else String(s.title))
		want["story_" + id] = {"label": label, "at": at, "story": id, "kind": "story", "new": i == -1}
	for k: String in spots.keys():
		if not want.has(k) or (spots[k] as JobSpot).at != want[k].at or (spots[k] as JobSpot).info.get("step", -1) != want[k].get("step", -1):
			if is_instance_valid(spots[k]):
				(spots[k] as Node).queue_free()
			spots.erase(k)
	for k: String in want:
		if spots.has(k) or want[k].at == Vector3.INF:
			continue
		var sp := JobSpot.new()
		sp.jobs = self
		sp.info = want[k]
		sp.at = want[k].at
		sp.name = "JobSpot_" + k
		city.add_child(sp)
		sp.position = sp.at
		spots[k] = sp


## The spots out now (tests, the map): [{key, label, pos (world)}].
func active_spots() -> Array:
	var out := []
	for k: String in spots:
		if is_instance_valid(spots[k]):
			out.append({"key": k, "label": String(spots[k].info.label), "pos": city.to_global(spots[k].at), "kind": String(spots[k].info.kind)})
	return out


# ------------------------------------------------------------------ places

## Every shop with a keeper and a spot to talk to them: [{name, keeper, marker, kind, district, talk (city space)}].
func _keepers() -> Array:
	if not _keepers_cache.is_empty():
		return _keepers_cache                     # (the shops and their keepers never change while the city's up)
	var out := []
	if city.doors == null:
		return out
	for s: Dictionary in city.doors.shops():
		var m := String(s.vendor)
		if m == "" or not city.has_marker(m):
			continue
		var talk := _talk_spot(m)
		if talk == Vector3.INF:
			continue
		var p := city.marker_props(String(s.marker))
		out.append({"name": String(s.name), "keeper": "the keeper at " + String(s.name), "marker": m, "kind": String(p.get("business", p.get("shop", ""))),
			"district": _place(talk), "talk": talk})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.marker) < String(b.marker))
	_keepers_cache = out
	return out

var _keepers_cache := []


func _talk_spot(marker: String) -> Vector3:
	var talk: Dictionary = Outpost42City._json(Outpost42City.DIR + "routes.json").get("npc_talk", {}) if _talk_cache.is_empty() else _talk_cache
	_talk_cache = talk
	if talk.has(marker):
		var q: Array = talk[marker]
		return Vector3(float(q[0]), float(q[1]), float(q[2]))
	return Vector3.INF

var _talk_cache := {}


func _chat_spot(rng: RandomNumberGenerator, near := Vector3.INF) -> Vector3:
	var life: O42Life = city.get_node_or_null("O42Life")
	var all: Array[Vector3] = []
	if life:
		for k: String in life.spots:
			for p: Vector3 in life.spots[k]:
				if near == Vector3.INF or p.distance_to(near) < 30.0:
					all.append(p)
	if all.is_empty() and near != Vector3.INF:
		return _floor_spot(near)
	return all[rng.randi() % all.size()] if not all.is_empty() else Vector3.INF


## A walkable spot in front of a marker (kiosks, boards): 1.2 m out from it, on its floor.
func _floor_spot(p: Vector3) -> Vector3:
	return Vector3(p.x, p.y, p.z)


func _place(at: Vector3) -> String:
	if at == Vector3.INF:
		return "the city"
	var d := city.district_at(city.to_global(at))
	return d if d != "" else "the city"


## A step's place in the city: F there does it. A beacon (a soft amber column, a "!" for a new story) shows where.
class JobSpot extends Node3D:
	var jobs: CityJobs
	var info := {}
	var at := Vector3.INF
	var npc_id := "o42_jobspot"
	var display_name := ""
	var interact_range := 2.6
	var conversation_range := 6.0
	var low_priority := false
	var _hint: Label3D

	func _ready() -> void:
		npc_id = "o42_job_" + name
		add_to_group(&"interactable")
		add_to_group(&"o42_jobspot")
		_hint = Label3D.new()
		_hint.text = ("! " if info.get("new", false) else "") + "[F] " + String(info.label)
		_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hint.no_depth_test = true
		_hint.font_size = 26
		_hint.outline_size = 10
		_hint.pixel_size = 0.004
		_hint.position.y = 1.9
		_hint.modulate = Color(1.0, 0.82, 0.3)
		_hint.visibility_range_end = 40.0
		add_child(_hint)
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.3
		cm.height = 2.4
		beam.mesh = cm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(1.0, 0.75, 0.25, 0.18)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		beam.material_override = m
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.position.y = 1.2
		beam.visibility_range_end = 60.0
		add_child(beam)

	func interact() -> void:
		if info.has("story"):
			jobs.story_do(String(info.story))
			return
		match String(info.kind):
			"calm":
				ChoiceMenu.open(get_tree(), "An argument", "Two neighbours, nose to nose over whose turn it is with the laundry dryer.",
					["\"Security's on the way.\" (a bluff)", "\"Split the cycle: half each, tonight.\"", "\"Fight it out, I'll hold your coats.\""],
					func(i: int) -> void:
						if i >= 0:
							jobs.do_step(String(info.job), int(info.step), i), self)
			"fix":
				QuestLog.instance().notify.emit("You pull the terminal's power, count to ten, and plug it back in. It boots. Somewhere, an IT tech weeps.", "system")
				jobs.do_step(String(info.job), int(info.step))
			_:
				jobs.do_step(String(info.job), int(info.step))
