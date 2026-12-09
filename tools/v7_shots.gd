extends SceneTree
## v7 review renders (windowed): tools/v7_sheet.py lays them out as assets/renders/characters/v7/V7_CREATOR.png.
## Run: godot --path . --resolution 600x900 -s res://tools/v7_shots.gd -- <set> [<tile_dir>]
##   pack     every pack character as the pack ships it (its atlas, its prefab's attachments on their bones), playing
##            the v7 Idle; the big-rig aliens in their rest pose (their rig is wider: our clips don't fit it)
##   attach   every hairstyle and beard the creator offers, on the Civilian of its frame
##   faces    every face type of both frames (head close-ups, the frame's default hair)
##   bodies   both body types as the creator builds them (default look), front / side / back, Idle
##   random   eight random creator characters (the creator's Randomize, fixed seeds)
##   creator  the character creator scene (1920x1080)
##   base     stage 2: the base look (the undersuit) of both frames, front / back
##   starters stage 2: each class's starter set over it, both frames
##   families stage 2: each gear family's armour (Field-Tested), both frames
##   details  stage 2: the creator's face details (scars, eyewear, paint, piercings) on both frames' human face
##   npcs     stage 2: the roster's named NPCs, guards and Cinder Rats as the game builds them
##   motion   audit: both body types (default look) in Idle, Walk, Run, combat (rifle aimed, running fire, a blade
##            swing) and seated on a 0.45 m bench, three-quarter view
##   rifle    both body types holding the Pipe Rifle in the two-handed clips (tools/build_rifle_clips.gd), RifleGrip on
##            the left hand: low ready, aimed, the shot's kick, running fire, the reload (three moments)
##   bends    the elbows bent, where skin under a sleeve would show: the base look, each class starter and each gear
##            family on both frames, aiming the rifle (Rifle_Aim, the elbows sharply bent) and in Idle seen from the
##            inner-elbow side (125 degrees)
##   o42      audit: Outpost-42's named NPCs (every [O42_*] roster section, its look as o42_people.gd dresses it)
##   crowds   audit: Outpost-42's walker pool as o42_people.gd builds it (6 security troopers, then citizens)
## Tiles: <tile_dir>/<set>/<name>.png (default assets/packs/synty/v7_work/tiles, ignored).

const V7 := preload("res://tools/v7_lib.gd")
const TestEnv := preload("res://tools/test_env.gd")
const SEEDS := [5, 12, 23, 31, 47, 58, 64, 89]

