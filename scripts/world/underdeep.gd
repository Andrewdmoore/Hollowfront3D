class_name Underdeep
extends Node3D
## The Underdeep, the first dungeon (levels 12-14; tools/blender/underdeep_build.py, docs: tools/blender/README.md): its own
## level file (assets/models/zones/underdeep.glb, scenes/dungeons/underdeep.tscn), entered through the sealed tunnel at
## the back of The Breach (a DungeonPortal at POI_UnderdeepEntrance, built by tools/build_outpost_test.gd).
## An instance: enter_instance() puts up a loading screen (its name, "Dungeon -- Levels 12-14"), throws away any
## previous instance, loads a fresh one at ORIGIN -- far from the zone in every direction, so nothing up there
## (interactables go by flat distance, mobs and NPCs sleep past 95 m) reaches it -- builds it (prepare(): its own
## navigation map, the packs, the bosses, the chests) and puts the party at DungeonEntrance. Leaving frees it: the next
## entry is a fresh instance (every pack and boss back, the chests full). Solo now; the party is Party.members() and
## the instance is sized for it (PARTY_HEALTH / PARTY_DAMAGE per member past the first, up to MAX_PARTY) -- and re-sized
## whenever that changes (sync_scaling: companions summoned or dismissed inside), so a shared instance later only has
## to put everyone through the same enter(). Tuned (tools/verify_party.gd times it) for a level-13 party of five in
## questing gear: trash packs ~25-45 s, elites' packs ~45-75 s, K-7 and the Matron 3-4 min, The Maw 4-6 min -- every
## mechanic several times over; alone at 13-14 it's a long, careful fight (tools/verify_underdeep.gd sizes both).
## While the player is inside: the sun is off (nothing from the sky reaches in), the shell's bounds are underground for
## the atmosphere (cave ambience, no ash, the player's own light: Atmosphere.add_cave_box), only the nearest
## MAX_SHADOWED lights cast shadows, those past LIGHT_HIDE metres are off, and dying brings you back at the entrance.
## The run: two packs in the survey annex, then Containment Warden K-7 in its containment hall (WardenK7Fight) -- the
## quarantine shutter down the corridor stays shut until it falls; the resin galleries' packs; the Brood Matron in the
## side cavern (BroodMatronFight, optional); the void; The Maw in THE NEST (MawFight) -- and after it, a signal from
## behind the resin seal at the back of the Nest (DeeperPassage).
## Markers (the .blend's empties, by name): DungeonEntrance, DungeonExit, BossArena_Warden / _Matron / _Maw,
## ArenaDoor_<Boss>, QuarantineShutter, WardenDock_n, BroodSac_n, TrashPack_n, Lore_n (lore_key), Chest_n,
## DeeperPassage; marker() / markers() find them.

signal prepared
## A boss fell, a door opened, the party came in or left: the quest tracker and the maps redraw.
signal progress_changed

const SCENE := "res://scenes/dungeons/underdeep.tscn"
const NAV := "res://scenes/dungeons/underdeep_nav.res"
## The dungeon's map image (tools/render_underdeep_map.gd draws it from NAV) and the Underdeep-local X / Z rect it
## covers (the tool prints it).
const MAP_TEXTURE := "res://assets/ui/maps/underdeep_map.png"
const MAP_RECT := Rect2(-6.0, -17.0, 253.0, 158.0)
const ORIGIN := Vector3(1500.0, -200.0, 1500.0)
const DISPLAY_NAME := "The Underdeep"
const LEVELS := [12, 14]
## Everything of the instance is within this of its origin (loot from a kill this close comes at its levels).
const EXTENT := 400.0
const MAX_SHADOWED := 8
const LIGHT_HIDE := 45.0
const LIGHT_TICK := 0.4
const MAX_PARTY := 5
## The loading screen stays up at least this long (it shouldn't just flash).
const LOADING_MIN := 1.6
## Per party member past the first: mob health +100%, damage +25% (five: x5 / x2) -- a party out-damages one player
## about 4.5 times, and its tank and healer take the hits.
const PARTY_HEALTH := 1.0
const PARTY_DAMAGE := 0.25
## The lore markers' keys (the markers carry them as lore_key too).
const LORE_KEYS := {"Lore_1": "UD_HaleOrder", "Lore_2": "UD_SampleLog", "Lore_3": "UD_SurveyLog", "Lore_4": "UD_HeadOffice",
	"Lore_5": "UD_OkonkwoNotes", "Lore_6": "UD_OkonkwoLast"}
