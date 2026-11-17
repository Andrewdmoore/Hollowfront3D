class_name ScrapTurret
extends Node3D
## Field Engineering's Deployable Turret (Professions.deploy_turret): a squat scrap turret beside the player that turns
## to the nearest living enemy within Professions.TURRET_RANGE and shoots it every TURRET_INTERVAL s (a tracer, the
## player as the damage source, so the kill is theirs) for `life` seconds, then folds away. Group "turrets".

var life := 30.0
var owner_player: Node3D
var shots := 0
var _cool := 0.4
var _head: Node3D


func _ready() -> void:
	add_to_group(&"turrets")
	var model: Node3D = Professions.prop("deployable_turret")
	if model == null:
		model = MeshInstance3D.new()
		var m := CylinderMesh.new()
		m.top_radius = 0.18
		m.bottom_radius = 0.28
		m.height = 0.7
		(model as MeshInstance3D).mesh = m
		model.position.y = 0.35
	add_child(model)
	_head = model


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	_cool -= delta
	var target := _nearest()
	if target == null:
		return
	var to := target.global_position - global_position
	to.y = 0.0
	if to.length() > 0.01:
		_head.rotation.y = atan2(to.x, to.z)
	if _cool <= 0.0:
		_cool = Professions.TURRET_INTERVAL
		shots += 1
		target.take_damage(Professions.TURRET_DAMAGE, false, owner_player if is_instance_valid(owner_player) else self)
		CombatFX.tracer(get_parent(), global_position + Vector3.UP * 0.6, target.global_position + Vector3.UP * 0.5, Color(1.0, 0.7, 0.3))


func _nearest() -> Node3D:
	var best: Node3D = null
	var bd := Professions.TURRET_RANGE
	for e in get_tree().get_nodes_in_group(&"enemies"):
		if not (e is Node3D) or not e.has_method("take_damage") or (e.has_method("is_dead") and e.is_dead()):
			continue
		var d := (e as Node3D).global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = e
	return best