var _stage: Node3D
var _cam: Camera3D
var _lib: AnimationLibrary
var _dir := ""


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var which := String(a[0]) if a.size() > 0 else "pack"
	if not TestEnv.start(self, "v7_shots", "operator" if which == "creator" else ""):
		return
	CharacterParts.use_version("v7")
	_dir = (String(a[1]) if a.size() > 1 else "res://assets/packs/synty/v7_work/tiles").path_join(which)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir))
	_lib = load(CharacterCatalog.ANIMATIONS_V6)
	if which == "creator":
		_creator()
		return
	_stage = _studio()
	_cam = _stage.get_node("Camera")
	match which:
		"pack":
			var pf: Dictionary = V7.prefabs().characters
			for id: String in V7.CHARACTERS:
				await _shot(id.trim_prefix("SM_Chr_ScifiWorlds_"), _pack_model(id, pf[id], "Characters.fbx"), 20.0, true)
			for id: String in V7.BIG:
				await _shot(id.trim_prefix("SM_Chr_ScifiWorlds_"), _pack_model(id, pf[id], "BR_Characters.fbx"), 20.0, false)
		"bodies":
			for body: String in ["masculine", "feminine"]:
				for v: Array in [["front", 0.0], ["side", 90.0], ["back", 180.0]]:
					await _shot("%s_%s" % [body, v[0]], CharacterBuilder.build(CharacterAppearance.default_for(body)), v[1], true)
		"faces":
			for body: String in ["masculine", "feminine"]:
				for id: String in CharacterParts.parts_for(body, "head"):
					var look := CharacterAppearance.default_for(body)
					look.set_face(id)
					await _shot(id, CharacterBuilder.build(look), 25.0, true, "head")
		"random":
			for i in SEEDS.size():
				var rng := RandomNumberGenerator.new()
				rng.seed = SEEDS[i]
				var look := CharacterAppearance.random(rng, ["player"])
				print("[v7] look %d: %s" % [i, _describe(look)])
				await _shot("look%d" % i, CharacterBuilder.build(look), 20.0, true)
		"base":
			for body: String in ["masculine", "feminine"]:
				for v: Array in [["front", 0.0], ["back", 180.0]]:
					await _shot("base_%s_%s" % [body.left(1), v[0]], CharacterBuilder.build(CharacterAppearance.default_for(body)), v[1], true)
		"starters":
			for cls: String in ["soldier", "operator", "corpsman"]:
				for body: String in ["masculine", "feminine"]:
					var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
					var eq := {}
					for it: Item in PlayerStats.starter_outfit(cls):
						eq[it.slot_type] = it
					CharacterGear.apply(m, eq)
					await _shot("starter_%s_%s" % [cls, body.left(1)], m, 20.0, true)
		"families":
			var fams := LootGenerator.families()
			for fam: String in fams:
				for body: String in ["masculine", "feminine"]:
					var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
					var eq := {}
					for slot: String in fams[fam].get("armor", {}):
						var it := Item.new()
						it.gear_id = String(fams[fam].armor[slot])
						it.slot_type = slot
						it.rarity = Item.Rarity.FIELD_TESTED
						eq[slot] = it
					CharacterGear.apply(m, eq)
					await _shot("family_%s_%s" % [fam, body.left(1)], m, 20.0, true)
		"details":
			for body: String in ["masculine", "feminine"]:
				var base := CharacterAppearance.default_for(body)
				for slot: String in ["scar", "eyewear", "face_paint", "piercing"]:
					for id: String in CharacterParts.parts_for(body, slot, ["player"], base.head):
						var look := CharacterAppearance.default_for(body)
						look.set(slot, id)
						look.hair = ""
						await _shot(id, CharacterBuilder.build(look), 25.0, true, "head")
		"npcs":
			for id: String in CharacterCatalog.config().get_sections():
				if not (id.begins_with("NPC_") or id.begins_with("Guard_")) or not CharacterCatalog.appearance_for(id) is Dictionary or id.ends_with("_Night"):
					continue
				var m := CharacterCatalog.instantiate_for(id)
				if m:
					await _shot(id.trim_prefix("NPC_"), m, 20.0, true)
		"packgear":
			for id: String in CharacterParts.parts_for("masculine", "headwear", ["npc_only"]) + ["m_field_pack", "m_light_pauldrons", "m_trooper_kit", "m_rifleman_pouches"]:
				var look := CharacterAppearance.default_for("masculine")
				var slot := String(CharacterParts.part(id).slot)
				look.set(slot, id)
				var m := CharacterBuilder.build(look)
				if slot == "headwear":
					await _shot(id, m, 30.0, true, "head")
				else:
					await _shot(id, m, 150.0 if slot == "back" else 30.0, true)
					var m2 := CharacterBuilder.build(look)
					await _shot(id + "_side", m2, 90.0, true)
		"motion":
			const RIFLE := "scrap_pipe_rifle"
			for body: String in ["masculine", "feminine"]:
				for v: Array in [["idle", "Idle", 0.3, ""], ["walk", "Walk", 0.25, ""], ["run", "Run", 0.25, ""],
						["aim", "Idle_Gun_Pointing", 0.3, RIFLE], ["runfire", "Run_Shoot", 0.25, RIFLE],
						["slash", "Sword_Slash", 0.45, "loot_blade"], ["sit", "Idle", 0.3, ""]]:
					var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
					if v[3] != "":
						GearCatalog.attach(m, String(v[3]), "standard_issue")
					await _shot("%s_%s" % [body.left(1), v[0]], m, 55.0, true, "body", String(v[1]), float(v[2]), v[0] == "sit")
		"rifle":
			for body: String in ["masculine", "feminine"]:
				for v: Array in [["ready", "Rifle_Idle", 0.3, 1.0, 55.0], ["aim", "Rifle_Aim", 0.3, 1.0, 55.0], ["aim_side", "Rifle_Aim", 0.3, 1.0, 90.0],
						["shot", "Rifle_Shoot", 0.15, 1.0, 55.0], ["runfire", "Rifle_Run_Shoot", 0.25, 1.0, 55.0],
						["reload_mag", "Rifle_Reload", 0.27, 0.0, 30.0], ["reload_pouch", "Rifle_Reload", 0.42, 0.0, 30.0], ["reload_in", "Rifle_Reload", 0.73, 0.0, 30.0]]:
					var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
					var att := GearCatalog.attach(m, "scrap_pipe_rifle", "standard_issue")
					var rg := RifleGrip.setup(m.get_node("%GeneralSkeleton"), att, "scrap_pipe_rifle")
					if rg:
						rg.weight = float(v[3])
					await _shot("%s_%s" % [body.left(1), v[0]], m, float(v[4]), true, "body", String(v[1]), float(v[2]))
		"bends":
			var outfits := {"base": {}}
			for cls: String in ["soldier", "operator", "corpsman"]:
				var eq := {}
				for it: Item in PlayerStats.starter_outfit(cls):
					eq[it.slot_type] = it
				outfits["starter_" + cls] = eq
			var fams := LootGenerator.families()
			for fam: String in fams:
				var eq := {}
				for slot: String in fams[fam].get("armor", {}):
					var it := Item.new()
					it.gear_id = String(fams[fam].armor[slot])
					it.slot_type = slot
					it.rarity = Item.Rarity.FIELD_TESTED
					eq[slot] = it
				outfits["family_" + fam] = eq
			for key: String in outfits:
				for body: String in ["masculine", "feminine"]:
					for v: Array in [["aim", "Rifle_Aim", 30.0], ["idle", "Idle", 125.0]]:
						var m := CharacterBuilder.build(CharacterAppearance.default_for(body))
						CharacterGear.apply(m, outfits[key])
						if v[0] == "aim":
							var att := GearCatalog.attach(m, "scrap_pipe_rifle", "standard_issue")
							var rg := RifleGrip.setup(m.get_node("%GeneralSkeleton"), att, "scrap_pipe_rifle")
							if rg:
								rg.weight = 1.0
						await _shot("%s_%s_%s" % [key, body.left(1), v[0]], m, float(v[2]), true, "body", String(v[1]), 0.3)
		"o42":
			var people: GDScript = load("res://scripts/world/o42_people.gd")
			var cfg := CharacterCatalog.config()
			for id: String in cfg.get_sections():
				if not id.begins_with("O42_"):
					continue
				if not cfg.has_section_key(id, "appearance"):
					cfg.set_value(id, "appearance", people.look(id))
				var m := CharacterCatalog.instantiate_for(id)
				if m:
					await _shot(id.trim_prefix("O42_"), m, 20.0, true, "body", String(cfg.get_value(id, "idle_animation", "Idle")))
		"crowds":
			var people: GDScript = load("res://scripts/world/o42_people.gd")
			var made := 0
			var seed := 0
			while made < 18:
				seed += 1
				var rng := RandomNumberGenerator.new()
				rng.seed = seed * 7919
				var fams: Array = people.CITIZEN_FAMILIES
				var app: Dictionary = people.dress(rng, "trooper", "", people.SECURITY) if made < 6 else people.dress(rng, String(fams[rng.randi() % fams.size()]))
				var m := CharacterBuilder.build(CharacterAppearance.from_dict(app))
				if m == null:
					continue
				await _shot("%s_%02d" % ["security" if made < 6 else "citizen", made], m, 20.0, true, "body", "Walk" if made % 2 else "Idle", 0.25)
				made += 1
		"attach":
			for body: String in ["masculine", "feminine"]:
				for slot in ["hair", "facial_hair"]:
					for id: String in CharacterParts.parts_for(body, slot, ["player"]):
						var look := CharacterAppearance.default_for(body)
						look.set(slot, id)
						await _shot(id, CharacterBuilder.build(look), 30.0, true, "head")
	quit()


