class_name Npc3D
extends Node3D
## A talking NPC: catalog model + shared humanoid animations, floating name, faces the player when close,
## waves the first time the player walks up, F or a right-click opens its dialogue (Interaction / DialogueBox).
## Built by NpcSpawner from data/npc_roster.cfg; the node's own -Z is the NPC's resting facing.
## Roster pose="sit": the NPC sits (SitPoseModifier; the spawn empty is on the seat) and keeps facing its table
## instead of turning to the player. Roster stance (NpcPoseModifier: "tablet", "hand_on_hip"): a signature stance over
## the idle. Roster cast_emitter (a class id): that class's cast emitter prop on the model (Iri wears the Corpsman's
## nanite bracer). The look itself -- face, hair, colours, the NPC's own garments and accessories -- is the roster
## appearance (CharacterBuilder).
## A friendly target for support abilities: it has health (it never takes damage today, but heals restore it, so a
## Corpsman can practise on the station's people), takes absorb shields, and is in the "allies" group with the
## party members to come.

const FACE_RANGE := 3.0
const TURN_SPEED := 6.0

var npc_id := ""
var display_name := ""
var role := "npc"
var idle_animation := "Idle"
var pose := "stand"
var stance := ""
var interact_range := 3.0
## Dialogue closes by itself beyond this distance.
var conversation_range := 5.0
var max_health := 100.0
var health := 100.0
var shield: AbsorbShield

var _visual: Node3D
var _anim: AnimationPlayer
var _name_label: Label3D
## The name, hint and quest marker: drawn over the world (never cut by a wall, a counter or the ceiling next to the
## NPC), shown while the NPC's head is in the camera's view (a ray every PLATE_CHECK s), so never through walls.
var _plates: Node3D
var _body: StaticBody3D
var _plate_timer := 0.0
var _plate_height := 1.8
const PLATE_CHECK := 0.15
var _hint_label: Label3D
## "!" quest available / "?" ready to turn in (as the 2D nameplate icon).
var _marker: Label3D
var _waved := false
var _rest_yaw := 0.0


## Builds the NPC under this node. Returns false if the model can't be created.
func setup(id: String) -> bool:
	npc_id = id
	name = id
	display_name = String(CharacterCatalog.get_value(id, "display_name", id))
	role = String(CharacterCatalog.get_value(id, "role", "npc"))
	idle_animation = String(CharacterCatalog.get_value(id, "idle_animation", "Idle"))
	pose = String(CharacterCatalog.get_value(id, "pose", "stand"))
	stance = String(CharacterCatalog.get_value(id, "stance", ""))
	var model := CharacterCatalog.instantiate_for(id)
	if model == null:
		return false

	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	model.name = "Model"
	_visual.add_child(model)
	var held := String(CharacterCatalog.get_value(id, "held_item", ""))
	if held != "":
		CharacterCatalog.attach_held_item(model, held)
	var emitter := String(CharacterCatalog.get_value(id, "cast_emitter", ""))
	if emitter != "":
		var settings: Dictionary = PlayerStats.class_table().get(emitter, {}).get("cast_emitter", {})
		if not settings.is_empty():
			GearCatalog.attach_prop(model, settings, "CastEmitter")
	_anim = AnimationPlayer.new()
	_anim.name = "AnimationPlayer"
	_visual.add_child(_anim)
	_anim.root_node = _anim.get_path_to(model)
	_anim.add_animation_library(&"", CharacterCatalog.animation_library())
	if not _anim.has_animation(idle_animation):
		push_warning("%s: no animation '%s', using Idle" % [id, idle_animation])
		idle_animation = "Idle"
	_anim.animation_finished.connect(_on_animation_finished)
	if pose == "sit":
		var seated := PostureModifier.of(model)
		if seated:
			seated.set_target(0.6)                     # upright, a little relaxed (as the seated player)
		var sit := SitPoseModifier.new()
		sit.name = "SitPose"
		sit.anchor = self
		model.get_node("%GeneralSkeleton").add_child(sit)
	elif stance in NpcPoseModifier.STANCES:
		var sp := NpcPoseModifier.new()
		sp.name = "Stance"
		sp.stance = stance
		model.get_node("%GeneralSkeleton").add_child(sp)

	var height := float(CharacterCatalog.get_value("defaults", "height", 1.8))
	var body := StaticBody3D.new()
	_body = body
	_plate_height = height
	body.name = "Body"
	body.collision_layer = 1 | Targeting.PICK_LAYER      # blocks like the world; clickable (Targeting.pick_any)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = height
	shape.shape = capsule
	shape.position.y = height * 0.5
	body.add_child(shape)
	add_child(body)

	_plates = Node3D.new()
	_plates.name = "Plates"
	add_child(_plates)
	_name_label = _label("Name", display_name, height + 0.26, 30, Color(1, 0.85, 0.2))
	_hint_label = _label("Hint", "[F] Talk", height + 0.12, 22, Color(0.85, 0.95, 1.0))
	_hint_label.visible = false
	_marker = _label("QuestMarker", "!", height + 0.5, 84, Color(1, 0.85, 0.2))
	_marker.outline_size = 18
	_marker.visible = false
	add_to_group(&"interactable")
	return true


