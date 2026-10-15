class_name EnemySpawnPoint
extends Node3D
## Keeps `count` enemies of `enemy_type` alive around this point (ported from the 2D spawn_point.gd): each slot
## respawns `respawn_time` seconds after its enemy dies. Positions are scattered within `radius` and dropped onto the
## ground below (place the point high above uneven terrain).

const WORLD_LAYER := 1

@export var enemy_type := "sentry_drone"
@export var count := 1
@export var radius := 0.0
@export var level_override := 0
@export var respawn_time := 30.0
## How far each enemy wanders from where it spawned (0 = the type default, enemy_types.json wander_radius). Roaming
## solo mobs use a large one.
@export var wander_radius := 0.0

var drones: Array = []


func _ready() -> void:
	add_to_group(&"enemy_camp")     # minimap / zone map
	drones.resize(count)
	await get_tree().physics_frame
	for i in count:
		_spawn_slot(i)


func _spawn_slot(index: int) -> void:
	var drone := EnemyDrone.new()
	drone.name = "%s_%s_%d" % [name, enemy_type, index + 1]
	drone.enemy_type = enemy_type
	drone.level = level_override
	drone.wander_radius = wander_radius
	drone.camp = self
	var angle := TAU * (index + randf() * 0.6) / maxf(count, 1)
	var offset := Vector3(cos(angle), 0, sin(angle)) * (radius * randf_range(0.4, 1.0) if radius > 0.0 else 0.0)
	var p := global_position + offset
	var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 80.0, WORLD_LAYER))
	if not hit.is_empty():
		p = hit.position
	drone.position = p
	drone.died.connect(_on_died.bind(index))
	drones[index] = drone
	get_parent().add_child(drone)


func _on_died(_drone: EnemyDrone, index: int) -> void:
	drones[index] = null
	if respawn_time <= 0.0 or not is_inside_tree():
		return
	await get_tree().create_timer(respawn_time).timeout
	if is_inside_tree():
		_spawn_slot(index)


func alive_count() -> int:
	return drones.filter(func(d: Variant) -> bool: return d != null and is_instance_valid(d)).size()
