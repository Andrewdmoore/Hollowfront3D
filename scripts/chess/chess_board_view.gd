class_name ChessBoardView
extends Control
## The board on screen (ChessWindow): squares, coordinates, the pieces (drawn as flat silhouettes, no font needed),
## the last move, the king in check, the selected piece and where it can go (dots; rings on captures). Clicks pick a
## piece and a square: square_clicked(square). It only draws a ChessMatch: it never moves anything itself.

signal square_clicked(square: int)

const LIGHT := Color(0.80, 0.76, 0.66)
const DARK := Color(0.33, 0.37, 0.40)
const LAST := Color(1.0, 0.68, 0.22, 0.38)
const SELECT := Color(0.36, 0.82, 0.95, 0.55)
const CHECK := Color(0.9, 0.15, 0.12, 0.6)
const DOT := Color(0.06, 0.07, 0.08, 0.45)
const WHITE_FILL := Color(0.96, 0.94, 0.88)
const WHITE_LINE := Color(0.12, 0.11, 0.10)
const BLACK_FILL := Color(0.12, 0.12, 0.14)
const BLACK_LINE := Color(0.82, 0.80, 0.74)

var match_ref: ChessMatch
var flipped := false
var selected := -1
var targets: Array[int] = []
var margin := 22.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false


func cell() -> float:
	return (minf(size.x, size.y) - margin) / 8.0


## The square's rect on screen.
func square_rect(s: int) -> Rect2:
	var f := s % 8
	var r := s / 8
	var c := cell()
	var col := 7 - f if flipped else f
	var row := r if flipped else 7 - r
	return Rect2(Vector2(margin + col * c, row * c), Vector2(c, c))


func square_at(p: Vector2) -> int:
	var c := cell()
	var col := int(floor((p.x - margin) / c))
	var row := int(floor(p.y / c))
	if col < 0 or col > 7 or row < 0 or row > 7:
		return -1
	var f := 7 - col if flipped else col
	var r := row if flipped else 7 - row
	return r * 8 + f


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var s := square_at((event as InputEventMouseButton).position)
		if s >= 0:
			square_clicked.emit(s)
			accept_event()


