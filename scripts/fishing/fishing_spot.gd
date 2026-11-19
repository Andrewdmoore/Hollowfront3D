class_name FishingSpot
extends Node3D
## Pip's radioactive-green pool, fishable (Angling; the 2D project's fishing_spot.gd + the casting half of
## fishing_panel.gd). It finds its water mesh (water_mesh, in the zone model) and sits on the surface's middle: an
## interactable (F when it's the nearest thing in reach, or a right-click on the water) with a pick area over the
## water. Fishing needs Angling (Pip teaches it) and a rod in the Tool slot (Angling.rod()).
##   cast     the player turns to the water, holds the rod (its catalog model, in its rarity's look) and casts
##            (placeholder clips: Sword_Slash, then Idle_Sword held); the bobber flies out on its line in an arc
##   wait     the bobber floats, bobbing, rings spreading; a bite comes after Angling.bite_wait() seconds
##   bite     it dips under three times, a splash of green water and a plunk; then the catch minigame
##            (FishingMinigame, its difficulty the rolled catch's): caught -> Angling.land() (bags, XP, log, quests),
##            the bobber pulled in, the catch's name rising over the water; escaped -> nothing
## Moving, jumping, taking damage, casting an ability or Esc in the minigame ends it ("You reel in your line.").
## The Tank Wraith (the she_rises quest, with Writhing Bait on the hook): a vast glowing shape circles under the
## surface while you wait, the bite is a surge, the fight the legendary preset; caught, she breaches the surface once.
## Pip (in reach of the pool) reacts to catches over his head (data/fishing.json pip).
## Tests: rng / wait_override, begin(player), stage, minigame.

enum Stage { IDLE, CASTING, WAITING, BITE, REELING, LANDED }

const CAST_TIME := 0.75
const FLIGHT_TIME := 0.55
const BITE_TIME := 0.8
const LANDED_TIME := 1.4
## How far out past the rim the bobber lands (m, along the way the player faces).
const CAST_REACH := 1.4
## The player may drift this far (flat m) from where they cast before the line comes in.
const MOVE_TOLERANCE := 0.35
const LINE_SEGMENTS := 10
const POOL_GREEN := Color(0.45, 1.0, 0.3)

@export var water_mesh := "Pool_Water"
@export var display_name := "Pip's Pool"
## Which catches come here (data/fishing.json catches' "pool", default "pips_pool"; Outpost-42's Arboretum pond:
## "arboretum_pond"). No water_mesh: the spot keeps the centre and radius it was given (O42Places sets them).
@export var pool := "pips_pool"

## Interaction's fields (an interactable): F reaches it within interact_range of the rim (interact_distance()).
var npc_id := "PipsPool"
var interact_range := 2.0
var conversation_range := 6.0
## F reaches the pool only when no NPC is in reach (Pip stands at its rim: F by him talks to him).
var low_priority := true
var centre := Vector3.ZERO
var radius := 2.0
var stage := Stage.IDLE
var rng := RandomNumberGenerator.new()
## > 0: every bite comes after exactly this many seconds (tests).
var wait_override := -1.0
var minigame: FishingMinigame
## The catch on the line (a data/fishing.json entry) and the last landing's result (Angling.land()).
var pending: Dictionary = {}
var last_result: Dictionary = {}
var wraith := false

static var _active: FishingSpot

var _player: Node3D
var _stand := Vector3.ZERO
var _health := 0.0
var _timer := 0.0
var _bob := Vector3.ZERO
var _bobber: Node3D
var _bobber_glow: OmniLight3D
var _line: Array[MeshInstance3D] = []
var _hint: Label3D
var _shadow: Node3D
var _wraith_segs: Array[MeshInstance3D] = []
var _wraith_mat: StandardMaterial3D
var _audio: AudioStreamPlayer3D
var _flash: OmniLight3D
var _sounds := {}


## Is the player in the catch minigame (Space reels, it doesn't jump; the player stands still)?
static func reeling() -> bool:
	return _active != null and is_instance_valid(_active) and _active.stage == Stage.REELING


## The spot the player is fishing at (null: not fishing).
static func active() -> FishingSpot:
	return _active if _active != null and is_instance_valid(_active) and _active.stage != Stage.IDLE else null


