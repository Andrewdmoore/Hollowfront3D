class_name OrbitView
extends Node3D
## Space over Ashfall, ready to film: the space sky (stars, a faint nebula, the ringed gas giant, the sun and its glare:
## space_sky.gdshader), the sun's light, Outpost-42 (Outpost42) at the origin, and Ashfall below -- the ashen, dusty
## planet's curve (ashfall_planet.gdshader) with its orange-brown haze round the limb (ashfall_atmosphere.gdshader),
## turning slowly. Glow on, one light. Bring your own camera (the title screen; the intro cinematic's opening shots).

## Towards the sun (world space): the sky's sun, the light, the planet's day side.
const SUN_DIR := Vector3(0.62, 0.28, -0.73)
const PLANET_RADIUS := 60000.0
## Ashfall's top is this far below the station; its air reaches ATMOSPHERE above it.
const PLANET_BELOW := 7000.0
const ATMOSPHERE := 900.0

var station: Outpost42
var sun: DirectionalLight3D
var planet: MeshInstance3D
var atmosphere: MeshInstance3D
var environment: Environment
var _time := 0.0


func _ready() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://assets/shaders/space_sky.gdshader")
	sky_mat.set_shader_parameter(&"sun_direction", SUN_DIR)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.20, 0.22, 0.30)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 1.05
	environment.glow_enabled = true                      # the gentle lens glow on lights and the sun
	environment.glow_intensity = 0.9
	environment.glow_bloom = 0.05
	environment.glow_hdr_threshold = 1.1
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = environment
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 1600.0
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, -SUN_DIR, Vector3.UP)
	station = Outpost42.new()
	station.name = "Outpost42"
	station.rotation = Vector3(deg_to_rad(4.0), deg_to_rad(20.0), deg_to_rad(-3.0))
	add_child(station)
	var centre := Vector3(0.0, -PLANET_BELOW - PLANET_RADIUS, 0.0)
	planet = _sphere("Ashfall", PLANET_RADIUS, "res://assets/shaders/ashfall_planet.gdshader", 256, 128)
	planet.position = centre
	atmosphere = _sphere("Ashfall_Atmosphere", PLANET_RADIUS + ATMOSPHERE, "res://assets/shaders/ashfall_atmosphere.gdshader", 192, 96)
	atmosphere.position = centre
	var am := atmosphere.mesh.material as ShaderMaterial
	am.set_shader_parameter(&"planet_radius", PLANET_RADIUS - 12.0)   # (inside the sphere's faceted edge: no gap)
	am.set_shader_parameter(&"atmosphere_radius", PLANET_RADIUS + ATMOSPHERE)


func _process(delta: float) -> void:
	_time += delta
	(planet.mesh.material as ShaderMaterial).set_shader_parameter(&"spin", _time * 0.0012)


## A camera for this view: wide enough to see the planet's far horizon.
static func make_camera() -> Camera3D:
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 52.0
	camera.near = 1.0
	camera.far = 160000.0
	return camera


func _sphere(node_name: String, r: float, shader: String, radial: int, rings: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = radial
	m.rings = rings
	var mat := ShaderMaterial.new()
	mat.shader = load(shader)
	mat.set_shader_parameter(&"sun_direction", SUN_DIR)
	m.material = mat
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi
