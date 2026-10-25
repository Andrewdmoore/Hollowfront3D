class_name ZoneMap
extends CanvasLayer
## The zone map, toggled with M ("toggle_map"; the micro-menu's Map button; Esc closes), in the shared window frame
## (UIWindow): the whole Ashen Reaches map image with the station and
## every location the player has discovered named (DiscoveryTrigger3D; the rest stay unmarked until found), drone camps with their level, the player arrow and tracked quest objectives
## (gold = main story, green = side; a quest ready to turn in points at its giver), plus a legend.

## The map image's largest height on screen (its width follows MapMarkers.WORLD_RECT's aspect).
const MAX_SIZE := 820.0
const COL_TEXT := UIKit.TEXT
const COL_TITLE := UIKit.AMBER

var panel: Control
var _view: Control
var _tex: Texture2D


func _ready() -> void:
	layer = 6
	_tex = MapMarkers.map_texture()
	panel = Control.new()
	panel.name = "Panel"
	panel.theme = load("res://assets/ui/ui_theme.tres")
	panel.size = Vector2(MAX_SIZE * _aspect() + 2.0 * UIWindow.PAD + 60.0, MAX_SIZE + UIWindow.HEADER + 110.0)
	panel.position = ((Vector2(1920, 1080) - panel.size) * 0.5).floor()
	panel.visible = false
	add_child(panel)
	var content := UIWindow.frame(panel, "map", MapMarkers.ZONE_NAME.to_upper() + "  ·  MAP", "M", UIKit.CYAN, close)
	_view = Control.new()
	_view.name = "MapView"
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	content.add_child(_view)


func is_open() -> bool:
	return panel.visible


func toggle() -> void:
	if panel.visible:
		close()
	else:
		panel.visible = true


func close() -> void:
	panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_map") and not Interaction.instance().dialogue_active:
		toggle()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if panel.visible:
		_view.queue_redraw()


## Screen rect the map image occupies.
func map_rect() -> Rect2:
	var vs := _view.size
	var h := minf(MAX_SIZE, minf(vs.y - 60.0, (vs.x - 40.0) / _aspect()))
	return Rect2(Vector2((vs.x - h * _aspect()) * 0.5, 16.0), Vector2(h * _aspect(), h))


## Width / height of the world the map covers.
static func _aspect() -> float:
	return MapMarkers.WORLD_RECT.size.x / MapMarkers.WORLD_RECT.size.y


func world_to_screen(p: Vector3) -> Vector2:
	var r := map_rect()
	return r.position + MapMarkers.world_to_uv(p) * r.size


