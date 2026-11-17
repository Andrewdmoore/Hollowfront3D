class_name CharacterCatalog
extends RefCounted
## Character models by id, from data/npc_roster.cfg. Every model is a humanoid-retargeted import
## (%GeneralSkeleton with SkeletonProfileHumanoid bone names), so all of them play ANIMATIONS.
##
##   var model := CharacterCatalog.instantiate_model("swat")   # scaled to height, facing -Z
##   CharacterCatalog.model_for("NPC_Kael")                    # -> "swat"

const CONFIG := "res://data/npc_roster.cfg"
const ANIMATIONS := "res://assets/animations/humanoid_base.res"
## The v6 bodies' own libraries (tools/build_v6_anim.gd makes them from the shared ones): the same clips, without the
## corrections that are about v4's bodies (its bent rest pose, its designed standing stance).
const ANIMATIONS_V6 := "res://assets/animations/humanoid_base_v6.res"
const SOCIAL := "res://assets/animations/social.res"
const SOCIAL_V6 := "res://assets/animations/social_v6.res"

static var _cfg: ConfigFile
static var _rest_height := {}       # scene path -> rest-pose height in the model's own space


static func config() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		var err := _cfg.load(CONFIG)
		if err != OK:
			push_error("CharacterCatalog: can't read %s (%s)" % [CONFIG, error_string(err)])
	return _cfg


static func get_value(section: String, key: String, default: Variant = null) -> Variant:
	var c := config()
	if c.has_section_key(section, key):
		return c.get_value(section, key)
	return c.get_value("defaults", key, default) if c.has_section_key("defaults", key) else default


## Model id configured for a spawn / the player section ("" if none).
static func model_for(section: String) -> String:
	return String(get_value(section, "model", ""))


static func scene_path(model_id: String) -> String:
	return String(config().get_value("model." + model_id, "scene", ""))


## Instantiates a model by id, scaled so its rest pose is `height` tall (default [defaults] height)
## and turned to face -Z. Returns null (with an error) if the id or scene is unknown or not retargeted.
static func instantiate_model(model_id: String, height: float = -1.0) -> Node3D:
	var path := scene_path(model_id)
	if path == "" or not ResourceLoader.exists(path):
		push_error("CharacterCatalog: unknown model '%s' (scene '%s')" % [model_id, path])
		return null
	var model := (load(path) as PackedScene).instantiate() as Node3D
	if model.get_node_or_null("%GeneralSkeleton") == null:
		push_error("CharacterCatalog: %s has no %%GeneralSkeleton; import it with a humanoid BoneMap" % path)
		model.free()
		return null
	if height <= 0.0:
		height = float(get_value("defaults", "height", 1.8))
	fit(model, path, height, String(config().get_value("model." + model_id, "forward", "+z")))
	model.set_meta(&"model_id", model_id)
	return model


## The model for a roster section ([player] / [NPC_*]): its `appearance` (a CharacterAppearance dictionary: a look built
## from the character creator's parts) if it has one, else its `model` id. Null if neither works.
static func instantiate_for(section: String, height: float = -1.0) -> Node3D:
	var app: Variant = appearance_for(section)
	if app is Dictionary:
		var model := CharacterBuilder.build(CharacterAppearance.from_dict(app), height)
		if model:
			model.set_meta(&"model_id", "appearance")
		return model
	return instantiate_model(model_for(section), height)


## A roster section's look (a CharacterAppearance dictionary), or null: its `appearance`, laid over its `uniform`'s
## (a [uniform.<id>] section: one appearance per body type -- the shared kit, e.g. Ashfall Security's armour) when it
## names one; the section's own keys win, accessories add up.
## A body version can dress a section its own way: `appearance_<version>` (e.g. appearance_v7: the POLYGON Sci-Fi Worlds
## outfits) is laid over `appearance` key by key, and a uniform's `<body>_<version>` look replaces its `<body>` look, when
## that version's library is in use (CharacterParts.version()) -- the other versions keep the plain keys.
static func appearance_for(section: String) -> Variant:
	var own: Variant = get_value(section, "appearance", null)
	var v := CharacterParts.version()
	var own_v: Variant = get_value(section, "appearance_" + v, null)
	if own is Dictionary and own_v is Dictionary:
		own = (own as Dictionary).duplicate(true)
		for k in own_v:
			own[k] = own_v[k]
	var uniform := String(get_value(section, "uniform", ""))
	if uniform == "" or not own is Dictionary:
		return own
	var body := String((own as Dictionary).get("body_type", "masculine"))
	var base: Variant = config().get_value("uniform." + uniform, body + "_" + v, null)
	if not base is Dictionary:
		base = config().get_value("uniform." + uniform, body, null)
	if not base is Dictionary:
		push_warning("CharacterCatalog: %s: no %s look in [uniform.%s]" % [section, body, uniform])
		return own
	var out: Dictionary = (base as Dictionary).duplicate(true)
	for k in own:
		if k == "accessories":
			out[k] = (out.get(k, []) as Array) + (own[k] as Array)
		else:
			out[k] = own[k]
	return out


