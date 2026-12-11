class_name Atmosphere
extends Node3D
## Atmosphere for the outpost test scene, built at runtime from the scene's own geometry:
##  1. Falling ash around the player: denser outside the perimeter walls and heavier still out in the Ashen Reaches
##     (up to ZONE_ASH_BOOST at ZONE_ASH_DISTANCE), none indoors. Interior Area3Ds (the station's rooms, from their floor
##     meshes: INTERIOR_FLOORS) fade the emitter out while the player is inside, and matching
##     GPUParticlesCollisionBox3Ds delete any flake that drifts into a building from outside.
##  2. Wind-blown dust wisps across the whole zone: ground anchors on a DUST_SPACING grid (raycast once at startup),
##     and a pool of DUST_POOL emitters kept on the anchors nearest the player.
##  3. Dark smoke columns from the foundry smokestacks, lighter smoke from the zone's Foundry Ruins furnaces and a thin
##     wisp from the Worker Camp's dead fire pit.
##  4. Campfire flames + embers, and a fire flicker on Light_Campfire; the same at the field hubs' fires (Breaker's
##     Yard, Waystation Four: CAMPFIRES).
##  5. Pulse on the road beacons (station road and the zone's ring roads) and mine warning lights (light + emissive
##     lamp mesh); the hacked Supply Camp beacon stutters, the Worker Camp lantern and Kassius' rig lamp flicker.
##     In the weathered station (STATION_FLICKER) a plaza lamp and a wall flood are dying, the market shelter's cage
##     lamp browns out, its salvaged neon sign buzzes, and its heater drum burns (flames + a fire flicker).
##  6. Ambient audio: wind outdoors / station hum indoors (cross-faded through doorways), positional campfire
##     crackle and pool water. Streams load from AUDIO_* paths when the files exist. Wind gusts (a slow noise) swell
##     the wind volume and speed up the dust; it's louder on high, exposed ground.
##  7. Dusk (and a little at dawn): thicker fog and more ash, driven by DayNightCycle.time_of_day.
##  8. The Last Light cantina: a faint volumetric haze under the dome (lit by the bar's own lamps), the hub's slow vent
##     fan, and old screens that stutter now and then.
##     Kassius' song plays from the band corner while he performs at night (KassiusMusic; when its file is there).
##  9. The Underdeep cave (Perimeter's Edge): one interior area (Interior_Cave, a box per rock shell) counts as indoors
##     (no ash, no wind), the sky light fades (DayNightCycle.ambient_scale), the haze thins, the cave ambience takes
##     over from the station hum, and the mine's dying work lamps stutter. More work lamps hang from the tunnel's roof
##     (CAVE_EXTRA_LAMPS: a pool of light every few metres down to the seal), a little teal ambient stays
##     (CAVE_AMBIENT, CAVE_AMBIENT_TINT) and a soft short-range light rides with the player underground (PLAYER_LIGHT),
##     so the floor and whatever is on it always show.
## 11. Indoors (the station, the Reaches buildings, the cave) the sky's ambient gives way to a neutral room ambient
##     (INDOOR_AMBIENT: DayNightCycle.indoor_*): no blue night cast or orange dusk on skin and walls inside.
## 10. The Ashen Reaches buildings (Workers' Block, Pump Station and its hidden room, Relay Station, Quarantine Clinic)
##     and the secret canyon cave: an interior area each (ZONE_INTERIORS, a box from the walls mesh) counts as indoors
##     -- no ash, no wind -- and the ruin ambience (creaks, drips, settling metal) takes over from the station hum.
## 12. Pip's pool: toxic green drips fall from the rusted pipes' spouts (Pool_DripSpout_* empties) into the water.

const AUDIO_WIND := "res://assets/audio/ambient/wind_outside.ogg"
const AUDIO_HUM := "res://assets/audio/ambient/station_hum.ogg"
const AUDIO_CAMPFIRE := "res://assets/audio/ambient/campfire_crackle.ogg"
const AUDIO_POOL := "res://assets/audio/ambient/pool_water.ogg"
const AUDIO_CAVE := "res://assets/audio/ambient/cave_ambience.ogg"
const AUDIO_RUIN := "res://assets/audio/ambient/ruin_interior.ogg"
## The zone's enterable buildings and the canyon cave: [walls mesh, metres cut off the box top]. The Workers' Block
## loses its parapet so standing on the roof is outdoors.
const ZONE_INTERIORS := [["WorkersBlock_Walls", 1.0], ["PumpStation_Walls", 0.2], ["PumpStation_HiddenRoom_Walls", 0.0],
	["RelayStation_Walls", 0.2], ["QuarantineClinic_Walls", 0.2], ["Terrain_SecretCave_Dome", 0.3]]

## Perimeter wall bounds (Godot XZ: Blender x -40..31, y -30..28, tools/blender/station_v2.py); ash is lighter inside.
const PERIMETER := Rect2(-40.0, -28.0, 71.0, 58.0)
## The station's rooms: each floor mesh (its origin at the floor surface) gives an interior area INTERIOR_HEIGHT tall.
## The Main Hall's upper floor (CommandPost_Floor) is a room of its own above the Concourse (MainHall_Floor).
const INTERIOR_FLOORS := ["MainHall_Floor", "CommandPost_Floor", "TradeDeck_Floor", "DrillHall_Floor", "MedBay_Floor",
	"GuardBooth_East_Floor", "GuardBooth_North_Floor", "GuardBooth_West_Floor", "LastLight_Floor"]
const INTERIOR_HEIGHT := 3.5
const STACKS := ["Wastes_Foundry_Stack_01", "Wastes_Foundry_Stack_02", "Wastes_Foundry_Stack_03", "Wastes_Foundry_Stack_04"]
## Zone smoke sources: [mesh, colour, particle size, amount].
const ZONE_SMOKE := [
	["Foundry_Furnace_1", Color(0.3, 0.27, 0.25, 0.55), 8.0, 18],
	["Foundry_Furnace_2", Color(0.3, 0.27, 0.25, 0.55), 8.0, 18],
	["WorkerCamp_FirePit_Ash_NoCol", Color(0.55, 0.52, 0.5, 0.35), 2.5, 10],
	["BreakersYard_FirePit_Ash_NoCol", Color(0.45, 0.42, 0.4, 0.4), 2.5, 12],
	["Waystation_FirePit_Ash_NoCol", Color(0.45, 0.42, 0.4, 0.4), 2.5, 12],
]
## The burning fires: [logs mesh, fire light, ember mesh ("" = none), node suffix ("" for the gate campfire's own
## CampfireFlames / CampfireEmbers)].
const CAMPFIRES := [["Wastes_Campfire_Logs", "Light_Campfire", "Wastes_Campfire_Embers_NoCol", ""],
	["BreakersYard_FirePit_Logs_NoCol", "Light_BreakersYard_Fire", "", "_BreakersYard"],
	["Waystation_FirePit_Logs_NoCol", "Light_Waystation_Fire", "", "_Waystation"]]
