class_name Targeting
extends Node
## Current hostile target (ported from the 2D target_system.gd): select / clear / Tab-cycle (nearest first, then
## round-robin), dropped when invalid or further than MAX_TARGET_RANGE. 3D addition: pick() raycasts from the
## camera through a screen point onto the "enemies" collision layer (left-click select, right-click attack), and
## pick_any() also finds NPCs / terminals ("interactable") and lootable corpses ("loot") through their bodies / pick
## areas on PICK_LAYER. A selected NPC is a friendly target: shown in the target frame, never attacked (is_hostile()).
## Access: Targeting.instance() (created on first use, works in tool runs too).

signal target_changed(target: Node)

## Collision layer bit the enemies sit on (value 4 = layer 3); pick() rays only hit this.
const ENEMY_LAYER := 4
## Collision layer bit (value 8 = layer 4) of the click areas on NPCs, terminals and lootable corpses (Area3Ds, no mask).
const PICK_LAYER := 8
## Sticky target is dropped beyond this distance from the player (a leash, not an ability range).
const MAX_TARGET_RANGE := 80.0
## Tab only cycles through enemies within this distance.
const CYCLE_RANGE := 45.0

static var _instance: Targeting

var current_target: Node = null


static func instance() -> Targeting:
	if _instance == null or not is_instance_valid(_instance):
		_instance = Targeting.new()
		_instance.name = "Targeting"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)
	return _instance


func _process(_delta: float) -> void:
	if current_target == null:
		return
	if not is_instance_valid(current_target) or (current_target.has_method("is_dead") and current_target.is_dead()):
		clear_target()
		return
	var player := _player()
	if player and player.global_position.distance_to((current_target as Node3D).global_position) > MAX_TARGET_RANGE:
		clear_target()


func select_target(enemy: Node) -> void:
	if current_target == enemy:
		return
	_unwatch()
	current_target = enemy
	if enemy:
		enemy.tree_exiting.connect(_on_target_gone, CONNECT_ONE_SHOT)     # never hold a freed node
	target_changed.emit(current_target)


func clear_target() -> void:
	if current_target == null:
		return
	_unwatch()
	current_target = null
	target_changed.emit(null)


func _on_target_gone() -> void:
	current_target = null
	target_changed.emit(null)


func _unwatch() -> void:
	if current_target and is_instance_valid(current_target) and current_target.tree_exiting.is_connected(_on_target_gone):
		current_target.tree_exiting.disconnect(_on_target_gone)


## Nearest live enemy first; if the current target is in the list, the next one after it (as 2D).
func cycle_target(from_position: Vector3) -> void:
	var enemies := (Engine.get_main_loop() as SceneTree).get_nodes_in_group(&"enemies").filter(func(e: Node) -> bool:
		return is_instance_valid(e) and not (e.has_method("is_dead") and e.is_dead()) \
				and from_position.distance_to((e as Node3D).global_position) <= CYCLE_RANGE)
	if enemies.is_empty():
		clear_target()
		return
	enemies.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return from_position.distance_to(a.global_position) < from_position.distance_to(b.global_position))
	if current_target == null or not enemies.has(current_target):
		select_target(enemies[0])
		return
	select_target(enemies[(enemies.find(current_target) + 1) % enemies.size()])


## True if `node` is something to fight (a live enemy), false for NPCs and nothing.
static func is_hostile(node: Variant) -> bool:
	return node != null and is_instance_valid(node) and node is Node and (node as Node).is_in_group(&"enemies")


## The enemy, NPC / terminal or lootable corpse under `screen_point` (viewport pixels), nearest first, or null.
## The world (layer 1) blocks the ray, so nothing is picked through walls or the ground.
func pick_any(camera: Camera3D, screen_point: Vector2) -> Node:
	if camera == null:
		return null
	var from := camera.project_ray_origin(screen_point)
	var to := from + camera.project_ray_normal(screen_point) * 200.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | ENEMY_LAYER | PICK_LAYER)
	q.collide_with_areas = true
	var space := camera.get_world_3d().direct_space_state
	var player := _player()
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	for i in 6:                       # step through areas that aren't pick areas (quest triggers, interiors...)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return null
		var c := hit.collider as CollisionObject3D
		if c == null:
			return null
		if c is Area3D and (c.collision_layer & PICK_LAYER) == 0:
			q.exclude = q.exclude + [c.get_rid()]
			continue
		if not (c is Area3D) and (c.collision_layer & (ENEMY_LAYER | PICK_LAYER)) == 0:
			return null           # the world (NPC bodies are on the world layer and PICK_LAYER)
		var n: Node = c
		while n and not (n.is_in_group(&"enemies") or n.is_in_group(&"interactable") or n.is_in_group(&"loot")):
			n = n.get_parent()
		return n
	return null


## The enemy under `screen_point` (viewport pixels), or null.
func pick(camera: Camera3D, screen_point: Vector2) -> Node:
	if camera == null:
		return null
	var from := camera.project_ray_origin(screen_point)
	var to := from + camera.project_ray_normal(screen_point) * 200.0
	var q := PhysicsRayQueryParameters3D.create(from, to, ENEMY_LAYER)
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var n := hit.collider as Node
	while n and not n.is_in_group(&"enemies"):
		n = n.get_parent()
	return n


func _player() -> Node3D:
	return (Engine.get_main_loop() as SceneTree).get_first_node_in_group(&"player") as Node3D