func _ready() -> void:
	add_to_group(&"allies")
	if _anim:
		_anim.play(idle_animation)
		_anim.seek(randf() * _anim.current_animation_length, true)    # don't idle in lockstep
	Interaction.instance().dialogue_opened.connect(func(_id: String) -> void: _refresh_hint())
	Interaction.instance().dialogue_closed.connect(func(_id: String) -> void: _refresh_hint())
	QuestLog.instance().quest_state_changed.connect(func(_id: String) -> void: _refresh_marker())
	_refresh_marker()


func _process(delta: float) -> void:
	if shield:
		shield.process(delta)
	var player := Interaction.instance().get_player()
	if player == null or _visual == null:
		return
	var d := Interaction.flat_distance(self, player)
	var talking := Interaction.instance().current == self
	var target_yaw := _rest_yaw
	if d <= FACE_RANGE or talking:
		if pose != "sit":
			var local := global_basis.inverse() * (player.global_position - global_position)
			target_yaw = atan2(-local.x, -local.z)
		if not _waved:
			_waved = true
			_anim.play(&"Wave", 0.25)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-TURN_SPEED * delta))
	_hint_label.visible = d <= interact_range and not Interaction.instance().dialogue_active
	_plate_timer -= delta
	if _plate_timer <= 0.0:
		_plate_timer = PLATE_CHECK
		_plates.visible = _head_in_view(player)


## Whether the camera sees this NPC's head (no world geometry between them; the NPC's own body and the player's
## don't count).
func _head_in_view(player: Node3D) -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return true
	var head := global_position + Vector3.UP * _plate_height * 0.92
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, head, 1)
	var skip: Array[RID] = []
	if _body:
		skip.append(_body.get_rid())
	if player is CollisionObject3D:
		skip.append((player as CollisionObject3D).get_rid())
	q.exclude = skip
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func aim_point() -> Vector3:
	return global_position + Vector3.UP * 1.25


func heal(amount: float) -> void:
	health = minf(health + amount, max_health)


func apply_absorb_shield(amount: float, duration: float) -> void:
	if shield == null:
		shield = AbsorbShield.new(self)
	shield.apply(amount, duration, 1.0)


func interact() -> void:
	Interaction.instance().open(self)
	Interaction.instance().npc_interacted.emit(self)


## True once the player has triggered the greeting wave.
func has_waved() -> bool:
	return _waved


func current_animation() -> String:
	return _anim.current_animation if _anim else ""


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name != StringName(idle_animation):
		_anim.play(idle_animation, 0.3)


func _refresh_hint() -> void:
	_name_label.visible = Interaction.instance().current != self
	_refresh_marker()


func _refresh_marker() -> void:
	if _marker == null:
		return
	var kind := QuestLog.instance().get_giver_marker(display_name)
	_marker.text = "?" if kind == "ready" else "!"
	_marker.visible = kind != "none" and Interaction.instance().current != self


## "available", "ready" or "none" as currently shown.
func quest_marker() -> String:
	if _marker == null or not _marker.visible:
		return "none"
	return "ready" if _marker.text == "?" else "available"


func _label(node_name: String, text: String, y: float, font_size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.name = node_name
	l.text = text
	l.position.y = y
	l.font_size = font_size
	l.outline_size = 8
	l.pixel_size = 0.0045
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.no_depth_test = true               # (over the world: a wall or ceiling beside the NPC can't cut it)
	l.render_priority = 10
	l.outline_render_priority = 9
	_plates.add_child(l)
	return l
