class_name Minimap
extends CanvasLayer
## Minimap, top right (ported from the 2D minimap.gd, 1.5x for 1080p): north-up square view of the zone map image
## centred on the player, with the player arrow (camera heading), enemy and NPC blips in range, point-of-interest
## diamonds and quest objective markers -- the last two clamp to the edge as direction pointers when out of range,
## as 2D's static markers did. The zone / location name sits on a plate underneath, in a chunky
## beveled bezel (the windows' buttons are on the micro-menu, bottom right: MicroMenu).
## Inside a dungeon (MapMarkers.dungeon) it shows the dungeon's own map instead, closer in (DUNGEON_RANGE): its floor,
## the route through it, the bosses (grey once dead), the sealed doors (red; green open), the mobs.

const SIZE := 240.0                ## panel is SIZE x SIZE pixels (2D: 160)
const MARGIN := 24.0
const BEZEL := 12.0
## World-space half-width shown, metres (2D: 800 px = 67 m). One value to zoom in or out.
const MINIMAP_RANGE := 80.0
const DUNGEON_RANGE := 45.0
const BLIP_SIZE := 6.0
const MARKER_HALF := 7.0
const EDGE_PAD := 10.0
const STATION_RECT := Rect2(-31.0, -20.6, 61.6, 42.2)   # perimeter walls (Godot X / Z)
const LOCATION_RADIUS := 26.0
const REDRAW_INTERVAL := 1.0 / 30.0     ## the map redraws at 30 Hz ...
const MARKER_INTERVAL := 0.5            ## ... and re-reads POIs / objectives / location twice a second

var _tex: Texture2D
var _view: Control
var _location: Label
var _pois: Array[Dictionary] = []
var _objectives: Array[Dictionary] = []
var _redraw_t := 0.0
var _marker_t := 0.0


func _ready() -> void:
	layer = 4
	_tex = MapMarkers.map_texture()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = load("res://assets/ui/ui_theme.tres")
	add_child(root)

	# chunky beveled bezel around the map view
	var frame := Control.new()
	frame.name = "Panel"
	frame.anchor_left = 1.0
	frame.anchor_right = 1.0
	frame.offset_left = -SIZE - MARGIN - BEZEL * 2.0
	frame.offset_right = -MARGIN
	frame.offset_top = MARGIN
	frame.offset_bottom = MARGIN + SIZE + BEZEL * 2.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	var hf := UIKit.decorate(frame, UIKit.CYAN)
	hf.chamfer = 16.0
	hf.scanlines = false
	_view = Control.new()
	_view.name = "MapView"
	_view.position = Vector2(BEZEL, BEZEL)
	_view.size = Vector2(SIZE, SIZE)
	_view.clip_contents = true
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	frame.add_child(_view)
	var rim := Control.new()          # inner bevel: dark top-left, light bottom-right (the glass sits recessed)
	rim.position = Vector2(BEZEL, BEZEL)
	rim.size = Vector2(SIZE, SIZE)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rim.draw.connect(func() -> void:
		var w := SIZE
		rim.draw_polyline(PackedVector2Array([Vector2(0, w), Vector2(0, 0), Vector2(w, 0)]), Color(0, 0, 0, 0.85), 3.0)
		rim.draw_polyline(PackedVector2Array([Vector2(w, 0), Vector2(w, w), Vector2(0, w)]), UIKit.METAL_LIGHT * Color(1, 1, 1, 0.7), 2.0)
		rim.draw_rect(Rect2(-3, -3, w + 6, w + 6), UIKit.METAL_DARK, false, 2.0))
	frame.add_child(rim)

	# zone name plate under the bezel
	var plate := Control.new()
	plate.name = "NamePlate"
	plate.anchor_left = 1.0
	plate.anchor_right = 1.0
	plate.offset_left = -SIZE - MARGIN - BEZEL * 2.0 + 18.0
	plate.offset_right = -MARGIN - 18.0
	plate.offset_top = MARGIN + SIZE + BEZEL * 2.0 - 4.0
	plate.offset_bottom = MARGIN + SIZE + BEZEL * 2.0 + 30.0
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(plate)
	var pf := UIKit.decorate(plate, UIKit.AMBER, false)
	pf.chamfer = 7.0
	pf.accent_strip = false
	pf.fill = UIKit.GUNMETAL_DARK
	_location = UIKit.label("", 19, UIKit.AMBER, "head", HORIZONTAL_ALIGNMENT_CENTER)
	_location.name = "Location"
	_location.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_location.clip_text = true
	plate.add_child(_location)