## Dust anchors cover this Godot X / Z area (the Ashen Reaches inside its boundary walls).
const DUST_AREA := Rect2(-410.0, -290.0, 820.0, 580.0)
const DUST_SPACING := 30.0
const DUST_POOL := 16
const DUST_RADIUS := 110.0
const ZONE_ASH_DISTANCE := 250.0
const ZONE_ASH_BOOST := 1.35
## The cantina's haze: two crossed boxes inside the rounded walls, [size along the floor's local x, z] (m).
const CANTINA_HAZE := [Vector2(12.8, 2.6), Vector2(6.8, 8.6)]
const CANTINA_HAZE_HEIGHT := 2.4
const CANTINA_HAZE_DENSITY := 0.07
const CANTINA_FAN_SPEED := 0.6        # rad/s
## The cave's rock shells; their bounds are the "underground" areas.
const CAVE_SHELLS := ["Terrain_Cave_Tunnel", "Terrain_Cave_Cavern", "Terrain_Cave_SealedTunnel"]
const CAVE_AMBIENT := 0.34          # ambient light scale underground (moody, but never black: visual_sweep)
const CAVE_AMBIENT_TINT := Color(0.36, 0.5, 0.48)   # the cave's ambient: a little teal from the resin
## the neutral ambient indoors (colour, energy)
const INDOOR_AMBIENT := [Color(0.56, 0.54, 0.52), 0.6]
## extra work lamps down the mine tunnel to the seal (Godot X, a height inside the tunnel, Z -- between the mine's own
## lamps; the floor found by a ray down from there, the roof by a ray up, the lamp hung under it)
const CAVE_EXTRA_LAMPS := [Vector3(267.3, -6.2, 52.0), Vector3(259.7, -8.0, 59.0), Vector3(249.0, -9.6, 62.5),
	Vector3(236.5, -10.0, 73.0)]
## the light that rides with the player underground: energy at full cave_blend, range (m), colour, height (m)
const PLAYER_LIGHT := [1.0, 7.5, Color(1.0, 0.93, 0.82), 1.4]
const CAVE_FOG := 0.25              # fog density scale underground
const CANTINA_SCREENS := ["LastLight_WallScreens_Screen_NoCol", "LastLight_Hub_Screens_NoCol"]

@export var day_night: DayNightCycle
@export var world_environment: WorldEnvironment
@export var player_path: NodePath = ^"../TestPlayer3D"
## Direction the wind blows towards (dust, ash drift, smoke lean).
@export var wind := Vector3(-1.0, 0.0, 0.35)
@export_group("Ash")
@export var ash_amount := 1800
@export var ash_inside_walls := 0.55
@export_group("Dusk")
@export var dusk_fog_multiplier := 2.2
@export var dusk_ash_multiplier := 1.7

var ash: GPUParticles3D
var ash_ground: GPUParticlesCollisionHeightField3D
var indoor_blend := 0.0              # 0 outdoors .. 1 indoors (smoothed: drives ash fade and audio cross-fade)
var dusk := 0.0                      # 0 .. 1, smoothed

var _player: Node3D
var _inside_count := 0
var _dusk_target := 0.0
var _base_fog := 0.0035
var _t := 0.0
var _pulsing: Array = []             # [material, base_energy, Callable]
var _wind_player: AudioStreamPlayer
var _hum_player: AudioStreamPlayer
var _cave_player: AudioStreamPlayer
var _soft_tex: GradientTexture2D
var gust := 1.0                      # wind strength multiplier, ~0.75 .. 1.35
var _gust_noise := FastNoiseLite.new()
var _dust_anchors := PackedVector3Array()
var _dust: Array[GPUParticles3D] = []
var _dust_slot: PackedInt32Array = []   # anchor index per pooled emitter (-1 = unused)
var _dust_timer := 0.0
var _cantina_fan: Node3D
var cave_blend := 0.0                # 0 above ground .. 1 underground (smoothed)
var _cave_count := 0
var _cave_lamps: Array = []          # [light, base energy, Callable]
var _lamp_noise := FastNoiseLite.new()
var _station_noise := FastNoiseLite.new()
var _player_light: OmniLight3D
var _indoor_applied := -1.0
var ruin_blend := 0.0                # 0 .. 1 inside a zone building / the canyon cave (smoothed)
var _ruin_count := 0
var _ruin_player: AudioStreamPlayer


func _ready() -> void:
	add_to_group(&"atmosphere")
	_player = get_node_or_null(player_path)
	_gust_noise.frequency = 0.08
	_soft_tex = _radial_texture()
	if world_environment and world_environment.environment:
		_base_fog = world_environment.environment.fog_density
	_build_interiors()
	_build_ash()
	_build_smoke()
	for fire: Array in CAMPFIRES:
		_build_campfire(fire[0], fire[1], fire[2], fire[3])
	_build_pulses()
	_build_station_lamps()
	_build_cantina()
	var music := KassiusMusic.new()
	music.name = "KassiusMusic"
	add_child(music)
	_build_pool_drips()
	_build_cave()
	_build_zone_interiors()
	_build_audio()
	if day_night:
		day_night.time_of_day.connect(_on_time_of_day)
		_on_time_of_day(day_night.hour, day_night.phase)
		dusk = _dusk_target
	await get_tree().physics_frame
	_build_dust()                    # needs physics for the ground raycasts
	_build_cave_lamps()              # (and the tunnel roof's)


