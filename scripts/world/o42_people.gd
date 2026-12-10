extends Node
## Outpost-42's people (Outpost42City):
##   named      every [O42_*] section of data/npc_roster.cfg (tools/o42_people.py: trainers, vendors, the bartender, the
##              concierge-innkeeper, the ship terminal attendant, customs, Kessler's people, Outpost Security at their
##              posts, the Backwash's traders...) as an Npc3D at its NPC_* marker, while the marker's chunk is in. Their
##              look is built here from the section's look_* keys: a face and body from look_seed
##              (CharacterAppearance.random), the outfit family's pieces (look_families: trooper, envoy, vacsuit...),
##              the colours (look_colors)
##   crowd      CROWD_PER_ROUTE walkers (O42Walker) on each of the chunk's baked routes, citizens in the pack's outfits;
##              SITTERS of the chunk's seats with someone on them (the lounges, the bar, the benches)
##   security   a patrol (O42Walker "patrol") on each of security's beats, in corporate uniform
## Everyone beyond NPC_FAR sleeps (PerfManager.set_asleep); MAX_CROWD caps the walkers and sitters at once. Spawning is
## spread over frames (SPAWN_PER_FRAME) so a chunk coming in doesn't hitch.

const CROWD_PER_ROUTE := 2
const SITTERS := 0.22
## Share of the crowd with dyed hair (teal, pink); the rest natural.
const DYED_HAIR := 0.15
const MAX_CROWD := 64
## Of those, kept for O42Life's chatter groups and street events (borrow()): the walking crowd stops short of it.
const LIFE_RESERVE := 14
const SPAWN_PER_FRAME := 1
const NPC_FAR := 45.0
const NPC_NEAR := 38.0
## The opened shops' keepers (NPC_Shopkeeper_O*: indoors or in a stall, seen through the front at most): awake this
## near, drawn a little further -- seventy of them, cheaper than the street's people.
const KEEPER_FAR := 18.0
const KEEPER_SHOWN := 30.0
const TICK := 0.5
## Citizens' outfit families.
const CITIZEN_FAMILIES := ["strider", "envoy", "scav_jacket", "vacsuit", "vacsuit2", "scav_vest"]
const SECURITY := [[0.20, 0.22, 0.27, 0.85], [0.62, 0.64, 0.68, 0.85], [0.80, 0.56, 0.18, 0.85]]

var city: Outpost42City
var routes := {}
var named := {}                # section -> {marker, chunk, node}
var crowd := {}                # chunk -> [O42Walker]
var _queue: Array = []         # [kind, chunk, data]
var _tick := 0.0
var _seed := 900
## The crowd's pool (POOL walkers, built while the city loads) and whether everyone's built yet.
const POOL := 64
var pool: Array[O42Walker] = []
var prebuilt := false
var _seats_by_chunk := {}      # chunk -> [Sit_ marker names] (not the ceremony's)


func _ready() -> void:
	name = "O42People"
	city = get_parent() as Outpost42City
	routes = Outpost42City._json(Outpost42City.DIR + "routes.json")
	var cfg := CharacterCatalog.config()
	for section in cfg.get_sections():
		if not section.begins_with("O42_"):
			continue
		var marker := String(cfg.get_value(section, "marker", ""))
		if not city.has_marker(marker):
			continue
		if not cfg.has_section_key(section, "appearance"):
			cfg.set_value(section, "appearance", look(section))
		var at: Vector3 = (city.markers[marker].xform as Transform3D).origin
		named[section] = {"marker": marker, "chunk": city.chunk_at(at, true), "node": null}
	for n in city.marker_names("Sit_"):
		if not n.begins_with("Sit_Ceremony"):
			(_seats_by_chunk.get_or_add(city.chunk_at((city.markers[n].xform as Transform3D).origin, true), []) as Array).append(n)
	city.chunk_loaded.connect(_on_loaded)
	city.chunk_unloaded.connect(_on_unloaded)
	Interaction.instance().npc_interacted.connect(_on_talk)


