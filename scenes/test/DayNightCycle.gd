class_name DayNightCycle
extends DirectionalLight3D
## Drives a full day/night cycle from this DirectionalLight3D (the sun).
## Rotates the sun along an east->west arc (it becomes a dim blue moon light at night),
## and blends sun colour/energy, ambient light, fog colour and the sky shader colours
## through dawn / day / dusk / night.
## Other nodes react through the `time_of_day` / `phase_changed` signals.

## Emitted whenever the in-game hour advances by `emit_step_hours`, and on every phase change.
signal time_of_day(hour: float, phase: StringName)
## Emitted once when the phase changes (dawn, day, dusk, night).
signal phase_changed(phase: StringName)

const PHASE_DAWN: StringName = &"dawn"
const PHASE_DAY: StringName = &"day"
const PHASE_DUSK: StringName = &"dusk"
const PHASE_NIGHT: StringName = &"night"

const SETTINGS := "res://data/world.json"

## Real-time length of one full 24 h cycle, in minutes (data/world.json day_night.cycle_length_minutes sets it).
@export var cycle_length_minutes: float = 120.0
## Hour the scene starts at (0 = midnight, 12 = noon).
@export_range(0.0, 24.0, 0.05) var start_hour: float = 16.5
@export var paused: bool = false
@export var world_environment: WorldEnvironment
## Highest sun elevation at noon.
@export_range(10.0, 90.0) var max_sun_elevation_deg: float = 68.0
@export var emit_step_hours: float = 0.1
@export_group("Phase boundaries (hours)")
@export var dawn_start: float = 5.5
@export var day_start: float = 7.0
@export var dusk_start: float = 18.0
@export var night_start: float = 20.0
@export_group("Debug")
## [ / ] skip one hour back / forward, \ pauses.
@export var debug_keys: bool = true

## Keyframes: hour -> look. Colours are sRGB-ish values, energies are Godot light energies.
## Night is moonlit, not black: a cool blue moon (sun_e at night) and a blue ambient keep the ground, roads and
## buildings readable; the sky stays dark with stars. Underground the Atmosphere scales the ambient down
## (ambient_scale) and the rock shadows the moon, so the cave stays dark.
var _keys: Array[Dictionary] = [
	{"h": 0.0, "sun": Color(0.62, 0.74, 1.0), "sun_e": 0.5, "amb": Color(0.26, 0.32, 0.50), "amb_e": 0.8,
		"fog": Color(0.10, 0.12, 0.19), "top": Color(0.010, 0.015, 0.045), "hor": Color(0.05, 0.05, 0.09), "night": 1.0, "dust": 0.0},
	{"h": 4.5, "sun": Color(0.62, 0.74, 1.0), "sun_e": 0.45, "amb": Color(0.27, 0.31, 0.47), "amb_e": 0.78,
		"fog": Color(0.12, 0.12, 0.18), "top": Color(0.02, 0.03, 0.07), "hor": Color(0.12, 0.09, 0.13), "night": 0.9, "dust": 0.15},
	{"h": 6.0, "sun": Color(1.0, 0.56, 0.30), "sun_e": 0.7, "amb": Color(0.50, 0.40, 0.38), "amb_e": 0.6,
		"fog": Color(0.58, 0.42, 0.33), "top": Color(0.20, 0.27, 0.45), "hor": Color(0.96, 0.56, 0.32), "night": 0.25, "dust": 1.0},
	{"h": 7.5, "sun": Color(1.0, 0.86, 0.66), "sun_e": 1.3, "amb": Color(0.58, 0.57, 0.60), "amb_e": 0.75,
		"fog": Color(0.72, 0.65, 0.57), "top": Color(0.25, 0.42, 0.66), "hor": Color(0.80, 0.71, 0.60), "night": 0.0, "dust": 0.25},
	{"h": 12.0, "sun": Color(1.0, 0.96, 0.90), "sun_e": 1.7, "amb": Color(0.62, 0.64, 0.68), "amb_e": 0.8,
		"fog": Color(0.79, 0.73, 0.65), "top": Color(0.21, 0.42, 0.72), "hor": Color(0.81, 0.75, 0.65), "night": 0.0, "dust": 0.0},
	{"h": 16.5, "sun": Color(1.0, 0.87, 0.68), "sun_e": 1.4, "amb": Color(0.62, 0.57, 0.55), "amb_e": 0.75,
		"fog": Color(0.77, 0.66, 0.55), "top": Color(0.24, 0.40, 0.65), "hor": Color(0.85, 0.71, 0.56), "night": 0.0, "dust": 0.25},
	{"h": 18.0, "sun": Color(1.0, 0.50, 0.25), "sun_e": 0.7, "amb": Color(0.48, 0.35, 0.33), "amb_e": 0.6,
		"fog": Color(0.62, 0.41, 0.30), "top": Color(0.19, 0.21, 0.40), "hor": Color(0.98, 0.50, 0.24), "night": 0.2, "dust": 1.0},
	{"h": 19.5, "sun": Color(0.6, 0.7, 0.98), "sun_e": 0.36, "amb": Color(0.26, 0.28, 0.43), "amb_e": 0.75,
		"fog": Color(0.16, 0.13, 0.18), "top": Color(0.03, 0.04, 0.10), "hor": Color(0.30, 0.16, 0.18), "night": 0.85, "dust": 0.35},
	{"h": 24.0, "sun": Color(0.62, 0.74, 1.0), "sun_e": 0.5, "amb": Color(0.26, 0.32, 0.50), "amb_e": 0.8,
		"fog": Color(0.10, 0.12, 0.19), "top": Color(0.010, 0.015, 0.045), "hor": Color(0.05, 0.05, 0.09), "night": 1.0, "dust": 0.0},
]