func _process(delta: float) -> void:
	_t += delta
	var indoor_target := 1.0 if _inside_count > 0 or _cave_count > 0 or _ruin_count > 0 else 0.0
	ruin_blend = move_toward(ruin_blend, 1.0 if _ruin_count > 0 else 0.0, delta / 0.8)
	indoor_blend = move_toward(indoor_blend, indoor_target, delta / 0.8)
	dusk = lerpf(dusk, _dusk_target, 1.0 - exp(-delta * 0.5))
	gust = 1.05 + 0.3 * _gust_noise.get_noise_1d(_t)
	if _player:
		ash.global_position = _player.global_position + Vector3.UP * 7.0
		var p := Vector2(_player.global_position.x, _player.global_position.z)
		var walls := ash_inside_walls if PERIMETER.has_point(p) else 1.0
		var zone := lerpf(1.0, ZONE_ASH_BOOST, clampf(p.length() / ZONE_ASH_DISTANCE, 0.0, 1.0))
		ash.amount_ratio = clampf(walls * zone * (1.0 + (dusk_ash_multiplier - 1.0) * dusk) / dusk_ash_multiplier,
				0.0, 1.0) * (1.0 - indoor_blend)
		_dust_timer -= delta
		if _dust_timer <= 0.0 and not _dust_anchors.is_empty():
			_dust_timer = 0.5
			_place_dust(_player.global_position)
	for d in _dust:
		d.speed_scale = gust
	var cave_target := 1.0 if _cave_count > 0 else 0.0
	if not is_equal_approx(cave_blend, cave_target):
		cave_blend = move_toward(cave_blend, cave_target, delta / 1.2)
		if day_night:
			day_night.ambient_scale = lerpf(1.0, CAVE_AMBIENT, cave_blend)
			if day_night.paused:
				day_night.refresh()
	if day_night and not is_equal_approx(_indoor_applied, indoor_blend + 2.0 * cave_blend):
		_indoor_applied = indoor_blend + 2.0 * cave_blend
		day_night.indoor_blend = indoor_blend
		day_night.indoor_ambient = (INDOOR_AMBIENT[0] as Color).lerp(CAVE_AMBIENT_TINT, cave_blend)
		day_night.indoor_ambient_energy = float(INDOOR_AMBIENT[1])
		if day_night.paused:
			day_night.refresh()
	if _player_light:
		_player_light.light_energy = float(PLAYER_LIGHT[0]) * cave_blend
		_player_light.visible = cave_blend > 0.01
	for c in _cave_lamps:
		(c[0] as Light3D).light_energy = float(c[1]) * float((c[2] as Callable).call(_t))
	if world_environment and world_environment.environment:
		world_environment.environment.fog_density = _base_fog * lerpf(1.0, dusk_fog_multiplier, dusk) * lerpf(1.0, CAVE_FOG, cave_blend)
	if _cantina_fan:
		_cantina_fan.rotate_object_local(Vector3.UP, delta * CANTINA_FAN_SPEED)
	for p in _pulsing:
		(p[0] as StandardMaterial3D).emission_energy_multiplier = float(p[1]) * float((p[2] as Callable).call(_t))
	if _wind_player:
		var exposed := clampf((_player.global_position.y - 2.0) / 10.0, 0.0, 1.0) * 3.0 if _player else 0.0
		_wind_player.volume_db = linear_to_db(maxf((1.0 - indoor_blend) * gust, 0.001)) - 6.0 + 3.0 * dusk + exposed
		_hum_player.volume_db = linear_to_db(maxf(indoor_blend * (1.0 - cave_blend) * (1.0 - ruin_blend), 0.001)) - 10.0
		_ruin_player.volume_db = linear_to_db(maxf(ruin_blend * (1.0 - cave_blend), 0.001)) - 8.0
		_cave_player.volume_db = linear_to_db(maxf(cave_blend, 0.001)) - 6.0


# ------------------------------------------------------------------ 1. ash + interiors

func _build_interiors() -> void:
	var outpost := get_node_or_null(^"../Outpost")
	if outpost == null:
		return
	for floor_name in INTERIOR_FLOORS:
		var mi := outpost.find_child(floor_name, true, false) as MeshInstance3D
		if mi == null:
			push_warning("Atmosphere: no %s" % floor_name)
			continue
		var box := mi.get_aabb()
		var size := Vector3(box.size.x, INTERIOR_HEIGHT, box.size.z)
		var centre := mi.global_transform * Vector3(box.get_center().x, 0.0, box.get_center().z) + Vector3.UP * INTERIOR_HEIGHT * 0.5
		var basis := mi.global_basis.orthonormalized()
		var area := Area3D.new()
		area.name = "Interior_" + floor_name.trim_suffix("_Floor")
		area.monitorable = false
		area.collision_mask = 2  # the player's own layer (test_player_3d.gd PLAYER_LAYER)
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size - Vector3(0.1, 0.0, 0.1)
		cs.shape = shape
		area.add_child(cs)
		add_child(area)
		area.global_transform = Transform3D(basis, centre)
		area.body_entered.connect(_on_interior_entered)
		area.body_exited.connect(_on_interior_exited)
		var col := GPUParticlesCollisionBox3D.new()
		col.name = "AshBlock_" + floor_name.trim_suffix("_Floor")
		col.size = size + Vector3(0.6, 0.4, 0.6)      # include walls and roof
		add_child(col)
		col.global_transform = Transform3D(basis, centre + Vector3.UP * 0.2)


func _on_interior_entered(body: Node3D) -> void:
	if body == _player:
		_inside_count += 1


func _on_interior_exited(body: Node3D) -> void:
	if body == _player:
		_inside_count = maxi(_inside_count - 1, 0)


func _build_ash() -> void:
	ash = GPUParticles3D.new()
	ash.name = "Ash"
	ash.amount = ash_amount
	ash.lifetime = 14.0
	ash.preprocess = 12.0
	ash.fixed_fps = 30
	ash.collision_base_size = 0.02
	ash.visibility_aabb = AABB(Vector3(-26, -12, -26), Vector3(52, 20, 52))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(24.0, 3.0, 24.0)
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.3
	pm.initial_velocity_max = 0.7
	pm.gravity = Vector3(wind.x * 0.25, -0.35, wind.z * 0.25)
	pm.damping_min = 0.2
	pm.damping_max = 0.4
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 3.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.color_ramp = _fade_ramp(Color(0.88, 0.87, 0.85, 0.9), 0.08, 0.85)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	ash.process_material = pm
	ash.draw_pass_1 = _billboard_quad(Vector2(0.08, 0.08), BaseMaterial3D.BLEND_MODE_MIX, BaseMaterial3D.SHADING_MODE_PER_VERTEX)
	ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ash)
	# the ground ends a flake's life too (height field follows the camera)
	var hf := GPUParticlesCollisionHeightField3D.new()
	ash_ground = hf
	hf.name = "AshGround"
	hf.size = Vector3(56, 40, 56)
	hf.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_256
	hf.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	hf.follow_camera_enabled = true
	add_child(hf)


# ------------------------------------------------------------------ 2. dust wisps across the zone