## The location plate's text, its font shrunk (LOCATION_FONT down to LOCATION_MIN) until all of it fits the plate --
## "Outpost-42  ·  The Arrival Docks" was clipped at both ends.
const LOCATION_FONT := 19
const LOCATION_MIN := 11


func set_location(text: String) -> void:
	if _location.text == text and _location.has_meta(&"fit_w") and is_equal_approx(float(_location.get_meta(&"fit_w")), _location.size.x):
		return
	_location.text = text
	var font := _location.get_theme_font(&"font")
	var room := _location.size.x - 14.0
	var fs := LOCATION_FONT
	if font and room > 0.0:
		while fs > LOCATION_MIN and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			fs -= 1
	_location.add_theme_font_size_override(&"font_size", fs)
	_location.set_meta(&"fit_w", _location.size.x)


## The font size the location plate settled on (verify_outpost42).
func location_font_size() -> int:
	return _location.get_theme_font_size(&"font_size")


func location_fits() -> bool:
	var font := _location.get_theme_font(&"font")
	return font.get_string_size(_location.text, HORIZONTAL_ALIGNMENT_LEFT, -1, location_font_size()).x <= _location.size.x - 4.0


func _process(delta: float) -> void:
	_marker_t -= delta
	if _marker_t <= 0.0:
		_marker_t = MARKER_INTERVAL
		_pois = MapMarkers.pois(get_tree())
		_objectives = MapMarkers.objectives(get_tree())
		var p := MapMarkers.player(get_tree())
		if p:
			var city := Outpost42City.current(get_tree())
			if city and city.inside:
				set_location("%s  ·  %s" % [Outpost42City.DISPLAY_NAME, city.district_at(p.global_position)])
			else:
				set_location(Underdeep.DISPLAY_NAME if MapMarkers.dungeon(get_tree()) else location_name(p.global_position))
	_redraw_t -= delta
	if _redraw_t <= 0.0:
		_redraw_t = REDRAW_INTERVAL
		_view.queue_redraw()


## Name of where `pos` is: the station, a point of interest within LOCATION_RADIUS, or the zone.
func location_name(pos: Vector3) -> String:
	if STATION_RECT.has_point(MapMarkers.flat(pos)):
		return "Ashfall Station"
	for poi in MapMarkers.pois(get_tree()):
		if MapMarkers.flat(poi["pos"]).distance_to(MapMarkers.flat(pos)) < LOCATION_RADIUS:
			return String(poi["name"])
	return MapMarkers.ZONE_NAME


## Pixel offset from the view centre for a world-space offset from the player.
func _to_view(offset: Vector2) -> Vector2:
	return offset * (SIZE * 0.5 / (DUNGEON_RANGE if _in_dungeon else MINIMAP_RANGE))


var _in_dungeon := false


