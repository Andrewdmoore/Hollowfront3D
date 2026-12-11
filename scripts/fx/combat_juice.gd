class_name CombatJuice
extends Node
## Combat feel (game-feel / audio-design skills): one node that answers combat events with sound, particles, screen
## shake and hit-stop, so the fight code only says what happened.
##   CombatJuice.ability(system, ability, target)   an ability went off: its sound and its VFX in the class colour
##                                                  (data/ability_juice.json; the clip is the caster's: begin_ability)
##   CombatJuice.hit(target, amount, crit, source)  something was hit: the hit sound (metal on drones), crit thump;
##                                                  the player's own crits shake and hit-stop
##   CombatJuice.killed(enemy, by_player)           a death: its sound; the player's kills shake and hit-stop
##   CombatJuice.player_hurt(player, amount)        the player was hit: the hurt sound and a shake by the share lost
##   CombatJuice.footstep(body)                     a foot came down (the player / companions: stride by distance)
## Plus, on its own: UI sounds (every button's press, windows opening and closing), loot (coins / items) and the
## level-up sting, from QuestLog.notify.
## Shake: trauma (0..1) decays at TRAUMA_DECAY/s; the camera's h/v offsets move by MAX_SHAKE * trauma^2 on smooth
## noise (small hits barely register, big ones read). Hit-stop: Engine.time_scale drops to HIT_STOP_SCALE of what it
## was for a few real-time milliseconds, then is put back (tests running at Engine.time_scale = 4 keep their speed);
## at most one per HIT_STOP_GAP s. GameSettings "screen_shake" off turns both off (accessibility).

const TRAUMA_DECAY := 1.8
const MAX_SHAKE := Vector2(0.22, 0.16)          # camera h / v offset (m) at trauma 1
const SHAKE_FREQ := 22.0
const HIT_STOP_SCALE := 0.06
const HIT_STOP_CRIT := 0.045
const HIT_STOP_KILL := 0.07
const HIT_STOP_GAP := 0.25
const DATA := "res://data/ability_juice.json"
## VFX styles (data/ability_juice.json vfx).
const VFX := ["muzzle", "muzzle_big", "slash", "nova", "spell", "heal", "shield", "buff", "dash", "beam", "ground"]

static var _instance: CombatJuice
## Off: abilities make no VFX (perf bisecting: verify_combat_juice --perf --no-vfx).
static var vfx_enabled := true

var trauma := 0.0
var stats := {"abilities": 0, "hits": 0, "kills": 0, "hit_stops": 0, "shakes": 0, "footsteps": 0, "ui": 0}
var juice: Dictionary = {}                      # ability name -> {clip, sfx, vfx}
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()          # (its own: sounds never move the game's seeded rolls)
var _t := 0.0
var _stop_until := 0                            # usec (real time)
var _stop_saved := 1.0
var _last_stop := -1.0e9
var _cam: Camera3D
var _cam_base := Vector2.ZERO


static func instance() -> CombatJuice:
	if _instance == null or not is_instance_valid(_instance):
		_instance = CombatJuice.new()
		_instance.name = "CombatJuice"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)
	return _instance


## The juice entry of ability `ability_name` ({} if none).
static func entry(ability_name: String) -> Dictionary:
	return instance().juice.get(ability_name, {})


func _init() -> void:
	_noise.frequency = 1.0
	_noise.seed = 7
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else null
	if d is Dictionary:
		juice = (d as Dictionary).get("abilities", {})


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100                      # after the camera rig has placed the camera
	get_tree().node_added.connect(_on_node_added)
	QuestLog.instance().notify.connect(_on_notify)


static func shake_on() -> bool:
	return GameSettings.instance().get_bool("screen_shake")


# ------------------------------------------------------------------ events

static func ability(system: Node, ab: Ability, target: Node) -> void:
	var me := instance()
	var caster := system.get("caster") as Node3D
	if caster == null or not caster.is_inside_tree():
		return
	var e: Dictionary = me.juice.get(ab.ability_name, {})
	if e.is_empty() or String(e.get("vfx", "")) == "":
		return
	me.stats.abilities += 1
	Sfx.play(StringName(e.sfx), caster)
	if vfx_enabled:
		me._vfx(String(e.vfx), caster, target as Node3D, class_color(caster, ab))