func _build_dust() -> void:
	# anchors: open, fairly flat ground on a grid over the zone (not inside the station walls, not on roofs / rocks)
	var space := get_world_3d().direct_space_state
	var x := DUST_AREA.position.x + DUST_SPACING * 0.5
	while x < DUST_AREA.end.x:
		var z := DUST_AREA.position.y + DUST_SPACING * 0.5
		while z < DUST_AREA.end.y:
			if not PERIMETER.grow(4.0).has_point(Vector2(x, z)):
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 120, z), Vector3(x, -60, z), 1))
				if not hit.is_empty() and (hit.normal as Vector3).y > 0.85 and hit.collider is StaticBody3D \
						and String((hit.collider as Node).get_parent().name).begins_with("Terrain"):
					_dust_anchors.append(hit.position + Vector3.UP * 0.6)
			z += DUST_SPACING
		x += DUST_SPACING
	for i in DUST_POOL:
		var p := _make_dust_emitter(i)
		p.emitting = false
		_dust.append(p)
		_dust_slot.append(-1)
	if _player:
		_place_dust(_player.global_position)


## Keeps the pooled emitters on the DUST_POOL anchors nearest `at` (within DUST_RADIUS); emitters whose anchor is
## still wanted stay put, the rest move to the new anchors.
func _place_dust(at: Vector3) -> void:
	var near: Array = []
	for i in _dust_anchors.size():
		var d := Vector2(_dust_anchors[i].x - at.x, _dust_anchors[i].z - at.z).length_squared()
		if d < DUST_RADIUS * DUST_RADIUS:
			near.append([d, i])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var wanted := {}
	for k in mini(near.size(), DUST_POOL):
		wanted[near[k][1]] = true
	var free_emitters: Array[int] = []
	for e in _dust.size():
		if wanted.has(_dust_slot[e]):
			wanted.erase(_dust_slot[e])
		else:
			free_emitters.append(e)
	for anchor in wanted:
		var e: int = free_emitters.pop_back()
		_dust_slot[e] = anchor
		_dust[e].global_position = _dust_anchors[anchor]
		_dust[e].emitting = true
	for e in free_emitters:
		_dust_slot[e] = -1
		_dust[e].emitting = false


## Number of dust emitters currently placed (for checks).
func active_dust() -> int:
	var n := 0
	for s in _dust_slot:
		n += int(s >= 0)
	return n


func dust_anchor_count() -> int:
	return _dust_anchors.size()


func _make_dust_emitter(n: int) -> GPUParticles3D:
	var w := wind.normalized()
	var p := GPUParticles3D.new()
	p.name = "DustWisps_%02d" % n
	p.amount = 14
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.fixed_fps = 20
	p.visibility_aabb = AABB(Vector3(-30, -2, -30), Vector3(60, 8, 60))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(8.0, 0.4, 8.0)
	pm.direction = w
	pm.spread = 12.0
	pm.initial_velocity_min = 2.5
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.7
	pm.scale_max = 1.6
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.06
	pm.color_ramp = _fade_ramp(Color(0.95, 0.89, 0.79, 0.32), 0.25, 0.65)
	p.process_material = pm
	p.draw_pass_1 = _billboard_quad(Vector2(6.0, 1.5), BaseMaterial3D.BLEND_MODE_MIX, BaseMaterial3D.SHADING_MODE_PER_VERTEX)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


# ------------------------------------------------------------------ 3. foundry smoke

func _build_smoke() -> void:
	var terrain := get_node_or_null(^"../Terrain")
	if terrain:
		for stack_name in STACKS:
			var mi := terrain.find_child(stack_name, true, false) as MeshInstance3D
			if mi == null:
				continue
			var box := mi.global_transform * mi.get_aabb()
			var top := Vector3(box.get_center().x, box.end.y, box.get_center().z)
			_smoke_column("Smoke_" + stack_name.trim_prefix("Wastes_Foundry_"), top + Vector3.UP * 0.5,
					Color(0.2, 0.18, 0.17, 0.75), 14.0, 32, 2.4)
	var zone := get_node_or_null(^"../Zone")
	if zone:
		for s in ZONE_SMOKE:
			var mi := zone.find_child(s[0], true, false) as MeshInstance3D
			if mi == null:
				push_warning("Atmosphere: no mesh %s" % s[0])
				continue
			var box := mi.global_transform * mi.get_aabb()
			var top := Vector3(box.get_center().x, box.end.y, box.get_center().z)
			_smoke_column("Smoke_" + String(s[0]).trim_suffix("_NoCol"), top + Vector3.UP * 0.3, s[1], s[2], s[3],
					1.6 if s[2] > 4.0 else 0.8)


## A rising, wind-leaning smoke column at `pos` (particles `size` metres across at full growth).
func _smoke_column(node_name: String, pos: Vector3, color: Color, size: float, amount: int, speed: float) -> void:
	var p := GPUParticles3D.new()
	p.name = node_name
	p.amount = amount
	p.lifetime = 26.0
	p.preprocess = 26.0
	p.fixed_fps = 15
	p.visibility_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 90, 120))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = size * 0.085
	pm.direction = Vector3.UP
	pm.spread = 8.0
	pm.initial_velocity_min = speed * 0.83
	pm.initial_velocity_max = speed * 1.17
	pm.gravity = Vector3(wind.x * 0.18, 0.05, wind.z * 0.18)
	pm.damping_min = 0.04
	pm.damping_max = 0.08
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -6.0
	pm.angular_velocity_max = 6.0
	pm.scale_min = 0.8
	pm.scale_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.25))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	pm.color_ramp = _fade_ramp(color, 0.06, 0.6)
	p.process_material = pm
	p.draw_pass_1 = _billboard_quad(Vector2(size, size), BaseMaterial3D.BLEND_MODE_MIX, BaseMaterial3D.SHADING_MODE_PER_VERTEX)
	# fog would wash 200 m-distant smoke out to beige; keep it dark (its colour already sits near the haze)
	((p.draw_pass_1 as QuadMesh).material as StandardMaterial3D).disable_fog = true
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = pos


# ------------------------------------------------------------------ 4. campfire