func _ready() -> void:
	add_to_group(&"interactable")
	add_to_group(&"fishing_spots")
	rng.randomize()
	if water_mesh != "":
		_find_water()
	else:
		global_position = centre
	var area := Area3D.new()                     # a right-click on the water picks the pool (Targeting.pick_any)
	area.name = "PickArea"
	area.collision_layer = Targeting.PICK_LAYER
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 0.3
	cs.shape = cyl
	cs.position.y = 0.1
	area.add_child(cs)
	add_child(area)
	_hint = Label3D.new()
	_hint.name = "Hint"
	_hint.text = "[F] Fish"
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.font_size = 26
	_hint.outline_size = 8
	_hint.modulate = Color(0.75, 1.0, 0.7)
	_hint.position.y = 1.1
	_hint.no_depth_test = true
	_hint.visible = false
	add_child(_hint)
	_build_bobber()
	_build_shadow()
	_audio = AudioStreamPlayer3D.new()
	_audio.name = "Splash"
	_audio.unit_size = 6.0
	_audio.top_level = true
	add_child(_audio)
	_flash = OmniLight3D.new()
	_flash.light_color = POOL_GREEN
	_flash.light_energy = 0.0
	_flash.omni_range = radius * 2.5
	_flash.shadow_enabled = true                 # (it reaches the Main Hall: no light through its wall)
	_flash.visible = false
	_flash.position.y = 0.4
	add_child(_flash)
	minigame = FishingMinigame.new()
	minigame.name = "FishingMinigame"
	add_child(minigame)
	minigame.caught.connect(_on_caught)
	minigame.escaped.connect(_on_escaped)


## Sits on the water mesh's surface, its middle; radius from its size.
func _find_water() -> void:
	var root := get_tree().current_scene if get_tree().current_scene else get_parent()
	var mi := root.find_child(water_mesh, true, false) as MeshInstance3D if root else null
	if mi == null:
		mi = get_parent().find_child(water_mesh, true, false) as MeshInstance3D
	if mi == null:
		push_warning("FishingSpot: no %s mesh: fishing at the spot's own position" % water_mesh)
		centre = global_position
		return
	var box := mi.global_transform * mi.get_aabb()
	centre = Vector3(box.get_center().x, box.end.y, box.get_center().z)
	radius = minf(box.size.x, box.size.z) * 0.5
	global_position = centre


## Interaction: how far the player is from fishing here (from the rim; the pool's middle is far from its edge).
func interact_distance(from: Node3D) -> float:
	var d := Vector2(from.global_position.x - centre.x, from.global_position.z - centre.z).length()
	return maxf(d - radius, 0.0) + 1.0


func in_reach(from: Node3D) -> bool:
	return interact_distance(from) <= interact_range + 1.0


## F / right-click: cast (or, while fishing, reel the line back in).
func interact() -> void:
	var player := Interaction.instance().get_player()
	if player == null:
		return
	if stage != Stage.IDLE:
		if stage != Stage.REELING:
			cancel("You reel in your line.")
		return
	begin(player)


## Starts a cast from `player` (false, with the reason in the chat, when it can't).
func begin(player: Node3D) -> bool:
	var ql := QuestLog.instance()
	if stage != Stage.IDLE or (active() != null and active() != self):
		return false
	if not Angling.knows():
		ql.notify.emit("A strange green pool... maybe someone nearby knows more. (Talk to Pip.)", "system")
		return false
	if Angling.rod() == null:
		ql.notify.emit("Equip a fishing rod in your Tool slot to fish." if Angling.has_any_rod()
			else "You need a fishing rod. Pip might have a spare.", "system")
		return false
	if player.has_method("is_dead") and player.is_dead():
		return false
	if not in_reach(player):
		ql.notify.emit("Get closer to the water.", "system")
		return false
	_player = player
	_active = self
	_stand = player.global_position
	_health = float(player.get("health")) if player.get("health") != null else 0.0
	wraith = Angling.wraith_ready() and pool == "pips_pool"
	_bob = _cast_point(player)
	if player.has_method("face_point"):
		player.face_point(_bob)
	if player.has_method("hold_rod"):
		player.hold_rod(Angling.rod())
	if player.has_method("fishing_pose"):
		player.fishing_pose("cast")
	_set_bobber_colour()
	stage = Stage.CASTING
	_timer = CAST_TIME
	_hint.visible = false
	return true


