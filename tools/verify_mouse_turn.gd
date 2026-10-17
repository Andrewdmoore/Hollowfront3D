extends SceneTree
## Camera mouse-turn check (windowed: it moves the real OS cursor):
##   godot --path . --resolution 1280x720 -s res://tools/verify_mouse_turn.gd
## Holding the right or the left mouse button over the world turns the camera with the cursor captured (hidden, held
## at the window centre); letting go must put the cursor back exactly where the button went down, not at the centre.
## Run at a window size the 1920x1080 canvas is stretched to (1280x720 = x0.667), so a viewport / window pixel mix-up
## shows too.

const SAVE := "user://test_runs/verify_mouse_turn/save.json"

var _ok := true


## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "verify_mouse_turn"):
		return
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("[mouse]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _run() -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	(scene.get_node("Sun") as DayNightCycle).paused = true
	var player = scene.get_node("TestPlayer3D")
	for i in 30:
		await process_frame
	for spot in [Vector2(600, 400), Vector2(1500, 260)]:
		for btn in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_LEFT]:
			root.warp_mouse(spot)
			await process_frame
			var start := root.get_mouse_position()
			var yaw: float = player._pivot.global_rotation.y
			var down := InputEventMouseButton.new()
			down.button_index = btn
			down.pressed = true
			down.position = start
			Input.parse_input_event(down)
			for i in 10:
				await process_frame
				var m := InputEventMouseMotion.new()
				m.relative = Vector2(8, 2)
				m.position = start
				m.button_mask = MOUSE_BUTTON_MASK_RIGHT if btn == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT
				Input.parse_input_event(m)
			await process_frame
			var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and player.is_mouse_turning()
			var turned: bool = absf(angle_difference(yaw, player._pivot.global_rotation.y)) > 0.05
			var up := InputEventMouseButton.new()
			up.button_index = btn
			up.position = start
			Input.parse_input_event(up)
			for i in 10:
				await process_frame
			var after := root.get_mouse_position()
			_check(captured and turned and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and after.distance_to(start) < 3.0,
				"%s button drag at %s turns the camera, cursor back at %s" % ["right" if btn == MOUSE_BUTTON_RIGHT else "left", start, after])
	if FileAccess.file_exists(SAVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("[mouse] all ok: ", _ok)
	quit()
