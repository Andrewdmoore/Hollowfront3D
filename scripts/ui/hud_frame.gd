class_name HudFrame
extends Control
## A HUD panel frame drawn in code (see UIKit): chamfered gunmetal plate with a worn / scratched grunge overlay, a
## bevel (light top-left, dark bottom-right), a thin metal border, rivets in the corners, faint scanlines and a short
## accent strip on the top edge. trim = "boss" / "elite" adds heavier corner brackets in gold / silver.

@export var chamfer := UIKit.CHAMFER
@export var fill := UIKit.GUNMETAL
@export var accent := UIKit.AMBER
@export var rivets := true
@export var scanlines := true
@export var accent_strip := true
@export var trim := ""


func _init() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func set_trim(t: String) -> void:
	if t != trim:
		trim = t
		queue_redraw()


func _outline(inset: float) -> PackedVector2Array:
	var w := size.x
	var h := size.y
	var c := maxf(chamfer - inset * 0.4, 1.0)
	var i := inset
	return PackedVector2Array([Vector2(i + c, i), Vector2(w - i - c, i), Vector2(w - i, i + c), Vector2(w - i, h - i - c),
			Vector2(w - i - c, h - i), Vector2(i + c, h - i), Vector2(i, h - i - c), Vector2(i, i + c)])


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return
	var outer := _outline(0.0)
	draw_colored_polygon(outer, fill)
	var uv := PackedVector2Array()
	var tex := UIKit.grunge()
	for p in outer:
		uv.append(p / Vector2(tex.get_width(), tex.get_height()))
	draw_colored_polygon(outer, Color(0.55, 0.57, 0.6, 0.16 * fill.a), uv, tex)
	if scanlines:
		var y := 3.0
		while y < size.y - 3.0:
			var inset := maxf(0.0, chamfer - minf(y, size.y - y)) + 2.0
			draw_line(Vector2(inset, y), Vector2(size.x - inset, y), Color(1, 1, 1, 0.025), 1.0)
			y += 3.0
	# bevel: light along the top / left edges, shadow along the bottom / right
	var inner := _outline(2.0)
	draw_polyline(PackedVector2Array([inner[6], inner[7], inner[0], inner[1], inner[2]]), Color(1, 1, 1, 0.07), 1.0)
	draw_polyline(PackedVector2Array([inner[2], inner[3], inner[4], inner[5], inner[6]]), Color(0, 0, 0, 0.35), 1.0)
	var border := outer.duplicate()
	border.append(outer[0])
	draw_polyline(border, UIKit.METAL_DARK, 3.0)
	draw_polyline(border, UIKit.METAL, 1.0)
	if accent_strip and size.x > 60.0:
		var lw := minf(size.x * 0.28, 120.0)
		draw_line(Vector2(chamfer + 6.0, 1.0), Vector2(chamfer + 6.0 + lw, 1.0), accent, 2.0)
		draw_line(Vector2(chamfer + 10.0 + lw, 1.0), Vector2(chamfer + 16.0 + lw, 1.0), accent * Color(1, 1, 1, 0.6), 2.0)
	if rivets and size.x > 40.0 and size.y > 30.0:
		var r := 2.4
		var o := chamfer * 0.5 + 6.0
		for p in [Vector2(o, o), Vector2(size.x - o, o), Vector2(size.x - o, size.y - o), Vector2(o, size.y - o)]:
			draw_circle(p, r + 0.8, Color(0, 0, 0, 0.55))
			draw_circle(p, r, UIKit.METAL)
			draw_circle(p - Vector2(0.7, 0.7), r * 0.45, UIKit.METAL_LIGHT)
	if trim != "":
		var col := UIKit.BOSS_TRIM if trim == "boss" else UIKit.ELITE_TRIM
		var L := 22.0
		for corner in [[Vector2(0, 0), Vector2(1, 1)], [Vector2(size.x, 0), Vector2(-1, 1)],
				[Vector2(size.x, size.y), Vector2(-1, -1)], [Vector2(0, size.y), Vector2(1, -1)]]:
			var p: Vector2 = corner[0]
			var d: Vector2 = corner[1]
			draw_polyline(PackedVector2Array([p + Vector2(0, d.y * (chamfer + L)), p + Vector2(0, d.y * chamfer),
					p + Vector2(d.x * chamfer, 0), p + Vector2(d.x * (chamfer + L), 0)]), col, 3.0)
		if trim == "boss":       # small crest spikes on the top edge
			var cx := size.x * 0.5
			draw_colored_polygon(PackedVector2Array([Vector2(cx - 14, 0), Vector2(cx, -9), Vector2(cx + 14, 0)]), col)
			draw_colored_polygon(PackedVector2Array([Vector2(cx - 34, 0), Vector2(cx - 26, -6), Vector2(cx - 18, 0)]), col)
			draw_colored_polygon(PackedVector2Array([Vector2(cx + 18, 0), Vector2(cx + 26, -6), Vector2(cx + 34, 0)]), col)