static func hit(target: Node, amount: float, is_crit: bool, source: Node) -> void:
	if target == null or not (target is Node3D) or not target.is_inside_tree():
		return
	var me := instance()
	me.stats.hits += 1
	var metal := String(target.get("enemy_type")) != "" and \
		String(EnemyTypes.get_enemy_data(String(target.get("enemy_type"))).get("category", "")) == "drone"
	Sfx.play(&"hit_metal" if metal else &"hit_flesh", target)
	if is_crit:
		Sfx.play(&"hit_crit", target)
	if source != null and source.is_in_group(&"player"):
		if is_crit:
			me.add_trauma(0.32)
			me.hit_stop(HIT_STOP_CRIT)
		else:
			me.add_trauma(0.09)
	elif not metal and me._rng.randf() < 0.35:
		Sfx.play(&"hurt_creature", target)


static func killed(enemy: Node3D, by_player: bool, by_me := false) -> void:
	var me := instance()
	me.stats.kills += 1
	var cat := String(EnemyTypes.get_enemy_data(String(enemy.get("enemy_type"))).get("category", ""))
	Sfx.play(&"death_drone" if cat == "drone" else &"death_creature", enemy.global_position)
	if by_me:
		me.add_trauma(0.4)
		me.hit_stop(HIT_STOP_KILL)
	elif by_player:
		me.add_trauma(0.12)


static func player_hurt(player: Node3D, amount: float, max_health: float) -> void:
	var me := instance()
	Sfx.play(&"hurt_player", player)
	me.add_trauma(clampf(0.12 + 2.2 * amount / maxf(max_health, 1.0), 0.0, 0.6))


static func footstep(body: Node3D, louder := 0.0) -> void:
	instance().stats.footsteps += 1
	Sfx.play(&"footstep", body.global_position, louder)


static func enemy_attack(enemy: Node3D) -> void:
	var cat := String(EnemyTypes.get_enemy_data(String(enemy.get("enemy_type"))).get("category", ""))
	if cat == "drone":
		Sfx.play(&"shot_enemy", enemy)
	elif cat == "cinder_rat":
		Sfx.play(&"swing", enemy)
	else:
		Sfx.play(&"attack_creature", enemy)


## The class colour of the caster (data/classes.json color), else the ability's icon colour.
static func class_color(caster: Node, ab: Ability = null) -> Color:
	var st: Variant = caster.get("stats")
	if st != null and st.get("class_data") is Dictionary:
		var c: Array = (st.get("class_data") as Dictionary).get("color", [])
		if c.size() >= 3:
			return Color(c[0], c[1], c[2])
	return ab.icon_color if ab else Color(1.0, 0.75, 0.3)


# ------------------------------------------------------------------ shake + hit-stop

func add_trauma(amount: float) -> void:
	if not shake_on():
		return
	trauma = minf(trauma + amount, 1.0)
	stats.shakes += 1


func hit_stop(seconds: float) -> void:
	if not shake_on() or DisplayServer.get_name() == "headless":
		return                                          # (headless: tests time fights; the verify calls it itself)
	_do_hit_stop(seconds)


