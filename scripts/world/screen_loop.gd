class_name ScreenLoop
extends Label3D
## The Old Relay Station's one live screen: a faint Kessler acquisitions handshake typing itself out line by line
## (Secrets.screen_lines()), a blinking cursor, a pause, then the loop starts over. Placed on the Lore_KesslerScreen
## empty by tools/build_outpost_test.gd (the node's +Z faces into the room). Dim on purpose: you notice it in the dark.

const CHARS_PER_SECOND := 18.0
const LINE_PAUSE := 0.7
const LOOP_PAUSE := 3.0
const SHOWN_LINES := 4

var lines: Array = []
var _line := 0
var _chars := 0.0
var _wait := 0.0
var _done: Array[String] = []
var _t := 0.0


func _ready() -> void:
	lines = Secrets.screen_lines()
	font_size = 26
	pixel_size = 0.0021
	outline_size = 0
	modulate = Color(0.04, 0.07, 0.09, 0.85)      # dark terminal text on the faintly lit glass
	# left / top alignment anchor the text's corner at the node: start at the glass's top-left (1.2 x 0.5 m)
	horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	vertical_alignment = VERTICAL_ALIGNMENT_TOP
	offset = Vector2(-0.55 / pixel_size, 0.22 / pixel_size)
	width = 1.1 / pixel_size
	autowrap_mode = TextServer.AUTOWRAP_OFF
	shaded = false
	double_sided = false
	add_to_group(&"screen_loop")


func _process(delta: float) -> void:
	if lines.is_empty():
		return
	_t += delta
	if _wait > 0.0:
		_wait -= delta
	elif _line < lines.size():
		_chars += delta * CHARS_PER_SECOND
		var full := String(lines[_line])
		if _chars >= full.length():
			_done.append(full)
			_line += 1
			_chars = 0.0
			_wait = LINE_PAUSE if _line < lines.size() else LOOP_PAUSE
	else:
		_line = 0
		_done.clear()
	var shown := _done.slice(maxi(_done.size() - SHOWN_LINES + 1, 0))
	var typing := String(lines[_line]).left(int(_chars)) if _line < lines.size() and _wait <= 0.0 else ""
	var cursor := "_" if fmod(_t, 1.0) < 0.55 else " "
	text = "\n".join(shown + [typing + cursor])


## The line being typed or last finished (tests).
func current_line() -> int:
	return _line