## Ends the fishing (the line comes in; nothing caught).
func cancel(reason := "") -> void:
	if stage == Stage.IDLE:
		return
	if reason != "":
		QuestLog.instance().notify.emit(reason, "system")
	minigame.stop()
	_finish()


func _finish() -> void:
	stage = Stage.IDLE
	pending = {}
	_bobber.visible = false
	for s in _line:
		s.visible = false
	_shadow.visible = false
	if _player and is_instance_valid(_player):
		if _player.has_method("fishing_pose"):
			_player.fishing_pose("")
		if _player.has_method("release_rod"):
			_player.release_rod()
	if _active == self:
		_active = null
	_player = null


## Where the bobber lands: CAST_REACH out past the rim along the way the player faces (when that's water), else
## towards the middle; never closer than 0.35 m to the rim.
func _cast_point(player: Node3D) -> Vector3:
	var p := Vector2(player.global_position.x, player.global_position.z)
	var c := Vector2(centre.x, centre.z)
	var to_c := (c - p).normalized() if p.distance_to(c) > 0.01 else Vector2.RIGHT
	var face := to_c
	var vis := player.get_node_or_null(^"Visual") as Node3D
	if vis:
		var f := -vis.global_basis.z
		var f2 := Vector2(f.x, f.z).normalized()
		if f2.dot(to_c) > cos(deg_to_rad(70.0)):
			face = f2
	var out := p + face * (maxf(p.distance_to(c) - radius, 0.0) + CAST_REACH)
	out = c + (out - c).limit_length(radius - 0.35)
	return Vector3(out.x, centre.y, out.y)


func bobber_position() -> Vector3:
	return _bobber.global_position


func _process(delta: float) -> void:
	_refresh_hint()
	if _flash.light_energy > 0.0:
		_flash.light_energy = maxf(_flash.light_energy - delta * 3.0, 0.0)
	_flash.visible = _flash.light_energy > 0.0
	if _shadow.visible:
		_swim(Time.get_ticks_msec() / 1000.0)
	if stage == Stage.IDLE:
		return
	if _player == null or not is_instance_valid(_player):
		_finish()
		return
	if _broken_off():
		cancel("You reel in your line.")
		return
	_timer -= delta
	var t := Time.get_ticks_msec() / 1000.0
	match stage:
		Stage.CASTING:
			var tip := _rod_tip()
			if _timer <= FLIGHT_TIME:                      # the bobber's out: an arc from the rod tip to the water
				var k := clampf(1.0 - _timer / FLIGHT_TIME, 0.0, 1.0)
				_bobber.visible = true
				_bobber.global_position = tip.lerp(_bob, k) + Vector3.UP * sin(k * PI) * 1.2
			if _timer <= 0.0:
				_bobber.global_position = _bob
				_ring(_bob, 0.5)
				_play("plip")
				stage = Stage.WAITING
				var w := Angling.bite_wait(wraith)
				_timer = wait_override if wait_override > 0.0 else rng.randf_range(w.x, w.y)
				if _player.has_method("fishing_pose"):
					_player.fishing_pose("wait")
				_shadow.visible = wraith
				if wraith:
					_pip_say("wraith_rise")
		Stage.WAITING:
			_bobber.global_position = _bob + Vector3.UP * sin(t * 2.4) * 0.012
			if wraith:
				var a := t * 0.9
				_shadow.global_position = centre + Vector3(cos(a), 0.0, sin(a)) * radius * 0.45 + Vector3.DOWN * 0.22
				_shadow.rotation = Vector3(0.0, PI - a, 0.0)          # (head first, round the pool)
			if _timer <= 0.0:
				_bite()
		Stage.BITE:
			var k := 1.0 - _timer / BITE_TIME
			_bobber.global_position = _bob + Vector3.DOWN * (0.07 * maxf(sin(k * PI * 6.0), 0.0) + (0.04 if wraith else 0.0))
			if _timer <= 0.0:
				stage = Stage.REELING
				_bobber.global_position = _bob + Vector3.DOWN * 0.03
				if _player.has_method("fishing_pose"):
					_player.fishing_pose("reel")
				minigame.start(pending, Angling.zone_size())
		Stage.REELING:
			_bobber.global_position = _bob + Vector3(sin(t * 9.0) * 0.05, -0.03 + sin(t * 13.0) * 0.02, cos(t * 7.0) * 0.05)
		Stage.LANDED:
			var k := clampf(1.0 - _timer / 0.45, 0.0, 1.0)
			_bobber.global_position = _bob.lerp(_rod_tip(), k) + Vector3.UP * sin(k * PI) * 0.6
			if _timer <= -(LANDED_TIME - 0.45):
				_finish()
				return
	_draw_line()


