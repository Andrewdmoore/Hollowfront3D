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
## The pistol is the only prop left: the Soldier's primitive baton and the Corpsman's Scrap MedStaff are gone -- they
## carry the gear library's Scrap Baton and Scrap Injector (tools/blender/gear/build_scrap_baton.py,
## build_scrap_injector.py).

const PACK := "res://assets/packs/Characters/Ultimate Modular Men- Feb 2022/"
const SRC := PACK + "Individual Characters/glTF/Swat.gltf"
const HUMANOID := PACK + "Humanoid Rig/Individual Characters/FBX/Swat.fbx"
const OUT_DIR := "res://assets/props/held"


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
	quit()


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