func _build_campfire(logs_name: String, light_name: String, ember_mesh: String, suffix: String) -> void:
	var logs := _find_mesh(logs_name)
	if logs == null:
		return
	var base := (logs.global_transform * logs.get_aabb()).get_center()
	var flames := GPUParticles3D.new()
	flames.name = "CampfireFlames" + suffix
	flames.amount = 36
	flames.lifetime = 0.7
	flames.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 2.5, 2))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.2
	pm.direction = Vector3.UP
	pm.spread = 10.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.0
	pm.gravity = Vector3(0, 0.6, 0)
	pm.angle_min = -30.0
	pm.angle_max = 30.0
	pm.scale_min = 0.7
	pm.scale_max = 1.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.2))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	pm.scale_curve = shrink_tex
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 0.0))
	g.set_color(1, Color(0.6, 0.12, 0.02, 0.0))
	g.add_point(0.12, Color(1.0, 0.75, 0.3, 0.9))
	g.add_point(0.55, Color(1.0, 0.38, 0.08, 0.6))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	flames.process_material = pm
	flames.draw_pass_1 = _billboard_quad(Vector2(0.45, 0.6), BaseMaterial3D.BLEND_MODE_ADD, BaseMaterial3D.SHADING_MODE_UNSHADED)
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flames)
	flames.global_position = base + Vector3.UP * 0.05

	var embers := GPUParticles3D.new()
	embers.name = "CampfireEmbers" + suffix
	embers.amount = 28
	embers.lifetime = 2.4
	embers.visibility_aabb = AABB(Vector3(-2, -0.5, -2), Vector3(4, 5, 4))
	var em := ParticleProcessMaterial.new()
	em.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	em.emission_sphere_radius = 0.25
	em.direction = Vector3.UP
	em.spread = 25.0
	em.initial_velocity_min = 0.8
	em.initial_velocity_max = 1.6
	em.gravity = Vector3(wind.x * 0.3, 0.2, wind.z * 0.3)
	em.turbulence_enabled = true
	em.turbulence_noise_strength = 1.2
	em.turbulence_noise_scale = 1.5
	em.scale_min = 0.6
	em.scale_max = 1.3
	em.color_ramp = _fade_ramp(Color(1.0, 0.55, 0.15, 1.0), 0.05, 0.7)
	embers.process_material = em
	embers.draw_pass_1 = _billboard_quad(Vector2(0.035, 0.035), BaseMaterial3D.BLEND_MODE_ADD, BaseMaterial3D.SHADING_MODE_UNSHADED)
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(embers)
	embers.global_position = base + Vector3.UP * 0.1

	var noise := FastNoiseLite.new()
	noise.frequency = 6.0
	var fire := func(t: float) -> float:
		return clampf(0.78 + 0.22 * noise.get_noise_1d(t) + 0.08 * sin(t * 23.0), 0.45, 1.15)
	_set_flicker(light_name, fire)
	if ember_mesh != "":
		_pulse_mesh(ember_mesh, fire)


# ------------------------------------------------------------------ 5. beacon / warning pulses

func _build_pulses() -> void:
	for i in range(1, 8):
		var phase: float = i * 0.9
		var beacon := func(t: float) -> float:
			return 0.55 + 0.45 * pow(0.5 + 0.5 * sin(t * TAU / 2.4 + phase), 2.0)
		_set_flicker("Light_RoadBeacon_%02d" % i, beacon)
		_pulse_mesh("Wastes_RoadBeacon_%02d_Lamp" % i, beacon)
	for i in [1, 2]:
		var phase: float = PI * (i - 1)                    # the two warning lights alternate
		var warning := func(t: float) -> float:
			var s := 0.5 + 0.5 * sin(t * TAU / 1.6 + phase)
			return 0.3 + 0.7 * s * s
		_set_flicker("Light_MineShaft_Warning_%02d" % i, warning)
		_pulse_mesh("MineShaft_WarningLight_%02d_Lamp" % i, warning)
	_pulse_mesh("MineShaft_Headframe_Beacon", func(t: float) -> float: return 0.4 + 0.6 * float(fmod(t, 1.2) < 0.15))
	# the zone's road beacons (every one pulses its lamp; every third also has a light)
	var n := 1
	while _find_mesh("Zone_RoadBeacon_%02d_Lamp" % n):
		var phase: float = n * 0.7
		var beacon := func(t: float) -> float:
			return 0.55 + 0.45 * pow(0.5 + 0.5 * sin(t * TAU / 2.4 + phase), 2.0)
		_pulse_mesh("Zone_RoadBeacon_%02d_Lamp" % n, beacon)
		var l := get_parent().find_child("Light_ZoneBeacon_%02d" % n, true, false) as Light3D
		if l:
			l.set_meta("flicker", beacon)
		n += 1
	# the drones' hacked beacon at the Supply Camp: an irregular double-blink
	var hacked := func(t: float) -> float:
		var c := fmod(t, 1.9)
		return 0.25 + 0.75 * float(c < 0.12 or (c > 0.3 and c < 0.42) or (fmod(t * 7.3, 5.0) < 0.25))
	if _find_mesh("SupplyCamp_HackedBeacon_Lamp"):
		_set_flicker("Light_SupplyCamp_HackedBeacon", hacked)
		_pulse_mesh("SupplyCamp_HackedBeacon_Lamp", hacked)
	# Worker Camp lantern and the rig's generator lamp: gentle and stuttering flicker
	var lamp_noise := FastNoiseLite.new()
	lamp_noise.frequency = 2.0
	var lantern := func(t: float) -> float:
		return clampf(0.85 + 0.15 * lamp_noise.get_noise_1d(t), 0.6, 1.1)
	var generator := func(t: float) -> float:
		return 0.15 if lamp_noise.get_noise_1d(t * 0.5 + 40.0) > 0.45 else 1.0
	for lamp in ["Light_WorkerCamp_Lantern", "Light_BreakersYard_Lantern", "Light_Waystation_Lantern"]:
		if get_parent().find_child(lamp, true, false):
			_set_flicker(lamp, lantern)
	if get_parent().find_child("Light_KassiusRig_Lamp", true, false):
		_set_flicker("Light_KassiusRig_Lamp", generator)


## The weathered station's unreliable lamps: [light, lamp mesh ("" = none), kind]. kind: "dying" (brownouts and dead
## seconds), "neon" (a buzzing tube that cuts out), "fire" (the market's heater drum).
const STATION_FLICKER := [
	["Light_Plaza_Lamp_02", "Plaza_LampPost_02_Lamp", "dying"],
	["Light_PerimeterWall_Light_027", "PerimeterWall_Light_027", "dying"],
	["Light_Market_CageLamp_02", "Market_CageLamp_02_Bulb_NoCol", "dying"],
	["Light_Market_Neon", "Market_Neon_Sign_Tube_NoCol", "neon"],
	["Light_Market_Heater", "Market_HeaterDrum_Embers_NoCol", "fire"],
]