## Shells whose bounds count as underground.
const SHELL_PREFIX := "Terrain_Cave_Underdeep_"
## The packs, by TrashPack_n: [enemy type, level]. Light trash in twos to fives, an elite leading the harder ones -- sized
## so a careful level-13 player in starter gear clears each alone (three ordinary level-13 mobs at once kill them).
const PACKS := {
	1: [["ud_skitter", 12], ["ud_skitter", 12], ["ud_skitter", 12], ["ud_spitter", 12]],
	2: [["ud_carapace_guard", 12], ["ud_skitter", 12], ["ud_skitter", 12]],
	3: [["ud_lurker", 12], ["ud_lurker", 12], ["ud_spitter", 12]],
	4: [["ud_spitter_mother", 13], ["ud_spitter", 12]],
	5: [["ud_ravager", 13], ["ud_skitter", 12], ["ud_skitter", 12]],
	6: [["ud_skitter", 13], ["ud_skitter", 13], ["ud_skitter", 13], ["ud_skitter", 13], ["ud_skitter", 13]],
	7: [["ud_carapace_guard", 13], ["ud_lurker", 13]],
	8: [["ud_ravager", 13], ["ud_spitter", 13]],
	9: [["ud_lurker", 13], ["ud_lurker", 13], ["ud_skitter", 13], ["ud_skitter", 13]],
	10: [["ud_spitter_mother", 14], ["ud_spitter", 13], ["ud_lurker", 13]],
}
## The run's objectives (the quest tracker's dungeon section, the map): encounter id, what to do, optional, where.
const OBJECTIVES := [
	["warden", "Defeat Containment Warden K-7", false, "Its containment hall: the side passage off the corridor, before the red quarantine shutter."],
	["matron", "Defeat the Brood Matron", true, "The side cavern off the second gallery chamber."],
	["maw", "Defeat The Maw", false, "Through the quarantine shutter, down the resin galleries to the Nest."],
]
const TIPS := ["Containment Warden K-7's beam sweeps at ankle height: jump it.",
	"The Maw's roar reaches everything it can see. Put a pillar between you -- and don't lean on the same one too long.",
	"Carapace Guards' shells turn your hits aside. Get round to their flanks.",
	"Each egg sac you burst makes the Brood Matron angrier. Burst the ones that are about to hatch."]

## Tests: size the next instance for this many (0 = the party's real size).
static var forced_party_size := 0
static var _loading := false

## Where leaving puts the player back (the Breach portal's spot), set by the portal that brought them in.
var return_point := Transform3D.IDENTITY
var inside := false
## Build the run (packs, bosses, chests) -- off for the bare level (the layout checks, the navmesh bake).
var populate := true
var is_prepared := false
var party_size := 1
var encounters := {}        # "warden" / "matron" / "maw" -> BossEncounter
var packs: Array[Node3D] = []
var shutter: ArenaSeal
var chests: Array[LootChest] = []
var signal_heard := false
## The way through, on the navigation mesh (the maps draw it): "main" entrance -> K-7 -> the shutter -> The Maw;
## "matron" the branch to the Brood Matron's cavern.
var route := {}
var _lights: Array[OmniLight3D] = []
var _tick := 0.0
var _scale_tick := 0.0
## How often (s) the instance checks the party's size against what it's scaled for.
const SCALE_TICK := 0.5
## A pack mob's leash at least (m): a party fights spread out (ranged 15-20 m back, the tank turning it), and a
## crowded cave floor drags a fight about -- a short leash would reset half the pulls.
const PACK_LEASH := 45.0
var _sun: Node3D
var _map := RID()
var _region := RID()


