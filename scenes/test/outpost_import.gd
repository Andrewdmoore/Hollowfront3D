@tool
extends EditorScenePostImport
## Post-import for the outpost / desert-terrain glTFs.
##  - Terrain_* meshes get a trimesh (concave) StaticBody3D.
##  - Every other solid mesh is split into its closed parts; each part becomes a
##    BoxShape3D (if it is a box) or a ConvexPolygonShape3D. Walls are modelled as
##    separate boxes in Blender, so doorways stay open without using trimesh.
##  - Lamp lenses, glass, antennas, trim strips etc. get no collision.
##  - *_InvisibleCol meshes keep their collision but are hidden (e.g. the Ashen Reaches zone boundary).
##  - Light energies from Blender (W -> glTF candela) are rescaled to Godot ranges,
##    and lamps are tagged for the day/night lamp controller. Interior lights are then evened out into soft pools:
##    the station's rooms and corridors (INTERIOR_*: lower, shorter, near-white instead of cyan), the Reaches
##    buildings (ZONE_INTERIOR: dim but readable) and the Underdeep tunnel (CAVE_*: work lamps with a real pool of
##    light, brighter bioluminescence). Walls stop the light: interior lights and the bigger exterior ones cast
##    shadows (EXTERIOR_SHADOW_RANGE).
##  - Desert materials use vertex colour as albedo.
##  - Emissive meshes get their emission energy capped by what they are (EMISSION_TIERS): bar bottles / holo table
##    and screens just glint, ceiling light panels stay below the glow threshold (no bloom), exterior beacons, lamps
##    and the cave's work lamps and resin stay bright enough to read (and halo) in the dark.
##    Each tier shares one copy of the emissive material.
##  - Terrain_Cave_* (the Underdeep cave's inward-facing rock shells) get trimesh collision like the terrain and
##    double-sided shadows.
##  - The station's and the local terrain's atlas surfaces get the weathering material (scripts/fx/weathering.gd: grime,
##    sand-blast, dust, rust, peeling paint, worn edges); the Ashen Reaches zone keeps its plain atlas, except the
##    POLYGON Sci-Fi Worlds pieces dressed into it (SFW_*: docs/SCIFI_WORLDS_ASSETS.md), weathered like the station's.
##  - Ashen Reaches zone only: small props get a visibility range (SMALL_PROP / MEDIUM_PROP) and tiny ones cast no
##    shadow, so the far side of the 600 m zone isn't drawn at full detail.

