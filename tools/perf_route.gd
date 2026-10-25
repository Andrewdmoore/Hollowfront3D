class_name PerfRoute
extends RefCounted
## The performance route (tools/perf_profile.gd reports it, tools/verify_performance.gd checks it): the player walks
## the gate -> the Supply Camp -> the Ashwright Workers' Block (a fight inside) -> the Last Light's interior -> The
## Breach, on the navmesh at run speed, can't die, and kills what aggroes on it (so corpses, loot, floating combat
## text, projectiles and hit effects come and go as in play). Vsync off, real-time frames (no fixed fps).
##   mode "quick": each stop reached by teleport plus a short walk-in, short dwells (~3 min) -- per-step comparisons
##   mode "full":  the whole route walked, then laps of the stops until `seconds` have passed (10 min) -- memory over
##                 time: the same stops visited again and again, so growth from one lap to the next is a leak
## Every frame's wall-clock time is kept (average FPS, 1% lows, spikes); once a second a sample of the renderer,
## physics, navigation, objects and memory; every few seconds a scan of the scene (lights, shadow casters, active AI,
## animation, particles, audio).

const SPEED := 5.0
const HOUR := 19.0                       # dusk: lamps on, densest ash and haze (as measure_fps.gd)
const GATE := Vector3(33.5, 0.05, 8.0)
## [name, where (a node path under the scene, or a Vector3), dwell seconds quick / full, fight there]
const STOPS := [
	["supply_camp", "Zone/POI_SupplyCamp", 15.0, 25.0, true],
	["workers_block", "Zone/POI_WorkersBlock", 35.0, 60.0, true],
	["cantina", "Outpost/LastLight_Floor", 20.0, 40.0, false],
	["the_breach", "Zone/POI_Cavern", 25.0, 45.0, true],
]
const SCAN_EVERY := 5.0
const FIGHT_EVERY := 1.2
const FIGHT_RANGE := 30.0

var tree: SceneTree
var scene: Node3D
var player: CharacterBody3D
var map: RID
var frames := PackedFloat32Array()          # every frame's time (s), scan frames left out
var frame_stop := PackedStringArray()       # the stretch each frame belongs to
var samples: Array[Dictionary] = []
var scans: Array[Dictionary] = []
var stretch := "start"
var _clock := 0.0
var _last_sample := 0.0
var _last_scan := -999.0
var _last_hit := 0.0
var _space: PhysicsDirectSpaceState3D
var _pivot: Node3D
var _lights: Array[Node] = []
var census_start := {}
var spikes: Array = []             # frames over 40 ms: when, where, how many nodes came / went that frame
var _nodes_last := 0


func _init(t: SceneTree, s: Node3D) -> void:
	tree = t
	scene = s


## Runs the route; returns the report (see summary()).
func run(mode: String, seconds := 600.0) -> Dictionary:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var sun := scene.get_node("Sun") as DayNightCycle
	await tree.process_frame
	sun.set_hour(HOUR)
	sun.paused = true
	player = scene.get_node("TestPlayer3D")
	_pivot = player.get_node("CameraPivot")
	_space = scene.get_world_3d().direct_space_state
	map = scene.get_world_3d().navigation_map
	# settle: the nav map synced (a long path answers), shaders compiled, particles preprocessed
	for i in 900:
		await tree.process_frame
		if i > 120 and _path(GATE, _where(STOPS[3][1])).size() > 1:
			break
	for i in 60:
		await tree.process_frame
	_lights = scene.find_children("*", "Light3D", true, false)
	census_start = census()
	_place(GATE)
	_clock = 0.0
	if mode == "full":
		for st: Array in STOPS:
			stretch = "walk -> " + String(st[0])
			await _walk_to(_where(st[1]))
			await _dwell(st, float(st[3]))
		var lap := 2
		while _clock < seconds:
			for st: Array in STOPS:
				if _clock >= seconds:
					break
				stretch = "lap %d %s" % [lap, st[0]]
				var at := _where(st[1])
				_place(_walk_in_start(at))
				await _walk_to(at)
				await _dwell(st, minf(float(st[2]), seconds - _clock))
			lap += 1
	else:
		for st: Array in STOPS:
			var at := _where(st[1])
			stretch = "walk -> " + String(st[0])
			_place(_walk_in_start(at))
			await _walk_to(at)
			await _dwell(st, float(st[2]))
	return summary()


# ------------------------------------------------------------------ moving

func _where(spec: Variant) -> Vector3:
	if spec is Vector3:
		return spec
	var n := scene.get_node_or_null(String(spec)) as Node3D
	return n.global_position if n else GATE


## 45 m back along the navmesh path from the gate: a short walk into the stop.
func _walk_in_start(at: Vector3) -> Vector3:
	var p := _path(GATE, at)
	var back := 45.0
	for i in range(p.size() - 1, 0, -1):
		var seg := p[i].distance_to(p[i - 1])
		if seg >= back:
			return p[i].lerp(p[i - 1], back / seg)
		back -= seg
	return GATE


