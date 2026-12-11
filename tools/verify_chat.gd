extends SceneTree
## Chat box + emotes check on outpost_test.tscn (Chat, ChatBox, the player's play_emote).
## Run: godot --path . --resolution 1920x1080 -s res://tools/verify_chat.gd [-- <shot_dir>]   (windowed: the UI layout
## and the screenshot; headless works too, without the screenshot)
##  - messages: plain dictionaries that survive a JSON round trip (the network later); receive() takes a well formed
##    one and turns away a malformed one (a missing field, an unknown channel, empty or over-long text)
##  - routing: QuestLog.notify by kind (system / story -> system, loot -> loot, xp -> combat), the ability warnings
##    ("Out of range") into the combat log, a kill's XP line into the combat log
##  - commands: plain text and /say (/s) say it with a size-to-fit bubble over the head (wrapping when long), /emote
##    (/e) acts it out, /wave and /point play their clips through the AnimationTree's emote layer, /sit drops the hips
##    to the floor (the cantina patrons' SitPoseModifier), /cheer throws the hands over the head, /dance dances (a
##    "social" library clip when baked, else EmotePoseModifier; /dance 2 picks one), /clear, /help, an unknown command
##  - moving cancels an emote; while the input is open the movement keys type instead of moving
##  - the box: in the bottom left corner, left of the action bar (the XP bar is under the action bar), small type, about
##    6 history lines; Enter opens the input, Enter
##    sends, Esc cancels; tabs filter the history by channel; idle it fades out and a new message brings it back; the
##    resize clamps to MIN_SIZE..MAX_SIZE with the bottom left fixed

## Sandboxed (never the player's saves), a fresh test character from the current data, a fixed clock and a seeded RNG
const TestEnv := preload("res://tools/test_env.gd")

var _shot_dir := ""
var _all_ok := true
var _scene: Node3D
var _player: CharacterBody3D
var _box: ChatBox
var _chat: Chat


func _initialize() -> void:
	if not TestEnv.start(self, "verify_chat"):
		return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_shot_dir = args[0]
	_run()


func _run() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _frames(20)
	_player = _scene.get_node("TestPlayer3D")
	_box = _scene.find_child("ChatBox", true, false) as ChatBox
	_chat = Chat.instance()
	_check(_box != null and _chat.is_inside_tree(), "the combat HUD has a chat box")
	if _box == null:
		_finish()
		return
	await _messages()
	await _routing()
	await _commands()
	await _cancel_and_typing()
	await _layout()
	await _tabs_fade_resize()
	await _screenshot()
	_finish()


func _messages() -> void:
	print("[chat] ---- messages")
	var m := Chat.message("say", "  hello over the wire  ", "Remote", "r-1")
	var wire: Variant = JSON.parse_string(JSON.stringify(m))
	var fields := m.keys()
	fields.sort()
	_check(fields == ["channel", "id", "sender", "sender_id", "text", "time", "v"] and m.text == "hello over the wire"
		and Chat.valid(wire), "a message is a plain dictionary (%s) that survives a JSON round trip" % [fields])
	var before := _chat.history.size()
	var took := _chat.receive(wire)
	var bad := []
	var missing: Dictionary = m.duplicate()
	missing.erase("sender_id")
	var chan: Dictionary = m.duplicate()
	chan.channel = "shout"
	var empty: Dictionary = m.duplicate()
	empty.text = ""
	var long: Dictionary = m.duplicate()
	long.text = "x".repeat(Chat.MAX_TEXT + 1)
	for d: Variant in [missing, chan, empty, long, "not a dict", null]:
		if _chat.receive(d):
			bad.append(d)
	_check(took and bad.is_empty() and _chat.history.size() == before + 1 and _chat.history[-1].sender == "Remote",
		"receive() delivers a well formed message and turns away malformed ones (%d slipped through)" % bad.size())


func _routing() -> void:
	print("[chat] ---- routing")
	var ql := QuestLog.instance()
	var got := {}
	for kind in ["system", "story", "loot", "xp"]:
		ql.notify.emit("a %s line" % kind, kind)
		got[kind] = String(_chat.history[-1].channel)
	_check(got == {"system": "system", "story": "system", "loot": "loot", "xp": "combat"},
		"QuestLog.notify routes by kind: %s" % [got])
	_player.abilities.combat_warning.emit("Out of range")
	var last: Dictionary = _chat.history[-1]
	_check(last.channel == "combat" and last.text == "Out of range", "\"Out of range\" goes to the combat log (%s: %s)" % [last.channel, last.text])
	# a kill: the hit and the XP line in the combat log
	var drone: Node = get_first_node_in_group(&"enemies")
	var kill_ok := false
	if drone:
		var n := _chat.history.size()
		drone.take_damage(99999.0, false, _player)
		await _frames(2)
		var lines := _chat.history.slice(n).map(func(x: Dictionary) -> String: return "%s|%s" % [x.channel, x.text])
		kill_ok = lines.any(func(t: String) -> bool: return t.begins_with("combat|You hit")) \
			and lines.any(func(t: String) -> bool: return t.begins_with("combat|") and "defeated" in t)
		print("[chat]   kill lines: %s" % [lines])
	_check(kill_ok, "a kill writes the hit and the defeat / XP line to the combat log")