const NO_COLLISION := [
	"Door_Light", "CeilingLight", "LightHead", "PerimeterWall_Light", "StringLight",
	"BeaconLight", "AccentStrip", "Hub_Window", "Antenna_", "Pool_Water", "Console_Screen",
	"Rivet", "FishingRod", "Comms_", "HazardRing", "LandingPad_Beacon", "Pool_SignBoard",
	"NoCol", "FloorMarker",
]
## [name patterns, emission energy multiplier]; first match wins, anything else gets EMISSION_DEFAULT.
## The WorldEnvironment glow only picks up pixels above its HDR threshold (2.0: tools/build_outpost_test.gd), so tiers
## below that don't bloom.
const EMISSION_TIERS := [
	[["Biolum"], 2.4],
	[["Bottles", "HoloTable"], 0.9],
	[["Screen", "Display", "Dials", "Keys", "Alerts", "Icons", "Till", "Jukebox", "BackBar", "Darts_Score",
		"Counter_Neon", "CoveStrip", "Booth", "Stage_Edge", "Cross", "MedBay_Sign", "WantedBoard", "FloorMarker",
		"Burners", "Pool_Water", "AccentStrip", "Range_Target", "TradeDeck_Sign", "Scanner", "SightGlass"], 1.2],
	[["CeilingLight", "Door_Light"], 0.8],
	[["WorkLamp"], 3.0],
	[["Beacon", "PerimeterWall_Light", "LightHead", "StringLight", "StringBulbs", "WarningLight", "NavLights",
		"Exhaust", "Embers", "Flames", "Sign_Text", "Sign_Tube", "Facade_Strip", "WhipTip", "Lamp", "Lantern"], 3.0],
]
const EMISSION_DEFAULT := 1.2
const ENERGY_SCALE := 1.0 / 2000.0
## The station's interior omni lights (rooms, corridors): energy scale, range (m: min, max, from 1.8 + 1.6 x energy),
## and how far their colour goes to a warm white (the cyan panels tinted skin and walls)
const INTERIOR_ENERGY := 0.45
const INTERIOR_RANGE := [3.5, 7.5]
const INTERIOR_WHITE := Color(1.0, 0.9, 0.78)
const INTERIOR_NEUTRAL := 0.65
## The ones hung right under a ceiling (above INTERIOR_CEILING m) become a pool and a fill: a spot under the panel
## pointing down (INTERIOR_POOL: its share of the energy, cone angle in degrees, range) -- a soft pool on the floor
## and the people in it -- and the omni brought down INTERIOR_FILL[1] m to mid-room with the rest of the energy
## (INTERIOR_FILL[0]) for the walls. (An omni a hand under the panel burned a white blob into the ceiling.)
const INTERIOR_CEILING := 2.4
const INTERIOR_POOL := [0.75, 62.0, 6.5]
const INTERIOR_FILL := [0.35, 1.2]
## The Reaches buildings' lamps: energy between these (dim, never black), range (m)
const ZONE_INTERIOR := [0.6, 1.1, 5.5]
## The Underdeep tunnel: the work lamps' energy and range, the bioluminescence's energy scale (at least the minimum)
## and range
const CAVE_LAMP := [1.7, 7.0]
const CAVE_BIOLUM := [1.6, 1.0, 6.0]
## The Underdeep dungeon's lights (tools/blender/underdeep_build.py), by name prefix: [energy, range (m)]. All shadowed
## (dual paraboloid: the tunnels run close, unshadowed light would come through the rock); scripts/world/underdeep.gd
## keeps the shadows on only for the nearest ones.
const UD_LIGHTS := {"Light_UD_Lamp_": [1.7, 8.0], "Light_UD_Panel_": [1.3, 8.5], "Light_UD_Glow_": [1.3, 7.5], "Light_UD_Fill_": [1.1, 17.0]}
## Walls stop light: every interior light casts shadows (and its pool), and so does every exterior spot and every
## exterior omni reaching EXTERIOR_SHADOW_RANGE m or more -- without, the rooms' lamps lit the street and the terrain
## through their walls at night and the perimeter / landing-pad floods lit the rooms through their roofs. Interior
## spots reach INTERIOR_SPOT_RANGE m (the cantina's bar and booth spots reached 16 m, into the corridor next door).
const EXTERIOR_SHADOW_RANGE := 4.5
const INTERIOR_SPOT_RANGE := 8.0
## Exterior lights hung right by a building's open front (the market shelter's lamps by the Trade Deck, the street
## poles by the Med Bay and the Main Hall): they cast shadows whatever their range, so they stop at the walls.
const SHADOWED_EXTERIOR := ["Light_Market_", "Light_Pole_"]
const WELD := 1000.0   # position welding precision: 1 mm
const ZONE_ROOT := "AshenReaches"
## [largest dimension below, visible up to (m)]
const SMALL_PROP := [2.5, 120.0]
const MEDIUM_PROP := [8.0, 220.0]
const NO_SHADOW_BELOW := 1.0


var _tier_materials := {}   # [source material, energy] -> capped copy
var _weather := false        # this scene's atlas surfaces get the weathering material