func _path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = NavigationServer3D.map_get_closest_point(map, from)
	q.target_position = NavigationServer3D.map_get_closest_point(map, to)
	q.path_search_max_polygons = 0
	var r := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, r)
	return r.path


func _place(p: Vector3) -> void:
	player.global_position = NavigationServer3D.map_get_closest_point(map, p) + Vector3.UP * 0.05
	player.velocity = Vector3.ZERO


func _walk_to(goal: Vector3) -> void:
	var route := _path(player.global_position, goal)
	if route.size() < 2:
		return
	var seg := 0
	var pos: Vector3 = route[0]
	while seg < route.size() - 1:
		var dt := await _frame()
		var to: Vector3 = route[seg + 1] - pos
		var flat := Vector3(to.x, 0, to.z)
		var step := SPEED * dt
		if to.length() <= step:
			pos = route[seg + 1]
			seg += 1
		else:
			pos += to.normalized() * step
		var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.5, pos + Vector3.DOWN * 3.0, 1, [player.get_rid()]))
		player.global_position = (hit.position as Vector3) + Vector3.UP * 0.02 if not hit.is_empty() else pos
		player.velocity = Vector3.ZERO
		if flat.length() > 0.01:
			_pivot.global_rotation.y = atan2(-flat.x, -flat.z)
		_fight()


func _dwell(st: Array, seconds: float) -> void:
	stretch = String(st[0])
	var t := 0.0
	while t < seconds:
		var dt := await _frame()
		t += dt
		_pivot.global_rotation.y += dt * 0.35        # (look round the place)
		if bool(st[4]):
			_fight()


## Kills what's fighting the player, one hit every FIGHT_EVERY seconds (the player can't die).
func _fight() -> void:
	player.set("max_health", 1e9)
	player.set("health", 1e9)
	if _clock - _last_hit < FIGHT_EVERY:
		return
	_last_hit = _clock
	var best: EnemyDrone = null
	var best_d := FIGHT_RANGE
	for e in tree.get_nodes_in_group(&"enemies"):
		var m := e as EnemyDrone
		if m == null or m.is_dead() or m.state != EnemyDrone.State.AGGRO:
			continue
		var d := m.global_position.distance_to(player.global_position)
		if d < best_d:
			best = m
			best_d = d
	if best:
		best.take_damage(best.max_health * 0.55, false, player)


# ------------------------------------------------------------------ measuring

var _t_last := 0


## One frame: waits for it, records its wall-clock time, samples / scans on schedule. Returns the frame time.
func _frame() -> float:
	await tree.process_frame
	var now := Time.get_ticks_usec()
	var dt := 0.0 if _t_last == 0 else (now - _t_last) / 1e6
	_t_last = now
	dt = minf(dt, 0.5)
	_clock += dt
	if _clock - _last_scan >= SCAN_EVERY:
		_last_scan = _clock
		scans.append(scan())
		_t_last = Time.get_ticks_usec()          # (the scan's own cost stays out of the frame times)
		return dt
	frames.append(dt)
	frame_stop.append(stretch)
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	if dt > 0.04 and spikes.size() < 40:
		spikes.append({"t": snappedf(_clock, 0.01), "ms": snappedf(dt * 1000.0, 0.1), "stretch": stretch, "nodes_delta": nodes - _nodes_last,
			"awake": tree.get_nodes_in_group(&"enemies").size(), "pos": [snappedf(player.global_position.x, 1), snappedf(player.global_position.z, 1)]})
	_nodes_last = nodes
	if _clock - _last_sample >= 1.0:
		_last_sample = _clock
		samples.append(sample())
	return dt


## The renderer, physics, navigation, objects and memory right now.
func sample() -> Dictionary:
	return {"t": snappedf(_clock, 0.1), "stretch": stretch, "pos": [snappedf(player.global_position.x, 0.1), snappedf(player.global_position.z, 0.1)],
		"fps": Performance.get_monitor(Performance.TIME_FPS),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"objects_drawn": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"video_mem_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"orphans": Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"resources": Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"physics_active": Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
		"physics_pairs": Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS),
		"nav_agents": Performance.get_monitor(Performance.NAVIGATION_AGENT_COUNT),
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0}