func _commands() -> void:
	print("[chat] ---- commands")
	var m := _box.submit("hello there")
	await _frames(2)
	var bub := _box.bubbles()
	_check(m.get("channel") == "say" and m.sender == Chat.local_name() and bub.size() == 1 and bub[0][0] == "hello there"
		and bub[0][2] and bub[0][1].x < 160.0, "plain text is said, with a small bubble over the head sized to the text %s" % [bub])
	var long_text := "this is a much longer line that has to wrap inside the speech bubble instead of running across the screen"
	_box.submit("/say " + long_text)
	await _frames(2)
	bub = _box.bubbles()
	_check(bub.size() == 1 and bub[0][0] == long_text and bub[0][1].x <= ChatBox.BUBBLE_WIDTH + 20.0 and bub[0][1].y > 30.0,
		"/say: a long line wraps in one bubble (the new one replaces the old) %s" % [bub[0][1] if bub.size() else null])
	m = _box.submit("/s short")
	_check(m.get("channel") == "say" and m.text == "short", "/s says")
	m = _box.submit("/e scratches their head")
	_check(m.get("channel") == "emote" and Chat.line(m) == "%s scratches their head" % Chat.local_name(), "/e acts it out: %s" % Chat.line(m))
	m = _box.submit("/emote nods")
	_check(m.get("channel") == "emote", "/emote")

	# clip emotes: the emote layer plays the clip over the whole body
	for spec in [["wave", "Wave"], ["point", "Idle_Gun_Pointing"]]:
		m = _box.submit("/" + spec[0])
		await _frames(30)
		var clip := String(((_player.get_node("Visual/AnimationTree") as AnimationTree).tree_root as AnimationNodeBlendTree).get_node(&"emote_clip").animation)
		var blend := float(_player.get_node("Visual/AnimationTree").get(&"parameters/emote/blend_amount"))
		_check(m.get("channel") == "emote" and _player.emote == spec[0] and clip == spec[1] and blend > 0.9,
			"/%s plays %s through the emote layer (blend %.2f) and says \"%s\"" % [spec[0], clip, blend, Chat.line(m)])
	await _frames(240)
	_check(_player.emote == "", "a clip emote ends by itself (point after ~2.5 s)")

	# /sit: the cantina patrons' pose on the floor
	var sk := _skeleton()
	var hips_stand := _bone_y(sk, "Hips")
	_box.submit("/sit")
	await _frames(20)
	var pose := sk.get_node_or_null("EmotePose")
	await _posed(sk)
	var hips_sit := _bone_y(sk, "Hips")
	_check(_player.emote == "sit" and pose is SitPoseModifier and hips_sit < 0.35 and hips_stand > 0.7,
		"/sit uses the cantina patrons' SitPoseModifier: the hips drop to the floor (%.2f -> %.2f m)" % [hips_stand, hips_sit])
	if _shot_dir != "":
		await _shot("sit")
	# /cheer: hands over the head
	_box.submit("/cheer")
	await _frames(30)
	pose = sk.get_node_or_null("EmotePose")
	await _posed(sk)
	var head := _bone_y(sk, "Head")
	var hands := minf(_bone_y(sk, "LeftHand"), _bone_y(sk, "RightHand"))
	_check(_player.emote == "cheer" and pose is EmotePoseModifier and hands > head,
		"/cheer throws both hands over the head (hands %.2f, head %.2f m)" % [hands, head])
	if _shot_dir != "":
		await _shot("cheer")
	# /dance: a social clip, else the procedural dance
	var dances: Array = _player.dance_clips()
	_box.submit("/dance")
	await _frames(30)
	pose = sk.get_node_or_null("EmotePose")
	var dancing: bool = _player.emote == "dance" and (pose is EmotePoseModifier if dances.is_empty() else pose == null)
	await _posed(sk)
	var y0 := _bone_y(sk, "LeftHand")
	await _frames(17)
	await _posed(sk)
	var moving := absf(_bone_y(sk, "LeftHand") - y0) > 0.02
	m = _box.submit("/dance 2")
	_check(dancing and moving and m.get("channel") == "emote" and _player.emote == "dance",
		"/dance dances (%s), /dance 2 too" % ("procedural: no Mixamo dance clips in the social library yet" if dances.is_empty() else "%d social clips" % dances.size()))
	if _shot_dir != "":
		await _shot("dance")
	_player.stop_emote()

	var n := _chat.history.size()
	_box.submit("/help")
	var dev := Chat.DEV_HELP.size() if Chat.dev_enabled() else 0   # (debug / tester builds add the dev commands: Chat.DEV_HELP)
	var listed := _chat.history.slice(n).map(func(m: Dictionary) -> String: return String(m.text))
	_check(_chat.history.size() == n + Chat.HELP.size() + Chat.PARTY_HELP.size() + dev and _chat.history[-1].channel == "system"
		and listed.has(Chat.PARTY_HELP[0]) and (dev == 0 or _chat.history[-1].text == Chat.DEV_HELP[-1]),
		"/help lists the commands and /party%s" % (" (and the dev commands: a debug build)" if dev else ""))
	await _release_commands()
	_box.submit("/frobnicate")
	_check(String(_chat.history[-1].text).begins_with("Unknown command: /frobnicate"), "an unknown command says so: %s" % _chat.history[-1].text)
	_box.submit("/clear")
	await _frames(1)
	_check(_chat.history.is_empty() and _box.history_lines().is_empty(), "/clear empties the chat")