## The line breaks off: the player moved, jumped, got hit, died, cast something or left.
func _broken_off() -> bool:
	if stage == Stage.LANDED:
		return false
	var p := _player.global_position
	if Vector2(p.x - _stand.x, p.z - _stand.z).length() > MOVE_TOLERANCE or p.y - _stand.y > 0.25:
		return true
	if _player.has_method("is_dead") and _player.is_dead():
		return true
	var h = _player.get("health")
	if h != null and float(h) < _health - 0.01:
		return true
	if h != null:
		_health = maxf(_health, float(h))
	var ab = _player.get("abilities")
	return ab != null and ab.has_method("is_casting") and ab.is_casting()


func _bite() -> void:
	stage = Stage.BITE
	_timer = BITE_TIME
	pending = Angling.catch_entry(Angling.WRAITH) if wraith else Angling.roll(rng, -1, pool)
	_splash(_bob, 2.2 if wraith else 1.0)
	_play("surge" if wraith else "bite")
	if wraith:
		_flash.light_energy = 3.0
	if _player.has_method("fishing_pose"):
		_player.fishing_pose("hook")


func _on_caught() -> void:
	if stage != Stage.REELING:
		return
	var c := pending
	last_result = Angling.land(c)
	stage = Stage.LANDED
	_timer = 0.45
	_splash(_bob, 1.4)
	_play("catch")
	if _player and _player.has_method("fishing_pose"):
		_player.fishing_pose("hook")
	var col: Color = Item.RARITY_COLORS.get(Item.rarity_from(String(c.get("rarity", "standard_issue"))), Color.WHITE)
	var ql := QuestLog.instance()
	if not last_result.stored:
		minigame.show_result("YOUR BAGS ARE FULL", UIKit.HEALTH_ENEMY)
		return
	var lvl_text := "Angling %d: %.0f/%.0f" % [Angling.level(), Angling.xp(), Angling.threshold()] if Angling.level() < Angling.max_level() else "Angling %d" % Angling.level()
	if String(c.id) == Angling.WRAITH:
		_breach()
		minigame.show_result("★ TANK WRAITH ★", col, 4.0)
		ql.notify.emit("★ LEGENDARY CATCH: Tank Wraith! ★ +%.0f Angling XP (%s). Return to Pip." % [float(last_result.xp), lvl_text], "loot")
		_pip_say("wraith_caught")
	else:
		minigame.show_result("CAUGHT!  %s" % String(c.name).to_upper(), col)
		_rise_label(String(c.name), col)
		ql.notify.emit("%s: %s! +%.0f Angling XP (%s)" % ["NEW CATCH" if last_result.new else "Caught",
			String(c.name), float(last_result.xp), lvl_text], "loot")
		_react(c)
	ql._queue_save()


func _on_escaped() -> void:
	if stage != Stage.REELING:
		return
	minigame.show_result("THE TANK WRAITH SLIPS AWAY" if wraith else "IT GOT AWAY", UIKit.HEALTH_ENEMY)
	QuestLog.instance().notify.emit("The Tank Wraith escaped! She's still down there... cast again." if wraith
		else "The fish got away!", "system")
	_pip_say("wraith_escape" if wraith else "escape")
	_finish()


## Pip's reaction to a landed catch (first ever, a new log entry, junk, salvage, a lore find, a rare one, a level).
func _react(c: Dictionary) -> void:
	if int(last_result.get("levels", 0)) > 0:
		_pip_say("level_up")
	elif Angling.log_size() == 1 and Angling.caught(String(c.id)) == 1:
		_pip_say("first_catch")
	elif String(c.rarity) == "reclaimed":
		_pip_say("rare", String(c.name))
	elif String(c.kind) in ["junk", "salvage", "lore"]:
		_pip_say(String(c.kind))
	elif last_result.new:
		_pip_say("new_entry")