func _draw() -> void:
	var c := cell()
	var font := UIKit.font("medium")
	var last := match_ref.last_move() if match_ref else {}
	for s in 64:
		var rect := square_rect(s)
		draw_rect(rect, LIGHT if (s % 8 + s / 8) % 2 == 1 else DARK)
		if not last.is_empty() and (s == int(last.from) or s == int(last.to)):
			draw_rect(rect, LAST)
		if s == selected:
			draw_rect(rect, SELECT)
	if match_ref and match_ref.in_check() and not match_ref.is_over() or (match_ref and match_ref.reason == "checkmate"):
		draw_rect(square_rect(match_ref.king_square(match_ref.turn())), CHECK)
	for i in 8:
		var fr := square_rect(i if not flipped else 7 - i)
		var file_s: String = ChessBoard.FILES[i if not flipped else 7 - i]
		draw_string(font, Vector2(fr.position.x + c * 0.5 - 5, 8 * c + 18), file_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIKit.TEXT_DIM)
		var rr := square_rect((i if not flipped else 7 - i) * 8)
		draw_string(font, Vector2(4, rr.position.y + c * 0.5 + 6), str((i if not flipped else 7 - i) + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIKit.TEXT_DIM)
	if match_ref == null:
		return
	for s in 64:
		var p := match_ref.piece_at(s)
		if p != 0:
			draw_piece(self, absi(p), p > 0, square_rect(s).grow(-c * 0.04))
	for t in targets:
		var rect := square_rect(t)
		if match_ref.piece_at(t) != 0:
			draw_arc(rect.get_center(), c * 0.44, 0, TAU, 32, DOT, c * 0.08, true)
		else:
			draw_circle(rect.get_center(), c * 0.15, DOT)
	draw_rect(Rect2(Vector2(margin, 0), Vector2(8 * c, 8 * c)), UIKit.METAL, false, 2.0)


# ------------------------------------------------------------------ the pieces (unit square, y down)

const BASE := [Vector2(0.22, 0.86), Vector2(0.78, 0.86), Vector2(0.74, 0.76), Vector2(0.26, 0.76)]
const SHAPES := {
	1: [[Vector2(0.38, 0.47), Vector2(0.62, 0.47), Vector2(0.69, 0.76), Vector2(0.31, 0.76)]],
	4: [[Vector2(0.27, 0.38), Vector2(0.27, 0.18), Vector2(0.36, 0.18), Vector2(0.36, 0.25), Vector2(0.45, 0.25),
		Vector2(0.45, 0.18), Vector2(0.55, 0.18), Vector2(0.55, 0.25), Vector2(0.64, 0.25), Vector2(0.64, 0.18),
		Vector2(0.73, 0.18), Vector2(0.73, 0.38)],
		[Vector2(0.33, 0.38), Vector2(0.67, 0.38), Vector2(0.69, 0.76), Vector2(0.31, 0.76)]],
	2: [[Vector2(0.28, 0.76), Vector2(0.74, 0.76), Vector2(0.72, 0.58), Vector2(0.68, 0.42), Vector2(0.70, 0.28),
		Vector2(0.62, 0.17), Vector2(0.52, 0.13), Vector2(0.47, 0.07), Vector2(0.42, 0.15), Vector2(0.31, 0.25),
		Vector2(0.21, 0.42), Vector2(0.25, 0.49), Vector2(0.33, 0.46), Vector2(0.45, 0.40), Vector2(0.40, 0.52),
		Vector2(0.30, 0.63)]],
	3: [[Vector2(0.50, 0.17), Vector2(0.60, 0.26), Vector2(0.65, 0.38), Vector2(0.63, 0.50), Vector2(0.57, 0.58),
		Vector2(0.43, 0.58), Vector2(0.37, 0.50), Vector2(0.35, 0.38), Vector2(0.40, 0.26)],
		[Vector2(0.36, 0.58), Vector2(0.64, 0.58), Vector2(0.62, 0.64), Vector2(0.38, 0.64)],
		[Vector2(0.40, 0.64), Vector2(0.60, 0.64), Vector2(0.67, 0.76), Vector2(0.33, 0.76)]],
	5: [[Vector2(0.27, 0.46), Vector2(0.21, 0.18), Vector2(0.36, 0.34), Vector2(0.42, 0.12), Vector2(0.50, 0.32),
		Vector2(0.58, 0.12), Vector2(0.64, 0.34), Vector2(0.79, 0.18), Vector2(0.73, 0.46)],
		[Vector2(0.34, 0.46), Vector2(0.66, 0.46), Vector2(0.70, 0.76), Vector2(0.30, 0.76)]],
	6: [[Vector2(0.46, 0.06), Vector2(0.54, 0.06), Vector2(0.54, 0.12), Vector2(0.60, 0.12), Vector2(0.60, 0.19),
		Vector2(0.54, 0.19), Vector2(0.54, 0.27), Vector2(0.46, 0.27), Vector2(0.46, 0.19), Vector2(0.40, 0.19),
		Vector2(0.40, 0.12), Vector2(0.46, 0.12)],
		[Vector2(0.27, 0.30), Vector2(0.73, 0.30), Vector2(0.69, 0.46), Vector2(0.31, 0.46)],
		[Vector2(0.33, 0.46), Vector2(0.67, 0.46), Vector2(0.70, 0.76), Vector2(0.30, 0.76)]],
}
const BALLS := {1: [[Vector2(0.5, 0.33), 0.13]], 3: [[Vector2(0.5, 0.13), 0.05]],
	5: [[Vector2(0.21, 0.17), 0.04], [Vector2(0.42, 0.11), 0.04], [Vector2(0.58, 0.11), 0.04], [Vector2(0.79, 0.17), 0.04]]}


static func draw_piece(ci: CanvasItem, type: int, white: bool, rect: Rect2) -> void:
	var fill := WHITE_FILL if white else BLACK_FILL
	var line := WHITE_LINE if white else BLACK_LINE
	var w := maxf(1.2, rect.size.x * 0.028)
	var at := func(p: Vector2) -> Vector2: return rect.position + p * rect.size
	var polys: Array = [BASE] + (SHAPES.get(type, []) as Array)
	for poly: Array in polys:
		var pts := PackedVector2Array()
		for p: Vector2 in poly:
			pts.append(at.call(p))
		ci.draw_colored_polygon(pts, fill)
		pts.append(pts[0])
		ci.draw_polyline(pts, line, w, true)
	for b: Array in BALLS.get(type, []):
		var c: Vector2 = at.call(b[0])
		var r: float = float(b[1]) * rect.size.x
		ci.draw_circle(c, r, fill)
		ci.draw_arc(c, r, 0, TAU, 24, line, w, true)
	if type == 3:              # the bishop's mitre cut
		ci.draw_line(at.call(Vector2(0.45, 0.30)), at.call(Vector2(0.57, 0.40)), line, w, true)
	if type == 2:              # the knight's eye
		ci.draw_circle(at.call(Vector2(0.52, 0.24)), rect.size.x * 0.025, line)
