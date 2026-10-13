extends SceneTree
## Lists every character model under assets/packs/Characters: animations, skeleton signature, size.
## Run: godot --headless --path . -s res://tools/character_inventory.gd

const ROOT := "res://assets/packs/Characters"


func _initialize() -> void:
	var files: Array[String] = []
	_collect(ROOT, files)
	files.sort()
	var rigs := {}          # signature -> rig id (bone names, parents and rest positions)
	var names := {}         # signature -> name-set id (bone names + hierarchy only)
	var rows := []
	for path in files:
		var ps := load(path) as PackedScene
		if ps == null:
			print("[inv] LOAD FAILED ", path)
			continue
		var inst := ps.instantiate()
		var skel := _find(inst, "Skeleton3D") as Skeleton3D
		var sig := "none"
		var nsig := "none"
		var bones := 0
		if skel:
			bones = skel.get_bone_count()
			var parts := PackedStringArray()
			for b in bones:
				var o := skel.get_bone_rest(b).origin
				parts.append("%s>%d@%.3f,%.3f,%.3f" % [skel.get_bone_name(b), skel.get_bone_parent(b), o.x, o.y, o.z])
			sig = str(";".join(parts).hash())
			var nparts := PackedStringArray()
			for b in bones:
				nparts.append("%s>%d" % [skel.get_bone_name(b), skel.get_bone_parent(b)])
			nsig = str(";".join(nparts).hash())
			if not names.has(nsig):
				names[nsig] = "N%d" % (names.size() + 1)
				var bn := PackedStringArray()
				for b in bones:
					bn.append(skel.get_bone_name(b))
				print("[bones] %s (first seen in %s): %s" % [names[nsig], path.get_file(), ", ".join(bn)])
			if not rigs.has(sig):
				rigs[sig] = "R%d" % (rigs.size() + 1)
		var anims := PackedStringArray()
		var ap := _find(inst, "AnimationPlayer") as AnimationPlayer
		if ap:
			for a in ap.get_animation_list():
				anims.append("%s(%.2fs)" % [a, ap.get_animation(a).length])
		var meshes := []
		_meshes(inst, meshes)
		var aabb := AABB()
		var first := true
		for mi: MeshInstance3D in meshes:
			var box: AABB = _global_xform(mi) * mi.get_aabb()
			aabb = box if first else aabb.merge(box)
			first = false
		var first_bone := skel.get_bone_name(0) if skel and bones > 0 else "-"
		rows.append([path.trim_prefix(ROOT + "/"), "%s/%s" % [rigs.get(sig, "-"), names.get(nsig, "-")], bones, first_bone, meshes.size(), aabb.size.y, anims])
		inst.free()
	for r in rows:
		print("[inv] %s | rig/names=%s bones=%d root_bone=%s meshes=%d height=%.2f | anims=%d" % [r[0], r[1], r[2], r[3], r[4], r[5], r[6].size()])
		if r[6].size() > 0:
			print("[inv]     ", ", ".join(r[6]))
	quit()


func _collect(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		var ext := f.get_extension().to_lower()
		if ext in ["gltf", "glb", "fbx"]:
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_collect(dir + "/" + d, out)


func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null


func _meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)


## Node isn't in the tree, so accumulate local transforms by hand.
func _global_xform(n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p is Node3D:
		t = (p as Node3D).transform * t
		p = p.get_parent()
	return t
