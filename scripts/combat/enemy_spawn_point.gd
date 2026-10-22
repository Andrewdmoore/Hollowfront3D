class_name EnemySpawnPoint
extends Node3D
## Keeps `count` enemies of `enemy_type` alive around this point (ported from the 2D spawn_point.gd): each slot
## respawns respawn_delay() seconds after its enemy dies (the type's timer unless the point sets its own). Positions are scattered within `radius` and dropped onto the
## ground below (place the point high above uneven terrain). The class comes from the type (create_enemy: CinderRat for
## the humanoid Cinder Rats); patrol_points (world positions) make each Rat walk that route while idle.

const WORLD_LAYER := 1

@export var enemy_type := "sentry_drone"
@export var count := 1
@export var radius := 0.0
@export var level_override := 0
## Seconds before a dead slot respawns: < 0 = the type's respawn_time (enemy_types.json; 30 s without one), 0 = never.
@export var respawn_time := -1.0
## How far each enemy wanders from where it spawned (0 = the type default, enemy_types.json wander_radius). Roaming
## solo mobs use a large one.
@export var wander_radius := 0.0
## Cinder Rats: a route walked in a loop while idle (world positions; empty = wander).
@export var patrol_points: Array[Vector3] = []

var drones: Array = []


func _ready() -> void:
	add_to_group(&"enemy_camp")     # minimap / zone map
	drones.resize(count)
	await get_tree().physics_frame
	for i in patrol_points.size():
		patrol_points[i] = _ground_below(patrol_points[i])      # (given high, like the spawn point itself)
	for i in count:
		_spawn_slot(i)


## The first ground under `p` (p itself if there's none).
func _ground_below(p: Vector3) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 80.0, WORLD_LAYER))
	return hit.position if not hit.is_empty() else p


func _spawn_slot(index: int) -> void:
	var drone := create_enemy(enemy_type)
	if drone is CinderRat and not patrol_points.is_empty():
		(drone as CinderRat).patrol_points = patrol_points
	drone.name = "%s_%s_%d" % [name, enemy_type, index + 1]
	drone.enemy_type = enemy_type
	drone.level = level_override
	drone.wander_radius = wander_radius
	drone.camp = self
	var angle := TAU * (index + randf() * 0.6) / maxf(count, 1)
	var offset := Vector3(cos(angle), 0, sin(angle)) * (radius * randf_range(0.4, 1.0) if radius > 0.0 else 0.0)
	drone.position = _ground_below(global_position + offset)
	drone.died.connect(_on_died.bind(index))
	drones[index] = drone
	get_parent().add_child(drone)


## A new enemy of `type` (not yet in the tree): the class its locomotion needs.
static func create_enemy(type: String) -> EnemyDrone:
	var e: EnemyDrone = CinderRat.new() if String(EnemyTypes.get_enemy_data(type).get("locomotion", "")) == "humanoid" else EnemyDrone.new()
	e.enemy_type = type
	return e


## Seconds a dead slot waits to respawn (0 = never).
func respawn_delay() -> float:
	if respawn_time >= 0.0:
		return respawn_time
	return float(EnemyTypes.get_enemy_data(enemy_type).get("respawn_time", 30.0))


func _on_died(_drone: EnemyDrone, index: int) -> void:
	drones[index] = null
	var wait := respawn_delay()
	if wait <= 0.0 or not is_inside_tree():
		return
	await get_tree().create_timer(wait).timeout
	if is_inside_tree():
		_spawn_slot(index)


func alive_count() -> int:
	return drones.filter(func(d: Variant) -> bool: return d != null and is_instance_valid(d)).size()
