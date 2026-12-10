extends SceneTree
## The intro cinematic (scenes/intro/intro.tscn, scripts/ui/intro_cinematic.gd), headless:
##   who        a new character's first Play goes to the intro (once: the record's intro_seen), an existing one's
##              straight to the game
##   timeline   ten shots in order with their speakers (data/intro.json), ~90-125 s, each line as long as its voice-over (reading speed where one has none); a line with a
##              voice (assets/audio/voice/intro_<n>.mp3; here a test tone) takes the voice's length
##   played     run to the end (sped up): every shot in turn with its subtitle, the letterbox and the skip prompt up;
##              radio static only as accents (the opening crackle, the surge in shot 6, the crackle under Mira), all
##              under the music; then the game -- the player on the landing pad at the shuttle's ramp, facing the
##              Command Post, its own camera, the HUD back, the clock at the cinematic's dusk, the parked shuttle
##              there, Mira's "!" (Welcome to Ashfall available), nothing of the intro left
##   skipped    held Esc in the second shot (before the game had even loaded): the same end state
##   replay     Settings > Replay Intro from the title screen plays it and comes back to the title
## Run: godot --headless --path . -s res://tools/verify_intro.gd

const TestEnv := preload("res://tools/test_env.gd")
const IDS := ["black", "starfield", "descent", "foundries", "ridge", "optic", "broadcast", "cabin", "window", "landing"]
const SPEAKERS := ["KASSIUS", "KASSIUS", "KASSIUS", "KASSIUS", "KASSIUS", "KASSIUS", "MIRA", "PILOT MILO", "KASSIUS", "KASSIUS"]

var _ok := true
var _checks := 0
const CHECKS := 8


func _initialize() -> void:
	if not TestEnv.start(self, "verify_intro"):
		return
	_run()


func _run() -> void:
	await process_frame
	await _who()
	await _timeline()
	await _played()
	await _skipped()
	await _replay()
	if _checks != CHECKS:
		_check(false, "every check ran (%d of %d)" % [_checks, CHECKS])
	print("[intro] all ok: ", _ok)
	quit(0 if _ok else 1)


func _who() -> void:
	var fresh := CharacterStore.create("Novak", "operator", CharacterAppearance.default_for("feminine"))
	var old := CharacterStore.create("Varga", "operator", CharacterAppearance.default_for("masculine"))
	var rec := CharacterStore.get_record(String(old.id))
	rec.erase("intro_seen")                                    # (made before the intro: no flag)
	CharacterStore.update(rec)
	var select: Node = load("res://scenes/ui/character_select.tscn").instantiate()
	root.add_child(select)
	await process_frame
	select.select(String(fresh.id))
	var first: String = select.play(false)
	var again: String = select.play(false)
	select.select(String(old.id))
	var existing: String = select.play(false)
	select.free()
	_check(first == IntroCinematic.SCENE and again == IntroCinematic.GAME_SCENE and existing == IntroCinematic.GAME_SCENE
		and bool(CharacterStore.get_record(String(fresh.id)).get("intro_seen", false)),
		"a new character's first Play -> the intro (%s), its next -> the game (%s); an existing character -> the game (%s)" % [
			first.get_file(), again.get_file(), existing.get_file()])
	CharacterStore.play(String(fresh.id))


func _timeline() -> void:
	var intro := _make()
	var ids := intro.shots.map(func(s: Dictionary) -> String: return s.id)
	var speakers := intro.shots.map(func(s: Dictionary) -> String: return s.speaker)
	var paged: bool = intro.shots.all(func(s: Dictionary) -> bool: return not (s.pages as Array).is_empty())
	var voiced_n: int = intro.shots.filter(func(s: Dictionary) -> bool: return s.voice != null).size()
	_check(ids == IDS and speakers == SPEAKERS and paged and intro.total > 88.0 and intro.total < 125.0 and voiced_n == 10,
		"ten shots in order with their speakers, every one voiced (%d of 10: tools/voice), %.0f s at the voices' pace" % [
			voiced_n, intro.total])
	intro.free()
	IntroCinematic.voice_override = {1: TitleScreen._tone([200.0, 260.0], 4.0, 0.1)}
	var voiced := _make()
	_check(is_equal_approx(float(voiced.shots[0].line), 4.0) and voiced.shots[0].voice != null,
		"with a voice for line 1 its line takes the voice's length (%.1f s)" % float(voiced.shots[0].line))
	voiced.free()
	IntroCinematic.voice_override = {}
	await process_frame