## Scales / turns an instantiated model in place.
static func fit(model: Node3D, path: String, height: float, forward: String = "+z") -> void:
	if not _rest_height.has(path):
		_rest_height[path] = _measure_rest_height(model)
	var s := height / maxf(_rest_height[path], 0.01)
	model.basis = Basis(Vector3.UP, PI if forward == "+z" else 0.0).scaled(Vector3.ONE * s)


## Puts held item `item_id` ([item.<id>] in the config) on a catalog model: a BoneAttachment3D on the item's bone
## (default RightHand) of %GeneralSkeleton, with the item scene as its child. A gear catalog id with a model (the
## Scrap Baton) is attached as that gear, Standard-Issue. Returns the attachment, or null.
static func attach_held_item(model: Node3D, item_id: String) -> BoneAttachment3D:
	var section := "item." + item_id
	if not config().has_section(section) and GearCatalog.has_model(item_id):
		return GearCatalog.attach(model, item_id, "standard_issue")
	var path := String(config().get_value(section, "scene", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_error("CharacterCatalog: unknown held item '%s' (scene '%s')" % [item_id, path])
		return null
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	var bone := String(config().get_value(section, "bone", "RightHand"))
	if sk.find_bone(bone) < 0:
		push_error("CharacterCatalog: %s has no bone %s for '%s'" % [model.name, bone, item_id])
		return null
	var att := BoneAttachment3D.new()
	att.name = "Held_" + item_id
	att.bone_name = bone
	sk.add_child(att)
	var item := (load(path) as PackedScene).instantiate()
	item.name = item_id.to_pascal_case()
	att.add_child(item)
	return att


## The clip library that goes with the bodies in use (CharacterParts.version()).
static func animation_library() -> AnimationLibrary:
	return load(ANIMATIONS_V6 if CharacterParts.synty_rig() and ResourceLoader.exists(ANIMATIONS_V6) else ANIMATIONS)


## The emote (dance) library that goes with the bodies in use; "" if there is none.
static func social_library_path() -> String:
	var path := SOCIAL_V6 if CharacterParts.synty_rig() and ResourceLoader.exists(SOCIAL_V6) else SOCIAL
	return path if ResourceLoader.exists(path) else ""


## Rest-pose height of a model's skinned meshes (CharacterBuilder's body scale).
static func rest_height_of(model: Node3D) -> float:
	return _measure_rest_height(model)


## Height of the skinned rest pose (mesh AABBs of skinned imports aren't in skeleton units, e.g. FBX in cm).
static func _measure_rest_height(model: Node3D) -> float:
	var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
	var to_model := _xform_to(sk, model)
	var lo := INF
	var hi := -INF
	for mi: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.skin == null:
			continue
		var skin := mi.skin
		var bind_xf: Array[Transform3D] = []
		for i in skin.get_bind_count():
			var b := skin.get_bind_bone(i)
			if b < 0:
				b = sk.find_bone(skin.get_bind_name(i))
			bind_xf.append(to_model * sk.get_bone_global_rest(b) * skin.get_bind_pose(i))
		for surf in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(surf)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones = arr[Mesh.ARRAY_BONES]
			var weights = arr[Mesh.ARRAY_WEIGHTS]
			if bones == null or weights == null or verts.is_empty():
				continue
			var per := (bones as PackedInt32Array).size() / verts.size()
			for v in verts.size():
				var p := Vector3.ZERO
				for k in per:
					var w: float = weights[v * per + k]
					if w > 0.0:
						p += (bind_xf[bones[v * per + k]] * verts[v]) * w
				lo = minf(lo, p.y)
				hi = maxf(hi, p.y)
	return hi - lo if hi > lo else 1.8


static func _xform_to(n: Node3D, ancestor: Node3D) -> Transform3D:
	var t := Transform3D()
	var cur: Node = n
	while cur != ancestor and cur is Node3D:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
