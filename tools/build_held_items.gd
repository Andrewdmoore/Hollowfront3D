extends SceneTree
## Builds held-item prop scenes for BoneAttachment3D use (data/npc_roster.cfg [item.*]).
## Run: godot --headless --path . -s res://tools/build_held_items.gd
##
## Pistol: the pack's pistol (Weapons/Pistol.fbx; the same 2014-vertex mesh ships inside the Swat / Suit glTFs).
## The glTF copy is skinned in metres to the T-pose rig the shared animations were baked from, so its mesh space
## is that rig's T-pose skeleton space. Unskinned, and offset by the inverse of the humanoid RightHand's T-pose
## transform, it sits exactly in the hand: the scene's origin is the RightHand bone.
## Validation: plays Idle_Gun on the original animated rig (pistol skinned there) and on a retargeted model with
## the attachment, and compares where the pistol ends up.
##
## Scrap Baton (Soldier) and Scrap MedStaff (Corpsman): no melee props in the pack, so they're built from primitives
## in the same T-pose skeleton space, gripped where the pistol's grip sits (FIST) and running along the fist's axis
## (T-pose +Y, thumb side up): a short rubber-gripped baton with a plasma emitter tip, and a long staff with a glowing
## nanite head. Same scene layout as the pistol (origin = RightHand bone).

const PACK := "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/"
const SRC := PACK + "Individual Characters/glTF/Swat.gltf"
const HUMANOID := PACK + "Humanoid Rig/Individual Characters/FBX/Swat.fbx"
const OUT_DIR := "res://assets/props/held"
## Centre of the right fist in T-pose skeleton space (the pistol's grip), and the grip axis.
const FIST := Vector3(-0.714, 1.405, 0.06)


func _initialize() -> void:
	var src := (load(SRC) as PackedScene).instantiate() as Node3D
	var src_mesh := src.find_child("Pistol", true, false) as MeshInstance3D
	var dst := (load(HUMANOID) as PackedScene).instantiate() as Node3D
	var ds := dst.get_node("%GeneralSkeleton") as Skeleton3D
	var hand_rest := ds.get_bone_global_rest(ds.find_bone("RightHand"))

	# unskinned copy of the mesh, materials kept
	var mesh := ArrayMesh.new()
	for s in src_mesh.mesh.get_surface_count():
		var arr := src_mesh.mesh.surface_get_arrays(s)
		arr[Mesh.ARRAY_BONES] = null
		arr[Mesh.ARRAY_WEIGHTS] = null
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(s, src_mesh.mesh.surface_get_material(s))
	mesh.resource_name = "Pistol"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var mesh_path := OUT_DIR.path_join("pistol_mesh.res")
	ResourceSaver.save(mesh, mesh_path)

	var root := Node3D.new()
	root.name = "Pistol"
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = load(mesh_path)
	mi.transform = hand_rest.affine_inverse()      # mesh space (T-pose skeleton space) -> RightHand space
	root.add_child(mi)
	mi.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	var scene_path := OUT_DIR.path_join("pistol.tscn")
	var err := ResourceSaver.save(ps, scene_path)
	print("[held] %s err=%d (mesh %s, %d surfaces)" % [scene_path, err, mesh_path, mesh.get_surface_count()])
	root.free()
	await _validate(src, src_mesh, dst, load(scene_path))
	var dark := _mat(Color(0.13, 0.12, 0.11), 0.2, 0.8)
	var steel := _mat(Color(0.55, 0.57, 0.6), 0.7, 0.35)
	var brass := _mat(Color(0.72, 0.52, 0.22), 0.6, 0.4)
	var plasma := _mat(Color(1.0, 0.45, 0.15), 0.0, 0.5, 2.0)
	var white := _mat(Color(0.82, 0.84, 0.82), 0.3, 0.5)
	var nanite := _mat(Color(0.3, 0.95, 0.6), 0.0, 0.3, 2.2)
	# [mesh, y offset of its centre from the fist, material]
	_save_prop("Baton", hand_rest, [
		[_cyl(0.028, 0.03), -0.085, dark], [_cyl(0.022, 0.14), -0.01, dark], [_cyl(0.032, 0.02), 0.07, brass],
		[_cyl(0.018, 0.42), 0.29, steel], [_cyl(0.024, 0.06), 0.53, plasma]])
	_save_prop("MedStaff", hand_rest, [
		[_cyl(0.022, 0.04), -0.6, brass], [_cyl(0.016, 1.36), 0.08, white], [_cyl(0.021, 0.2), 0.0, dark],
		[_cyl(0.03, 0.05), 0.72, brass], [_sphere(0.055), 0.82, nanite], [_torus(0.065, 0.08), 0.82, brass]])
	quit()