## A line of Pip's (data/fishing.json pip.<key>), over his head and in Say, when he's near the pool.
func _pip_say(key: String, catch_name := "") -> String:
	var pip: Dictionary = Angling.data().get("pip", {})
	var lines: Array = pip.get(key, [])
	if lines.is_empty():
		return ""
	var npc: Node3D = null
	for n in get_tree().get_nodes_in_group(&"interactable"):
		if String(n.get("npc_id")) == "NPC_Pip":
			npc = n
	if npc == null or npc.global_position.distance_to(centre) > float(pip.get("say_range", 30.0)):
		return ""
	var text := String(lines[rng.randi() % lines.size()]).replace("{name}", catch_name).replace("{level}", str(Angling.level()))
	Chat.instance().post(Chat.message("say", text, String(npc.get("display_name")), "npc:NPC_Pip"))
	return text


func _rod_tip() -> Vector3:
	if _player and _player.has_method("rod_tip"):
		return _player.rod_tip()
	return _player.global_position + Vector3.UP * 1.4 if _player else centre


func _refresh_hint() -> void:
	var p := Interaction.instance().get_player()
	_hint.visible = stage == Stage.IDLE and p != null and Angling.knows() and in_reach(p) and not Interaction.instance().dialogue_active
	if _hint.visible:
		_hint.global_position = _cast_point(p) + Vector3.UP * 0.9


# ------------------------------------------------------------------ the look
func _build_bobber() -> void:
	_bobber = Node3D.new()
	_bobber.name = "Bobber"
	_bobber.top_level = true
	_bobber.visible = false
	add_child(_bobber)
	var top := StandardMaterial3D.new()
	top.albedo_color = Color(0.85, 0.18, 0.12)
	top.roughness = 0.5
	var low := StandardMaterial3D.new()
	low.albedo_color = Color(0.9, 0.9, 0.86)
	low.roughness = 0.6
	for spec in [[top, 0.025], [low, -0.012]]:
		var s := SphereMesh.new()
		s.radius = 0.035
		s.height = 0.06
		s.radial_segments = 10
		s.rings = 5
		s.material = spec[0]
		var mi := MeshInstance3D.new()
		mi.mesh = s
		mi.position.y = spec[1]
		mi.scale = Vector3(1.0, 0.8, 1.0)
		_bobber.add_child(mi)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.033
	ring.outer_radius = 0.042
	ring.rings = 12
	ring.ring_segments = 6
	var gm := StandardMaterial3D.new()
	gm.emission_enabled = true
	gm.albedo_color = POOL_GREEN * 0.4
	gm.emission = POOL_GREEN
	gm.emission_energy_multiplier = 4.0
	ring.material = gm
	var rmi := MeshInstance3D.new()
	rmi.name = "Glow"
	rmi.mesh = ring
	rmi.position.y = 0.006
	_bobber.add_child(rmi)
	var stem := CylinderMesh.new()
	stem.top_radius = 0.006
	stem.bottom_radius = 0.006
	stem.height = 0.05
	stem.material = top
	var smi := MeshInstance3D.new()
	smi.mesh = stem
	smi.position.y = 0.065
	_bobber.add_child(smi)
	_bobber_glow = OmniLight3D.new()
	_bobber_glow.light_color = POOL_GREEN
	_bobber_glow.light_energy = 0.5
	_bobber_glow.omni_range = 0.9
	_bobber.add_child(_bobber_glow)
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.82, 0.92, 0.88, 0.75)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0022
	cm.bottom_radius = 0.0022
	cm.height = 1.0
	cm.radial_segments = 4
	cm.rings = 1
	cm.material = lm
	for i in LINE_SEGMENTS:
		var seg := MeshInstance3D.new()
		seg.name = "Line_%d" % i
		seg.mesh = cm
		seg.top_level = true
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		seg.visible = false
		add_child(seg)
		_line.append(seg)


## The bobber's glow: the rod's lure colour (the Lucky Lure's gold), else the pool's green.
func _set_bobber_colour() -> void:
	var lc: Array = Angling.rod_bonus(Angling.rod()).get("lure_color", [])
	var c := Color(lc[0], lc[1], lc[2]) if lc.size() >= 3 else POOL_GREEN
	var glow := _bobber.get_node("Glow") as MeshInstance3D
	var m := (glow.mesh as TorusMesh).material as StandardMaterial3D
	m.emission = c
	m.albedo_color = c * 0.4
	_bobber_glow.light_color = c