## What's live in the scene: lights (on / casting shadows / within 60 m), mobs (total / running AI), animation,
## particles, audio, floating text.
func scan() -> Dictionary:
	var pp := player.global_position
	var lights_on := 0
	var shadows := 0
	var walled := 0
	var near := 0
	for l in scene.find_children("*", "Light3D", true, false):
		var li := l as Light3D
		if li == null or not li.is_visible_in_tree() or li.light_energy <= 0.0:
			continue
		lights_on += 1
		if li.shadow_enabled:
			shadows += 1
			walled += int(bool(li.get_meta(&"walled", false)))
		if li is DirectionalLight3D or li.global_position.distance_to(pp) < 60.0:
			near += 1
	var mobs := 0
	var awake := 0
	for e in tree.get_nodes_in_group(&"enemies") + tree.get_nodes_in_group(&"enemies_asleep"):
		var n := e as Node
		mobs += 1
		if n.can_process() and n.is_physics_processing() and not bool(n.get("asleep") if n.get("asleep") != null else false):
			awake += 1
	var anims := 0
	for a in scene.find_children("*", "AnimationMixer", true, false):
		if (a as AnimationMixer).active and (a as Node).can_process():
			anims += 1
	var parts := 0
	for p in scene.find_children("*", "GPUParticles3D", true, false):
		if (p as GPUParticles3D).emitting and (p as GPUParticles3D).is_visible_in_tree():
			parts += 1
	var cpu_parts := 0
	for p in scene.find_children("*", "CPUParticles3D", true, false):
		if (p as CPUParticles3D).emitting and (p as CPUParticles3D).is_visible_in_tree():
			cpu_parts += 1
	var audio := 0
	for a in scene.find_children("*", "AudioStreamPlayer*", true, false):
		if a.get("playing"):
			audio += 1
	var floats := scene.find_children("*", "Label3D", true, false).size()
	return {"t": snappedf(_clock, 0.1), "stretch": stretch, "lights_on": lights_on, "shadow_casters": shadows, "walled_casters": walled, "lights_near": near,
		"mobs": mobs, "mobs_awake": awake, "anim_active": anims, "gpu_particles": parts, "cpu_particles": cpu_parts,
		"audio_playing": audio, "label3d": floats}


## Nodes in the tree by class and name (digits dropped: Corpse_Foo_3 -> Corpse_Foo_): what piles up shows here.
func census() -> Dictionary:
	var out := {}
	var stack: Array[Node] = [tree.root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		var key := "%s:%s" % [n.get_class(), String(n.name).rstrip("0123456789").left(28)]
		out[key] = int(out.get(key, 0)) + 1
		stack.append_array(n.get_children(true))
	return out


# ------------------------------------------------------------------ the report

static func frame_stats(t: PackedFloat32Array) -> Dictionary:
	if t.is_empty():
		return {"frames": 0, "avg_fps": 0.0, "low1_fps": 0.0, "max_ms": 0.0, "spikes_33": 0, "spikes_50": 0}
	var s := Array(t)
	s.sort()
	var total := 0.0
	var spikes33 := 0
	var spikes50 := 0
	for v: float in s:
		total += v
		spikes33 += int(v > 0.0333)
		spikes50 += int(v > 0.05)
	var p99: float = s[mini(s.size() - 1, int(s.size() * 0.99))]
	return {"frames": s.size(), "avg_fps": snappedf(s.size() / total, 0.1), "low1_fps": snappedf(1.0 / p99, 0.1),
		"max_ms": snappedf(float(s[-1]) * 1000.0, 0.1), "spikes_33": spikes33, "spikes_50": spikes50}


func summary() -> Dictionary:
	var by_stretch := {}
	for i in frames.size():
		var k := frame_stop[i]
		if not by_stretch.has(k):
			by_stretch[k] = []
		(by_stretch[k] as Array).append(frames[i])
	var stretches := {}
	for k: String in by_stretch:
		stretches[k] = frame_stats(PackedFloat32Array(by_stretch[k]))
	var grew := {}
	var now := census()
	for k: String in now:
		var d := int(now[k]) - int(census_start.get(k, 0))
		if d != 0:
			grew[k] = d
	var keys := grew.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return absi(grew[a]) > absi(grew[b]))
	var top := {}
	for k in keys.slice(0, 15):
		top[k] = grew[k]
	var mem: Array = samples.map(func(s: Dictionary) -> float: return float(s.static_mem_mb))
	var nodes: Array = samples.map(func(s: Dictionary) -> float: return float(s.nodes))
	return {"seconds": snappedf(_clock, 0.1), "overall": frame_stats(frames), "stretches": stretches,
		"mem_start_mb": snappedf(float(mem[min(10, mem.size() - 1)]) if not mem.is_empty() else 0.0, 0.1),
		"mem_end_mb": snappedf(float(mem[-1]) if not mem.is_empty() else 0.0, 0.1),
		"mem_max_mb": snappedf(float(mem.max()) if not mem.is_empty() else 0.0, 0.1),
		"nodes_start": nodes[min(10, nodes.size() - 1)] if not nodes.is_empty() else 0, "nodes_end": nodes[-1] if not nodes.is_empty() else 0,
		"node_growth": top, "spikes": spikes, "samples": samples, "scans": scans,
		"gpu": RenderingServer.get_video_adapter_name(), "window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y]}


## Per-stop averages of a sample / scan field.
static func per_stretch(rows: Array, field: String) -> Dictionary:
	var acc := {}
	for r: Dictionary in rows:
		var k := String(r.stretch)
		if not acc.has(k):
			acc[k] = [0.0, 0]
		acc[k][0] += float(r[field])
		acc[k][1] += 1
	var out := {}
	for k: String in acc:
		out[k] = snappedf(acc[k][0] / maxf(acc[k][1], 1.0), 0.1)
	return out