func _post_import(scene: Node) -> Object:
	var stats := {"trimesh": 0, "box": 0, "convex": 0, "skipped": 0, "lights": 0}
	_tier_materials.clear()
	_weather = scene.name != ZONE_ROOT
	for node in _all_children(scene):
		if node is MeshInstance3D:
			_fix_materials(node, stats)
			if String(node.name).begins_with("Terrain_Cave"):
				# the cave's rock shells face inwards: shadow them from both sides so the sun can't reach in
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
			_add_collision(node, scene, stats)
			if scene.name == ZONE_ROOT:
				_set_draw_range(node, stats)
		elif node is DirectionalLight3D:
			# The test scene's DayNightCycle sun replaces the baked Blender suns.
			node.visible = false
		elif node is OmniLight3D or node is SpotLight3D:
			_fix_light(node, scene.name == ZONE_ROOT)
			stats.lights += 1
	print("[outpost_import] %s: %s" % [scene.name, stats])
	return scene


func _all_children(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		out.append(c)
		out.append_array(_all_children(c))
	return out


func _fix_materials(mi: MeshInstance3D, stats: Dictionary) -> void:
	for i in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if m and m.resource_name.begins_with("M_Desert"):
			m.vertex_color_use_as_albedo = true
		# (the POLYGON Sci-Fi Worlds pieces, SFW_*, are weathered wherever they stand: tools/blender/scifi_worlds_dress.py)
		if (_weather or String(mi.name).begins_with("SFW_")) and m and not m.emission_enabled and m.resource_name.begins_with("M_Outpost_Atlas"):
			mi.mesh.surface_set_material(i, Weathering.material_from(m))
			stats["weathered"] = stats.get("weathered", 0) + 1
		elif m and m.emission_enabled:
			var energy := minf(_emission_tier(mi.name), m.emission_energy_multiplier)
			var key := [m, energy]
			if not _tier_materials.has(key):
				var capped := m.duplicate() as StandardMaterial3D
				capped.resource_name = "%s_E%.1f" % [m.resource_name, energy]
				capped.emission_energy_multiplier = energy
				capped.set_meta("source_emission_energy", m.emission_energy_multiplier)
				_tier_materials[key] = capped
			mi.mesh.surface_set_material(i, _tier_materials[key])
			stats["emissive"] = stats.get("emissive", 0) + 1


func _emission_tier(mesh_name: String) -> float:
	for tier in EMISSION_TIERS:
		for pat in tier[0]:
			if mesh_name.contains(pat):
				return tier[1]
	return EMISSION_DEFAULT


func _set_draw_range(mi: MeshInstance3D, stats: Dictionary) -> void:
	if mi.name.begins_with("Terrain") or not mi.visible:
		return
	var aabb := mi.get_aabb()
	var size := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	if size < NO_SHADOW_BELOW:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for r in [SMALL_PROP, MEDIUM_PROP]:
		if size < r[0]:
			mi.visibility_range_end = r[1]
			mi.visibility_range_end_margin = 10.0
			stats["ranged"] = stats.get("ranged", 0) + 1
			return


func _fix_light(l: Light3D, zone: bool) -> void:
	var e := clampf(l.light_energy * ENERGY_SCALE, 0.25, 6.0)
	var n := String(l.name)
	for prefix: String in UD_LIGHTS:
		if n.begins_with(prefix) and l is OmniLight3D:
			var ol := l as OmniLight3D
			ol.light_energy = float(UD_LIGHTS[prefix][0])
			ol.omni_range = float(UD_LIGHTS[prefix][1])
			ol.omni_attenuation = 1.2
			ol.shadow_enabled = true
			ol.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
			ol.set_meta("on_energy", ol.light_energy)
			ol.add_to_group(&"underdeep_light", true)
			return
	var interior := n.contains("Interior") or n.begins_with("Light_Corridor_")
	var omni_range := clampf(2.5 + 2.2 * e, 4.0, 14.0)
	l.shadow_enabled = interior
	if n.begins_with("Light_CaveInterior_WorkLamp"):
		e = CAVE_LAMP[0]
		omni_range = CAVE_LAMP[1]
	elif n.begins_with("Light_CaveInterior_Biolum"):
		e = maxf(e * CAVE_BIOLUM[0], CAVE_BIOLUM[1])
		omni_range = CAVE_BIOLUM[2]
	elif interior and zone:
		e = clampf(e * 2.0, ZONE_INTERIOR[0], ZONE_INTERIOR[1])
		omni_range = ZONE_INTERIOR[2]
	elif interior and l is OmniLight3D:
		e *= INTERIOR_ENERGY
		omni_range = clampf(1.8 + 1.6 * e, INTERIOR_RANGE[0], INTERIOR_RANGE[1])
		l.light_color = l.light_color.lerp(INTERIOR_WHITE, INTERIOR_NEUTRAL)
		if l.position.y > INTERIOR_CEILING and l.get_parent() != null:
			var pool := SpotLight3D.new()
			pool.name = n + "_Pool"
			pool.light_color = l.light_color
			pool.light_energy = e * float(INTERIOR_POOL[0])
			pool.set_meta("on_energy", pool.light_energy)
			pool.spot_angle = float(INTERIOR_POOL[1])
			pool.spot_angle_attenuation = 0.6
			pool.spot_range = float(INTERIOR_POOL[2])
			pool.spot_attenuation = 1.0
			pool.shadow_enabled = l.shadow_enabled
			l.get_parent().add_child(pool)
			pool.owner = l.owner
			pool.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), l.position)    # (-Z, the cone, down)
			pool.add_to_group(&"outpost_lamp", true)
			pool.add_to_group(&"outpost_lamp_interior", true)
			e *= float(INTERIOR_FILL[0])
			l.position.y -= float(INTERIOR_FILL[1])
	l.light_energy = e
	l.set_meta("on_energy", e)
	if l is OmniLight3D:
		l.omni_range = omni_range
		l.omni_attenuation = 1.0
	else:
		l.spot_range = INTERIOR_SPOT_RANGE if interior else 16.0
		l.spot_attenuation = 1.0
	if not interior and (l is SpotLight3D or omni_range >= EXTERIOR_SHADOW_RANGE or SHADOWED_EXTERIOR.any(func(p: String) -> bool: return n.begins_with(p))):
		l.shadow_enabled = true
	l.add_to_group(&"outpost_lamp", true)
	l.add_to_group(&"outpost_lamp_interior" if interior else &"outpost_lamp_exterior", true)