func _describe(a: CharacterAppearance) -> String:
	var bits := [a.body_type]
	for slot in CharacterParts.SLOTS:
		if String(a.get(slot)) != "":
			bits.append(String(a.get(slot)))
	return ", ".join(bits)


## A pack character as its prefab shows it.
func _pack_model(id: String, nodes: Array, fbx: String) -> Node3D:
	var root := (load(V7.WORK + "/" + fbx) as PackedScene).instantiate() as Node3D
	var sk := root.get_node("%GeneralSkeleton") as Skeleton3D
	var want := String(V7.CHARACTERS[id][0]) if V7.CHARACTERS.has(id) else id
	var atlas := "01_A"
	for n: Dictionary in nodes:
		if n.skinned:
			atlas = V7.atlas_of(n.materials)
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) != want and not (id.contains("Spikes") and String(mi.name).contains("Tail")):
			mi.get_parent().remove_child(mi)
			mi.free()
			continue
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, _atlas_mat(atlas))
	for n: Dictionary in nodes:
		if n.skinned:
			continue
		var at := V7.placement(n)
		var m := V7.attachment_mesh(String(n.mesh))
		if at.is_empty() or m.is_empty():
			print("[v7]   %s: %s not placed (bone %s)" % [id, n.mesh, n.bone])
			continue
		var ba := BoneAttachment3D.new()
		ba.bone_name = at[0]
		sk.add_child(ba)
		var mi := MeshInstance3D.new()
		mi.mesh = m[0]
		var b := sk.find_bone(at[0])
		mi.transform = sk.get_bone_global_rest(b).affine_inverse() * (at[1] as Transform3D) * (m[1] as Transform3D)
		var glass := (n.materials as Array).has("Glass_01.mat")
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, _glass() if glass else _atlas_mat(V7.atlas_of(n.materials)))
		ba.add_child(mi)
	for ap in root.find_children("*", "AnimationPlayer", true, false):
		ap.get_parent().remove_child(ap)
		ap.free()
	return root


