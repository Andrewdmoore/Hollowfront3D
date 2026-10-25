class_name PerfManager
extends Node
## Keeps the frame cheap round the player (docs/PERFORMANCE.md has the numbers):
##   draw distance  every static mesh of the station, the terrain and the Ashen Reaches gets a visibility range by its
##                  size (clutter goes first, buildings and landmarks stay; the terrain always draws), faded in the
##                  dusty distance the fog already softens; NPCs, mobs and their labels draw to MOB_DRAW
##   occlusion      occluders built at load (OccluderInstance3D): the terrain as a coarse heightfield sunk under the
##                  ground (hills hide what's behind them), and the walls, roofs and floors of the station and the
##                  zone's buildings from their own triangles (inside one, the outdoors and the other rooms aren't drawn)
##   warm-up        at load every combat effect and mob model is shown once in front of the camera, so their shaders
##                  compile behind the loading frames, not in the first fight (a 60-100 ms hitch each)
##   sleep          mobs more than SLEEP_FAR from the player freeze (no AI, pathing, avoidance, animation or physics:
##                  out of the physics world and moved from the "enemies" group to "enemies_asleep", so the awake ones'
##                  avoidance, the guards and the abilities never look at them) and wake as a camp once any of them is
##                  within WAKE_NEAR -- far beyond aggro range, so a fight never starts on a frozen mob; one fighting or
##                  walking home stays awake. NPCs freeze beyond NPC_FAR; between NPC_FULL and that, and off-screen,
##                  they animate (the mixer and the skeleton's pose modifiers) on one frame in THROTTLE, round robin;
##                  beyond NPC_SHADOW they cast no shadows.
##   lights         point / spot lights fade out with distance (interiors sooner); only the SHADOW_BUDGET nearest of
##                  the ones built to cast shadows do, the rest light without -- except that a light inside an
##                  interior or reaching into one (its shadow is what stops it at the walls) keeps it where a leak
##                  would show: from another room it reaches into, or outdoors within its range plus WALL_SHADOW (the lamp controller still switches them at
##                  dusk / dawn: it drives their visibility and energy, this their shadows and fade)
##   particles      the atmosphere's smoke, fire and embers emit only within PARTICLE_FAR (smoke columns further)
##   audio          3D sounds beyond their reach pause
##   nav tiles      mobs path on small per-tile navigation maps (NavTiles), not the whole zone's (a closest-point
##                  look-up on the zone's ~78k-polygon mesh costs ~2.4 ms, a path ~4.8 ms)
##   chunks         the world split into chunks (data/world_chunks.json: the station, each hub's region, the
##                  interiors) -- every static mesh knows its chunk, ready for streaming later (set_chunk_visible)

const TICK := 0.2
const PHASES := 4
const WAKE_NEAR := 80.0
const SLEEP_FAR := 95.0
const NPC_NEAR := 32.0
const NPC_FAR := 40.0
const NPC_FULL := 15.0
## Nearer than this an NPC animates in full even off-screen (it may be at the screen's edge, or casting a shadow in view).
const NPC_CLOSE := 4.0
## NPCs further than this cast no shadows (a few pixels of sun shadow, and every shadow pass drew them).
const NPC_SHADOW := 20.0
## Guards stay awake much further (their walkway patrols, the gates they defend: the whole station from outside it).
const GUARD_NEAR := 140.0
const GUARD_FAR := 150.0
const THROTTLE := 3
## Seconds everything runs before anything is put to sleep: each NPC and mob plays its idle once, so a sleeper
## freezes in a pose, never the bind pose.
const WARMUP := 1.5
const MOB_DRAW := 110.0
## A camp's navigation tile (NavTiles) is built in the background once it's this near, and freed TILE_IDLE ms after
## the last camp needing it went (or nothing queried it).
const TILE_NEAR := 100.0
const TILE_IDLE := 30000
const SHADOW_BUDGET := 4
## Lights stopped by walls (inside or reaching into an interior) keep their shadows, seen from outdoors, while the
## player is within their range plus this: an interior lamp leaks outdoors only onto the ground by its walls (their
## outer faces turn away from it), seen up close.
const WALL_SHADOW := 2.0
## A light this far outside a room's box still belongs to it (the ceiling lamps hang in the roof space).
const ROOM_SLACK := 0.6
## Another space's light shows through a room's walls if the room is within this part of its range (further, it's a
## few percent of the room's own lamps).
const LEAK_REACH := 0.5
const LIGHT_FADE := 55.0
const INTERIOR_LIGHT_FADE := 28.0
const PARTICLE_FAR := 90.0
const SMOKE_FAR := 260.0
## Visibility ranges by a mesh's largest extent: [up to this size (m), drawn to this distance (m)]; bigger: always.
const RANGES := [[0.6, 45.0], [1.5, 90.0], [3.5, 160.0], [8.0, 300.0], [20.0, 500.0]]
const RANGE_MARGIN := 0.12
## The terrain occluder's grid step (m) and how far under the ground it sits.
const OCCLUDER_STEP := 6.0
const OCCLUDER_SINK := 2.5
const CHUNKS := "res://data/world_chunks.json"
## What's switched on (tools/perf_profile.gd turns them on one at a time to measure each): ranges, occlusion, sleep,
## lights, particles.
static var features := {"ranges": true, "occlusion": true, "sleep": true, "lights": true, "particles": true}