## A release build (Chat.dev_override 0): /party is there for everyone (listed in /help, it answers), the dev commands
## (/level /gear /tp /god /credits /reset /angling) answer "Unknown command" and change nothing; a debug build runs them.
func _release_commands() -> void:
	var ql := QuestLog.instance()
	Chat.dev_override = 0
	var n := _chat.history.size()
	_box.submit("/help")
	var help := _chat.history.slice(n).map(func(m: Dictionary) -> String: return String(m.text))
	_check(help.has(Chat.PARTY_HELP[0]) and not help.has(Chat.DEV_HELP[0]) and help.size() == Chat.HELP.size() + Chat.PARTY_HELP.size(),
		"release: /help lists /party and no dev commands (%d lines)" % help.size())
	_box.submit("/party dismiss")
	var said := String(_chat.history[-1].text)
	_check(not said.begins_with("Unknown command") and said.contains("companions"), "release: /party works (/party dismiss: \"%s\")" % said)
	var xp0 := ql.xp
	var cr0 := ql.credits
	var refused: Array[String] = []
	for c in ["/level 20", "/gear", "/tp the_breach", "/god", "/credits 999", "/reset confirm", "/angling 20"]:
		_box.submit(c)
		if String(_chat.history[-1].text).begins_with("Unknown command: " + c.split(" ")[0]):
			refused.append(c)
	_check(refused.size() == 7 and ql.xp == xp0 and ql.credits == cr0 and not bool(_player.god_mode),
		"release: the dev commands are disabled (%d of 7 refused: %s), nothing changed" % [refused.size(), refused])
	Chat.dev_override = 1
	_box.submit("/credits 5")
	_check(ql.credits == cr0 + 5, "debug: the dev commands run (/credits 5: %d -> %d)" % [cr0, ql.credits])
	var lvl0 := ql.xp
	_box.submit("/reset confirm")                      # (not armed: it asks first, wipes nothing)
	_check(ql.xp == lvl0 and ql.credits == cr0 + 5 and String(_chat.history[-1].text).contains("Are you sure"),
		"debug: /reset asks for confirmation first (\"%s\")" % _chat.history[-1].text)
	Chat.dev_override = -1


func _cancel_and_typing() -> void:
	print("[chat] ---- moving cancels, typing doesn't move")
	_box.submit("/sit")
	await _frames(5)
	Input.action_press("move_up")
	await _frames(10)
	Input.action_release("move_up")
	await _frames(5)
	_check(_player.emote == "" and _skeleton().get_node_or_null("EmotePose") == null, "moving cancels an emote")
	await _frames(30)
	# Enter opens the input; the movement keys then type
	_key(KEY_ENTER)
	await _frames(2)
	var opened := _box.is_input_open() and ChatBox.typing
	var p0 := _player.global_position
	Input.action_press("move_up")
	await _frames(30)
	Input.action_release("move_up")
	var still := _player.global_position.distance_to(p0) < 0.05
	_check(opened and still, "Enter opens the input (%s), and while it's open W doesn't move the player (%.3f m)" % [opened, _player.global_position.distance_to(p0)])
	# Esc cancels
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(not _box.is_input_open() and not ChatBox.typing, "Esc closes the input")
	# Enter, text, Enter sends
	_key(KEY_ENTER)
	await _frames(2)
	for c in "hi all":
		_char(c)
	await _frames(1)
	_key(KEY_ENTER)
	await _frames(2)
	var last: Dictionary = _chat.history[-1] if not _chat.history.is_empty() else {}
	_check(last.get("channel") == "say" and last.get("text") == "hi all" and not _box.is_input_open(),
		"typed text and Enter sends it and closes the input (%s)" % [last.get("text")])