## The dungeon instance in `tree`'s current scene, loaded (at ORIGIN, without a loading screen) if there isn't one.
static func instance(tree: SceneTree) -> Underdeep:
	var u := tree.get_first_node_in_group(&"underdeep") as Underdeep
	if u == null:
		u = (load(SCENE) as PackedScene).instantiate() as Underdeep
		u.party_size = party_count(tree)
		tree.current_scene.add_child(u)
		u.global_position = ORIGIN
	return u


## How many the next instance is for: the party (1-5), or forced_party_size.
static func party_count(tree: SceneTree) -> int:
	if forced_party_size > 0:
		return clampi(forced_party_size, 1, MAX_PARTY)
	return clampi(Party.members(tree).size(), 1, MAX_PARTY)


## Mob health / damage multipliers for a party of `n`.
static func scaling(n: int) -> Vector2:
	return Vector2(1.0 + PARTY_HEALTH * (n - 1), 1.0 + PARTY_DAMAGE * (n - 1))


## The way in: a loading screen, a fresh instance (any old one thrown away), built, then `player` at its entrance.
static func enter_instance(tree: SceneTree, player: Node3D, back_to: Transform3D) -> void:
	if _loading:
		return
	_loading = true
	var screen := LoadingScreen.show_for(tree, DISPLAY_NAME, "Dungeon  --  Levels %d-%d" % [LEVELS[0], LEVELS[1]], TIPS.pick_random(),
		"res://assets/renders/underdeep/nest.png")
	var shown_at := Time.get_ticks_msec()
	await tree.process_frame
	var old := tree.get_first_node_in_group(&"underdeep") as Underdeep
	if old:
		if old.inside:
			old.leave(player, false)
		old.remove_from_group(&"underdeep")
		old.queue_free()
		await tree.process_frame
	ResourceLoader.load_threaded_request(SCENE)
	var progress := []
	while ResourceLoader.load_threaded_get_status(SCENE, progress) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		screen.set_progress(float(progress[0]) * 0.5 if not progress.is_empty() else 0.1)
		await tree.process_frame
	var packed := ResourceLoader.load_threaded_get(SCENE) as PackedScene
	var u := packed.instantiate() as Underdeep
	u.party_size = party_count(tree)
	tree.current_scene.add_child(u)
	u.global_position = ORIGIN
	while not u.is_prepared:
		screen.set_progress(0.5 + 0.45 * u.prepare_progress())
		await tree.process_frame
	while Time.get_ticks_msec() - shown_at < LOADING_MIN * 1000.0 and not Engine.is_editor_hint():
		screen.set_progress(0.95)
		await tree.process_frame
	u.enter(player, back_to)
	screen.finish()
	_loading = false