var asleep_mobs := 0
var asleep_npcs := 0
var shadowed: Array[Light3D] = []
var occluders := 0
var chunk_of := {}                 # MeshInstance3D -> chunk id

var _scene: Node3D
var _player: Node3D
var _clock := 0.0
var _lights: Array[Light3D] = []
var _rooms: Array = []            # the interior areas: [inverse transform, half size]
var _particles: Array[GPUParticles3D] = []
var _audio: Array[AudioStreamPlayer3D] = []
var _chunks: Array = []
var _throttled := {}              # NPC -> [mixers, skeletons, delta saved up]
var _frame := 0
var _phase := 0
var _age := 0.0


func _ready() -> void:
	_scene = get_parent() as Node3D
	_setup.call_deferred()


func _setup() -> void:
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group(&"player") as Node3D
	var world: Array[Node] = []
	for n in ["Terrain", "Outpost", "Zone"]:
		var w := _scene.get_node_or_null(n)
		if w:
			world.append(w)
	_load_chunks()
	for w in world:
		for g in w.find_children("*", "GeometryInstance3D", true, false):
			if features.ranges:
				_range_static(g as GeometryInstance3D)
			else:
				_note_chunk(g as GeometryInstance3D)
	if features.occlusion:
		_build_occluders(world)
	_prewarm()
	var nav := _scene.get_node_or_null("Navigation") as NavigationRegion3D
	if nav and features.sleep:
		NavTiles.prepare(nav.navigation_mesh)
		var pp := _player.global_position if _player else Vector3.ZERO
		for sp in _scene.get_node("Enemies").get_children() if _scene.has_node("Enemies") else []:
			if sp is Node3D and (sp as Node3D).global_position.distance_to(pp) < TILE_NEAR:
				NavTiles.build_now((sp as Node3D).global_position)      # (the ones round the start: built now)
		print("[perf] %d mob nav tiles round the start" % NavTiles.map_count())
	for l in _scene.find_children("*", "Light3D", true, false) if features.lights else []:
		if l is DirectionalLight3D:
			continue
		var li := l as Light3D
		li.set_meta(&"casts", li.shadow_enabled)
		li.set_meta(&"walled", li.shadow_enabled and not _rooms_reached(li, 1.0).is_empty())
		li.set_meta(&"reaches", _rooms_reached(li, LEAK_REACH))
		li.set_meta(&"room", _room_at(li.global_position, ROOM_SLACK))
		if li is OmniLight3D:
			li.set_meta(&"shadow_mode", (li as OmniLight3D).omni_shadow_mode)
		li.distance_fade_enabled = true
		var interior := String(li.name).contains("Interior") or String(li.name).contains("Cave")
		li.distance_fade_begin = INTERIOR_LIGHT_FADE if interior else LIGHT_FADE
		li.distance_fade_length = 10.0
		li.distance_fade_shadow = 18.0
		_lights.append(li)
	var atmo := _scene.get_node_or_null("Atmosphere")
	if atmo and features.particles:
		for p in atmo.find_children("*", "GPUParticles3D", true, false):
			if not String(p.name).begins_with("DustWisps") and String(p.name) != "Ash":
				_particles.append(p as GPUParticles3D)
	for a in _scene.find_children("*", "AudioStreamPlayer3D", true, false) if features.particles else []:
		_audio.append(a as AudioStreamPlayer3D)
	print("[perf] %d static meshes ranged, %d occluders, %d lights managed (%d built to cast shadows), %d particle systems, %d 3D sounds, %d chunks" % [
		chunk_of.size(), occluders, _lights.size(), _lights.filter(func(l: Light3D) -> bool: return bool(l.get_meta(&"casts"))).size(),
		_particles.size(), _audio.size(), _chunks.size()])
	_update()