func _played() -> void:
	IntroCinematic.ending = "game"
	var intro := _make()
	root.add_child(intro)
	current_scene = intro
	await process_frame
	Engine.time_scale = 12.0
	var seen: Array[String] = []
	var said := {}
	var framed := true
	var crackle := {}
	var frames := 0
	while is_instance_valid(intro) and not intro.done and frames < 60000:
		await process_frame
		frames += 1
		if not is_instance_valid(intro):
			break
		if intro.shot >= 0 and (seen.is_empty() or seen[-1] != intro.shots[intro.shot].id):
			seen.append(intro.shots[intro.shot].id)
		if not intro.subtitle.is_empty():
			said[intro.shots[intro.shot].id] = intro.subtitle.speaker
		if intro.shot >= 0 and not intro.done:
			framed = framed and intro.bars.all(func(b: ColorRect) -> bool: return b.visible) and intro.skip_label.visible
			if intro._static.playing and intro._static.volume_db > -45.0:
				crackle[intro.shots[intro.shot].id] = true
	Engine.time_scale = 1.0
	var spoke := IDS.all(func(id: String) -> bool: return said.get(id, "") == SPEAKERS[IDS.find(id)])
	_check(seen == Array(IDS, TYPE_STRING, &"", null) and spoke and framed,
		"played through: %s; each with its subtitle (%d of 10), the letterbox and the skip prompt up" % [", ".join(seen), said.size()])
	var accents := ["black", "optic", "broadcast"]
	var fading := ["starfield", "cabin"]                        # (the crackle fading out at the cut)
	var only_accents: bool = crackle.keys().all(func(id: String) -> bool: return id in accents or id in fading)
	var under_music := maxf(IntroCinematic.CRACKLE_DB, maxf(IntroCinematic.SURGE_DB, IntroCinematic.RADIO_DB)) < -14.0
	_check(accents.all(func(id: String) -> bool: return crackle.has(id)) and only_accents and under_music,
		"static only as accents: heard in %s (the opening crackle, the surge, under Mira), all under the music" % [crackle.keys()])
	await _frames(150)
	await _arrived("played to the end")


func _skipped() -> void:
	_clear_game()
	await _frames(5)
	var intro := _make()
	root.add_child(intro)
	current_scene = intro
	while intro.shot < 1:
		await process_frame
	var early := intro.game == null
	Input.action_press("ui_cancel")
	var frames := 0
	while is_instance_valid(intro) and not intro.done and frames < 600:
		await process_frame
		frames += 1
	Input.action_release("ui_cancel")
	print("[intro]     skipped in the %s, the game %s loaded yet" % ["starfield", "not" if early else "already"])
	await _frames(150)
	await _arrived("held Esc in the second shot (the game not loaded yet: %s)" % early)


func _replay() -> void:
	_clear_game()
	await _frames(5)
	var title := (load("res://scenes/title/title_screen.tscn") as PackedScene).instantiate() as TitleScreen
	root.add_child(title)
	current_scene = title
	await _frames(5)
	CharacterStore.active = {}
	title.settings.replay.pressed.emit()
	var intro: IntroCinematic = null
	for i in 120:
		await process_frame
		intro = current_scene as IntroCinematic
		if intro:
			break
	var went := intro != null and IntroCinematic.ending == "title"
	if intro:
		await _frames(10)
		intro.skip()
	for i in 300:
		await process_frame
		if current_scene is TitleScreen:
			break
	_check(went and current_scene is TitleScreen, "Replay Intro from the title: the intro plays (%s), and it comes back to the title (%s)" % [
		went, current_scene.name if current_scene else "-"])


## The game, just as it should be after the intro.
func _arrived(how: String) -> void:
	var game := current_scene
	var player := game.find_child("TestPlayer3D", true, false) as Node3D if game else null
	var cam := root.get_viewport().get_camera_3d()
	var hud := game.find_child("CombatHud", false, false) as CanvasLayer if game else null
	var mira: Node = _with_marker(game.get_node("Npcs").find_child("NPC_Mira", true, false)) if game else null      # (the outpost has a spawn marker of that name too)
	var sun := game.get_node_or_null("Sun") if game else null
	var shuttle := game.find_child("Shuttle_Hull", true, false) as Node3D if game else null
	var leftovers := root.find_children("*", "IntroCinematic", true, false).size() + (1 if root.find_child("IntroUI", true, false) else 0)
	var marker := String(mira.call("quest_marker")) if mira and mira.has_method("quest_marker") else "-"
	var ok := game != null and game.scene_file_path == IntroCinematic.GAME_SCENE and player != null and player.visible \
		and player.can_process() and player.global_position.distance_to(IntroCinematic.ARRIVAL) < 1.5 and cam != null and player.is_ancestor_of(cam) \
		and hud != null and hud.visible and marker == "available" and QuestLog.instance().is_available("welcome_to_ashfall") \
		and sun != null and float(sun.get("hour")) >= IntroCinematic.DUSK_HOUR - 0.01 and float(sun.get("hour")) < IntroCinematic.DUSK_HOUR + 0.4 \
		and String(sun.get("phase")) == "dusk" and shuttle != null and shuttle.visible \
		and leftovers == 0
	_check(ok, "%s: in the game, the player %.1f m from the ramp's foot (camera theirs: %s), the HUD up (%s), Mira's marker %s, the clock %.2f h (dusk: %.1f), the shuttle parked (%s), the intro gone (%d left)" % [
		how, player.global_position.distance_to(IntroCinematic.ARRIVAL) if player else -1.0, cam != null and player != null and player.is_ancestor_of(cam),
		hud.visible if hud else false, marker, float(sun.get("hour")) if sun else -1.0, IntroCinematic.DUSK_HOUR, shuttle.visible if shuttle else false, leftovers])


## The node under `n` (or `n`) that shows a quest marker (Npc3D).
func _with_marker(n: Node) -> Node:
	if n == null or n.has_method("quest_marker"):
		return n
	for c in n.find_children("*", "", true, false):
		if c.has_method("quest_marker"):
			return c
	return null


func _make() -> IntroCinematic:
	return (load(IntroCinematic.SCENE) as PackedScene).instantiate() as IntroCinematic


func _clear_game() -> void:
	if current_scene and is_instance_valid(current_scene):
		current_scene.queue_free()
	current_scene = null


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(cond: bool, what: String) -> void:
	_checks += 1
	print("[intro] %s %s" % ["  ok  " if cond else "  FAIL", what])
	if not cond:
		_ok = false
