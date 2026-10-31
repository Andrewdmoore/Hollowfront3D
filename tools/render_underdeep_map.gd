extends SceneTree
## Draws The Underdeep's map image (the minimap and the map window inside the dungeon: MapMarkers.dungeon_map) from its
## navigation mesh (scenes/dungeons/underdeep_nav.res: every floor you can walk on), north up: floor shaded by depth
## (the deeper, the darker and bluer), a bright rim along the walls, the rock dark. Saves Underdeep.MAP_TEXTURE and
## prints the rect it covers (Underdeep-local X / Z metres), which goes in Underdeep.MAP_RECT (verify_underdeep checks
## the two agree). Headless is fine (no renderer needed); then import:
##   godot --headless --path . -s res://tools/render_underdeep_map.gd
##   godot --headless --path . --import

## Pixels per metre, and the margin of rock round the floor (m).
const PPM := 4.0
const PAD := 8.0
const ROCK := Color(0.055, 0.05, 0.047)
const RIM := Color(0.78, 0.66, 0.46)
const HIGH := Color(0.47, 0.42, 0.33)
const LOW := Color(0.2, 0.25, 0.3)


func _initialize() -> void:
	var nm := load(Underdeep.NAV) as NavigationMesh
	var verts := nm.get_vertices()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var ylo := INF
	var yhi := -INF
	for v in verts:
		lo = lo.min(Vector2(v.x, v.z))
		hi = hi.max(Vector2(v.x, v.z))
		ylo = minf(ylo, v.y)
		yhi = maxf(yhi, v.y)
	var rect := Rect2(lo - Vector2.ONE * PAD, hi - lo + Vector2.ONE * PAD * 2.0)
	rect = Rect2(rect.position.floor(), rect.size.ceil())
	var w := int(rect.size.x * PPM)
	var h := int(rect.size.y * PPM)
	var depth := PackedFloat32Array()
	depth.resize(w * h)
	depth.fill(-INF)
	var polys := []
	for i in nm.get_polygon_count():
		var idx := nm.get_polygon(i)
		var pts := PackedVector2Array()
		var y := 0.0
		for k in idx:
			pts.append((Vector2(verts[k].x, verts[k].z) - rect.position) * PPM)
			y += verts[k].y
		polys.append([pts, y / idx.size()])
	polys.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])      # the upper floors drawn over the lower
	for p in polys:
		var pts: PackedVector2Array = p[0]
		var bl := pts[0]
		var bh := pts[0]
		for q in pts:
			bl = bl.min(q)
			bh = bh.max(q)
		for y in range(maxi(int(bl.y) - 1, 0), mini(int(bh.y) + 2, h)):
			for x in range(maxi(int(bl.x) - 1, 0), mini(int(bh.x) + 2, w)):
				if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), pts):
					depth[y * w + x] = p[1]
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.08
	for y in h:
		for x in w:
			var d := depth[y * w + x]
			var c := ROCK
			if d > -INF:
				var t := clampf((d - ylo) / maxf(yhi - ylo, 0.01), 0.0, 1.0)
				c = LOW.lerp(HIGH, t)
				var edge := false
				for o in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
					var xx: int = x + o.x
					var yy: int = y + o.y
					if xx < 0 or yy < 0 or xx >= w or yy >= h or depth[yy * w + xx] == -INF:
						edge = true
						break
				if edge:
					c = RIM.lerp(c, 0.25)
			c = c.lightened(noise.get_noise_2d(x, y) * 0.06) if noise.get_noise_2d(x, y) > 0.0 else c.darkened(-noise.get_noise_2d(x, y) * 0.08)
			img.set_pixel(x, y, c)
	img.save_png(ProjectSettings.globalize_path(Underdeep.MAP_TEXTURE))
	print("render_underdeep_map: %d x %d px -> %s" % [w, h, Underdeep.MAP_TEXTURE])
	print("MAP_RECT := Rect2(%.1f, %.1f, %.1f, %.1f)" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y])
	quit()