func _ready() -> void:
	add_to_group(&"underdeep")
	for l in find_children("Light_UD_*", "OmniLight3D", true, false):
		_lights.append(l as OmniLight3D)
		(l as OmniLight3D).visible = false
	for m in markers("Lore_"):                          # Kessler's logs and Dara Okonkwo's notes (data/secrets.json lore)
		var key := String((m.get_meta("extras", {}) as Dictionary).get("lore_key", LORE_KEYS.get(String(m.name), "")))
		if key != "":
			var ins := Inspectable.new()
			ins.name = "Inspect_" + String(m.name)
			ins.kind = "lore"
			ins.key = key
			add_child(ins)
			ins.global_position = m.global_position
	var exit := marker("DungeonExit")
	if exit:
		var portal := DungeonPortal.new()
		portal.name = "ExitPortal"
		portal.mode = "exit"
		add_child(portal)
		portal.global_transform = exit.global_transform
	await get_tree().process_frame
	_sun = get_tree().current_scene.get_node_or_null("Sun") as Node3D if get_tree().current_scene else null
	var atmo := get_tree().get_first_node_in_group(&"atmosphere")
	if atmo and atmo.has_method("add_cave_box") and atmo.get_node_or_null("Interior_Underdeep") == null:
		for mi in find_children(SHELL_PREFIX + "*", "MeshInstance3D", true, false):
			atmo.add_cave_box((mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb())
	if populate:
		await prepare()


## Builds the run: the navigation map, then the packs, the bosses and their seals, the shutter, the chests.
func prepare() -> void:
	_build_nav()
	for i in 300:                                       # a new map needs a while before its queries answer
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(_map) > 0 and NavigationServer3D.map_get_closest_point(_map, marker("DungeonEntrance").global_position) != Vector3.ZERO:
			break
	var s := scaling(party_size)
	for k in PACKS:
		_spawn_pack(int(k), s)
	_spawn_bosses(s)
	_build_route()
	var i := 0
	for m in markers("Chest_"):
		i += 1
		var c := LootChest.new()
		c.name = "Chest_%d_Loot" % i
		c.setup_chest(i, 13)
		add_child(c)
		c.global_transform = m.global_transform
		chests.append(c)
	is_prepared = true
	prepared.emit()


## How far prepare() has got (the loading bar).
func prepare_progress() -> float:
	if is_prepared:
		return 1.0
	return 0.5 if _map.is_valid() else 0.0


func nav_map() -> RID:
	return _map


func _build_nav() -> void:
	var nm := load(NAV) as NavigationMesh
	_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(_map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(_map, nm.cell_height)
	NavigationServer3D.map_set_active(_map, true)
	_region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(_region, _map)
	NavigationServer3D.region_set_transform(_region, global_transform)
	NavigationServer3D.region_set_navigation_mesh(_region, nm)


func _exit_tree() -> void:
	if _region.is_valid():
		NavigationServer3D.free_rid(_region)
	if _map.is_valid():
		NavigationServer3D.free_rid(_map)
	_region = RID()
	_map = RID()


## The navmesh the dungeon's mobs use (the zone navmesh's agent: tools/bake_underdeep_nav.gd bakes it).
static func make_navmesh() -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.75
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.region_min_size = 4.0
	return nm


func _spawn_pack(k: int, s: Vector2) -> void:
	var m := marker("TrashPack_%d" % k)
	if m == null:
		return
	var pack := Node3D.new()
	pack.name = "Pack_%d" % k
	add_child(pack)
	pack.global_position = m.global_position
	packs.append(pack)
	var list: Array = PACKS[k]
	for i in list.size():
		var e := EnemySpawnPoint.create_enemy(String(list[i][0]))
		e.name = "Pack%d_%s_%d" % [k, list[i][0], i + 1]
		e.level = int(list[i][1])
		e.camp = pack
		e.nav_map_rid = _map
		e.wander_radius = 1.5
		var at := m.global_position
		if i > 0:                                       # the leader in the middle, the rest round it
			var a := TAU * i / maxf(list.size() - 1, 1) + k
			at += Vector3(cos(a), 0.0, sin(a)) * 2.6
		at = _on_mesh(at)
		pack.add_child(e)
		e.global_position = at
		e.spawn_position = at
		e.rotation.y = randf() * TAU
		e.rescale_party(s)
		e.leash_range = maxf(e.leash_range, PACK_LEASH)


func _on_mesh(p: Vector3) -> Vector3:
	var q := NavigationServer3D.map_get_closest_point(_map, p)
	return q if q != Vector3.ZERO and q.distance_to(p) < 3.0 else p


func _seal(marker_name: String, look: String) -> ArenaSeal:
	var m := marker(marker_name)
	if m == null:
		return null
	var ex: Dictionary = m.get_meta("extras", {})
	var s := ArenaSeal.new()
	s.name = "Seal_" + marker_name
	s.look = look
	s.width = float(ex.get("width", 5.0))
	s.height = float(ex.get("height", 4.4))
	add_child(s)
	s.global_transform = m.global_transform
	return s


func _arena(marker_name: String) -> Array:
	var m := marker(marker_name)
	return [m.global_position, float((m.get_meta("extras", {}) as Dictionary).get("radius", 12.0))]


func _spawn_bosses(s: Vector2) -> void:
	var a := _arena("BossArena_Warden")
	var ex: Dictionary = marker("BossArena_Warden").get_meta("extras", {})
	var warden := WardenK7Fight.new()
	warden.name = "Encounter_Warden"
	warden.tile = float(ex.get("tile", 4.0))
	warden.grid = int(ex.get("grid", 6))
	for d in markers("WardenDock_"):
		warden.docks.append(d.global_position)
	var seal_list: Array[ArenaSeal] = [_seal("ArenaDoor_Warden", "energy")]
	warden.setup(self, "ud_warden_k7", 13, a[0], a[1], seal_list, s.x, s.y)
	add_child(warden)
	encounters["warden"] = warden
	shutter = _seal("QuarantineShutter", "energy")
	shutter.lock_text = "Defeat Containment Warden K-7 to open it"
	shutter.map_text = "Opens when K-7 falls"
	shutter.close()
	warden.defeated.connect(_on_warden_down)
	a = _arena("BossArena_Matron")
	var matron := BroodMatronFight.new()
	matron.name = "Encounter_Matron"
	for b in markers("BroodSac_"):
		matron.sac_spots.append(_on_mesh(b.global_position))
	seal_list = [_seal("ArenaDoor_Matron", "resin")]
	matron.setup(self, "ud_brood_matron", 13, a[0], a[1], seal_list, s.x, s.y)
	add_child(matron)
	encounters["matron"] = matron
	a = _arena("BossArena_Maw")
	var maw := MawFight.new()
	maw.name = "Encounter_Maw"
	seal_list = [_seal("ArenaDoor_Maw", "resin")]
	maw.setup(self, "ud_the_maw", 14, a[0], a[1], seal_list, s.x, s.y)
	add_child(maw)
	encounters["maw"] = maw
	maw.defeated.connect(_on_maw_down)
	for f: BossEncounter in encounters.values():
		for seal in f.seals:
			seal.lock_text = "Sealed while %s fights -- win, or fall" % f.display_name()
			seal.map_text = "Sealed: the fight is on"
		f.defeated.connect(progress_changed.emit)
		f.engaged.connect(progress_changed.emit)
		f.wiped.connect(progress_changed.emit)


## The objectives now: [{id, text ("Defeat Containment Warden K-7"), done, optional, hint, next (the one to do now)}].
func objectives() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var next_set := false
	for o in OBJECTIVES:
		var f: BossEncounter = encounters.get(o[0])
		var done := f != null and f.stage == BossEncounter.Stage.DEFEATED
		var d := {"id": o[0], "text": o[1], "done": done, "optional": o[2], "hint": o[3], "next": false}
		if not done and not o[2] and not next_set:
			d.next = true
			next_set = true
		out.append(d)
	return out


## The tracker's lines for an objective: "Defeat Containment Warden K-7  0/1", "(optional)" after the optional one.
static func objective_line(o: Dictionary) -> String:
	return "%s%s  %d/1" % [o.text, " (optional)" if o.optional else "", 1 if o.done else 0]


## Where an encounter's boss waits (the maps' markers).
func boss_spot(id: String) -> Vector3:
	var f: BossEncounter = encounters.get(id)
	return f.arena_center if f else global_position


func _build_route() -> void:
	route.clear()
	var e := marker("DungeonEntrance")
	var w := marker("BossArena_Warden")
	var sh := marker("QuarantineShutter")
	var mw := marker("BossArena_Maw")
	var mt := marker("BossArena_Matron")
	if e == null or w == null or sh == null or mw == null:
		return
	var main := PackedVector3Array()
	for leg in [[e, w], [w, sh], [sh, mw]]:
		main.append_array(NavigationServer3D.map_get_path(_map, (leg[0] as Node3D).global_position, (leg[1] as Node3D).global_position, true))
	route["main"] = main
	if mt:
		route["matron"] = NavigationServer3D.map_get_path(_map, sh.global_position, mt.global_position, true)


func _on_warden_down() -> void:
	shutter.open()
	QuestLog.instance().notify.emit("The quarantine shutter grinds open. The corridor runs on, down into the resin.", "story")
	progress_changed.emit()


## The final beat: from behind the resin seal at the back of the Nest, a signal.
func _on_maw_down() -> void:
	QuestLog.instance().set_flag("underdeep_maw_slain")
	var seal_light := find_child("Light_UD_Glow_DeepSeal", true, false) as OmniLight3D
	if seal_light:
		var base := seal_light.light_energy
		var tw := seal_light.create_tween().set_loops()
		tw.tween_property(seal_light, "light_energy", base * 3.2, 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_property(seal_light, "light_energy", base * 0.6, 1.3).set_trans(Tween.TRANS_SINE)
	var deep := marker("DeeperPassage")
	if deep:
		var ins := Inspectable.new()
		ins.name = "Inspect_DeepSignal"
		ins.kind = "lore"
		ins.key = "UD_DeepSignal"
		add_child(ins)
		ins.global_position = deep.global_position
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		if not is_inside_tree():
			return
		signal_heard = true
		Chat.instance().boss("Behind the resin seal at the back of the Nest, something pulses -- faint, rhythmic, patient. Your comm picks it up and won't let go.")
		QuestLog.instance().notify.emit("A signal pulses from the sealed resin passage behind the Nest.", "story"))


## A marker by name (null if there's none).
func marker(marker_name: String) -> Node3D:
	return find_child(marker_name, true, false) as Node3D


## The instance the player is in now (null outside every dungeon).
static func current(tree: SceneTree) -> Underdeep:
	for d in tree.get_nodes_in_group(&"underdeep"):
		if (d as Underdeep).inside and not d.is_queued_for_deletion():
			return d as Underdeep
	return null


## Underdeep-local world point -> 0..1 across the map image.
func map_uv(p: Vector3) -> Vector2:
	var l := to_local(p)
	return (Vector2(l.x, l.z) - MAP_RECT.position) / MAP_RECT.size


## Every marker whose name starts with `prefix`, in number order (TrashPack_1, TrashPack_2...).
func markers(prefix: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in find_children(prefix + "*", "Node3D", true, false):
		if n.get_parent() is Node3D and not (n is LootChest or n is ArenaSeal or n is EnemyDrone):
			out.append(n as Node3D)
	out = out.filter(func(n: Node3D) -> bool: return String(n.name).trim_prefix(prefix).is_valid_int())
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	return out


## Every mob of the run still standing (packs, bosses and what they brought).
func mobs() -> Array[EnemyDrone]:
	var out: Array[EnemyDrone] = []
	for n in find_children("*", "EnemyDrone", true, false):
		if not (n as EnemyDrone).is_dead():
			out.append(n as EnemyDrone)
	return out


## Into the dungeon: the player at DungeonEntrance, the sun off.
func enter(player: Node3D, back_to: Transform3D) -> void:
	return_point = back_to.translated(-back_to.basis.z.normalized() * 1.6)      # a step out from the seal
	var at := marker("DungeonEntrance")
	_put(player, at.global_transform if at else global_transform)
	inside = true
	add_to_group(&"respawn_override")
	if _sun == null and get_tree().current_scene:
		_sun = get_tree().current_scene.get_node_or_null("Sun") as Node3D
	if _sun:
		_sun.visible = false
	_tick = 0.0
	_update_lights(player)
	QuestLog.instance().notify.emit("You squeeze through Hale's seal into the Underdeep.", "story")
	QuestLog.instance().notify.emit("Objective: %s. %s" % [OBJECTIVES[0][1], OBJECTIVES[0][3]], "system")
	progress_changed.emit()


## Out again: back at the portal that brought the player in, the sky back on; the instance goes (`close`: a fresh one
## next time).
func leave(player: Node3D, close := true) -> void:
	inside = false
	remove_from_group(&"respawn_override")
	_put(player, return_point)
	if _sun:
		_sun.visible = true
	for l in _lights:
		l.visible = false
	BossBar.instance(get_tree()).hide_boss()
	QuestLog.instance().notify.emit("You climb back out into The Breach.", "story")
	progress_changed.emit()
	if close:
		remove_from_group(&"underdeep")
		queue_free()


## Where someone who dies in here comes back: the entrance (Underdeep joins "respawn_override" while you're inside).
func respawn_transform(_who: Node3D) -> Transform3D:
	var at := marker("DungeonEntrance")
	return at.global_transform if at else global_transform


func _put(player: Node3D, xf: Transform3D) -> void:
	player.global_position = xf.origin + Vector3.UP * 0.1
	var fwd := -xf.basis.z
	fwd.y = 0.0
	if fwd.length() > 0.01:
		player.rotation.y = atan2(-fwd.x, -fwd.z)
	if "velocity" in player:
		player.velocity = Vector3.ZERO
	if player.has_method("reset_camera"):
		player.reset_camera()


func _process(delta: float) -> void:
	if not inside:
		return
	_scale_tick -= delta
	if _scale_tick <= 0.0 and is_prepared:
		_scale_tick = SCALE_TICK
		sync_scaling()
	_tick -= delta
	if _tick <= 0.0:
		_tick = LIGHT_TICK
		_update_lights(Interaction.instance().get_player())


## Scaling follows the party: when its size changes (companions summoned or dismissed, someone joining) the instance is
## re-sized -- every mob not in a fight takes the new scaling at once, those fighting once they're back out (idle), a
## boss only before its pull (BossEncounter.rescale: never mid-fight). Returns how many enemies changed this tick.
func sync_scaling() -> int:
	var n := party_count(get_tree())
	if n != party_size:
		party_size = n
		QuestLog.instance().notify.emit("The Underdeep stirs: it's sized for a party of %d now." % n, "system")
	var s := scaling(party_size)
	var changed := 0
	var bosses := {}
	for k in encounters:
		var enc: BossEncounter = encounters[k]
		if is_instance_valid(enc.boss):
			bosses[enc.boss] = true
			if not enc.boss.party_scale.is_equal_approx(s) and enc.rescale(s):
				changed += 1
	for pack in packs:
		if not is_instance_valid(pack):
			continue
		for e in pack.get_children():
			if e is EnemyDrone and not bosses.has(e) and not (e as EnemyDrone).is_dead() \
					and (e as EnemyDrone).state == EnemyDrone.State.IDLE and not (e as EnemyDrone).party_scale.is_equal_approx(s):
				(e as EnemyDrone).rescale_party(s)
				changed += 1
	return changed


## The nearest MAX_SHADOWED lights shadowed, the rest unshadowed, those past LIGHT_HIDE off.
func _update_lights(player: Node3D) -> void:
	if player == null:
		return
	var p := player.global_position
	var near := _lights.duplicate()
	near.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool: return a.global_position.distance_squared_to(p) < b.global_position.distance_squared_to(p))
	for i in near.size():
		var l: OmniLight3D = near[i]
		var d := l.global_position.distance_to(p)
		l.visible = d < LIGHT_HIDE + l.omni_range
		l.shadow_enabled = i < MAX_SHADOWED