## Saves `parts` as <OUT_DIR>/<name lower>.tscn: a Mesh node in RightHand space holding one MeshInstance3D per part,
## centred on the fist's axis.
func _save_prop(prop_name: String, hand_rest: Transform3D, parts: Array) -> void:
	var root := Node3D.new()
	root.name = prop_name
	var mesh_root := Node3D.new()
	mesh_root.name = "Mesh"
	mesh_root.transform = hand_rest.affine_inverse()     # T-pose skeleton space -> RightHand space
	root.add_child(mesh_root)
	mesh_root.owner = root
	for i in parts.size():
		var part: Array = parts[i]
		var mi := MeshInstance3D.new()
		mi.name = "Part%d" % i
		mi.mesh = part[0]
		mi.material_override = part[2]
		mi.position = FIST + Vector3.UP * float(part[1])
		mesh_root.add_child(mi)
		mi.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	var path := OUT_DIR.path_join(prop_name.to_lower() + ".tscn")
	print("[held] %s err=%d (%d parts)" % [path, ResourceSaver.save(ps, path), parts.size()])
	root.free()


func _mat(c: Color, metal: float, rough: float, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m


func _cyl(r: float, h: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 10
	m.rings = 1
	return m


func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 12
	m.rings = 6
	return m


func _torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 16
	m.ring_segments = 6
	return m


func _validate(src: Node3D, src_mesh: MeshInstance3D, dst: Node3D, item: PackedScene) -> void:
	root.add_child(src)
	root.add_child(dst)
	var ds := dst.get_node("%GeneralSkeleton") as Skeleton3D
	var att := BoneAttachment3D.new()
	att.bone_name = "RightHand"
	ds.add_child(att)
	var prop := item.instantiate() as Node3D
	att.add_child(prop)
	var dst_mesh := prop.get_node("Mesh") as MeshInstance3D
	var ap := AnimationPlayer.new()
	dst.add_child(ap)
	ap.root_node = ^".."
	ap.add_animation_library(&"", load("res://assets/animations/humanoid_base.res"))
	var sp := src.get_node("AnimationPlayer") as AnimationPlayer
	var ss := src.get_node("CharacterArmature/Skeleton3D") as Skeleton3D
	await process_frame
	# sample points of the pistol: muzzle-ish and grip-ish extremes of the mesh
	var verts: PackedVector3Array = src_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var probes := [verts[0], verts[verts.size() / 2], verts[verts.size() - 1]]
	var skin := src_mesh.skin
	var bind_i := 0
	for i in skin.get_bind_count():
		var bn := skin.get_bind_name(i)
		if bn == "" and skin.get_bind_bone(i) >= 0:
			bn = ss.get_bone_name(skin.get_bind_bone(i))
		if bn == "Middle1.R":
			bind_i = i
	var src_bone := ss.find_bone("Middle1.R")
	for anim in ["Idle_Gun", "Idle_Gun_Pointing", "Idle"]:
		var worst := 0.0
		for k in 10:
			var t := sp.get_animation(anim).length * k / 10.0
			sp.assigned_animation = anim
			sp.seek(t, true)
			ap.assigned_animation = anim
			ap.seek(t, true)
			await process_frame
			for v in probes:
				var a: Vector3 = ss.global_transform * ss.get_bone_global_pose(src_bone) * skin.get_bind_pose(bind_i) * v
				var b: Vector3 = dst_mesh.global_transform * v
				worst = maxf(worst, a.distance_to(b))
		print("[held] %-17s pistol position vs original rig: max %.3f m" % [anim, worst])