func _add_collision(mi: MeshInstance3D, owner_root: Node, stats: Dictionary) -> void:
	if mi.name.contains("InvisibleCol"):
		mi.visible = false          # collision only (zone boundary walls)
		stats["invisible"] = stats.get("invisible", 0) + 1
	for pat in NO_COLLISION:
		if mi.name.contains(pat):
			stats.skipped += 1
			return
	var body := StaticBody3D.new()
	body.name = "StaticBody3D"
	mi.add_child(body, true)
	body.owner = owner_root
	if mi.name.begins_with("Terrain"):
		var cs := CollisionShape3D.new()
		cs.name = "Trimesh"
		cs.shape = mi.mesh.create_trimesh_shape()
		body.add_child(cs, true)
		cs.owner = owner_root
		stats.trimesh += 1
		return
	var k := 0
	for pts in _closed_parts(mi.mesh):
		var cs := CollisionShape3D.new()
		var box := _as_box(pts)
		if box.is_empty():
			if _is_flat(pts):
				continue
			var hull := ConvexPolygonShape3D.new()
			hull.points = pts
			cs.shape = hull
			stats.convex += 1
		else:
			var b := BoxShape3D.new()
			b.size = box.size
			cs.shape = b
			cs.transform = box.xform
			stats.box += 1
		k += 1
		cs.name = "Part%02d" % k
		body.add_child(cs, true)
		cs.owner = owner_root
	if k == 0:
		body.free()
		stats.skipped += 1