## The line: rod tip to bobber, sagging a little while slack, taut while reeling.
func _draw_line() -> void:
	var a := _rod_tip()
	var b := _bobber.global_position
	var sag := 0.0 if stage in [Stage.REELING, Stage.BITE] else 0.25
	var pts: Array[Vector3] = []
	for i in LINE_SEGMENTS + 1:
		var k := float(i) / LINE_SEGMENTS
		pts.append(a.lerp(b, k) + Vector3.DOWN * sag * 4.0 * k * (1.0 - k))
	for i in LINE_SEGMENTS:
		var seg := _line[i]
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var seg_len := p0.distance_to(p1)
		seg.visible = _bobber.visible and seg_len > 0.001
		if not seg.visible:
			continue
		var up := (p1 - p0) / seg_len
		var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		seg.global_transform = Transform3D(Basis(side, up * seg_len, side.cross(up)), (p0 + p1) * 0.5)


## The Tank Wraith: a long glowing serpent -- a tapering chain of segments with two bright eyes -- that swims in a
## wave (_swim(): every frame while she's shown); under the surface while you wait, out of it when she breaches.
const WRAITH_SEGMENTS := 10
const WRAITH_SPACING := 0.3


func _build_shadow() -> void:
	_shadow = Node3D.new()
	_shadow.name = "WraithShadow"
	_shadow.top_level = true
	_shadow.visible = false
	add_child(_shadow)
	_wraith_mat = StandardMaterial3D.new()
	_wraith_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wraith_mat.albedo_color = Color(0.3, 0.75, 0.3, 0.5)
	_wraith_mat.emission_enabled = true
	_wraith_mat.emission = Color(0.5, 1.0, 0.4)
	_wraith_mat.emission_energy_multiplier = 1.6
	_wraith_mat.roughness = 0.25
	for i in WRAITH_SEGMENTS:
		var k := float(i) / (WRAITH_SEGMENTS - 1)
		var sm := SphereMesh.new()
		sm.radius = lerpf(0.3, 0.06, k)
		sm.height = sm.radius * 2.0
		sm.radial_segments = 10
		sm.rings = 6
		sm.material = _wraith_mat
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.scale = Vector3(1.0, 0.75, 1.35)
		mi.position = Vector3(0, 0, WRAITH_SPACING * i)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shadow.add_child(mi)
		_wraith_segs.append(mi)
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = Color(1.0, 1.0, 0.75)
	for x in [-0.13, 0.13]:
		var em := SphereMesh.new()
		em.radius = 0.045
		em.height = 0.09
		em.material = eye
		var e := MeshInstance3D.new()
		e.mesh = em
		e.position = Vector3(x, 0.1, -0.2)
		_wraith_segs[0].add_child(e)


## The body's wave (segment i follows the head's sway, later and wider towards the tail).
func _swim(t: float) -> void:
	for i in _wraith_segs.size():
		var k := float(i) / (WRAITH_SEGMENTS - 1)
		_wraith_segs[i].position = Vector3(sin(t * 4.0 - i * 0.7) * 0.18 * k, sin(t * 2.5 - i * 0.5) * 0.04, WRAITH_SPACING * i)


## She breaches: an arc up out of the middle of the pool and back in, a splash where she leaves and where she lands,
## a flash of green.
func _breach() -> void:
	_shadow.visible = true
	var dir := Vector3(cos(rng.randf() * TAU), 0.0, sin(rng.randf() * TAU)).normalized()
	var a := centre - dir * radius * 0.7 + Vector3.DOWN * 0.4
	var b := centre + dir * radius * 0.7 + Vector3.DOWN * 0.4
	_wraith_mat.albedo_color.a = 0.85
	_splash(a + Vector3.UP * 0.4, 2.0)
	var tw := _shadow.create_tween()
	tw.tween_method(func(k: float) -> void:
		var p := a.lerp(b, k) + Vector3.UP * 4.0 * k * (1.0 - k) * 1.9
		var ahead := a.lerp(b, k + 0.02) + Vector3.UP * 4.0 * (k + 0.02) * (0.98 - k) * 1.9
		_shadow.global_position = p
		_shadow.look_at(ahead, Vector3.UP), 0.0, 1.0, 1.3)          # (head first: -Z)
	tw.tween_callback(func() -> void:
		_shadow.visible = false
		_wraith_mat.albedo_color.a = 0.5
		_splash(b + Vector3.UP * 0.4, 3.0))
	_flash.light_energy = 4.0