func _draw_view() -> void:
	var r := map_rect()
	var font := UIKit.font("bold")
	_draw_bezel(r.grow(14.0))
	if _tex:
		_view.draw_texture_rect(_tex, r, false, Color(0.85, 0.85, 0.85))
	else:
		_view.draw_rect(r, Color(0.3, 0.27, 0.22))
	_text(font, r.position + Vector2(r.size.x * 0.5 - 6.0, 22.0), "N", 18, COL_TEXT)

	# drone camps
	for c in MapMarkers.camps(get_tree()):
		var sp := world_to_screen(c["pos"])
		_view.draw_circle(sp, 7.0, Color(0, 0, 0, 0.7))
		_view.draw_circle(sp, 5.0, MapMarkers.COL_ENEMY)
		_text(font, sp + Vector2(9.0, 5.0), "Lv %d" % c["level"], 13, Color(1.0, 0.55, 0.5))
	# station and points of interest
	var st := world_to_screen(Vector3.ZERO)
	_view.draw_colored_polygon(MapMarkers.diamond(st, 9.0), MapMarkers.COL_STATION)
	_text(font, st + Vector2(-80.0, -14.0), "Ashfall Station", 18, MapMarkers.COL_STATION, 160.0, HORIZONTAL_ALIGNMENT_CENTER)
	for poi in revealed():
		var sp := world_to_screen(poi["pos"])
		_view.draw_colored_polygon(MapMarkers.diamond(sp, 8.0), Color(0, 0, 0, 0.8))
		_view.draw_colored_polygon(MapMarkers.diamond(sp, 6.0), MapMarkers.COL_POI)
		_text(font, sp + Vector2(-90.0, -12.0), String(poi["name"]), 18, COL_TEXT, 180.0, HORIZONTAL_ALIGNMENT_CENTER)
	# quest areas (the circles round where an objective's kills / pickups are) under the markers
	var drawn := {}
	for o in MapMarkers.objectives(get_tree()):
		if float(o["radius"]) <= 0.0 or drawn.has(o["area_centre"]):
			continue
		drawn[o["area_centre"]] = true
		var col: Color = MapMarkers.COL_OBJECTIVE_MAIN if o["main"] else MapMarkers.COL_OBJECTIVE_SIDE
		var c := world_to_screen(o["area_centre"])
		var rad := float(o["radius"]) / MapMarkers.WORLD_RECT.size.x * r.size.x
		_view.draw_circle(c, rad, Color(col, 0.16))
		_view.draw_arc(c, rad, 0.0, TAU, 48, Color(col, 0.75), 2.5)
	# quest objectives
	var stacked := {}
	for o in MapMarkers.objectives(get_tree()):
		var sp := world_to_screen(o["pos"])
		var key := Vector2i(sp / 20.0)
		var row: int = stacked.get(key, 0)
		stacked[key] = row + 1
		var col: Color = MapMarkers.COL_OBJECTIVE_MAIN if o["main"] else MapMarkers.COL_OBJECTIVE_SIDE
		_view.draw_colored_polygon(MapMarkers.diamond(sp, 12.0), Color(0, 0, 0, 0.85))
		_view.draw_colored_polygon(MapMarkers.diamond(sp, 9.0), col)
		var label := ("Turn in: " if o["turn_in"] else "") + String(o["title"])
		_text(font, sp + Vector2(-110.0, 30.0 + row * 20.0), label, 17, col, 220.0, HORIZONTAL_ALIGNMENT_CENTER)
	# player
	var player := MapMarkers.player(get_tree())
	if player:
		var pp := world_to_screen(player.global_position)
		var h := MapMarkers.heading(get_viewport())
		_view.draw_colored_polygon(MapMarkers.arrow(pp, h, 13.0), Color(0, 0, 0, 0.85))
		_view.draw_colored_polygon(MapMarkers.arrow(pp, h, 10.0), MapMarkers.COL_PLAYER)

	# legend
	var lx := r.position.x
	var ly := r.end.y + 30.0
	for item in [[MapMarkers.COL_PLAYER, "You"], [MapMarkers.COL_OBJECTIVE_MAIN, "Main quest"],
			[MapMarkers.COL_OBJECTIVE_SIDE, "Side quest"], [MapMarkers.COL_POI, "Point of interest"],
			[MapMarkers.COL_ENEMY, "Drone camp"]]:
		_view.draw_colored_polygon(MapMarkers.diamond(Vector2(lx + 7.0, ly - 6.0), 6.0), item[0])
		_text(font, Vector2(lx + 18.0, ly), item[1], 16, COL_TEXT)
		lx += 30.0 + font.get_string_size(item[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	_text(font, Vector2(r.end.x - 200.0, ly), "M / Esc to close", 16, Color(0.6, 0.6, 0.65), 200.0, HORIZONTAL_ALIGNMENT_RIGHT)


## The named places the map shows: the discovered locations (in a scene without discovery triggers, every point of
## interest, as before).
func revealed() -> Array[Dictionary]:
	var found := MapMarkers.discoveries(get_tree())
	if found.is_empty():
		return MapMarkers.pois(get_tree())
	var out: Array[Dictionary] = []
	for d in found:
		if d["discovered"]:
			out.append(d)
	return out


## Chunky gunmetal bezel (as the minimap's) with a recessed inner edge and rivets.
func _draw_bezel(b: Rect2) -> void:
	var c := 18.0
	var p := b.position
	var e := b.end
	var outer := PackedVector2Array([Vector2(p.x + c, p.y), Vector2(e.x - c, p.y), Vector2(e.x, p.y + c), Vector2(e.x, e.y - c),
			Vector2(e.x - c, e.y), Vector2(p.x + c, e.y), Vector2(p.x, e.y - c), Vector2(p.x, p.y + c)])
	_view.draw_colored_polygon(outer, UIKit.GUNMETAL)
	var tex := UIKit.grunge()
	var uv := PackedVector2Array()
	for q in outer:
		uv.append(q / Vector2(tex.get_width(), tex.get_height()))
	_view.draw_colored_polygon(outer, Color(0.55, 0.57, 0.6, 0.15), uv, tex)
	outer.append(outer[0])
	_view.draw_polyline(outer, UIKit.METAL_DARK, 4.0)
	_view.draw_polyline(outer, UIKit.METAL, 1.5)
	_view.draw_line(Vector2(p.x + c + 8.0, p.y + 1.0), Vector2(p.x + c + 160.0, p.y + 1.0), UIKit.AMBER, 2.0)
	var inner := b.grow(-14.0)
	_view.draw_rect(inner.grow(2.0), Color(0, 0, 0, 0.9), false, 3.0)
	_view.draw_line(inner.position + Vector2(0, inner.size.y + 2.0), inner.end + Vector2(2.0, 2.0), UIKit.METAL_LIGHT * Color(1, 1, 1, 0.6), 1.0)
	_view.draw_line(Vector2(inner.end.x + 2.0, inner.position.y), inner.end + Vector2(2.0, 2.0), UIKit.METAL_LIGHT * Color(1, 1, 1, 0.6), 1.0)
	for q in [p + Vector2(9, 9), Vector2(e.x - 9, p.y + 9), e - Vector2(9, 9), Vector2(p.x + 9, e.y - 9)]:
		_view.draw_circle(q, 3.2, Color(0, 0, 0, 0.55))
		_view.draw_circle(q, 2.4, UIKit.METAL)


func _text(font: Font, pos: Vector2, text: String, size: int, col: Color, width := -1.0,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_view.draw_string_outline(font, pos, text, align, width, size, 5, Color(0, 0, 0, 0.9))
	_view.draw_string(font, pos, text, align, width, size, col)