func _build_station_lamps() -> void:
	if get_parent().find_child("Light_Market_Heater", true, false) == null:
		return
	_station_noise.frequency = 1.1
	for i in STATION_FLICKER.size():
		var spec: Array = STATION_FLICKER[i]
		var offset: float = 53.0 * i
		var f: Callable
		match spec[2]:
			"dying":
				f = func(t: float) -> float:
					var n := _station_noise.get_noise_1d(t + offset)
					if n > 0.5:
						return 0.04
					return clampf(0.8 + 0.3 * n + 0.08 * sin((t + offset) * 37.0), 0.35, 1.0)
			"neon":
				f = func(t: float) -> float:
					var n := _station_noise.get_noise_1d(t * 2.5 + offset)
					if n > 0.42:
						return 0.08 if fmod(t * 23.0, 1.0) < 0.6 else 0.9
					return 0.92 + 0.08 * sin(t * 120.0)
			_:
				f = func(t: float) -> float:
					return clampf(0.75 + 0.25 * _station_noise.get_noise_1d(t * 5.0 + offset) + 0.08 * sin(t * 21.0), 0.45, 1.15)
		_set_flicker(spec[0], f)
		if spec[1] != "":
			_pulse_mesh(spec[1], f)
	# the heater drum's small fire
	var drum := _find_mesh("Market_HeaterDrum")
	if drum == null:
		return
	var top := drum.global_transform * drum.get_aabb()
	var flames := GPUParticles3D.new()
	flames.name = "HeaterFlames"
	flames.amount = 16
	flames.lifetime = 0.55
	flames.visibility_aabb = AABB(Vector3(-0.6, -0.3, -0.6), Vector3(1.2, 1.4, 1.2))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.12
	pm.direction = Vector3.UP
	pm.spread = 12.0
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 0.7
	pm.gravity = Vector3(0, 0.5, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	pm.color_ramp = _fade_ramp(Color(1.0, 0.5, 0.12, 0.85), 0.1, 0.5)
	flames.process_material = pm
	flames.draw_pass_1 = _billboard_quad(Vector2(0.26, 0.34), BaseMaterial3D.BLEND_MODE_ADD, BaseMaterial3D.SHADING_MODE_UNSHADED)
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flames)
	flames.global_position = Vector3(top.get_center().x, top.end.y - 0.02, top.get_center().z)


func _set_flicker(light_name: String, f: Callable) -> void:
	var l := get_parent().find_child(light_name, true, false) as Light3D
	if l:
		l.set_meta("flicker", f)
	else:
		push_warning("Atmosphere: no light %s" % light_name)


## Gives the lamp mesh its own copy of the emissive material and pulses its emission.
func _pulse_mesh(mesh_name: String, f: Callable) -> void:
	var mi := _find_mesh(mesh_name)
	if mi == null:
		push_warning("Atmosphere: no mesh %s" % mesh_name)
		return
	var mat := (mi.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	mi.material_override = mat
	_pulsing.append([mat, mat.emission_energy_multiplier, f])


# ------------------------------------------------------------------ 8. The Last Light

func _build_cantina() -> void:
	var floor_mi := _find_mesh("LastLight_Floor")
	if floor_mi == null:
		return
	# haze: local volumetric fog only (global density stays 0), so it shows just under the dome and catches the lamps
	if world_environment and world_environment.environment:
		var env := world_environment.environment
		if not env.volumetric_fog_enabled:
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.0
	var fog_mat := FogMaterial.new()
	fog_mat.density = CANTINA_HAZE_DENSITY
	fog_mat.albedo = Color(0.82, 0.74, 0.64)
	fog_mat.edge_fade = 0.35
	var centre := floor_mi.global_transform * Vector3(0.0, 0.1 + CANTINA_HAZE_HEIGHT * 0.5, 0.0)
	for i in CANTINA_HAZE.size():
		var fog := FogVolume.new()
		fog.name = "CantinaHaze_%d" % (i + 1)
		fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		fog.size = Vector3(CANTINA_HAZE[i].x, CANTINA_HAZE_HEIGHT, CANTINA_HAZE[i].y)
		fog.material = fog_mat
		add_child(fog)
		fog.global_transform = Transform3D(floor_mi.global_basis.orthonormalized(), centre)
	_cantina_fan = _find_mesh("LastLight_Hub_Fan_NoCol")
	# old screens: steady with a faint scan wobble, and every so often a stutter
	var screen_noise := FastNoiseLite.new()
	screen_noise.frequency = 0.6
	for i in CANTINA_SCREENS.size():
		if _find_mesh(CANTINA_SCREENS[i]) == null:
			continue
		var offset := 23.0 * i
		var screen := func(t: float) -> float:
			if screen_noise.get_noise_1d(t + offset) > 0.5:
				return 0.3 if fmod((t + offset) * 17.0, 1.0) < 0.45 else 1.0
			return 0.93 + 0.07 * sin(t * 47.0 + offset)
		_pulse_mesh(CANTINA_SCREENS[i], screen)


# ------------------------------------------------------------------ 9. the Underdeep cave

func _build_cave() -> void:
	var area := Area3D.new()
	area.name = "Interior_Cave"
	area.monitorable = false
	area.collision_mask = 2  # the player's own layer (test_player_3d.gd PLAYER_LAYER)
	for shell_name in CAVE_SHELLS:
		var mi := _find_mesh(shell_name)
		if mi == null:
			continue
		var box := mi.global_transform * mi.get_aabb()
		var cs := CollisionShape3D.new()
		cs.name = shell_name.trim_prefix("Terrain_Cave_")
		var shape := BoxShape3D.new()
		shape.size = box.size - Vector3(0.4, 0.2, 0.4)
		cs.shape = shape
		cs.position = box.get_center()
		area.add_child(cs)
	if area.get_child_count() == 0:
		area.free()
	else:
		add_child(area)
		area.global_transform = Transform3D.IDENTITY
		area.body_entered.connect(_on_cave_entered)
		area.body_exited.connect(_on_cave_exited)
		var col := GPUParticlesCollisionBox3D.new()     # flakes that drift in through the mouth vanish
		col.name = "AshBlock_Cave"
		var all := AABB()
		for c in area.get_children():
			var b := AABB((c as CollisionShape3D).position - ((c as CollisionShape3D).shape as BoxShape3D).size * 0.5,
					((c as CollisionShape3D).shape as BoxShape3D).size)
			all = b if all.size == Vector3.ZERO else all.merge(b)
		col.size = all.size
		add_child(col)
		col.global_position = all.get_center()
	# dying work lamps: mostly on, with brownout dips and the odd dead second
	_lamp_noise.frequency = 1.3
	for l in get_parent().find_children("Light_CaveInterior_WorkLamp_*", "Light3D", true, false):
		var dying := _dying(37.0 * _cave_lamps.size())
		_cave_lamps.append([l, (l as Light3D).light_energy, dying])
		var bulbs := _find_mesh("Cave_WorkLamp_Bulbs_NoCol")
		if bulbs and _cave_lamps.size() == 1:
			_pulse_mesh("Cave_WorkLamp_Bulbs_NoCol", dying)
	if _player and _cave_lamps.size() > 0:
		_player_light = OmniLight3D.new()
		_player_light.name = "UndergroundLight"
		_player_light.omni_range = float(PLAYER_LIGHT[1])
		_player_light.light_color = PLAYER_LIGHT[2]
		_player_light.light_energy = 0.0
		_player_light.visible = false
		_player_light.shadow_enabled = false
		_player_light.position = Vector3.UP * float(PLAYER_LIGHT[3])
		_player.add_child(_player_light)


## A work lamp's flicker (offset: its own stretch of the noise): mostly on, brownout dips, the odd dead second.
func _dying(offset: float) -> Callable:
	return func(t: float) -> float:
		var n := _lamp_noise.get_noise_1d(t + offset)
		if n > 0.55:
			return 0.05
		return clampf(0.75 + 0.35 * n + 0.1 * sin((t + offset) * 31.0), 0.3, 1.0)


## The tunnel's extra work lamps (CAVE_EXTRA_LAMPS): each hung on a short cable under the roof (a ray up from the
## floor), a caged bulb with its own light, flickering like the mine's own.
func _build_cave_lamps() -> void:
	if not has_node("Interior_Cave"):
		return
	var space := get_world_3d().direct_space_state
	var housing := StandardMaterial3D.new()
	housing.albedo_color = Color(0.16, 0.15, 0.13)
	housing.roughness = 0.7
	housing.metallic = 0.5
	for i in CAVE_EXTRA_LAMPS.size():
		var at: Vector3 = CAVE_EXTRA_LAMPS[i]
		var xz := Vector2(at.x, at.z)
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 8.0, 1))
		if down.is_empty():
			continue
		var floor_y: float = (down.position as Vector3).y
		var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(xz.x, floor_y + 0.5, xz.y), Vector3(xz.x, floor_y + 8.0, xz.y), 1))
		var roof_y: float = (up.position as Vector3).y if not up.is_empty() else floor_y + 3.2
		var y := clampf(roof_y - 0.45, floor_y + 2.0, floor_y + 3.4)
		var lamp := Node3D.new()
		lamp.name = "Cave_ExtraWorkLamp_%02d" % (i + 1)
		add_child(lamp)
		lamp.global_position = Vector3(xz.x, y, xz.y)
		var cable := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.008
		cm.bottom_radius = 0.008
		cm.height = maxf(roof_y - y, 0.05)
		cable.mesh = cm
		cable.material_override = housing
		cable.position.y = cm.height * 0.5
		lamp.add_child(cable)
		var cage := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.16, 0.12, 0.16)
		cage.mesh = box
		cage.material_override = housing
		lamp.add_child(cage)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.055
		sm.height = 0.11
		bulb.mesh = sm
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Color(1.0, 0.85, 0.62)
		glow.emission_enabled = true
		glow.emission = Color(1.0, 0.81, 0.58)
		glow.emission_energy_multiplier = 3.0
		bulb.material_override = glow
		bulb.position.y = -0.09
		bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lamp.add_child(bulb)
		var light := OmniLight3D.new()
		light.name = "Light_CaveInterior_ExtraWorkLamp_%02d" % (i + 1)
		light.light_color = Color(1.0, 0.81, 0.58)
		light.light_energy = 1.7
		light.omni_range = 7.0
		light.omni_attenuation = 1.0
		light.shadow_enabled = true
		light.position.y = -0.2
		lamp.add_child(light)
		var dying := _dying(37.0 * (_cave_lamps.size() + 1))
		_cave_lamps.append([light, light.light_energy, dying])
		_pulsing.append([glow, glow.emission_energy_multiplier, dying])
	_build_cavern_glow()