## A roster section's look: a random face and body (look_seed), its outfit family's pieces, its colours.
static func look(section: String) -> Dictionary:
	var cfg := CharacterCatalog.config()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cfg.get_value(section, "look_seed", 1))
	var fams: Array = cfg.get_value(section, "look_families", ["strider"])
	var body := String(cfg.get_value(section, "look_body", ""))
	var cols: Variant = cfg.get_value(section, "look_colors", [])
	if (cols as Array).is_empty():
		cols = null
	return dress(rng, String(fams[rng.randi() % fams.size()]), body, cols)


## A random citizen (face, hair, skin from `rng`) in outfit `family`; body "m" / "f" / "" (either); colours: three
## [r, g, b, a] tints or null (the pack's own colours, or random tints half the time).
static func dress(rng: RandomNumberGenerator, family: String, body := "", cols: Variant = null) -> Dictionary:
	# (the human face is a "player" part; v7's only npc_only face is the suited aliens', which drawn from npc_only
	# alone gave the whole city one alien head: about one in five keeps it)
	var a := CharacterAppearance.random(rng, ["player", "npc_only"])
	if body != "":
		var want := "masculine" if body == "m" else "feminine"
		var tries := 0
		while a.body_type != want and tries < 12:
			a = CharacterAppearance.random(rng, ["player", "npc_only"])
			tries += 1
	# hair: natural, dyed (teal, pink) about one in seven -- a city, but not a parade; beards and brows natural
	a.hair_color = CharacterAppearance.pick_hair(rng, DYED_HAIR)
	if a.facial_hair_color.a > 0.0:
		a.facial_hair_color = CharacterAppearance.pick_hair(rng)
	if a.brow_color.a > 0.0:
		a.brow_color = CharacterAppearance.pick_hair(rng)
	var human := a.head.replace("_head_alien", "_head_human")
	if human != a.head and CharacterParts.has_part(human) and rng.randf() < 0.6:
		a.set_face(human)
	var b := "m" if a.body_type == "masculine" else "f"
	for slot in ["torso", "legs", "feet", "hands", "waist"]:
		var id := "%s_%s_%s" % [b, family, slot]
		if CharacterParts.has_part(id):
			a.set(slot, id)
		elif slot in ["hands", "waist"]:
			a.set(slot, "")
	if family == "trooper":
		var kit := "%s_trooper_kit" % b
		if CharacterParts.has_part(kit) and CharacterParts.part(kit).get("slot", "") == "back":
			a.back = kit
	a.headwear = ""
	a.back = a.back if family == "trooper" else ""
	if cols is Array:
		var keys := ["outfit_primary", "outfit_secondary", "outfit_accent"]
		for i in mini(3, (cols as Array).size()):
			var c: Array = cols[i]
			a.set(keys[i], Color(c[0], c[1], c[2], c[3]))
	return a.to_dict()


## Everyone built now (the city's loading: behind the shuttle's flight or the loading screen), a few a frame: every
## named NPC at its marker (asleep and hidden until its district is in), and the crowd's pool. Building a character
## costs 20-30 ms in the frames round it -- spawning them as districts streamed in dragged the frame rate down.
func prebuild(progress := Callable()) -> void:
	var total := named.size() + POOL
	var done := 0
	for section: String in named:
		if named[section].node == null:
			_spawn_named(section)
			var n: Node3D = named[section].node
			if n and not city.is_loaded(String(named[section].chunk)):
				PerfManager.set_asleep(n, true)
				n.visible = false
		done += 1
		if done % 3 == 0:
			if progress.is_valid():
				progress.call(float(done) / total)
			await get_tree().process_frame
	while pool.size() < POOL:
		_seed += 1
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed * 7919
		var w := O42Walker.new()
		w.city = city
		w.pooled = true
		var app := dress(rng, "trooper", "", SECURITY) if pool.size() < 6 else dress(rng, CITIZEN_FAMILIES[rng.randi() % CITIZEN_FAMILIES.size()])
		if not w.setup(app, _seed):
			w.free()
			continue
		w.name = ("Patrol_%d" if pool.size() < 6 else "Citizen_%d") % _seed
		w.set_meta(&"security", pool.size() < 6)
		city.add_child(w)
		w.park()
		pool.append(w)
		done += 1
		if done % 3 == 0:
			if progress.is_valid():
				progress.call(float(done) / total)
			await get_tree().process_frame
	prebuilt = true
	for k: String in city.loaded_chunks():           # (the districts already in: their crowds out of the pool)
		_queue = _queue.filter(func(q: Array) -> bool: return q[1] != k)
		_on_loaded(k, null)


