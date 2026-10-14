class_name AbsorbShield
extends RefCounted
## An absorb shield on one character (ported from the 2D player.gd shield_current / apply_absorb_shield()): soaks up
## to `amount` incoming damage (after damage reduction) for `remaining` seconds; a new shield replaces the old one, as
## 2D. While up, a translucent bubble surrounds its owner. The owner calls process(delta) every frame and passes
## incoming damage through absorb().

var amount := 0.0
var remaining := 0.0
var _owner: Node3D
var _bubble: MeshInstance3D


func _init(owner: Node3D) -> void:
	_owner = owner


func is_active() -> bool:
	return amount > 0.0 and remaining > 0.0


func apply(value: float, duration: float, height := 1.0) -> void:
	amount = value
	remaining = duration
	if _bubble == null or not is_instance_valid(_bubble):
		_bubble = CombatFX.shield_bubble(_owner, height)
	_bubble.visible = true


func process(delta: float) -> void:
	if remaining <= 0.0:
		return
	remaining -= delta
	if remaining <= 0.0 or amount <= 0.0:
		clear()


## Takes what it can of `damage`; returns the rest (what reaches health). Shows the absorbed amount.
func absorb(damage: float) -> float:
	if not is_active() or damage <= 0.0:
		return damage
	var soaked := minf(amount, damage)
	amount -= soaked
	if soaked > 0.0:
		var at: Vector3 = _owner.call("aim_point") if _owner.has_method("aim_point") else _owner.global_position + Vector3.UP * 1.3
		FloatingText3D.spawn_text(_owner, at + Vector3.UP * 0.8, "Absorbed %d" % roundi(soaked), Color(0.5, 0.82, 1.0))
	if amount <= 0.0:
		clear()
	return damage - soaked


func clear() -> void:
	amount = 0.0
	remaining = 0.0
	if _bubble and is_instance_valid(_bubble):
		_bubble.visible = false