func _layout() -> void:
	print("[chat] ---- layout")
	var hud := _box.get_parent()
	while hud and not hud is CanvasLayer:
		hud = hud.get_parent()
	var bar := hud.find_child("AbilityBar", true, false) as Control if hud else null
	var r := _box.get_global_rect()
	var br := bar.get_global_rect() if bar else Rect2()
	var vp := _box.get_viewport_rect().size
	var lines := _box.visible_lines()
	_check(bar != null and r.position.x <= 24.0 and r.end.y <= vp.y and vp.y - r.end.y < 16.0 and r.end.x < br.position.x
		and r.position.x + r.size.x < vp.x * 0.4 and ChatBox.FONT <= 16 and lines >= 5 and lines <= 7,
		"bottom left corner, left of the action bar (box %s, bar from x %.0f), small type (%d px), %d history lines" % [r, br.position.x, ChatBox.FONT, lines])


func _tabs_fade_resize() -> void:
	print("[chat] ---- tabs, fade, resize")
	_chat.clear()
	_box.submit("tab test")
	_chat.system("a system line")
	_chat.combat("a combat line")
	_chat.loot("a loot line")
	_box.submit("/e grins")
	var counts := {}
	for t: String in ChatBox.TABS:
		_box.set_tab(t)
		counts[t] = _box.history_lines().size()
	_box.set_tab("general")
	_check(counts == {"general": 5, "say": 2, "system": 1, "combat": 1, "loot": 1}, "tabs filter by channel %s" % [counts])
	await _frames(int((ChatBox.IDLE_SECONDS + ChatBox.FADE_SECONDS + 1.0) * 60.0))
	var faded := _box.opacity()
	_chat.system("wake up")
	await _frames(20)
	var woke := _box.opacity()
	_check(faded < 0.05 and woke > 0.95, "idle it fades (%.2f) and a new message brings it back (%.2f)" % [faded, woke])
	var bottom := _box.position.y + _box.size.y
	var left := _box.position.x
	_box.resize_by(Vector2(5000, 5000))
	var big := _box.size
	_box.resize_by(Vector2(-9000, -9000))
	var small := _box.size
	var kept := is_equal_approx(_box.position.y + _box.size.y, bottom) and is_equal_approx(_box.position.x, left)
	_box.resize_by(ChatBox.DEFAULT_SIZE - _box.size)
	_check(big == ChatBox.MAX_SIZE and small == ChatBox.MIN_SIZE and kept and _box.size == ChatBox.DEFAULT_SIZE,
		"resizing clamps (%s .. %s) with the bottom left fixed" % [small, big])


func _screenshot() -> void:
	if _shot_dir == "":
		return
	_chat.clear()
	QuestLog.instance().notify.emit("Quest accepted: Signal in the Static", "system")
	_player.abilities.combat_warning.emit("Out of range")
	_chat.combat("You hit Scrap Drone for 12.")
	QuestLog.instance().notify.emit("You loot 14 Credits.", "loot")
	_box.submit("/wave")
	_box.submit("Anyone heading out to the ridge?")
	await _frames(40)
	await _shot("chat")


# ------------------------------------------------------------------ helpers

func _skeleton() -> Skeleton3D:
	return _player.get_node("Visual/Model").get_node("%GeneralSkeleton") as Skeleton3D


## Waits for the skeleton's next update (the emote modifiers apply then: bone poses read outside it are the
## animation's alone). Read the bones straight after.
func _posed(sk: Skeleton3D) -> void:
	await sk.skeleton_updated


## A bone's height above the player's feet, metres.
func _bone_y(sk: Skeleton3D, bone: String) -> float:
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin).y - _player.global_position.y


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
	Input.flush_buffered_events()


func _char(c: String) -> void:
	var e := InputEventKey.new()
	e.unicode = c.unicode_at(0)
	e.keycode = OS.find_keycode_from_string(c.to_upper()) if c != " " else KEY_SPACE
	e.pressed = true
	Input.parse_input_event(e)
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(3)
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	var img := root.get_texture().get_image()
	if img:
		img.save_png(_shot_dir.path_join("chat_%s.png" % name))
		print("[chat]   shot %s" % _shot_dir.path_join("chat_%s.png" % name))


func _check(ok: bool, what: String) -> void:
	print("[chat] %s %s" % ["PASS" if ok else "FAIL", what])
	_all_ok = _all_ok and ok


func _finish() -> void:
	print("[chat] %s" % ("ALL PASS" if _all_ok else "SOME CHECKS FAILED"))
	quit(0 if _all_ok else 1)
