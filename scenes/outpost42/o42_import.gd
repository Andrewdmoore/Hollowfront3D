@tool
extends EditorScenePostImport
## Post-import for Outpost-42's chunk GLBs (tools/blender/outpost42_export.py -> assets/models/zones/outpost42/city/):
##  - collision: every solid mesh but the see-through and decorative ones (NO_COLLISION, *_NoCol) -- big ones (floors,
##    shells, the pack's building pieces, which are walked through: corridors, arcades) as trimesh, small props as one
##    convex hull; the Views chunk (the station outside the windows), lib.glb (MultiMesh sources: the city builds their
##    collision per placement) and tram.glb (moving) get none
##  - draw ranges by size (RANGES; the shells and landmarks always draw) and no shadows from small things
##  - lights: Blender's watts brought to Godot energies and ranges (LIGHTS), no shadows here (Outpost42City lets the
##    nearest few cast them), faded with distance, in group "o42_light"
## Materials are swapped at runtime (O42Materials.apply), one shared material per name across the chunks.

const NO_COLLISION := ["NoCol", "Holo", "Neon", "Steam", "Strip", "Sign_Text", "Sign_Sub", "Lit_", "Screens", "Shield",
	"Hologram", "Banner", "Beam", "Light_", "Lamp", "Drone", "Tree", "Plant", "Palm", "Flower", "Glow", "Door"]
## [largest size below (m), draw range (m)]; bigger than the last draws always.
const RANGES := [[1.2, 45.0], [3.5, 90.0], [9.0, 170.0], [24.0, 320.0]]
const NO_SHADOW_BELOW := 2.0
## Small enough for one convex hull (largest size, m).
const CONVEX_BELOW := 3.0
## Blender watts -> Godot: energy = clamp(W * ENERGY, ...), range from the energy.
const LIGHT_ENERGY := 1.0 / 2200.0
const LIGHT_FADE := 70.0


func _post_import(scene: Node) -> Object:
	var src := get_source_file()
	var file := src.get_file().get_basename()
	var collide := file != "Views" and file != "lib" and file != "tram"
	var stats := {"trimesh": 0, "convex": 0, "nocol": 0, "ranged": 0, "lights": 0}
	for n in _all(scene):
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var aabb := mi.get_aabb()
			var size := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
			if size < NO_SHADOW_BELOW or _clear(mi):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if file != "lib" and file != "tram" and file != "Views":
				for r in RANGES:
					if size < float(r[0]):
						mi.visibility_range_end = float(r[1])
						mi.visibility_range_end_margin = 8.0
						mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
						stats.ranged += 1
						break
			if collide:
				_collide(mi, scene, size, stats)
		elif n is Light3D:
			_fix_light(n as Light3D)
			stats.lights += 1
	if collide:
		stats["occluder_tris"] = _occluders(scene)
	scene.set_meta(&"o42_chunk", file)
	print("[o42_import] %s: %s" % [file, stats])
	return scene


## The chunk's solid walls as an occluder (ArrayOccluder3D, their own triangles): the buildings, the shells and the roofs
## -- seen from the Concourse, its drum and the quadrants' towers hide what's behind them. Glass, neon and the like
## never occlude.
const OCCLUDE := ["_Buildings", "_Shell", "_Roofs"]


func _occluders(scene: Node) -> int:
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for n in _all(scene):
		if not n is MeshInstance3D or not OCCLUDE.any(func(s: String) -> bool: return String(n.name).contains(s)):
			continue
		var mi := n as MeshInstance3D
		var xf := mi.transform
		var p := mi.get_parent()
		while p and p != scene:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			var mn := String(m.resource_name) if m else ""
			if mn.begins_with("O42_Glass") or mn.begins_with("O42_Holo") or mn.begins_with("O42_Neon") or mn.begins_with("O42_Porthole") 					or mn.begins_with("O42_Water") or mn.begins_with("O42_Steam") or mn.begins_with("O42_ForceField"):
				continue
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var base := verts.size()
			for v in vs:
				verts.append(xf * v)
			var ii = arr[Mesh.ARRAY_INDEX]
			if ii != null and (ii as PackedInt32Array).size() > 0:
				for i in ii:
					idx.append(base + int(i))
			else:
				for i in vs.size():
					idx.append(base + i)
	if idx.is_empty():
		return 0
	var occ := ArrayOccluder3D.new()
	occ.set_arrays(verts, idx)
	var oi := OccluderInstance3D.new()
	oi.name = "Occluder"
	oi.occluder = occ
	scene.add_child(oi, true)
	oi.owner = scene
	return idx.size() / 3


func _all(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		out.append(c)
		out.append_array(_all(c))
	return out


## All its surfaces see-through (glass, holograms, neon).
func _clear(mi: MeshInstance3D) -> bool:
	if mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return true
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i)
		var nm := String(m.resource_name) if m else ""
		if not (nm.begins_with("O42_Glass") or nm.begins_with("O42_Holo") or nm.begins_with("O42_Neon")
				or nm.begins_with("O42_Steam") or nm.begins_with("O42_ForceField") or nm.begins_with("O42_Porthole")):
			return false
	return true


func _collide(mi: MeshInstance3D, owner_root: Node, size: float, stats: Dictionary) -> void:
	var nm := String(mi.name)
	for p in NO_COLLISION:
		if nm.contains(p):
			stats.nocol += 1
			return
	if _clear(mi) and not nm.contains("Glass") and not nm.contains("Window") and not nm.contains("Dome"):
		stats.nocol += 1
		return
	var body := StaticBody3D.new()
	body.name = "StaticBody3D"
	mi.add_child(body, true)
	body.owner = owner_root
	var cs := CollisionShape3D.new()
	if size < CONVEX_BELOW:
		cs.name = "Convex"
		cs.shape = mi.mesh.create_convex_shape(true, true)
		stats.convex += 1
	else:
		cs.name = "Trimesh"
		cs.shape = mi.mesh.create_trimesh_shape()
		stats.trimesh += 1
	body.add_child(cs, true)
	cs.owner = owner_root
	if nm.contains("ColOnly"):
		# (a stair's ramp: its collision only -- the visible steps over it are *_NoCol; tools/blender/outpost42_stairs.py)
		cs.name = "Ramp"
		cs.shape = mi.mesh.create_trimesh_shape()
		mi.mesh = null
		stats["ramps"] = int(stats.get("ramps", 0)) + 1


func _fix_light(l: Light3D) -> void:
	var e := clampf(l.light_energy * LIGHT_ENERGY, 0.25, 2.2)
	var n := String(l.name)
	l.set_meta(&"blender_energy", l.light_energy)
	if n.contains("Underdecks"):
		e = clampf(e * 1.3, 0.6, 3.0)
	l.light_energy = e
	l.set_meta(&"on_energy", e)
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = LIGHT_FADE
	l.distance_fade_length = 15.0
	l.distance_fade_shadow = 30.0
	l.light_specular = 0.4
	if l is OmniLight3D:
		var o := l as OmniLight3D
		o.omni_range = clampf(5.0 + 4.0 * e, 6.0, 26.0)
		o.omni_attenuation = 1.1
		o.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	elif l is SpotLight3D:
		var s := l as SpotLight3D
		s.spot_range = clampf(10.0 + 6.0 * e, 12.0, 40.0)
		s.spot_attenuation = 1.0
	l.add_to_group(&"o42_light", true)