## The brood cavern's roof and far walls fell to black past the player's own light: a few dim, shadowless teal fills
## under its roof (the resin's glow), a grid over the cavern's bounds, faded in with the cave like its lamps (so they
## never light the ground above).
func _build_cavern_glow() -> void:
	var cavern := _find_mesh("Terrain_Cave_Cavern")
	if cavern == null:
		return
	var box := cavern.global_transform * cavern.get_aabb()
	var nx := clampi(int(round(box.size.x / 16.0)), 1, 3)
	var nz := clampi(int(round(box.size.z / 16.0)), 1, 3)
	var reach := maxf(box.size.x / nx, box.size.z / nz) * 0.95
	for ix in nx:
		for iz in nz:
			var light := OmniLight3D.new()
			light.name = "Light_CaveInterior_ResinGlow_%d%d" % [ix, iz]
			light.light_color = Color(0.45, 0.85, 0.75)
			light.omni_range = reach
			light.omni_attenuation = 0.8
			light.shadow_enabled = false
			add_child(light)
			light.global_position = Vector3(box.position.x + box.size.x * (ix + 0.5) / nx,
				box.position.y + box.size.y * 0.6, box.position.z + box.size.z * (iz + 0.5) / nz)
			_cave_lamps.append([light, 0.55, func(_t: float) -> float: return cave_blend])


## Another underground place (The Underdeep, scripts/world/underdeep.gd, loaded later): `box` (world space) counts as the
## cave -- underground ambience and audio, no ash, the player's own light.
func add_cave_box(box: AABB) -> void:
	var area := get_node_or_null("Interior_Underdeep") as Area3D
	if area == null:
		area = Area3D.new()
		area.name = "Interior_Underdeep"
		area.monitorable = false
		area.collision_mask = 2  # the player's own layer (test_player_3d.gd PLAYER_LAYER)
		add_child(area)
		area.global_transform = Transform3D.IDENTITY
		area.body_entered.connect(_on_cave_entered)
		area.body_exited.connect(_on_cave_exited)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size
	cs.shape = shape
	cs.position = box.get_center()
	area.add_child(cs)


func _on_cave_entered(body: Node3D) -> void:
	if body == _player:
		_cave_count += 1


func _on_cave_exited(body: Node3D) -> void:
	if body == _player:
		_cave_count = maxi(_cave_count - 1, 0)


# ------------------------------------------------------------------ 10. the zone's buildings