## A splash of green droplets and a spreading ring at `at` (`size` 1 = a fish's).
func _splash(at: Vector3, size: float) -> void:
	var p := CPUParticles3D.new()
	p.top_level = true
	p.one_shot = true
	p.emitting = false
	p.amount = int(18 * size)
	p.lifetime = 0.7
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = 1.4 * sqrt(size)
	p.initial_velocity_max = 2.6 * sqrt(size)
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var s := SphereMesh.new()
	s.radius = 0.018
	s.height = 0.036
	s.radial_segments = 4
	s.rings = 2
	var m := StandardMaterial3D.new()
	m.albedo_color = POOL_GREEN * 0.6
	m.emission_enabled = true
	m.emission = POOL_GREEN
	m.emission_energy_multiplier = 1.5
	s.material = m
	p.mesh = s
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)
	_ring(at, size)


func _ring(at: Vector3, size: float) -> void:
	var r := MeshInstance3D.new()
	r.top_level = true
	var t := TorusMesh.new()
	t.inner_radius = 0.1
	t.outer_radius = 0.13
	t.rings = 20
	t.ring_segments = 3
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.7, 1.0, 0.6, 0.6)
	t.material = m
	r.mesh = t
	add_child(r)
	r.global_position = at + Vector3.UP * 0.005
	r.scale = Vector3(1.0, 0.2, 1.0)
	var tw := r.create_tween()
	tw.tween_property(r, "scale", Vector3(4.0 * size, 0.2, 4.0 * size), 0.9)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.9)
	tw.tween_callback(r.queue_free)


## The catch's name rising off the water.
func _rise_label(text: String, col: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 40
	l.outline_size = 10
	l.modulate = col.lightened(0.2)
	l.no_depth_test = true
	l.top_level = true
	add_child(l)
	l.global_position = _bob + Vector3.UP * 0.4
	var tw := l.create_tween()
	tw.tween_property(l, "global_position", _bob + Vector3.UP * 1.6, 1.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.8).set_delay(0.6)
	tw.tween_callback(l.queue_free)


# ------------------------------------------------------------------ sounds
func _play(kind: String) -> void:
	if not _sounds.has(kind):
		_sounds[kind] = make_sound(kind)
	_audio.stream = _sounds[kind]
	_audio.global_position = _bob
	_audio.play()


## Synthesised: "plip" (the bobber lands), "bite" (a plunk and a splash), "surge" (the Wraith: a deep rush),
## "catch" (a splash out of the water).
static func make_sound(kind: String) -> AudioStreamWAV:
	var rate := 22050
	var secs: float = {"plip": 0.25, "bite": 0.6, "surge": 1.4, "catch": 0.7}.get(kind, 0.5)
	var n := int(rate * secs)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = hash(kind)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var v := 0.0
		match kind:
			"plip":                                       # a little drop: a falling blip
				phase += TAU * lerpf(1400.0, 500.0, t / secs) / rate
				v = sin(phase) * 0.3 * exp(-t * 18.0)
			"bite":                                       # the plunk, then water
				phase += TAU * lerpf(420.0, 120.0, minf(t / 0.12, 1.0)) / rate
				v = sin(phase) * 0.55 * exp(-t * 14.0)
				lp = lerpf(lp, rng2.randf_range(-1.0, 1.0), 0.35)
				v += lp * 0.5 * exp(-maxf(t - 0.05, 0.0) * 6.0) * minf(t * 30.0, 1.0)
			"surge":                                      # a deep rush building and breaking
				phase += TAU * lerpf(55.0, 35.0, t / secs) / rate
				lp = lerpf(lp, rng2.randf_range(-1.0, 1.0), 0.12)
				var env := sin(PI * t / secs)
				v = (sin(phase) * 0.45 + lp * 0.9) * env
			_:                                            # the catch: a bright splash
				lp = lerpf(lp, rng2.randf_range(-1.0, 1.0), 0.5)
				v = lp * 0.7 * exp(-t * 5.0) * minf(t * 40.0, 1.0)
				v += sin(TAU * 900.0 * t) * 0.08 * exp(-t * 20.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
