extends SceneTree
## Body skeleton fix: the Frame B pack rig hangs its thighs (LeftUpperLeg / RightUpperLeg) off Root, not Hips, so a clip
## that moves or turns the hips (Roll, Death: the shared library's only position track is the Hips') left the legs
## standing where they were, torn away from the body. fix() re-parents every humanoid bone whose profile parent is Hips
## (the thighs, the spine) onto Hips, keeping its rest pose in the skeleton (global rests unchanged, so every skin's bind
## poses stay valid) -- Frame B then plays the clips exactly as Frame A does. tools/convert_character_parts.gd applies it
## when it writes the body scenes; run this to fix the committed ones in place:
##   godot --headless --path . -s res://tools/fix_body_skeletons.gd

const BODIES_DIR := "res://assets/characters/bodies"
const UNDER_HIPS := ["Spine", "LeftUpperLeg", "RightUpperLeg"]


func _initialize() -> void:
	var failed := 0
	for f in DirAccess.get_files_at(BODIES_DIR):
		if not f.ends_with(".scn"):
			continue
		var path := BODIES_DIR.path_join(f)
		var root := (load(path) as PackedScene).instantiate()
		var sk := root.get_node("%GeneralSkeleton") as Skeleton3D
		var moved := fix(sk)
		if moved.is_empty():
			print("[skeleton] %s: already right" % f)
			root.free()
			continue
		var ps := PackedScene.new()
		ps.pack(root)
		root.free()
		var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_BUNDLE_RESOURCES | ResourceSaver.FLAG_COMPRESS)
		failed += int(err != OK)
		print("[skeleton] %s: %s now under Hips (err %d)" % [f, moved, err])
	quit(1 if failed > 0 else 0)


## Re-parents UNDER_HIPS bones that hang elsewhere onto Hips, rests kept in place; returns the bones moved.
static func fix(sk: Skeleton3D) -> Array:
	var hips := sk.find_bone("Hips")
	var moved: Array = []
	if hips < 0:
		return moved
	var hips_rest := sk.get_bone_global_rest(hips)
	for n in UNDER_HIPS:
		var b := sk.find_bone(n)
		if b < 0 or sk.get_bone_parent(b) == hips:
			continue
		var g := sk.get_bone_global_rest(b)
		sk.set_bone_parent(b, hips)
		sk.set_bone_rest(b, hips_rest.affine_inverse() * g)
		sk.reset_bone_pose(b)
		moved.append(n)
	return moved