func _do_hit_stop(seconds: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_stop < HIT_STOP_GAP or _stop_until > 0:
		return
	_last_stop = now
	_stop_saved = Engine.time_scale
	Engine.time_scale = _stop_saved * HIT_STOP_SCALE
	_stop_until = Time.get_ticks_usec() + int(seconds * 1.0e6)
	stats.hit_stops += 1


## True while a hit-stop holds time.
func stopping() -> bool:
	return _stop_until > 0


func _process(delta: float) -> void:
	if _stop_until > 0 and Time.get_ticks_usec() >= _stop_until:
		_stop_until = 0
		Engine.time_scale = _stop_saved
	var real := delta / maxf(Engine.time_scale, 0.0001) if _stop_until > 0 else delta
	_t += real
	var cam := get_viewport().get_camera_3d()
	if cam != _cam:
		if _cam and is_instance_valid(_cam):
			_cam.h_offset = _cam_base.x
			_cam.v_offset = _cam_base.y
		_cam = cam
		_cam_base = Vector2(cam.h_offset, cam.v_offset) if cam else Vector2.ZERO
	if _cam == null:
		return
	trauma = maxf(trauma - TRAUMA_DECAY * real, 0.0)
	var s := trauma * trauma
	# (simplex noise mostly stays within +-0.5: doubled, clamped, it uses the whole range)
	_cam.h_offset = _cam_base.x + MAX_SHAKE.x * s * clampf(2.0 * _noise.get_noise_2d(_t * SHAKE_FREQ, 0.0), -1.0, 1.0)
	_cam.v_offset = _cam_base.y + MAX_SHAKE.y * s * clampf(2.0 * _noise.get_noise_2d(0.0, _t * SHAKE_FREQ), -1.0, 1.0)


## Camera offset now (verify).
func shake_offset() -> Vector2:
	return Vector2(_cam.h_offset, _cam.v_offset) - _cam_base if _cam and is_instance_valid(_cam) else Vector2.ZERO


# ------------------------------------------------------------------ VFX (pooled sparks + the shared effects)

func _vfx(style: String, caster: Node3D, target: Node3D, c: Color) -> void:
	var scene := caster.get_tree().current_scene       # (this node may not be in the tree yet: added deferred)
	var at := caster.global_position
	var fwd := -caster.global_basis.z
	var muzzle: Vector3 = caster.call("muzzle_position") if caster.has_method("muzzle_position") else at + Vector3.UP * 1.3
	var hand: Vector3 = caster.call("cast_hand_position") if caster.has_method("cast_hand_position") else muzzle
	var to := at + fwd * 3.0 + Vector3.UP
	if target and is_instance_valid(target) and target.is_inside_tree():
		to = target.call("aim_point") if target.has_method("aim_point") else target.global_position + Vector3.UP
	var hot := c.lerp(Color.WHITE, 0.05)
	match style:
		"muzzle":
			CombatFX.sparks(scene, muzzle, 10, hot, 3.0, 0.18, 1.7)
		"muzzle_big":
			CombatFX.sparks(scene, muzzle, 22, hot, 5.0, 0.22, 1.7)
			CombatFX.sparks(scene, to, 18, c, 4.0, 0.4, 1.7)
		"slash":
			for i in 3:
				var side := caster.global_basis.x * (float(i) - 1.0) * 0.45
				CombatFX.sparks(scene, at + fwd * 1.2 + side + Vector3.UP * (1.1 + 0.15 * i), 12, hot, 3.0, 0.3, 1.7)
		"nova":
			CombatFX.shockwave(scene, at + Vector3.UP * 0.1, 5.0, c)
			CombatFX.sparks(scene, at + Vector3.UP * 0.6, 40, hot, 6.5, 0.5, 1.7)
		"spell":
			CombatFX.sparks(scene, hand, 16, hot, 1.6, 0.35, 1.7)
			CombatFX.sparks(scene, to, 20, c, 3.5, 0.45, 1.7)
		"heal":
			CombatFX.sparks(scene, to + Vector3.DOWN * 0.6, 26, Color(0.6, 1.0, 0.7, 1.7).lerp(c, 0.4), 2.2, 0.8)
		"shield":
			CombatFX.sparks(scene, to, 28, c.lerp(Color(0.6, 0.85, 1.0, 1.7), 0.5), 2.6, 0.6)
		"buff":
			CombatFX.shockwave(scene, at + Vector3.UP * 0.05, 1.8, c)
			CombatFX.sparks(scene, at + Vector3.UP * 1.0, 24, hot, 2.4, 0.7, 1.7)
		"dash":
			CombatFX.sparks(scene, at + Vector3.UP * 0.4, 24, hot, 3.5, 0.4, 1.7)
			CombatFX.sparks(scene, to, 20, c, 4.5, 0.4, 1.7)
		"beam":
			CombatFX.tracer(scene, hand, to, hot, 0.06, 0.18)
			CombatFX.sparks(scene, to, 18, c, 3.5, 0.4, 1.7)
		"ground":
			CombatFX.sparks(scene, at + fwd * 1.5 + Vector3.UP * 0.1, 18, hot, 2.0, 0.5, 1.7)


# ------------------------------------------------------------------ UI / loot / level sounds

func _on_node_added(n: Node) -> void:
	if n is BaseButton and not (n as BaseButton).has_meta(&"silent"):
		(n as BaseButton).pressed.connect(_ui_click, CONNECT_DEFERRED)
	elif n is Control and n.name == "Panel" and n.get_parent() is CanvasLayer:
		(n as Control).visibility_changed.connect(_window_shown.bind(n))


func _ui_click() -> void:
	stats.ui += 1
	Sfx.play(&"ui_click")


func _window_shown(p: Control) -> void:
	if not is_instance_valid(p) or UIWindow.of(p) == null:
		return
	stats.ui += 1
	Sfx.play(&"ui_open" if p.visible else &"ui_close")


func _on_notify(text: String, kind: String) -> void:
	if kind == "loot":
		Sfx.play(&"loot_coins" if text.contains("Credits") else &"loot_item")
	elif text.begins_with("You reached level"):
		Sfx.play(&"level_up")
	elif kind == "error":
		Sfx.play(&"ui_error")