## A pooled walker for the job (security for patrols), or null if the pool is empty.
func _from_pool(security: bool) -> O42Walker:
	for i in pool.size():
		if bool(pool[i].get_meta(&"security", false)) == security:
			return pool.pop_at(i)
	return null


func _on_loaded(k: String, _node: Node3D) -> void:
	for section: String in named:
		if named[section].chunk == k:
			if named[section].node == null:
				_queue.append(["named", k, section])
			else:
				(named[section].node as Node3D).visible = true      # (built at the start: _sleep wakes it near)
	for r: Dictionary in routes.get(k, []):
		for i in StationClock.crowd_per_route(k):        # (the hour's crowd: StationClock)
			_queue.append(["route", k, r])
	var seats: Array = _seats_by_chunk.get(k, [])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	for n in seats:
		if rng.randf() < StationClock.sitters(k):
			_queue.append(["sit", k, n])
	var beats: Dictionary = routes.get("patrols", {})
	for b: String in beats:
		if String(beats[b].chunk) == k:
			_queue.append(["patrol", k, beats[b].points])


func _on_unloaded(k: String) -> void:
	_queue = _queue.filter(func(q: Array) -> bool: return q[1] != k)
	for section: String in named:
		if named[section].chunk == k and named[section].node:
			var n: Node3D = named[section].node
			if prebuilt:
				PerfManager.set_asleep(n, true)            # (kept: hidden and asleep until its district's back)
				n.visible = false
			else:
				n.queue_free()
				named[section].node = null
	for w in crowd.get(k, []):
		if is_instance_valid(w):
			if (w as O42Walker).pooled:
				(w as O42Walker).park()
				pool.append(w)
			else:
				(w as Node).queue_free()
	crowd.erase(k)


## Lends a citizen (`body` "m" / "f" / "" any; security: a uniform) from the pool to O42Life's chatter and events;
## null if the pool's dry or the city's crowd is at MAX_CROWD. give_back() returns it.
var lent: Array[O42Walker] = []


func borrow(body := "", security := false) -> O42Walker:
	if crowd_count() >= MAX_CROWD:
		return null
	var pick := -1
	var other := -1                           # (the wrong body, if that's all there is)
	for i in pool.size():
		if bool(pool[i].get_meta(&"security", false)) != security:
			continue
		var bt := String(pool[i].appearance.get("body_type", ""))
		if body == "" or (body == "f") == (bt == "feminine"):
			pick = i
			break
		if other < 0:
			other = i
	if pick < 0:
		pick = other
	if pick < 0 and security:                 # (no uniform free: anyone will do)
		return borrow(body, false)
	if pick < 0:
		return null
	var w: O42Walker = pool.pop_at(pick)
	w.activate("stand", null, "")
	lent.append(w)
	return w


func give_back(w: O42Walker) -> void:
	if not is_instance_valid(w):
		return
	lent.erase(w)
	w.park()
	if not pool.has(w):
		pool.append(w)


func crowd_count() -> int:
	var n := lent.size()
	for k: String in crowd:
		n += (crowd[k] as Array).filter(func(w: Variant) -> bool: return is_instance_valid(w)).size()
	return n


