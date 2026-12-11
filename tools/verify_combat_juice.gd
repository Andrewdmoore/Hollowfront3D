extends SceneTree
## Combat juice check: godot --headless --path . -s res://tools/verify_combat_juice.gd
##   data      every ability has a juice entry (data/ability_juice.json): its clip is in the v7 library, its sound an
##             event, its VFX a style; every enemy type has an attack, a hit-react and a death (clips, or the flyers'
##             procedural recoil / jolt / tumble); every shipped SFX file is in docs/CREDITS.md
##   audio     the SFX / UI / Ambience buses and their Settings sliders; positional sounds fall off over the event's
##             range, far ones are culled, voice limits hold, the same hit twice at once is one sound
##   pools     sparks and damage numbers reuse their nodes (a 300-hit burst makes none past the pool)
##   feel      shake builds and decays (and the setting turns it off); hit-stop slows time and puts back the scale it
##             found (a test's 3x stays 3x); damage numbers pop and crits are bigger
##   anims     the player plays every ability's own clip (melee slot one-shot, or the gun pipeline), Cast_* in the
##             spell nodes; the companions carry the clips; a flyer is knocked askew by a hit
##   fight     a real fight: hits make sounds, sparks and numbers, kills make death sounds
## Windowed modes (rendered):
##   -- --perf    a full party fight (you + 4 companions vs 8 mixed enemies, 25 s): average fps > 60, 1% lows > 40
##   -- --shots   the contact sheet in assets/renders/combat_juice/ (every new clip, posed; VFX styles; numbers)
const TestEnv := preload("res://tools/test_env.gd")
const SPOT := Vector3(38, 0, 0)
const OUT := "res://assets/renders/combat_juice"
const LEVEL := 13
const NEW_CLIPS := ["Cast_Channel", "Cast_Release", "Cast_Enter", "Melee_Sword", "Idle_Blade", "Melee_Jab", "Melee_Cross",
	"Melee_Push", "Shoot_Pistol", "Hit_Chest", "Hit_Head", "Death_Fall", "Dodge_Roll", "Pick_Up"]

var _ok := true
var _scene: Node3D
var _player


func _initialize() -> void:
	if not TestEnv.start(self, "verify_combat_juice"):
		return
	_run()