## Multiplies the ambient light (Atmosphere drops it underground, where no sky light reaches).
var ambient_scale: float = 1.0
## Indoors the sky's ambient (blue at night, warm at dusk) gives way to the room's own: indoor_ambient at
## indoor_ambient_energy, by indoor_blend (0 outdoors .. 1 inside; Atmosphere sets all three, refresh() applies them
## while the clock is paused). Skin and walls keep their colours inside at any hour.
var indoor_blend: float = 0.0
var indoor_ambient: Color = Color(0.56, 0.54, 0.52)
var indoor_ambient_energy: float = 0.6
var hour: float = 0.0
var phase: StringName = &""
var sun_direction: Vector3 = Vector3.UP
var _last_emitted_hour: float = -100.0
var _sky_material: ShaderMaterial


func _ready() -> void:
	var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	if cfg is Dictionary:
		var dn: Dictionary = cfg.get("day_night", {})
		cycle_length_minutes = float(dn.get("cycle_length_minutes", cycle_length_minutes))
		start_hour = float(dn.get("start_hour", start_hour))
	hour = fposmod(start_hour, 24.0)
	if world_environment and world_environment.environment and world_environment.environment.sky:
		_sky_material = world_environment.environment.sky.sky_material as ShaderMaterial
	_apply()
	_update_phase(true)


func _process(delta: float) -> void:
	if paused or cycle_length_minutes <= 0.0:
		return
	set_hour(hour + delta * 24.0 / (cycle_length_minutes * 60.0))


func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	_apply()
	_update_phase(false)


## Re-applies the current look (after ambient_scale changes while the clock is paused).
func refresh() -> void:
	_apply()


func is_night() -> bool:
	return phase == PHASE_DUSK or phase == PHASE_NIGHT


func phase_for_hour(h: float) -> StringName:
	if h >= dawn_start and h < day_start:
		return PHASE_DAWN
	if h >= day_start and h < dusk_start:
		return PHASE_DAY
	if h >= dusk_start and h < night_start:
		return PHASE_DUSK
	return PHASE_NIGHT


func _update_phase(force: bool) -> void:
	var p := phase_for_hour(hour)
	var changed := p != phase
	phase = p
	if changed:
		phase_changed.emit(phase)
	var step := absf(hour - _last_emitted_hour)
	step = minf(step, 24.0 - step)
	if force or changed or step >= emit_step_hours:
		_last_emitted_hour = hour
		time_of_day.emit(hour, phase)


func _apply() -> void:
	# Sun path: rises in the east (+X) at 06:00, sets in the west (-X) at 18:00,
	# arcing towards the south (+Z, Blender -Y).
	var a := (hour - 6.0) / 12.0 * PI
	var tilt := deg_to_rad(90.0 - max_sun_elevation_deg)
	sun_direction = Vector3(cos(a), sin(a) * cos(tilt), sin(a) * sin(tilt)).normalized()
	# Above the horizon the light is the sun; below it, a moon opposite the sun.
	var light_from := sun_direction if sun_direction.y > 0.0 else -sun_direction
	var up := Vector3.UP if absf(light_from.y) < 0.99 else Vector3.FORWARD
	global_basis = Basis.looking_at(-light_from, up)

	var k := _sample(hour)
	light_color = k.sun
	# fade to zero right at the horizon so the sun -> moon swap is invisible
	light_energy = k.sun_e * smoothstep(0.0, 0.08, absf(sun_direction.y))

	if world_environment and world_environment.environment:
		var env := world_environment.environment
		env.ambient_light_color = (k.amb as Color).lerp(indoor_ambient, indoor_blend)
		env.ambient_light_energy = lerpf(k.amb_e, indoor_ambient_energy, indoor_blend) * ambient_scale
		env.fog_light_color = k.fog
	if _sky_material:
		_sky_material.set_shader_parameter(&"sky_top_color", k.top)
		_sky_material.set_shader_parameter(&"sky_horizon_color", k.hor)
		_sky_material.set_shader_parameter(&"ground_color", (k.hor as Color).darkened(0.55))
		_sky_material.set_shader_parameter(&"sun_direction", sun_direction)
		_sky_material.set_shader_parameter(&"sun_color", k.sun)
		_sky_material.set_shader_parameter(&"night_factor", k.night)
		_sky_material.set_shader_parameter(&"dust_glow", k.dust)


func _sample(h: float) -> Dictionary:
	for i in range(_keys.size() - 1):
		var k0: Dictionary = _keys[i]
		var k1: Dictionary = _keys[i + 1]
		if h >= k0.h and h <= k1.h:
			var t := smoothstep(0.0, 1.0, (h - k0.h) / maxf(k1.h - k0.h, 0.0001))
			var out := {}
			for key in k0:
				if key == "h":
					continue
				out[key] = lerp(k0[key], k1[key], t)
			return out
	return _keys[0]


func _unhandled_input(event: InputEvent) -> void:
	if not debug_keys or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_BRACKETRIGHT:
			set_hour(hour + 1.0)
		KEY_BRACKETLEFT:
			set_hour(hour - 1.0)
		KEY_BACKSLASH:
			paused = not paused