func _atlas_mat(variant: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(V7.WORK + "/tex/PolygonScifiWorlds_Texture_%s.png" % variant)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.roughness = 0.8
	return m


func _glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.8, 0.9, 0.3)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.1
	return m


func _shot(name: String, m: Node3D, turn: float, animate: bool, view := "body", clip := "Idle", at := 0.3, seated := false) -> void:
	var pivot := Node3D.new()
	_stage.add_child(pivot)
	pivot.add_child(m)
	if seated:
		# a 0.45 m bench under the model's origin (raised onto its top), the studio floor solid for the feet's ray
		var bench := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.5, 0.45, 0.45)
		cs.shape = box
		bench.add_child(cs)
		var bm := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = box.size
		bm.mesh = bx
		bench.add_child(bm)
		bench.position = Vector3(0, 0.225, 0.12)          # (behind the sitter, who faces the pivot's -Z)
		pivot.add_child(bench)
		var ground := StaticBody3D.new()
		var gs := CollisionShape3D.new()
		gs.shape = WorldBoundaryShape3D.new()
		ground.add_child(gs)
		pivot.add_child(ground)
		m.position.y = 0.45
		var seat := Node3D.new()                           # (the seat: origin on the bench top, -Z the way the sitter faces;
		seat.position.y = 0.45                             # not the model's root, which CharacterBuilder turns half round)
		pivot.add_child(seat)
		var sit := SitPoseModifier.new()
		sit.name = "SitPose"
		sit.anchor = seat
		m.get_node("%GeneralSkeleton").add_child(sit)
	# (the camera looks from +Z: the pack's own models face +Z, CharacterBuilder's are turned to face -Z)
	pivot.rotation.y = deg_to_rad(turn) + (PI if m.get_node_or_null("%GeneralSkeleton") and CharacterBuilder.appearance_of(m) else 0.0)
	if animate:
		var ap := AnimationPlayer.new()
		m.add_child(ap)
		ap.root_node = ap.get_path_to(m)
		ap.add_animation_library(&"", _lib)
		ap.play(StringName(clip) if _lib.has_animation(clip) else &"Idle")
		ap.seek(ap.current_animation_length * at, true)
		ap.pause()
		await process_frame
		ap.seek(ap.current_animation_length * at, true)
	await process_frame
	if view == "head":
		var sk := m.get_node("%GeneralSkeleton") as Skeleton3D
		var head := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin + Vector3(0, 0.1, 0)
		_cam.fov = 16.0
		_cam.look_at_from_position(head + Vector3(0, 0.02, 2.4), head)
	else:
		_cam.fov = 30.0
		_cam.look_at_from_position(Vector3(0, 1.05, 4.6), Vector3(0, 0.95, 0))
	for i in 8:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join(name + ".png"))
	print("[v7] %s" % name)
	pivot.queue_free()
	await process_frame


func _creator() -> void:
	var scene: Node = load("res://scenes/ui/character_creator_3d.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 30:
		await process_frame
	scene.set_char_name("Vesna")
	scene.set_class("soldier")
	for i in 200:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join("creator_body.png"))
	scene.show_tab("head")
	for i in 90:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir.path_join("creator_head.png"))
	print("[v7] creator shots")
	quit()


func _studio() -> Node3D:
	var stage := Node3D.new()
	root.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.40, 0.42, 0.45)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.68)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, -32, 0)
	key.light_energy = 1.25
	key.shadow_enabled = true
	stage.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-15, 140, 0)
	fill.light_energy = 0.35
	stage.add_child(fill)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.33, 0.35, 0.38)
	fm.roughness = 1.0
	plane.material = fm
	floor_mesh.mesh = plane
	stage.add_child(floor_mesh)
	var cam := Camera3D.new()
	cam.name = "Camera"
	stage.add_child(cam)
	cam.current = true
	return stage