func _process(delta: float) -> void:
	for i in (SPAWN_PER_FRAME if not prebuilt else 2):
		if _queue.is_empty():
			break
		var q: Array = _queue.pop_front()
		if not city.is_loaded(String(q[1])):
			continue
		var t0 := Time.get_ticks_usec()
		match String(q[0]):
			"named":
				_spawn_named(String(q[2]))
			"route", "sit", "patrol":
				if crowd_count() - lent.size() < MAX_CROWD - LIFE_RESERVE and crowd_count() < MAX_CROWD:
					_spawn_walker(String(q[0]), String(q[1]), q[2])
		Outpost42City.note("spawn " + String(q[0]), (Time.get_ticks_usec() - t0) / 1000.0)
	_tick -= delta
	if _tick <= 0.0 and city.inside:
		_tick = TICK
		_sleep()


func _spawn_named(section: String) -> void:
	if named[section].node != null and is_instance_valid(named[section].node):
		return                     # (already built: prebuild() and a district's spawn queue can both ask for it)
	var n := Npc3D.new()
	if not n.setup(section):
		n.free()
		return
	city.add_child(n)
	var spot: Array = (routes.get("npc_spots", {}) as Dictionary).get(String(named[section].marker), [])
	if spot.size() == 4:           # (its marker can't be walked to: tools/bake_o42_nav.gd found it a spot near by)
		n.transform = Transform3D(Basis(Vector3.UP, float(spot[3])), Vector3(spot[0], spot[1], spot[2]))
	else:
		var xf := city.marker_xform(String(named[section].marker)).orthonormalized()
		var fwd := -xf.basis.z
		n.global_transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), xf.origin)
	n.add_to_group(&"o42_npc")
	named[section].node = n


func _spawn_walker(kind: String, k: String, data: Variant) -> void:
	if prebuilt:
		var pw := _from_pool(kind == "patrol")
		if pw:
			pw.activate(kind, data, k)
			(crowd.get_or_add(k, []) as Array).append(pw)
		return
	_seed += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed * 7919
	var w := O42Walker.new()
	w.city = city
	w.chunk = k
	var app: Dictionary
	if kind == "patrol":
		app = dress(rng, "trooper", "", SECURITY)
		w.mode = "patrol"
		var pts := PackedVector3Array()
		for p: Array in data:
			pts.append(O42Walker._v(p))
		w.patrol = pts
	else:
		app = dress(rng, CITIZEN_FAMILIES[rng.randi() % CITIZEN_FAMILIES.size()])
		if kind == "sit":
			w.mode = "sit"
			w.seat_marker = String(data)
		else:
			w.mode = "route"
			w.route = data
	if not w.setup(app, _seed):
		w.free()
		return
	w.name = "Citizen_%d" % _seed if kind != "patrol" else "Patrol_%d" % _seed
	city.add_child(w)
	(crowd.get_or_add(k, []) as Array).append(w)


## Named NPCs far from the player sleep (no processing, no animation) and wake as they come near.
func _sleep() -> void:
	var p := Interaction.instance().get_player()
	if p == null:
		return
	for section: String in named:
		var n: Node3D = named[section].node
		if n == null or not is_instance_valid(n):
			continue
		if not city.is_loaded(String(named[section].chunk)):
			continue                                       # (its district's out: it stays parked)
		var d := n.global_position.distance_to(p.global_position)
		var asleep := n.process_mode == Node.PROCESS_MODE_DISABLED
		if String(named[section].marker).begins_with("NPC_Shopkeeper_O"):
			PerfManager.set_asleep(n, d > KEEPER_FAR or (asleep and d > KEEPER_FAR - 3.0))
			n.visible = d < KEEPER_SHOWN
			continue
		PerfManager.set_asleep(n, d > NPC_FAR or (asleep and d > NPC_NEAR))
		n.visible = d < NPC_FAR + 15.0


## Talking to the Ship Terminal Attendant offers the shuttle home.
func _on_talk(npc: Node) -> void:
	if String(npc.get("npc_id")) == "O42_ShipTerminalAttendant":
		await get_tree().create_timer(0.2).timeout
		ShuttleTerminal.offer(get_tree(), "docks", npc as Node3D)


## The Npc3D for roster section `section` if it's spawned now (tests).
func npc(section: String) -> Npc3D:
	var e: Dictionary = named.get(section, {})
	return e.get("node") as Npc3D if not e.is_empty() and is_instance_valid(e.get("node")) else null
