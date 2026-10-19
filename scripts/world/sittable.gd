class_name Sittable
extends Node3D
## A place to sit (data/seats.json, found in the furniture by tools/build_seats.gd; tools/build_outpost_test.gd puts one
## on each): the node's origin is the seat surface, its -Z the way the sitter faces. kind: stool / booth / bench / ledge /
## crate -- all sat on with the chair pose (hips on the seat, thighs forward, shins down); the floor pose is /sit with
## no seat near (the player's own).
## F (Interaction: an interactable with a short range) or a right-click (a small pick area on the seat) walks the player
## to it and sits them down, snapped to the seat; moving or jumping stands them up. One occupant at a time; a seated NPC
## (roster pose "sit") takes the seat under it when the scene starts.

const PICK_RADIUS := 0.32

@export_enum("stool", "booth", "bench", "ledge", "crate") var kind := "bench"
@export var seat_id := ""
## The floor spot (world) a sitter walks up to and is put back on when getting up (data/seats.json "stand").
@export var stand_pos := Vector3.ZERO

var npc_id := ""
var display_name := "Seat"
var interact_range := 1.3
var conversation_range := 99.0
## who sits here (null = free)
var occupant: Node3D
var _hint: Label3D
var _claim_frames := 60
var _stand_grounded := false
var _surfaced := false
## the seat point is checked against the furniture's surface once: buried in it by more than this (m), it's raised
## onto it (data/seats.json takes a mesh's island top, which can sit under the collision surface: the pool ledge did by
## 11 cm). Never lowered: a booth's cushion has no collision, and its seat point is on the cushion.
const SURFACE_CHECK := 0.3


func _ready() -> void:
	npc_id = "seat_" + seat_id
	add_to_group(&"sittable")
	add_to_group(&"interactable")
	var pick := Area3D.new()
	pick.name = "Pick"
	pick.collision_layer = Targeting.PICK_LAYER
	pick.collision_mask = 0
	pick.monitoring = false
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = PICK_RADIUS
	cs.shape = sphere
	cs.position = Vector3.UP * 0.22
	pick.add_child(cs)
	add_child(pick)
	_hint = Label3D.new()
	_hint.no_depth_test = true          # (over the world: never cut by the wall or rock next to it; shown up close only)
	_hint.render_priority = 10
	_hint.name = "Hint"
	_hint.text = "[F] Sit"
	_hint.position.y = 0.75
	_hint.font_size = 24
	_hint.outline_size = 10
	_hint.pixel_size = 0.004
	_hint.modulate = Color(0.85, 0.95, 1.0)
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.visible = false
	add_child(_hint)


func _process(_delta: float) -> void:
	if not _surfaced and Engine.get_physics_frames() > 2:
		_surfaced = true
		_onto_surface()
	if _claim_frames > 0:                     # (the NPCs spawn at runtime too: look for a seated one for a moment)
		_claim_frames -= 1
		if is_free():
			_claim_seated_npc()
	var player := Interaction.instance().get_player()
	if player == null:
		return
	interact_range = 1.3 if is_free() or occupant == player else 0.0
	_hint.visible = is_free() and Interaction.flat_distance(self, player) <= interact_range \
		and absf(player.global_position.y - global_position.y) < 1.4 and not Interaction.instance().dialogue_active 		and player.get("seat") == null          # (sat down already: the seats beside it don't offer themselves)


func is_free() -> bool:
	return occupant == null or not is_instance_valid(occupant)


## Raises the seat point onto the furniture's collision surface if it's inside it (a ray down from above; sitters'
## bodies -- a seated NPC, the player -- don't count).
func _onto_surface() -> void:
	var space := get_world_3d().direct_space_state
	var top := global_position + Vector3.UP * SURFACE_CHECK
	var skip: Array[RID] = []
	for i in 4:
		var q := PhysicsRayQueryParameters3D.create(top, global_position + Vector3.DOWN * 0.05, 1)
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return
		var c := hit.collider as Node
		var body := c is CharacterBody3D or (c != null and (c.get_parent() is Npc3D or c.is_in_group(&"allies")))
		if body:
			skip.append(hit.rid)
			continue
		var y: float = (hit.position as Vector3).y
		if y > global_position.y + 0.005:
			global_position.y = y
		return


## Where a sitter stands to sit down / ends up after getting up: stand_pos dropped onto the floor under it (seats.json
## gives it at the seat's height for stools and benches; the floor is found once, at first use).
func stand_point() -> Vector3:
	if not _stand_grounded and is_inside_tree():
		_stand_grounded = true
		var hit := get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(stand_pos + Vector3.UP * 0.3, stand_pos + Vector3.DOWN * 2.0, 1))
		if not hit.is_empty():
			stand_pos = hit.position
	return stand_pos


## F: the player sits here (or stands up, if it's them sitting).
func interact() -> void:
	var player := Interaction.instance().get_player()
	if player and player.has_method("sit_on"):
		if occupant == player:
			player.stand_up()
		else:
			player.sit_on(self)


## Takes the seat for `who`; false if someone else has it.
func take(who: Node3D) -> bool:
	if not is_free() and occupant != who:
		return false
	occupant = who
	return true


func release(who: Node3D) -> void:
	if occupant == who:
		occupant = null


## The nearest free seat within `reach` (flat) of `p`, at about the same height; null if none.
static func nearest_free(tree: SceneTree, p: Vector3, reach: float) -> Sittable:
	var best: Sittable = null
	var best_d := reach
	for s: Sittable in tree.get_nodes_in_group(&"sittable"):
		var d := Vector2(s.global_position.x - p.x, s.global_position.z - p.z).length()
		if s.is_free() and d < best_d and absf(s.global_position.y - p.y) < 1.4:
			best_d = d
			best = s
	return best


## A seated NPC (an Npc3D with pose "sit") standing on this seat owns it.
func _claim_seated_npc() -> void:
	for npc in get_tree().get_nodes_in_group(&"interactable"):
		if npc is Npc3D and (npc as Npc3D).pose == "sit" and is_free() \
				and Vector2(npc.global_position.x - global_position.x, npc.global_position.z - global_position.z).length() < 0.45:
			occupant = npc
			return