func _build_zone_interiors() -> void:
	for entry in ZONE_INTERIORS:
		var mi := _find_mesh(String(entry[0]))
		if mi == null:
			continue
		var box := mi.global_transform * mi.get_aabb()
		var size := Vector3(box.size.x - 0.8, box.size.y - float(entry[1]), box.size.z - 0.8)
		var area := Area3D.new()
		area.name = "Interior_Zone_" + String(entry[0]).trim_suffix("_Walls").trim_prefix("Terrain_")
		area.monitorable = false
		area.collision_mask = 2  # the player's own layer (test_player_3d.gd PLAYER_LAYER)
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		area.add_child(cs)
		add_child(area)
		area.global_position = box.position + Vector3(box.size.x * 0.5, size.y * 0.5, box.size.z * 0.5)
		area.body_entered.connect(_on_ruin_entered)
		area.body_exited.connect(_on_ruin_exited)
		var col := GPUParticlesCollisionBox3D.new()
		col.name = "AshBlock_" + area.name.trim_prefix("Interior_")
		col.size = size
		add_child(col)
		col.global_position = area.global_position


func _on_ruin_entered(body: Node3D) -> void:
	if body == _player:
		_ruin_count += 1


func _on_ruin_exited(body: Node3D) -> void:
	if body == _player:
		_ruin_count = maxi(_ruin_count - 1, 0)


## Inside a building / the cave / a zone ruin (the areas count the player in)?
func is_indoors() -> bool:
	return _inside_count > 0 or _cave_count > 0 or _ruin_count > 0


# ------------------------------------------------------------------ 6. audio

func _build_audio() -> void:
	var missing := PackedStringArray()
	var audio := Node3D.new()
	audio.name = "Audio"
	add_child(audio)
	_wind_player = AudioStreamPlayer.new()
	_wind_player.name = "WindOutside"
	audio.add_child(_wind_player)
	_hum_player = AudioStreamPlayer.new()
	_hum_player.name = "StationHumIndoor"
	audio.add_child(_hum_player)
	_cave_player = AudioStreamPlayer.new()
	_cave_player.name = "CaveAmbience"
	audio.add_child(_cave_player)
	_ruin_player = AudioStreamPlayer.new()
	_ruin_player.name = "RuinInterior"
	audio.add_child(_ruin_player)
	var crackle := AudioStreamPlayer3D.new()
	crackle.name = "CampfireCrackle"
	crackle.unit_size = 3.0
	crackle.max_distance = 28.0
	audio.add_child(crackle)
	var logs := _find_mesh("Wastes_Campfire_Logs")
	if logs:
		crackle.global_position = logs.global_position + Vector3.UP * 0.4
	var water := AudioStreamPlayer3D.new()
	water.name = "PoolWater"
	water.unit_size = 2.5
	water.max_distance = 20.0
	audio.add_child(water)
	var pool := _find_mesh("Pool_Water")
	if pool:
		water.global_position = (pool.global_transform * pool.get_aabb()).get_center()
	for pair in [[_wind_player, AUDIO_WIND], [_hum_player, AUDIO_HUM], [crackle, AUDIO_CAMPFIRE], [water, AUDIO_POOL],
			[_cave_player, AUDIO_CAVE], [_ruin_player, AUDIO_RUIN]]:
		var stream := _load_loop(pair[1])
		if stream == null:
			missing.append(String(pair[1]).trim_prefix("res://"))
			continue
		pair[0].stream = stream
		pair[0].play()
	if not missing.is_empty():
		print("[atmosphere] audio files not found (players are set up, add these to enable): ", ", ".join(missing))
	var amb := GameSettings.apply_bus("ambience_volume")         # the beds play on the Ambience bus (its slider)
	for p in audio.get_children():
		if p is AudioStreamPlayer or p is AudioStreamPlayer3D:
			p.bus = AudioServer.get_bus_name(amb)


func _load_loop(path: String) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var s := load(path) as AudioStream
	if s is AudioStreamOggVorbis or s is AudioStreamMP3:
		s.loop = true
	elif s is AudioStreamWAV:
		(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	return s


# ------------------------------------------------------------------ 7. dusk haze

func _on_time_of_day(hour: float, _phase: StringName) -> void:
	# peaks around 19:00 (dusk), small bump at dawn
	var dusk_peak := exp(-pow((hour - 19.0) / 1.1, 2.0))
	var dawn_peak := 0.5 * exp(-pow((hour - 6.2) / 0.8, 2.0))
	_dusk_target = clampf(dusk_peak + dawn_peak, 0.0, 1.0)


# ------------------------------------------------------------------ helpers

## 12. Toxic drips from each of the pool pipes' spouts, falling to the water (Pool_Water's top) below.
func _build_pool_drips() -> void:
	var outpost := get_node_or_null(^"../Outpost")
	var pool := _find_mesh("Pool_Water")
	if outpost == null or pool == null:
		return
	var water_y := (pool.global_transform * pool.get_aabb()).end.y
	for spout: Node3D in outpost.find_children("Pool_DripSpout_*", "Node3D", true, false):
		var fall := maxf(spout.global_position.y - water_y, 0.2)
		var drips := GPUParticles3D.new()
		drips.name = "PoolDrips_" + String(spout.name).trim_prefix("Pool_DripSpout_")
		drips.amount = 4
		drips.lifetime = sqrt(2.0 * fall / 9.8)
		drips.randomness = 0.3
		drips.visibility_aabb = AABB(Vector3(-0.3, -fall - 0.2, -0.3), Vector3(0.6, fall + 0.4, 0.6))
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.DOWN
		pm.spread = 1.5
		pm.initial_velocity_min = 0.0
		pm.initial_velocity_max = 0.15
		pm.gravity = Vector3(0, -9.8, 0)
		pm.scale_min = 0.7
		pm.scale_max = 1.1
		pm.color = Color(0.5, 1.0, 0.28, 0.9)
		drips.process_material = pm
		drips.draw_pass_1 = _billboard_quad(Vector2(0.035, 0.08), BaseMaterial3D.BLEND_MODE_ADD, BaseMaterial3D.SHADING_MODE_UNSHADED)
		drips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(drips)
		drips.global_position = spout.global_position


func _find_mesh(mesh_name: String) -> MeshInstance3D:
	return get_parent().find_child(mesh_name, true, false) as MeshInstance3D


func _radial_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.55))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


func _billboard_quad(size: Vector2, blend: BaseMaterial3D.BlendMode, shading: BaseMaterial3D.ShadingMode) -> QuadMesh:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = blend
	m.shading_mode = shading
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_tex
	m.disable_receive_shadows = true
	var q := QuadMesh.new()
	q.size = size
	q.material = m
	return q


## Colour over lifetime: fade in until `in_t`, hold, fade out from `out_t`.
func _fade_ramp(c: Color, in_t: float, out_t: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(c, 0.0))
	g.set_color(1, Color(c, 0.0))
	g.add_point(in_t, c)
	g.add_point(out_t, c)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t