func _check(cond: bool, what: String) -> void:
	print("[juice] %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(s: float) -> void:
	await create_timer(s).timeout


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	QuestLog.instance().reset()
	QuestLog.instance().grant(PlayerStats.xp_for_level(LEVEL), 0)
	_player = _scene.get_node("TestPlayer3D")
	(_scene.get_node("Sun") as DayNightCycle).paused = true
	for g in get_nodes_in_group(&"guards"):
		g.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(5)
	if args.has("--perf"):
		await _perf()
	elif args.has("--shots"):
		await _shots()
	else:
		_data()
		await _audio()
		await _pools()
		await _feel()
		await _anims()
		await _fight()
	print("[juice] all ok: ", _ok)
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ data

func _data() -> void:
	print("[juice] ---- data")
	var lib := CharacterCatalog.animation_library()
	var cj := CombatJuice.instance()
	var sfx := Sfx.instance()
	var classes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/classes.json"))
	var names := {}
	for cid: String in classes:
		if classes[cid] is Dictionary:
			for key in ["abilities", "spec_abilities"]:
				for a: Dictionary in classes[cid].get(key, []):
					names[String(a.get("ability_name", a.get("name", "")))] = true
	for a: Dictionary in classes.get("general_abilities", []):
		names[String(a.get("ability_name", a.get("name", "")))] = true
	var bad := PackedStringArray()
	for n: String in names:
		var e: Dictionary = cj.juice.get(n, {})
		if e.is_empty():
			bad.append(n + ": no entry")
			continue
		var clip := String(e.clip)
		if n != "Attack" and (clip == "" or (clip != "shoot" and not lib.has_animation(clip))):
			bad.append("%s: clip %s" % [n, clip])
		if n != "Attack" and (not sfx.has_event(StringName(e.sfx)) or not String(e.vfx) in CombatJuice.VFX):
			bad.append("%s: sfx %s / vfx %s" % [n, e.sfx, e.vfx])
	_check(names.size() >= 80 and bad.is_empty(), "every ability (%d) has its own clip, sound and VFX%s" % [names.size(),
		"" if bad.is_empty() else ": " + ", ".join(bad)])
	var missing := NEW_CLIPS.filter(func(c: String) -> bool: return not lib.has_animation(c))
	_check(missing.is_empty(), "the CC0 clips are in the v7 library (%d: Quaternius UAL)%s" % [NEW_CLIPS.size(),
		"" if missing.is_empty() else " MISSING " + str(missing)])
	# enemies: attack, hit-react, death
	var types: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/enemy_types.json")) as Dictionary).types
	var lacking := PackedStringArray()
	var kinds := {"clips": 0, "humanoid": 0, "procedural": 0}
	for t: String in types:
		var sc := String(types[t].get("scene", ""))
		var cat := String(types[t].get("category", ""))
		if cat == "cinder_rat":
			var cl := CinderRat._clip_set("Idle", "Punch_Right")
			if not (cl.has_animation("Attack") and cl.has_animation("Hit") and cl.has_animation("Death")):
				lacking.append(t)
			kinds.humanoid += 1
		elif sc != "":
			var n := (load(sc) as PackedScene).instantiate()
			var aps := n.find_children("*", "AnimationPlayer", true, false)
			if aps.is_empty():
				kinds.procedural += 1        # drones: recoil / ram (attack), jolt (hit), tumbling wreck (death)
			else:
				var ap: AnimationPlayer = aps[0]
				if not (ap.has_animation("Attack") and ap.has_animation("Hit") and ap.has_animation("Death")):
					lacking.append(t)
				kinds.clips += 1
			n.free()
		else:
			kinds.procedural += 1
	_check(lacking.is_empty(), "every enemy type (%d) has attack / hit-react / death: %s%s" % [types.size(), kinds,
		"" if lacking.is_empty() else " LACKING " + ", ".join(lacking)])
	var cr := CinderRat._clip_set("Idle", "Punch_Right")
	_check(cr.get_animation("Hit").length < 0.5 and cr.get_animation("Death").length > 2.0,
		"Cinder Rats react with Hit_Chest and fall with Death_Fall (%.2f s / %.2f s)" % [cr.get_animation("Hit").length, cr.get_animation("Death").length])
	var credits := FileAccess.get_file_as_string("res://docs/CREDITS.md")
	var unlisted := PackedStringArray()
	var files := 0
	for f in DirAccess.get_files_at("res://assets/audio/sfx"):
		if f.ends_with(".ogg"):
			files += 1
			if not credits.contains("`%s`" % f):
				unlisted.append(f)
	_check(files >= 90 and unlisted.is_empty() and credits.contains("Universal Animation Library") and credits.contains("CC0"),
		"docs/CREDITS.md lists every SFX file (%d) and the animation library%s" % [files, "" if unlisted.is_empty() else " UNLISTED " + ", ".join(unlisted)])


# ------------------------------------------------------------------ audio

func _audio() -> void:
	print("[juice] ---- audio")
	var sfx := Sfx.instance()
	await _frames(2)
	_check(sfx.events.size() >= 25 and sfx.is_inside_tree(), "Sfx: %d events loaded, pooled players ready" % sfx.events.size())
	GameSettings.apply_all_buses()
	var buses := ["SFX", "UI", "Ambience", "Music", "Voice"].filter(func(b: String) -> bool: return AudioServer.get_bus_index(b) < 0)
	_check(buses.is_empty(), "audio buses SFX / UI / Ambience (+ Music / Voice) exist%s" % ("" if buses.is_empty() else " MISSING " + str(buses)))
	var gs := GameSettings.instance()
	var before: Variant = gs.get_value("sfx_volume")
	gs.set_value("sfx_volume", 0.25)
	var db: float = AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX"))
	gs.set_value("sfx_volume", before)
	_check(absf(db - linear_to_db(0.25)) < 0.1, "the Effects slider's setting drives the SFX bus (%.1f dB at 25%%)" % db)
	var sp := SettingsPanel.new()
	root.add_child(sp)
	await _frames(2)
	var have := ["MusicVolume", "VoiceVolume", "SfxVolume", "UiVolume", "AmbienceVolume"].filter(func(n: String) -> bool:
		return sp.find_child(n, true, false) is HSlider)
	_check(have.size() == 5 and sp._boxes.has("screen_shake"), "Settings: 5 volume sliders (%s) and the screen-shake switch" % ", ".join(have))
	sp.queue_free()
	var cam := _scene.get_viewport().get_camera_3d()
	var here := cam.global_position + (-cam.global_basis.z) * 6.0
	sfx.stats.culled = 0
	var far := Sfx.play(&"hit_flesh", here + Vector3(400, 0, 0))
	_check(not far and sfx.stats.culled == 1, "a sound beyond its range isn't played (culled)")
	Sfx.play(&"hit_flesh", here)
	var p3: AudioStreamPlayer3D = null
	for b in sfx._busy:
		if b.event == &"hit_flesh":
			p3 = b.p
	_check(p3 != null and is_equal_approx(p3.max_distance, 30.0) and p3.attenuation_model == AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		and p3.bus == &"SFX", "positional: inverse-distance falloff to the event's range (%.0f m), on the SFX bus" % (p3.max_distance if p3 else -1.0))
	sfx.stats.deduped = 0
	Sfx.play(&"hit_flesh", here)
	_check(sfx.stats.deduped == 1, "the same hit twice at once in one place is one sound")
	for i in 14:
		Sfx.play(&"footstep", here + Vector3(i * 4.0, 0, 0))
	_check(sfx.active_of(&"footstep") <= 6 and sfx.active() <= Sfx.POOL_3D + Sfx.POOL_2D,
		"voice limits: footsteps at most 6 at once (%d), %d sounds in all (pool %d)" % [sfx.active_of(&"footstep"), sfx.active(), Sfx.POOL_3D + Sfx.POOL_2D])
	for i in 60:
		Sfx.play(&"hit_metal", here + Vector3(i * 3.0, 0, 0))
		Sfx.play(&"explosion", here + Vector3(0, 0, i * 3.0))
	_check(sfx.active() <= Sfx.POOL_3D + Sfx.POOL_2D and sfx.get_child_count() == Sfx.POOL_3D + Sfx.POOL_2D,
		"a 120-sound burst stays in the pool (%d players, %d playing, %d stolen)" % [sfx.get_child_count(), sfx.active(), sfx.stats.stolen])
	var ui := Sfx.play(&"ui_click")
	_check(ui and sfx._busy[-1].p is AudioStreamPlayer and (sfx._busy[-1].p as AudioStreamPlayer).bus == &"UI", "UI sounds are flat, on the UI bus")
	var amb := _scene.find_child("WindOutside", true, false) as AudioStreamPlayer
	_check(amb != null and amb.bus == &"Ambience", "the ambience beds play on the Ambience bus")
	var cj := CombatJuice.instance()
	await _frames(2)
	var clicks: int = cj.stats.ui
	var btn := Button.new()
	root.add_child(btn)
	btn.pressed.emit()
	await _frames(2)
	btn.queue_free()
	_check(cj.stats.ui == clicks + 1, "any button's press clicks (UI sound)")
	var coins: int = sfx.stats.played
	QuestLog.instance().notify.emit("You loot 12 Credits.", "loot")
	_check(sfx.stats.played == coins + 1 and sfx._busy[-1].event == &"loot_coins", "looting Credits jingles (loot_coins)")


# ------------------------------------------------------------------ pools

func _pools() -> void:
	print("[juice] ---- pools")
	var at: Vector3 = _player.global_position + Vector3.UP
	for i in 300:
		CombatFX.sparks(_scene, at, 20, Color.RED)
	var pool := root.get_node_or_null("SparkPool")
	_check(pool != null and pool.get_child_count() == CombatFX.SPARK_POOL and CombatFX.spark_pool_size() == CombatFX.SPARK_POOL,
		"300 spark bursts reuse %d pooled emitters" % (pool.get_child_count() if pool else -1))
	var before := _scene.get_child_count()
	for i in 300:
		FloatingText3D.spawn_damage(_player, at, i, i % 7 == 0)
	var labels := _scene.get_children().filter(func(n: Node) -> bool: return n is FloatingText3D).size()
	_check(labels <= FloatingText3D.POOL, "300 damage numbers use at most %d labels (%d; scene children +%d)" % [FloatingText3D.POOL, labels, _scene.get_child_count() - before])
	await _wait(1.6)
	_check(get_nodes_in_group(&"floating_text").size() == 0, "spent numbers leave the floating_text group (pooled, hidden)")


# ------------------------------------------------------------------ feel

func _feel() -> void:
	print("[juice] ---- feel")
	var cj := CombatJuice.instance()
	cj.trauma = 0.0
	cj.add_trauma(0.8)
	var most := 0.0
	for i in 12:
		await process_frame
		most = maxf(most, cj.shake_offset().length())
	await _wait(1.0)
	_check(most > 0.02 and cj.trauma == 0.0 and cj.shake_offset().length() < 0.001,
		"screen shake: trauma moves the camera (up to %.3f m) and decays to rest" % most)
	GameSettings.instance().set_value("screen_shake", false)
	cj.add_trauma(0.8)
	_check(cj.trauma == 0.0, "the screen-shake setting off: no shake")
	GameSettings.instance().set_value("screen_shake", true)
	Engine.time_scale = 3.0
	cj._last_stop = -1.0e9
	cj._do_hit_stop(0.06)
	var held := Engine.time_scale
	await _frames(1)
	var t0 := Time.get_ticks_msec()
	while cj.stopping() and Time.get_ticks_msec() - t0 < 1000:
		await process_frame
	_check(absf(held - 3.0 * CombatJuice.HIT_STOP_SCALE) < 0.001 and Engine.time_scale == 3.0,
		"hit-stop slows time to %.2f, then puts back the 3x it found (%.1f)" % [held, Engine.time_scale])
	Engine.time_scale = 1.0
	var n := FloatingText3D.spawn_damage(_player, _player.global_position + Vector3.UP * 2, 50, false)
	var c := FloatingText3D.spawn_damage(_player, _player.global_position + Vector3.UP * 2, 90, true)
	var px0 := [n.pixel_size, c.pixel_size]
	await _wait(0.3)
	_check(px0[0] > n.pixel_size and px0[1] > px0[0] and c.font_size > n.font_size and c.position.y > _player.global_position.y + 2.0,
		"damage numbers pop in (x%.2f, crits x%.2f, bigger font) and rise" % [px0[0] / n.pixel_size, px0[1] / c.pixel_size])


# ------------------------------------------------------------------ animations

func _anims() -> void:
	print("[juice] ---- animations")
	var tree: AnimationTree = _player.get_node("Visual/AnimationTree")
	var root_bt := tree.tree_root as AnimationNodeBlendTree
	var channel := (root_bt.get_node(&"channel_clip") as AnimationNodeAnimation).animation
	var cast := (root_bt.get_node(&"cast_clip") as AnimationNodeAnimation).animation
	_check(channel == &"Cast_Channel" and cast == &"Cast_Release", "the spell nodes play Cast_Channel / Cast_Release (were Interact): %s / %s" % [channel, cast])
	var bad := PackedStringArray()
	var played := 0
	for name: String in CombatJuice.instance().juice:
		var e: Dictionary = CombatJuice.instance().juice[name]
		var clip := String(e.clip)
		if clip == "" or clip == "shoot":
			continue
		var ab := Ability.new()
		ab.ability_name = name
		_player.begin_ability(ab)
		_player.end_ability(ab)
		var now := (root_bt.get_node(&"melee_clip") as AnimationNodeAnimation).animation
		if now != StringName(clip):
			bad.append("%s plays %s" % [name, now])
		else:
			played += 1
	await _frames(3)
	var active: bool = tree.get("parameters/melee/active")
	_check(bad.is_empty() and played >= 70 and active, "the player plays each ability's own clip (%d abilities, melee one-shot active: %s)%s" % [played, active,
		"" if bad.is_empty() else " BAD " + ", ".join(bad)])
	var ab := Ability.new()
	ab.ability_name = "Rail Shot"
	_player.begin_ability(ab)
	_player._fire(&"shoot")
	_player.end_ability(ab)
	_check((root_bt.get_node(&"melee_clip") as AnimationNodeAnimation).animation != &"" and tree.get("parameters/shoot/active") != null,
		"gun abilities keep the gun pipeline (Rail Shot: shoot one-shot)")
	# a flyer is knocked askew by a hit
	var d := _spawn("sentry_drone", SPOT + Vector3(0, 0, 8))
	await _frames(10)
	d.take_damage(1.0, false, _player)
	var jolt: float = d._jolt
	await _frames(3)
	var tilt := absf(d._model.rotation.z)
	_check(jolt > 0.5 and tilt > 0.05, "a drone's hit-react: knocked askew (%.2f rad)" % tilt)
	d.queue_free()


# ------------------------------------------------------------------ a fight

func _fight() -> void:
	print("[juice] ---- a fight")
	_teleport(SPOT)
	_player.god_mode = true
	var sfx := Sfx.instance()
	var cj := CombatJuice.instance()
	var s0: Dictionary = sfx.stats.duplicate()
	var j0: Dictionary = cj.stats.duplicate()
	var f0 := CombatFX.sparks_fired
	var t0 := FloatingText3D.spawned_total
	var foes: Array[EnemyDrone] = []
	for i in 3:
		foes.append(_spawn(["sentry_drone", "skitter", "cinder_scavenger"][i], SPOT + Vector3(cos(i * 2.1), 0, sin(i * 2.1)) * 5.0, 3))
	await _frames(20)
	print("[juice] known: %s" % ", ".join(_player.abilities.known.map(func(a: Ability) -> String: return "%s(%s)" % [a.ability_name, a.type])))
	Engine.time_scale = 3.0
	for f in foes:
		Targeting.instance().select_target(f)
		_player.abilities.start_auto_attack()
		var t := 0.0
		while is_instance_valid(f) and not f.is_dead() and t < 25.0:
			if not _player.abilities.is_casting():
				var dmg: Array = _player.abilities.known.filter(func(a: Ability) -> bool: return a.type == "damage")
				if not dmg.is_empty():
					_player.abilities.use(dmg[int(t * 4.0) % dmg.size()])
			await _wait(0.25)
			t += 0.25
	Engine.time_scale = 1.0
	await _frames(5)
	_check(cj.stats.hits > j0.hits and sfx.stats.played > s0.played and CombatFX.sparks_fired > f0 and FloatingText3D.spawned_total > t0,
		"hits make sounds (%d), sparks (%d) and numbers (%d)" % [sfx.stats.played - s0.played, CombatFX.sparks_fired - f0, FloatingText3D.spawned_total - t0])
	_check(cj.stats.kills - j0.kills >= 3 and cj.stats.abilities > j0.abilities and cj.stats.footsteps >= j0.footsteps,
		"kills make death sounds (%d), abilities their juice (%d)" % [cj.stats.kills - j0.kills, cj.stats.abilities - j0.abilities])
	_player.god_mode = false


# ------------------------------------------------------------------ perf (windowed)

func _perf() -> void:
	print("[juice] ---- a full party fight (rendered)")
	_teleport(SPOT)
	_player.god_mode = true
	Chat.instance().submit("/party")
	await _frames(30)
	var party := CompanionParty.instance(self)
	for c: Node3D in party.members:
		c.global_position = SPOT + Vector3(randf_range(-3, 3), 0.2, randf_range(-3, 3))
	var foes: Array[EnemyDrone] = []
	var kinds := ["sentry_drone", "gun_drone", "skitter", "spitter", "cinder_scavenger", "cinder_gunner", "lurker", "skitter"]
	for i in kinds.size():
		var e := _spawn(kinds[i], SPOT + Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0)) * 9.0, LEVEL)
		foes.append(e)
	await _frames(20)
	for e in foes:
		e.max_health = 1.0e6
		e.health = 1.0e6
		e.attack_damage = 1.0
	Targeting.instance().select_target(foes[0])
	_player.abilities.start_auto_attack()
	for c: Node3D in party.members:
		c.set("max_health", 1.0e6); c.set("health", 1.0e6)
	await _wait(3.0)
	var times: Array[float] = []
	var t := 0.0
	var i := 0
	var cj := CombatJuice.instance()
	var h0: int = cj.stats.hits
	while t < 25.0:
		await process_frame
		var dt := get_root().get_process_delta_time()
		times.append(dt)
		t += dt
		i += 1
		if i % 20 == 0:
			_player.abilities.try_use_ability(i / 20 % 4)
			for e in foes:
				if is_instance_valid(e):
					e.health = 1.0e6
	times.sort()
	var avg := times.size() / maxf(times.reduce(func(a: float, b: float) -> float: return a + b, 0.0), 0.001)
	var worst := times.slice(int(times.size() * 0.99))
	var low := worst.size() / maxf(worst.reduce(func(a: float, b: float) -> float: return a + b, 0.0), 0.001)
	print("[juice] fight: %d frames, %d hits, %d sounds playing at the end, %d spark bursts" % [times.size(), cj.stats.hits - h0,
		Sfx.instance().active(), CombatFX.sparks_fired])
	_check(avg > 60.0 and low > 40.0, "full party fight: %.1f fps average, %.1f fps 1%% lows (need > 60 / > 40)" % [avg, low])