func _draw_view() -> void:
	var player := MapMarkers.player(get_tree())
	var centre := Vector2(SIZE, SIZE) * 0.5
	_view.draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.1, 0.09, 0.08))
	if player == null:
		return
	var pp := MapMarkers.flat(player.global_position)
	var u := MapMarkers.dungeon(get_tree())
	_in_dungeon = u != null
	if u:
		_view.draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE, SIZE)), Color(0.055, 0.05, 0.047))     # (the map image's rock)
		_draw_dungeon(u, player, centre, pp)
		return
	var city := MapMarkers.city(get_tree())
	if city:
		_draw_city(city, centre, pp)
		return

	# map image: the part of the texture under the view, clipped to the texture
	if _tex:
		var tex_size := _tex.get_size()
		var world_view := Rect2(pp - Vector2.ONE * MINIMAP_RANGE, Vector2.ONE * MINIMAP_RANGE * 2.0)
		var shown := world_view.intersection(MapMarkers.WORLD_RECT)
		if shown.has_area():
			var src := Rect2((shown.position - MapMarkers.WORLD_RECT.position) / MapMarkers.WORLD_RECT.size * tex_size,
					shown.size / MapMarkers.WORLD_RECT.size * tex_size)
			var dst := Rect2(centre + _to_view(shown.position - pp), _to_view(shown.size))
			_view.draw_texture_rect_region(_tex, dst, src, Color(0.85, 0.85, 0.85))

	var clamp_r := SIZE * 0.5 - EDGE_PAD
	# points of interest (clamped to the edge)
	for poi in _pois:
		var m := _clamped(_to_view(MapMarkers.flat(poi["pos"]) - pp), clamp_r)
		_view.draw_colored_polygon(MapMarkers.diamond(centre + m, MARKER_HALF * 0.8), MapMarkers.COL_POI)
	# station (cyan, as the 2D exit marker)
	_view.draw_colored_polygon(MapMarkers.diamond(centre + _clamped(_to_view(-pp), clamp_r), MARKER_HALF * 0.8),
			MapMarkers.COL_STATION)
	# blips in range
	for e in get_tree().get_nodes_in_group(&"enemies") + get_tree().get_nodes_in_group(&"enemies_asleep"):
		if e is Node3D and not e.is_queued_for_deletion():
			_blip(centre, _to_view(MapMarkers.flat(e.global_position) - pp), MapMarkers.COL_ENEMY)
	for n in get_tree().get_nodes_in_group(&"interactable"):
		if n is ResourceNode:                     # (resource nodes: below, only when you can see them)
			continue
		if n is Node3D:
			_blip(centre, _to_view(MapMarkers.flat(n.global_position) - pp), MapMarkers.COL_ALLY)
	# resource nodes: to a character with their profession (gathering skill), or marked by a Survey Scanner
	for n in get_tree().get_nodes_in_group(&"resource_nodes"):
		var rn := n as ResourceNode
		if rn and (rn.highlighted() or rn.scanned()):
			_blip(centre, _to_view(MapMarkers.flat(rn.global_position) - pp),
				Color(0.45, 1.0, 0.5) if rn.profession() == "botany" else Color(0.45, 0.8, 1.0))
	# quest areas: the objective's circle, where it reaches the view
	var drawn := {}
	for o in _objectives:
		if float(o.get("radius", 0.0)) <= 0.0 or drawn.has(o["area_centre"]):
			continue
		drawn[o["area_centre"]] = true
		var col: Color = MapMarkers.COL_OBJECTIVE_MAIN if o["main"] else MapMarkers.COL_OBJECTIVE_SIDE
		var c := centre + _to_view(MapMarkers.flat(o["area_centre"]) - pp)
		var rad := _to_view(Vector2(float(o["radius"]), 0.0)).x
		if c.distance_to(centre) - rad < SIZE * 0.75:
			_view.draw_circle(c, rad, Color(col, 0.14))
			_view.draw_arc(c, rad, 0.0, TAU, 40, Color(col, 0.7), 1.5)
	# quest objectives on top (clamped), gold = main story, green = side
	for o in _objectives:
		var m := _clamped(_to_view(MapMarkers.flat(o["pos"]) - pp), clamp_r)
		var col: Color = MapMarkers.COL_OBJECTIVE_MAIN if o["main"] else MapMarkers.COL_OBJECTIVE_SIDE
		_view.draw_colored_polygon(MapMarkers.diamond(centre + m, MARKER_HALF + 2.0), Color(0, 0, 0, 0.8))
		_view.draw_colored_polygon(MapMarkers.diamond(centre + m, MARKER_HALF), col)
	# player arrow
	var heading := MapMarkers.heading(get_viewport())
	_view.draw_colored_polygon(MapMarkers.arrow(centre, heading, 10.0), Color(0, 0, 0, 0.8))
	_view.draw_colored_polygon(MapMarkers.arrow(centre, heading, 8.0), MapMarkers.COL_PLAYER)
	# north tick
	_view.draw_string(UIKit.font("head_bold"), Vector2(SIZE * 0.5 - 5.0, 18.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			UIKit.AMBER)


## The dungeon around the player: its map image, the route, seals, bosses, mobs, the arrow.
func _draw_dungeon(u: Underdeep, player: Node3D, centre: Vector2, pp: Vector2) -> void:
	var tex := MapMarkers.dungeon_texture()
	if tex:
		var origin := MapMarkers.flat(u.global_position)
		var world := Rect2(origin + Underdeep.MAP_RECT.position, Underdeep.MAP_RECT.size)
		var view := Rect2(pp - Vector2.ONE * DUNGEON_RANGE, Vector2.ONE * DUNGEON_RANGE * 2.0)
		var shown := view.intersection(world)
		if shown.has_area():
			var ts := tex.get_size()
			var src := Rect2((shown.position - world.position) / world.size * ts, shown.size / world.size * ts)
			_view.draw_texture_rect_region(tex, Rect2(centre + _to_view(shown.position - pp), _to_view(shown.size)), src)
	for line in MapMarkers.dungeon_route(u):
		var pts := PackedVector2Array()
		for q in line:
			pts.append(centre + _to_view(MapMarkers.flat(q) - pp))
		if pts.size() > 1:
			_view.draw_polyline(pts, Color(MapMarkers.COL_ROUTE, 0.45), 2.0)
	var clamp_r := SIZE * 0.5 - EDGE_PAD
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if e is Node3D and u.is_ancestor_of(e) and not e.is_queued_for_deletion():
			_blip(centre, _to_view(MapMarkers.flat(e.global_position) - pp), MapMarkers.COL_ENEMY)
	for mk in MapMarkers.dungeon_marks(u):
		var m := _to_view(MapMarkers.flat(mk.pos) - pp)
		match String(mk.kind):
			"seal":
				if absf(m.x) < SIZE * 0.5 and absf(m.y) < SIZE * 0.5:
					var across := Vector2(cos(-float(mk.yaw)), sin(-float(mk.yaw))) * _to_view(Vector2(float(mk.width) * 0.5, 0.0)).x
					_view.draw_line(centre + m - across, centre + m + across, MapMarkers.COL_SEALED if mk.closed else MapMarkers.COL_OPEN, 4.0)
			"boss":
				var col: Color = MapMarkers.COL_DONE if mk.done else MapMarkers.COL_BOSS
				var at := centre + (_clamped(m, clamp_r) if mk.next else m)
				if mk.next or (absf(m.x) < SIZE * 0.5 and absf(m.y) < SIZE * 0.5):
					_view.draw_colored_polygon(MapMarkers.diamond(at, MARKER_HALF + 2.0), Color(0, 0, 0, 0.8))
					_view.draw_colored_polygon(MapMarkers.diamond(at, MARKER_HALF), col)
			_:
				_view.draw_colored_polygon(MapMarkers.diamond(centre + _clamped(m, clamp_r), MARKER_HALF * 0.8), MapMarkers.COL_STATION)
	var heading := MapMarkers.heading(get_viewport())
	_view.draw_colored_polygon(MapMarkers.arrow(centre, heading, 10.0), Color(0, 0, 0, 0.8))
	_view.draw_colored_polygon(MapMarkers.arrow(centre, heading, 8.0), MapMarkers.COL_PLAYER)
	_view.draw_string(UIKit.font("head_bold"), Vector2(SIZE * 0.5 - 5.0, 18.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIKit.AMBER)


## Outpost-42: the city's map around the player, the venues (labelled), the shops (labelled close in), the tram stops
## and directories, the people to talk to, quest markers, the arrow.
func _draw_city(c: Outpost42City, centre: Vector2, pp: Vector2) -> void:
	var tex := MapMarkers.city_texture()
	if tex:
		var world := MapMarkers.city_world_rect(c)
		var view := Rect2(pp - Vector2.ONE * MINIMAP_RANGE, Vector2.ONE * MINIMAP_RANGE * 2.0)
		var shown := view.intersection(world)
		if shown.has_area():
			var ts := tex.get_size()
			var src := Rect2((shown.position - world.position) / world.size * ts, shown.size / world.size * ts)
			_view.draw_texture_rect_region(tex, Rect2(centre + _to_view(shown.position - pp), _to_view(shown.size)), src)
	for n in get_tree().get_nodes_in_group(&"interactable"):
		if n is Npc3D:
			_blip(centre, _to_view(MapMarkers.flat((n as Node3D).global_position) - pp), MapMarkers.COL_ALLY)
	var font := UIKit.font("bold")
	var clamp_r := SIZE * 0.5 - EDGE_PAD
	for mk in MapMarkers.city_marks(c):
		var m := _to_view(MapMarkers.flat(mk.pos) - pp)
		var inside := absf(m.x) < SIZE * 0.5 - 4.0 and absf(m.y) < SIZE * 0.5 - 4.0
		var kind := String(mk.kind)
		if kind == "job":                         # (an odd-job's spot: on the rim when it's further, like an objective)
			m = _clamped(m, clamp_r)
		elif not inside:
			continue
		MapMarkers.draw_city_icon(_view, kind, centre + m, 6.0 if kind == "venue" else 4.5)
		var label := String(mk.short)
		if label != "" and (kind == "venue" or (kind == "shop" and m.length() < SIZE * 0.3) or kind == "tram"):
			var fs := 13 if kind == "venue" else 11
			var col: Color = MapMarkers.COL_VENUE.lightened(0.3) if kind == "venue" else (MapMarkers.COL_SHOP if kind == "shop" else MapMarkers.COL_TRAM)
			var at := centre + m + Vector2(-60.0, -9.0)
			_view.draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, 120.0, fs, 4, Color(0, 0, 0, 0.9))
			_view.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, 120.0, fs, col)
	for o in _objectives:
		var m := _clamped(_to_view(MapMarkers.flat(o["pos"]) - pp), clamp_r)
		var col: Color = MapMarkers.COL_OBJECTIVE_MAIN if o["main"] else MapMarkers.COL_OBJECTIVE_SIDE
		_view.draw_colored_polygon(MapMarkers.diamond(centre + m, MARKER_HALF + 2.0), Color(0, 0, 0, 0.8))
		_view.draw_colored_polygon(MapMarkers.diamond(centre + m, MARKER_HALF), col)
	var heading := MapMarkers.heading(get_viewport())
	_view.draw_colored_polygon(MapMarkers.arrow(centre, heading, 10.0), Color(0, 0, 0, 0.8))
	_view.draw_colored_polygon(MapMarkers.arrow(centre, heading, 8.0), MapMarkers.COL_PLAYER)
	_view.draw_string(UIKit.font("head_bold"), Vector2(SIZE * 0.5 - 5.0, 18.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIKit.AMBER)


func _clamped(m: Vector2, r: float) -> Vector2:
	# square panel: clamp to the inner square, not a circle
	var k := maxf(absf(m.x), absf(m.y))
	return m * (r / k) if k > r else m


func _blip(centre: Vector2, m: Vector2, col: Color) -> void:
	if absf(m.x) > SIZE * 0.5 or absf(m.y) > SIZE * 0.5:
		return
	_view.draw_rect(Rect2(centre + m - Vector2.ONE * BLIP_SIZE * 0.5, Vector2.ONE * BLIP_SIZE), col)
