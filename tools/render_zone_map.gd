extends SceneTree
## Renders the top-down map image the minimap and zone map draw on: an orthographic view straight down onto the local
## terrain, the outpost and the Ashen Reaches zone, covering MapMarkers.WORLD_RECT (Godot X / Z, north up), saved to
## MapMarkers.MAP_TEXTURE. Needs a real renderer, so run it windowed (not --headless), then import:
##   godot --path . -s res://tools/render_zone_map.gd
##   godot --headless --path . --import

## The image's height in pixels (its width follows MapMarkers.WORLD_RECT's aspect).
const SIZE := 1600
const SCENES := ["res://assets/models/ashen_reaches_terrain.glb", "res://assets/models/hollowfront_outpost.glb",
	"res://assets/models/zones/ashen_reaches.glb"]


func _initialize() -> void:
	_run()


func _run() -> void:
	var rect := MapMarkers.WORLD_RECT
	var vp := SubViewport.new()
	vp.size = Vector2i(roundi(SIZE * rect.size.x / rect.size.y), SIZE)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	for path in SCENES:
		vp.add_child((load(path) as PackedScene).instantiate())

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.11, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.68)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	# low-ish afternoon sun from the south-west so ridges and buildings read as relief
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 1200.0
	sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-135.0), 0.0)
	vp.add_child(sun)

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = rect.size.y
	cam.near = 1.0
	cam.far = 600.0
	cam.position = Vector3(rect.get_center().x, 250.0, rect.get_center().y)
	cam.rotation = Vector3(-PI / 2.0, 0.0, 0.0)    # looking down, screen up = -Z (north)
	vp.add_child(cam)
	cam.current = true

	for i in 30:
		await process_frame
	var img := vp.get_texture().get_image()
	var out := ProjectSettings.globalize_path(MapMarkers.MAP_TEXTURE)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var err := img.save_png(out)
	print("[zone_map] %dx%d -> %s err=%d" % [img.get_width(), img.get_height(), MapMarkers.MAP_TEXTURE, err])
	quit()