func _exit_tree() -> void:
	NavTiles.clear()


func _process(delta: float) -> void:
	_frame += 1
	_age += delta
	var i := 0
	for n: Variant in _throttled:
		var t: Array = _throttled[n]
		t[2] += delta
		if (i + _frame) % THROTTLE == 0 and is_instance_valid(n):
			for m: AnimationMixer in t[0]:
				m.advance(t[2])
			for sk: Skeleton3D in t[1]:
				sk.advance(t[2])
			t[2] = 0.0
		i += 1
	_clock += delta
	if _clock >= TICK / PHASES:
		_clock = 0.0
		_update(_phase)
		_phase = (_phase + 1) % PHASES


## One part of the tick (`phase`: the mobs, the NPCs, the shadows, the particles and sounds -- one a frame, so no
## frame does it all), or all of it (-1).
func _update(phase := -1) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player == null:
			return
	var pp := _player.global_position
	if features.sleep and _age >= WARMUP:
		if phase < 0 or phase == 0:
			_sleep_mobs(pp)
		if phase < 0 or phase == 1:
			_sleep_npcs(pp)
	if phase < 0 or phase == 2:
		_budget_shadows(pp)
	if phase >= 0 and phase != 3:
		return
	for p in _particles:
		if not is_instance_valid(p):
			continue
		var far := SMOKE_FAR if String(p.name).begins_with("Smoke") else PARTICLE_FAR
		var on := p.global_position.distance_to(pp) < far
		if p.visible != on:
			p.visible = on
			p.speed_scale = 1.0 if on else 0.0
	for a in _audio:
		if is_instance_valid(a):
			a.stream_paused = a.global_position.distance_to(pp) > a.max_distance * 1.15


# ------------------------------------------------------------------ sleep

## Mobs freeze far from the player and wake by camp (EnemySpawnPoint: drone.camp) as it comes within WAKE_NEAR.
func _sleep_mobs(pp: Vector3) -> void:
	var camps := {}
	for e in get_tree().get_nodes_in_group(&"enemies") + get_tree().get_nodes_in_group(&"enemies_asleep"):
		var m := e as EnemyDrone
		if m == null or m.state == EnemyDrone.State.DEAD:
			continue
		if not m.has_meta(&"_ranged"):
			m.set_meta(&"_ranged", true)
			for g in m.find_children("*", "GeometryInstance3D", true, false):
				(g as GeometryInstance3D).visibility_range_end = MOB_DRAW
		var key: Variant = m.camp if m.camp != null and is_instance_valid(m.camp) else m
		var c: Array = camps.get(key, [INF, false, []])
		c[0] = minf(c[0], m.global_position.distance_to(pp))
		c[1] = c[1] or m.state != EnemyDrone.State.IDLE
		(c[2] as Array).append(m)
		camps[key] = c
	asleep_mobs = 0
	NavTiles.evict(TILE_IDLE)
	for key: Variant in camps:
		var c: Array = camps[key]
		if c[0] < TILE_NEAR or c[1]:
			NavTiles.request((c[2][0] as EnemyDrone).spawn_position)
		var any_asleep: bool = (c[2] as Array).any(func(m: EnemyDrone) -> bool: return m.process_mode == Node.PROCESS_MODE_DISABLED)
		var sleep: bool = not c[1] and (c[0] > SLEEP_FAR or (any_asleep and c[0] > WAKE_NEAR))
		for m: EnemyDrone in c[2]:
			set_asleep(m, sleep)
			asleep_mobs += int(sleep)


