class_name RepairDrone
extends EnemyDrone
## Containment Warden K-7's maintenance drones (WardenK7Fight): they drop in through the ceiling hatches, fly down to a
## spot beside the Warden (hovering at its height: in reach of a blade) and channel a Repair Beam at it (a cast bar over them and in the target frame) -- every beam
## that completes gives the Warden back HEAL of its health. They never attack. Interrupt the beam (any interrupting
## ability: a few seconds' lockout) or shoot them down: they're fragile.

const HEAL := 0.015
const STAND_OFF := 4.5
## How fast it comes down from its hatch (m/s).
const DESCEND := 3.5

var warden: EnemyDrone
var beams := 0
var _beam_fx := 0.0
var _angle := 0.0


func _ready() -> void:
	super()
	held = true
	cast = {"name": "Repair Beam", "time": 3.0}
	loot_roll = func() -> Dictionary: return {}
	_angle = randf() * TAU


## The spot it holds: STAND_OFF from the Warden, on its own side.
func post() -> Vector3:
	if warden == null or not is_instance_valid(warden):
		return global_position
	return warden.global_position + Vector3(cos(_angle), 0.0, sin(_angle)) * STAND_OFF


func _tick_swing_clock(delta: float) -> void:
	if warden == null or not is_instance_valid(warden) or warden.is_dead():
		_cancel_cast()
		return
	_swing_cd = maxf(_swing_cd - delta, 0.0)
	# down from the hatch to the Warden's floor (the hover ray only looks 6 m down: from the ceiling it never found the
	# floor, and the drones hung out of a melee fighter's reach)
	if global_position.y > warden.global_position.y + 0.05:
		global_position.y = move_toward(global_position.y, warden.global_position.y, DESCEND * delta)
	var spot := post()
	if _flat(global_position, spot) > 1.0:
		steer_to(spot, move_speed)
		face_point(spot, delta)
		return
	steer_to(global_position, 0.0)
	face_point(warden.global_position, delta)
	if is_controlled() and _freeze_timer > 0.0:
		_cancel_cast()
		return
	if not _casting:
		if _swing_cd > 0.0:
			return                                   # locked out after an interrupt
		_casting = true
		_cast_elapsed = 0.0
		_update_cast_bar()
		return
	_cast_elapsed += delta
	_update_cast_bar()
	_beam_fx -= delta
	if _beam_fx <= 0.0:
		_beam_fx = 0.2
		CombatFX.tracer(get_tree().current_scene, muzzle_point(), warden.aim_point(), Color(0.35, 1.0, 0.55), 0.05, 0.22)
	if _cast_elapsed >= float(cast.time):
		_casting = false
		_update_cast_bar()
		beams += 1
		var amount := warden.max_health * HEAL
		warden.health = minf(warden.health + amount, warden.max_health)
		warden.call("_update_bar")
		FloatingText3D.spawn_heal(warden, warden.aim_point() + Vector3.UP * 1.0, amount)
		Chat.instance().combat("%s repairs %s for %.0f." % [enemy_name, warden.enemy_name, amount])
