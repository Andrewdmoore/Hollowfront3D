extends SceneTree
## Gear contact sheet: one item in every rarity it has, as the game shows it (GearCatalog material swaps on the one
## model): a studio close-up of the item alone on top, the player model holding it below (aiming: Gun_Shoot's first
## frame; GearCatalog.attach: Socket_Grip on the catalog's hand offset, the fingers closed by its HandGrip), the tier name in its colour and its look rule.
## Run (windowed): godot --path . --resolution 1920x1080 -s res://tools/gear_contact_sheet.gd -- <gear_id> <out.png>
## e.g. -- scrap_pistol res://assets/renders/gear/weapons_pistol_rarities.png

var _hands: Array = []      # [camera, attachment] per in-hand view, aimed once the pose is applied


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else "scrap_pistol", args[1] if args.size() > 1 else "user://gear_sheet.png")


func _run(gear_id: String, out: String) -> void:
	var info := GearCatalog.item(gear_id)
	var tiers: Array = info.get("rarities", [])
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.055, 0.06)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)
	var title := UIKit.label("%s  ·  GEAR RARITIES" % String(info.get("display_name", gear_id)).to_upper(), 34, UIKit.AMBER, "head_bold")
	title.position = Vector2(40, 18)
	ui.add_child(title)
	var sub := UIKit.label("%s  ·  one model, five material sets (data/gear_catalog.json)  ·  %s" % [gear_id, info.get("model", "")], 18, UIKit.TEXT_DIM, "mono")
	sub.position = Vector2(42, 62)
	ui.add_child(sub)
	var w: float = root.get_visible_rect().size.x
	var col_w: float = (w - 80 - 16 * (tiers.size() - 1)) / maxi(tiers.size(), 1)
	for i in tiers.size():
		var t := String(tiers[i])
		var x := 40 + i * (col_w + 16)
		var td := GearCatalog.tier(t)
		var uc: Array = td.get("ui_color", [1, 1, 1])
		var colour := Color(uc[0], uc[1], uc[2])
		ui.add_child(_view(_studio(gear_id, t), Vector2(x, 100), Vector2(col_w, 380), colour))
		ui.add_child(_view(_in_hand(gear_id, t), Vector2(x, 496), Vector2(col_w, 420), colour))
		var name_l := UIKit.label(GearCatalog.tier_name(t).to_upper(), 30, colour, "head_bold", HORIZONTAL_ALIGNMENT_CENTER)
		name_l.position = Vector2(x, 930)
		name_l.size = Vector2(col_w, 34)
		ui.add_child(name_l)
		var look := UIKit.label(String(td.get("look", "")), 17, UIKit.TEXT, "medium", HORIZONTAL_ALIGNMENT_CENTER)
		look.position = Vector2(x, 972)
		look.size = Vector2(col_w, 26)
		ui.add_child(look)
		var rar := UIKit.label("item rarity: %s" % ", ".join(td.get("item_rarities", [])), 15, UIKit.TEXT_DIM, "mono", HORIZONTAL_ALIGNMENT_CENTER)
		rar.position = Vector2(x, 1004)
		rar.size = Vector2(col_w, 22)
		ui.add_child(rar)
	for i in 10:
		await process_frame
	for h in _hands:                 # close on the hand: out to the character's right, a little in front and above
		var cam: Camera3D = h[0]
		var holder: Node3D = h[2]
		var facing := holder.global_basis * Vector3(0, 0, -1)       # instantiated player models face -Z
		var right := holder.global_basis * Vector3(1, 0, 0)
		var at: Vector3 = (h[1] as Node3D).find_child(GearCatalog.SOCKET_GRIP, true, false).global_position
		at += facing * 0.04 - right * 0.02
		cam.global_position = at + right * 0.6 + facing * 0.5 + Vector3.UP * 0.12
		cam.look_at(at)
	for i in 60:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out.get_base_dir()))
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("[gear] contact sheet ", out, " ", img.get_size())
	quit()


## A framed SubViewport showing `world_root` (which carries its own camera).
func _view(world_root: Node3D, pos: Vector2, size: Vector2, accent: Color) -> Control:
	var frame := Control.new()
	frame.position = pos
	frame.size = size
	var f := UIKit.decorate(frame, accent, false)
	f.chamfer = 8.0
	var c := SubViewportContainer.new()
	c.stretch = true
	c.position = Vector2(4, 4)
	c.size = size - Vector2(8, 8)
	frame.add_child(c)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	c.add_child(vp)
	vp.add_child(world_root)
	return frame


## Lights, a dark studio environment and a camera looking at `at` from `eye`.
func _stage(eye: Vector3, at: Vector3, fov: float) -> Node3D:
	var r := Node3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.11, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.0
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	r.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.6
	key.rotation_degrees = Vector3(-40, 50, 0)
	r.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.6
	rim.light_color = Color(0.6, 0.75, 1.0)
	rim.rotation_degrees = Vector3(-20, -130, 0)
	r.add_child(rim)
	var cam := Camera3D.new()
	cam.fov = fov
	cam.near = 0.01
	r.add_child(cam)
	cam.position = eye
	cam.ready.connect(func() -> void: cam.look_at(at))
	return r


## The item alone, its right side (power cell) to the camera.
func _studio(gear_id: String, tier: String) -> Node3D:
	var model := GearCatalog.instantiate(gear_id, tier)
	var aabb := _aabb(model)
	var c := aabb.get_center()
	var r := _stage(c + Vector3(aabb.size.length() * 1.35, aabb.size.length() * 0.35, aabb.size.length() * 0.35), c, 32.0)
	r.add_child(model)
	return r


## The player model aiming the item (Gun_Shoot at its first frame, before the recoil), framed on the hand.
func _in_hand(gear_id: String, tier: String) -> Node3D:
	var model := CharacterCatalog.instantiate_model(CharacterCatalog.model_for("player"))
	var holder := Node3D.new()
	holder.add_child(model)
	var att := GearCatalog.attach(model, gear_id, tier)
	var ap := AnimationPlayer.new()
	holder.add_child(ap)
	ap.root_node = ap.get_path_to(model)
	ap.add_animation_library(&"", CharacterCatalog.animation_library())
	ap.ready.connect(func() -> void:
		ap.play(&"Gun_Shoot")
		ap.seek(0.0, true)
		ap.pause())
	var r := _stage(Vector3(0.15, 1.45, 1.55), Vector3(-0.05, 1.12, 0.0), 30.0)
	r.add_child(holder)
	for c in r.get_children():
		if c is Camera3D:
			_hands.append([c, att, holder])
	return r


func _aabb(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var b := mi.transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