## Freezes (or wakes) a mob or NPC: no processing at all (its AI, animation, pose modifiers and physics with it); a
## mob also leaves the physics world and the "enemies" group while it sleeps.
static func set_asleep(n: Node, sleep: bool) -> void:
	var want := Node.PROCESS_MODE_DISABLED if sleep else Node.PROCESS_MODE_INHERIT
	if n.process_mode == want:
		return
	n.process_mode = want
	if n is CharacterBody3D:
		(n as CharacterBody3D).velocity = Vector3.ZERO
	if n is EnemyDrone:
		var m := n as EnemyDrone
		if sleep:
			m.set_meta(&"_layers", [m.collision_layer, m.collision_mask])
			m.collision_layer = 0
			m.collision_mask = 0
			m.remove_from_group(&"enemies")
			m.add_to_group(&"enemies_asleep")
		else:
			var lm: Array = m.get_meta(&"_layers", [m.collision_layer, m.collision_mask])
			m.collision_layer = int(lm[0])
			m.collision_mask = int(lm[1])
			m.remove_from_group(&"enemies_asleep")
			m.add_to_group(&"enemies")


func _sleep_npcs(pp: Vector3) -> void:
	var npcs := _scene.get_node_or_null("Npcs")
	if npcs == null:
		return
	asleep_npcs = 0
	var cam := get_viewport().get_camera_3d()
	for n in npcs.get_children():
		if not n is Node3D or Interaction.instance().current == n:
			continue
		var d := (n as Node3D).global_position.distance_to(pp)
		var seen := cam == null or d < NPC_CLOSE or cam.is_position_in_frustum((n as Node3D).global_position + Vector3.UP)
		var sleeping := n.process_mode == Node.PROCESS_MODE_DISABLED
		var guard := n is Guard3D
		var sleep := d > (GUARD_FAR if guard else NPC_FAR) or (sleeping and d > (GUARD_NEAR if guard else NPC_NEAR))
		set_asleep(n, sleep)
		asleep_npcs += int(sleep)
		var busy := guard and ((n as Guard3D).in_combat() or (n as Guard3D).mode == Guard3D.Mode.PATROL and d < NPC_FAR)
		_set_throttled(n, not sleep and (d > NPC_FULL or not seen) and not busy)
		if not n.has_meta(&"_ranged"):
			n.set_meta(&"_ranged", true)
			var casters := []
			for g in n.find_children("*", "GeometryInstance3D", true, false):
				(g as GeometryInstance3D).visibility_range_end = MOB_DRAW
				if (g as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					casters.append([g, (g as GeometryInstance3D).cast_shadow])
			n.set_meta(&"_casters", casters)
			n.set_meta(&"_shadows", true)
		var shadows := d < NPC_SHADOW
		if shadows != bool(n.get_meta(&"_shadows")):
			n.set_meta(&"_shadows", shadows)
			for c: Array in n.get_meta(&"_casters"):
				if is_instance_valid(c[0]):
					(c[0] as GeometryInstance3D).cast_shadow = c[1] if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Animates `n` on one frame in THROTTLE (on) or every frame (off): its mixers and skeletons in manual mode, advanced
## by _process with the time saved up.
func _set_throttled(n: Node, on: bool) -> void:
	if on == _throttled.has(n):
		return
	var mixers := n.find_children("*", "AnimationMixer", true, false)
	var skels := n.find_children("*", "Skeleton3D", true, false)
	for m in mixers:
		(m as AnimationMixer).callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if on 			else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	for sk in skels:
		(sk as Skeleton3D).modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL if on 			else Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	if on:
		_throttled[n] = [mixers, skels, 0.0]
	else:
		_throttled.erase(n)


# ------------------------------------------------------------------ lights

## The SHADOW_BUDGET nearest of the lights built to cast shadows (lit, in fade range) keep them, and so do the walled
## ones that would leak into the player's sight without (leaks_to), with cheaper dual-paraboloid shadows (2 passes,
## not a cube's 6: enough to stop light at a wall); the rest don't.
func _budget_shadows(pp: Vector3) -> void:
	var here := _room_at(pp)
	var cands: Array = []
	for l in _lights:
		if not is_instance_valid(l) or not bool(l.get_meta(&"casts")) or not l.is_visible_in_tree() or l.light_energy <= 0.0:
			continue
		var d := l.global_position.distance_to(pp)
		if d < l.distance_fade_begin:
			cands.append([d, l])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var keep := {}                  # light -> one of the nearest (true) or kept only against a leak (false)
	for i in cands.size():
		var l: Light3D = cands[i][1]
		if i < SHADOW_BUDGET or bool(l.get_meta(&"walled")) and leaks_to(l, pp, here):
			keep[l] = i < SHADOW_BUDGET
	shadowed.clear()
	for l in _lights:
		if not is_instance_valid(l):
			continue
		var on := keep.has(l)
		if l.shadow_enabled != on:
			l.shadow_enabled = on
		if l is OmniLight3D and l.has_meta(&"shadow_mode"):
			var mode: int = l.get_meta(&"shadow_mode") if keep.get(l, true) else OmniLight3D.SHADOW_DUAL_PARABOLOID
			if (l as OmniLight3D).omni_shadow_mode != mode:
				(l as OmniLight3D).omni_shadow_mode = mode
		if on:
			shadowed.append(l)


## How far `l` lights.
static func reach_of(l: Light3D) -> float:
	return (l as OmniLight3D).omni_range if l is OmniLight3D else (l as SpotLight3D).spot_range if l is SpotLight3D else 0.0


## The interior areas `l` is in or that are within `part` of its range (all of it: the lights tools/verify_atmosphere.gd
## wants built to cast shadows).
func _rooms_reached(l: Light3D, part: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var rooms := _interior_rooms()
	for i in rooms.size():
		if _outside(rooms[i], l.global_position) < maxf(reach_of(l) * part, 0.001):
			out.append(i)
	return out


## Would `l` (walled) leak where the player at `pp`, in room `here` (-1 outdoors), can see it without its shadow? In a
## room: if it's another space's light reaching well into this one (within LEAK_REACH of its range; the room's own
## lamps leak only onto the far side of its walls). Outdoors: if it's an interior's light that comes within WALL_SHADOW.
static func leaks_to(l: Light3D, pp: Vector3, here: int) -> bool:
	var room := int(l.get_meta(&"room"))
	if here >= 0:
		return room != here and (l.get_meta(&"reaches") as PackedInt32Array).has(here)
	return room >= 0 and l.global_position.distance_to(pp) < reach_of(l) + WALL_SHADOW


## Which interior area `p` is in, give or take `slack` m (an index into _interior_rooms()), or -1 outdoors.
func _room_at(p: Vector3, slack := 0.0) -> int:
	var rooms := _interior_rooms()
	for i in rooms.size():
		if _outside(rooms[i], p) <= slack:
			return i
	return -1


## The atmosphere's interior areas (Atmosphere._build_interiors: a box each): [inverse transform, half size].
func _interior_rooms() -> Array:
	if _rooms.is_empty():
		var atmo := _scene.get_node_or_null("Atmosphere")
		for area in atmo.get_children() if atmo else []:
			if area is Area3D and String(area.name).begins_with("Interior_") and area.get_child_count() > 0 					and area.get_child(0) is CollisionShape3D and (area.get_child(0) as CollisionShape3D).shape is BoxShape3D:
				var cs := area.get_child(0) as CollisionShape3D
				_rooms.append([cs.global_transform.affine_inverse(), (cs.shape as BoxShape3D).size * 0.5])
	return _rooms


## How far `p` is outside the room box `r` (0 inside).
static func _outside(r: Array, p: Vector3) -> float:
	var lp: Vector3 = (r[0] as Transform3D) * p
	var half: Vector3 = r[1]
	return Vector3(maxf(absf(lp.x) - half.x, 0), maxf(absf(lp.y) - half.y, 0), maxf(absf(lp.z) - half.z, 0)).length()


# ------------------------------------------------------------------ draw distance

func _range_static(g: GeometryInstance3D) -> void:
	var name := String(g.name)
	if name.begins_with("Terrain") or not g.is_visible_in_tree() and not g.visible:
		_note_chunk(g)
		return
	var aabb := g.get_aabb()
	var size := (g.global_transform.basis * aabb.size).abs()
	var s := maxf(size.x, maxf(size.y, size.z))
	for r: Array in RANGES:
		if s <= float(r[0]):
			g.visibility_range_end = float(r[1])
			g.visibility_range_end_margin = float(r[1]) * RANGE_MARGIN
			g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			break
	_note_chunk(g)


# ------------------------------------------------------------------ occlusion

func _build_occluders(world: Array[Node]) -> void:
	var root := Node3D.new()
	root.name = "Occluders"
	_scene.add_child(root)
	# the terrain: a coarse heightfield a little under the ground, from rays that pass through everything but terrain
	var space := _scene.get_world_3d().direct_space_state
	var rect := MapMarkers.WORLD_RECT
	var nx := int(rect.size.x / OCCLUDER_STEP) + 1
	var nz := int(rect.size.y / OCCLUDER_STEP) + 1
	var h := PackedFloat32Array()
	h.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			var x := rect.position.x + ix * OCCLUDER_STEP
			var z := rect.position.y + iz * OCCLUDER_STEP
			h[iz * nx + ix] = _terrain_height(space, x, z)
	# sunk under the lowest of each vertex's neighbours: never in front of ground you can see
	var verts := PackedVector3Array()
	verts.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			var lo := INF
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var jx: int = clampi(ix + dx, 0, nx - 1)
					var jz: int = clampi(iz + dz, 0, nz - 1)
					lo = minf(lo, h[jz * nx + jx])
			verts[iz * nx + ix] = Vector3(rect.position.x + ix * OCCLUDER_STEP, lo - OCCLUDER_SINK, rect.position.y + iz * OCCLUDER_STEP)
	var idx := PackedInt32Array()
	for iz in nz - 1:
		for ix in nx - 1:
			var a := iz * nx + ix
			var b := a + 1
			var c := a + nx
			var d := c + 1
			if is_nan(h[a]) or is_nan(h[b]) or is_nan(h[c]) or is_nan(h[d]):
				continue
			idx.append_array([a, c, b, b, c, d])
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, idx)
	var oi := OccluderInstance3D.new()
	oi.name = "Occluder_Terrain"
	oi.occluder = occ
	root.add_child(oi)
	occluders += 1
	# walls, roofs and floors: their own triangles (walls are boxes: a few thousand triangles in all)
	var bverts := PackedVector3Array()
	for w in world:
		for m in w.find_children("*", "MeshInstance3D", true, false):
			var name := String(m.name)
			if name.begins_with("Terrain") or name.contains("NoCol") or name.contains("Glass") or name.contains("Window") 					or name.contains("Door") or name.contains("Boundary") or name.contains("Light") or name.contains("Lamp"):
				continue
			if not (name.contains("Wall") or name.contains("Roof") or name.contains("Floor") or name.contains("Ceiling") or name.contains("Slab")):
				continue
			var mi := m as MeshInstance3D
			if mi.mesh == null:
				continue
			var s := mi.get_aabb().size
			if maxf(s.x, maxf(s.y, s.z)) < 2.0:
				continue
			var xf := mi.global_transform
			for v in mi.mesh.get_faces():
				bverts.append(xf * v)
			occluders += 1
	if not bverts.is_empty():
		var bidx := PackedInt32Array()
		bidx.resize(bverts.size())
		for i in bverts.size():
			bidx[i] = i
		var occ2 := ArrayOccluder3D.new()
		occ2.set_arrays(bverts, bidx)
		var oi2 := OccluderInstance3D.new()
		oi2.name = "Occluder_Buildings"
		oi2.occluder = occ2
		root.add_child(oi2)
	print("[perf] occluders: terrain %d triangles, buildings %d triangles from %d meshes" % [idx.size() / 3, bverts.size() / 3, occluders - 1])


## Shows every combat effect and mob model once in front of the camera (then frees them), so their shaders compile
## now and not in the first fight.
func _prewarm() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var root := Node3D.new()
	root.name = "Prewarm"
	_scene.add_child(root)
	var at := cam.global_position - cam.global_basis.z * 4.0
	var side := cam.global_basis.x
	CombatFX.tracer(root, at - side, at + side, Color(1, 0.8, 0.4))
	CombatFX.dart(root, at - side, at + side, Color(0.4, 0.9, 1.0))
	CombatFX.bolt(root, at - side, at + side, Color(0.8, 0.4, 1.0))
	CombatFX.nanite_stream(root, at - side, at + side, Color(0.4, 1.0, 0.6))
	CombatFX.sparks(root, at, 14)
	CombatFX.smoke(root, at)
	CombatFX.hologram(root, at, Color(0.4, 0.8, 1.0), 0.5)
	CombatFX.shockwave(root, at, 2.0, Color(1, 0.6, 0.2))
	CombatFX.sparkle(root, at)
	var x := -3.0
	for id: String in EnemyTypes.table().get("types", {}):
		var path := String(EnemyTypes.get_enemy_data(id).get("scene", ""))
		if path == "" or not ResourceLoader.exists(path):
			continue
		var model := (load(path) as PackedScene).instantiate() as Node3D
		root.add_child(model)
		model.global_position = at + side * x - cam.global_basis.z * 3.0
		x += 1.5
	for i in 4:
		await get_tree().process_frame
	root.queue_free()


## The terrain's height at (x, z): the first terrain surface down from high above (props and buildings passed
## through), NAN if none.
func _terrain_height(space: PhysicsDirectSpaceState3D, x: float, z: float) -> float:
	var from := Vector3(x, 200.0, z)
	var skip: Array[RID] = []
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(from, Vector3(x, -60.0, z), 1, skip)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return NAN
		var col := hit.collider as Node
		var up := col
		while up and not String(up.name).begins_with("Terrain"):
			up = up.get_parent()
			if up == _scene:
				up = null
		if up != null and not String(up.name).begins_with("Terrain_Cave"):
			return (hit.position as Vector3).y
		skip.append(hit.rid)
	return NAN


# ------------------------------------------------------------------ chunks (streaming later)

func _load_chunks() -> void:
	if not FileAccess.file_exists(CHUNKS):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHUNKS))
	if d is Dictionary:
		_chunks = d.get("chunks", [])


## The chunk a point belongs to: the first whose box ([x0, z0, x1, z1], and an optional y floor / ceiling for
## interiors) holds it, in data order (interiors first).
func chunk_at(p: Vector3) -> String:
	for c: Dictionary in _chunks:
		var b: Array = c.box
		if p.x >= float(b[0]) and p.z >= float(b[1]) and p.x <= float(b[2]) and p.z <= float(b[3]):
			if c.has("y") and (p.y < float(c.y[0]) or p.y > float(c.y[1])):
				continue
			return String(c.id)
	return "reaches"


func _note_chunk(g: GeometryInstance3D) -> void:
	if g is MeshInstance3D:
		chunk_of[g] = chunk_at(g.global_transform * (g as MeshInstance3D).get_aabb().get_center())


## Shows or hides every static mesh of `chunk` (the hook a streaming system would use to unload it).
func set_chunk_visible(chunk: String, on: bool) -> int:
	var n := 0
	for g: Variant in chunk_of:
		if is_instance_valid(g) and chunk_of[g] == chunk:
			(g as Node3D).visible = on
			n += 1
	return n