## Splits a mesh into closed parts. Positions are welded, then triangles are joined
## only across manifold edges (edges used by exactly two triangles), so separate boxes
## that merely touch (wall jamb + lintel) stay separate convex pieces.
func _closed_parts(mesh: Mesh) -> Array:
	var key_to_id := {}
	var positions := PackedVector3Array()
	var tris := PackedInt32Array()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		var vid := PackedInt32Array()
		vid.resize(verts.size())
		for i in verts.size():
			var key := Vector3i((verts[i] * WELD).round())
			if not key_to_id.has(key):
				key_to_id[key] = positions.size()
				positions.append(verts[i])
			vid[i] = key_to_id[key]
		var n: int = idx.size() if idx != null and idx.size() > 0 else verts.size()
		for t in range(0, n, 3):
			for c in 3:
				tris.append(vid[idx[t + c]] if idx != null and idx.size() > 0 else vid[t + c])
	var tri_count := tris.size() / 3
	var parent := PackedInt32Array()
	parent.resize(tri_count)
	for i in tri_count:
		parent[i] = i
	var edges := {}
	for t in tri_count:
		for c in 3:
			var a := tris[t * 3 + c]
			var b := tris[t * 3 + (c + 1) % 3]
			var ek := Vector2i(mini(a, b), maxi(a, b))
			if edges.has(ek):
				edges[ek].append(t)
			else:
				edges[ek] = [t]
	for ek in edges:
		var ts: Array = edges[ek]
		if ts.size() == 2:
			_union(parent, ts[0], ts[1])
	var groups := {}
	for t in tri_count:
		var r := _find(parent, t)
		if not groups.has(r):
			groups[r] = {}
		for c in 3:
			groups[r][tris[t * 3 + c]] = true
	var out := []
	for r in groups:
		var pts := PackedVector3Array()
		for vi in groups[r]:
			pts.append(positions[vi])
		if pts.size() >= 4:
			out.append(pts)
	return out


func _find(p: PackedInt32Array, i: int) -> int:
	while p[i] != i:
		p[i] = p[p[i]]
		i = p[i]
	return i


func _union(p: PackedInt32Array, a: int, b: int) -> void:
	var ra := _find(p, a)
	var rb := _find(p, b)
	if ra != rb:
		p[ra] = rb


## Returns {size, xform} when the 8 points form a (possibly rotated) box.
func _as_box(pts: PackedVector3Array) -> Dictionary:
	if pts.size() != 8:
		return {}
	var p0 := pts[0]
	var vecs := []
	for i in range(1, 8):
		vecs.append(pts[i] - p0)
	for i in vecs.size():
		for j in range(i + 1, vecs.size()):
			for k in range(j + 1, vecs.size()):
				var e1: Vector3 = vecs[i]
				var e2: Vector3 = vecs[j]
				var e3: Vector3 = vecs[k]
				if absf(e1.normalized().dot(e2.normalized())) > 1e-3: continue
				if absf(e1.normalized().dot(e3.normalized())) > 1e-3: continue
				if absf(e2.normalized().dot(e3.normalized())) > 1e-3: continue
				var corners := [e1 + e2, e1 + e3, e2 + e3, e1 + e2 + e3]
				var ok := true
				for cv in corners:
					var found := false
					for v in vecs:
						if (v - cv).length() < 2.0 / WELD:
							found = true
							break
					if not found:
						ok = false
						break
				if not ok: continue
				if e1.cross(e2).dot(e3) < 0.0:
					var tmp := e1
					e1 = e2
					e2 = tmp
				var basis := Basis(e1.normalized(), e2.normalized(), e3.normalized())
				return {"size": Vector3(e1.length(), e2.length(), e3.length()),
						"xform": Transform3D(basis, p0 + (e1 + e2 + e3) * 0.5)}
	return {}


func _is_flat(pts: PackedVector3Array) -> bool:
	var aabb := AABB(pts[0], Vector3.ZERO)
	for p in pts:
		aabb = aabb.expand(p)
	var s := aabb.size
	return minf(s.x, minf(s.y, s.z)) < 0.004 and pts.size() <= 4