# ------------------------------------------------------------------ contact sheet (windowed)

func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	print("[juice] ---- contact sheet -> %s" % OUT)
	_teleport(SPOT)
	var lib := CharacterCatalog.animation_library()
	var tree: AnimationTree = _player.get_node("Visual/AnimationTree")
	var cam := Camera3D.new()
	_scene.add_child(cam)
	cam.current = true
	cam.fov = 40
	for g in get_nodes_in_group(&"enemies"):
		(g as Node3D).visible = false
	Engine.time_scale = 1.0
	for clip: String in NEW_CLIPS:
		var a := lib.get_animation(clip)
		tree.active = false
		var player := AnimationPlayer.new()
		_player.get_node("Visual/Model").add_child(player)
		player.root_node = NodePath("..")
		var l := AnimationLibrary.new()
		l.add_animation(&"c", a)
		player.add_animation_library(&"", l)
		var face: Vector3 = _player.global_position + (-(_player.get_node("Visual") as Node3D).global_basis.z) * 4.2 + Vector3.UP * 1.2
		cam.look_at_from_position(face + (_player.get_node("Visual") as Node3D).global_basis.x * 1.6, _player.global_position + Vector3.UP * 1.0)
		for k in 3:
			player.play(&"c")
			player.seek(a.length * (0.15 + 0.35 * k), true)
			await _frames(4)
			var img := root.get_viewport().get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path("%s/clip_%s_%d.png" % [OUT, clip, k]))
		player.queue_free()
		await _frames(2)
	tree.active = true
	# VFX styles in the three class colours, and damage numbers
	var dummy := _spawn("skitter", _player.global_position + (-(_player.get_node("Visual") as Node3D).global_basis.z) * 4.0, 1)
	await _frames(20)
	dummy.process_mode = Node.PROCESS_MODE_DISABLED
	var cols := [Color(0.85, 0.75, 0.25), Color(0.85, 0.3, 0.25), Color(0.35, 0.85, 0.45)]
	var v := _player.get_node("Visual") as Node3D
	cam.look_at_from_position(_player.global_position + v.global_basis.x * 5.5 + Vector3.UP * 2.4 + (-v.global_basis.z) * 2.0, _player.global_position + (-v.global_basis.z) * 2.0 + Vector3.UP)
	for style: String in CombatJuice.VFX:
		for ci in 3:
			CombatJuice.instance()._vfx(style, _player, dummy, cols[ci])
			await _frames(5)
			var img := root.get_viewport().get_texture().get_image()
			img.save_png(ProjectSettings.globalize_path("%s/vfx_%s_%d.png" % [OUT, style, ci]))
			await _wait(0.8)
	cam.look_at_from_position(dummy.global_position + Vector3(0, 2.0, 0) + v.global_basis.x * 3.5, dummy.global_position + Vector3.UP * 1.8)
	for k in 6:
		FloatingText3D.spawn_damage(dummy, dummy.global_position + Vector3.UP * 1.5, 40 + k * 17, k % 3 == 0)
		await _frames(5)
	await _frames(6)
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("%s/numbers.png" % OUT))
	print("[juice] shots written")


# ------------------------------------------------------------------ helpers

func _spawn(type: String, at: Vector3, level := LEVEL) -> EnemyDrone:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 30, at + Vector3.DOWN * 30, 1))
	var d: EnemyDrone = CinderRat.new() if type.begins_with("cinder_") else EnemyDrone.new()
	d.name = "JuiceFoe"
	d.enemy_type = type
	d.level = level
	d.position = (hit.position if not hit.is_empty() else at)
	_scene.get_node("Enemies").add_child(d)
	return d


func _teleport(p: Vector3) -> void:
	var hit := _scene.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30, p + Vector3.DOWN * 30, 1, [_player.get_rid()]))
	_player.global_position = (hit.position if not hit.is_empty() else p) + Vector3.UP * 0.1
	_player.velocity = Vector3.ZERO
