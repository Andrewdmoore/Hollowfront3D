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
## Roster props (HoldPoseModifier): [{model, hold, grip}]: a prop scene the pose modifier places in its hands (or
## slung), the hands put on its sockets; `hold` is the starting hold (Guard3D switches them), `grip` the gear catalog
## attach rule the right hand holds it by. play_clip: a clip that, when the library has it (a Mixamo download),
## replaces the idle and drives the hands (the prop is still placed). set_props: [{model, at, yaw}] things set down
## beside it (Kassius' amp), in its own frame. fishing_line: {to_y, color}: a line from the prop's Socket_Tip down to
## that height with a glowing lure. faces_player=false: keeps its resting facing (a fisherman at his pool, a musician
## to his audience) and only turns its head. dialogue: the data/npc_dialogue.json section it talks from (default its
## own id: the guards share one). subtitle: a second line under the name ("<Ashfall Security>").
## A friendly target for support abilities: it has health (it never takes damage today, but heals restore it, so a
## Corpsman can practise on the station's people), takes absorb shields, and is in the "allies" group with the
## party members to come.

const FACE_RANGE := 3.0
const TURN_SPEED := 6.0

var npc_id := ""
## The data/npc_dialogue.json section it talks from.
var dialogue_id := ""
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
var faces_player := true
## Greets with a wave the first time the player walks up.
var waves := true
var hold_pose: HoldPoseModifier
var _model: Node3D
var _line: MeshInstance3D
var _lure: MeshInstance3D
var _line_to_y := 0.0


## Builds the NPC under this node. Returns false if the model can't be created.
func setup(id: String) -> bool:
	npc_id = id
	name = id
	dialogue_id = String(CharacterCatalog.get_value(id, "dialogue", id))
	display_name = String(CharacterCatalog.get_value(id, "display_name", id))
	faces_player = bool(CharacterCatalog.get_value(id, "faces_player", true))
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
	var clip := String(CharacterCatalog.get_value(id, "play_clip", ""))
	if clip != "" and _anim.has_animation(clip):
		idle_animation = clip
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
	_model = model
	var props: Variant = CharacterCatalog.get_value(id, "props", [])
	if props is Array and not (props as Array).is_empty():
		var spec: Dictionary = props[0]
		var sk := model.get_node("%GeneralSkeleton") as Skeleton3D
		var p := _load_prop(String(spec.get("model", "")))
		if p:
			p.name = "Prop"
			sk.add_child(p)
			hold_pose = HoldPoseModifier.new()
			hold_pose.name = "Hold"
			hold_pose.grip_rule = String(spec.get("grip", "weapon"))
			hold_pose.hands_from_clip = clip != "" and idle_animation == clip
			sk.add_child(hold_pose)
			for side in ["Right", "Left"]:
				var g := HandGrip.create(sk, side + "Hand", "Run_Shoot", 0.0)
				if g:
					g.name = "Grip" + side
					sk.add_child(g)
					hold_pose.grips[side] = g
			hold_pose.set_prop(p)
			hold_pose.set_hold(String(spec.get("hold", "none")))
	for sp: Dictionary in CharacterCatalog.get_value(id, "set_props", []):
		var p := _load_prop(String(sp.get("model", "")))
		if p:
			var at: Array = sp.get("at", [0, 0, 0])
			p.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(sp.get("yaw", 0.0)))), Vector3(at[0], at[1], at[2]))
			add_child(p)
	var line: Variant = CharacterCatalog.get_value(id, "fishing_line", null)
	if line is Dictionary and hold_pose:
		_make_line(line)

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
	var sub := String(CharacterCatalog.get_value(id, "subtitle", ""))
	if sub != "":
		_name_label.position.y += 0.1
		_label("Subtitle", sub, height + 0.24, 22, Color(0.85, 0.8, 0.6))
	_hint_label = _label("Hint", "[F] Talk", height + 0.12, 22, Color(0.85, 0.95, 1.0))
	_hint_label.visible = false
	_marker = _label("QuestMarker", "!", height + 0.5, 84, Color(1, 0.85, 0.2))
	_marker.outline_size = 18
	_marker.visible = false
	add_to_group(&"interactable")
	return true


func _ready() -> void:
	add_to_group(&"allies")
	Telegraph.keep_off(self)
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
	if _line:
		_update_line()
	var player := Interaction.instance().get_player()
	if player == null or _visual == null:
		return
	var d := Interaction.flat_distance(self, player)
	_behave(delta, player, d)
	_hint_label.visible = d <= interact_range and not Interaction.instance().dialogue_active
	_plate_timer -= delta
	if _plate_timer <= 0.0:
		_plate_timer = PLATE_CHECK
		_plates.visible = _head_in_view(player)


## This frame's turning and greeting (Guard3D does its own): faces the player when close or talking (seated, or
## faces_player=false: only the head turns), waves the first time.
func _behave(delta: float, player: Node3D, d: float) -> void:
	var talking := Interaction.instance().current == self
	var target_yaw := _rest_yaw
	var close := d <= FACE_RANGE or talking
	if close:
		if pose != "sit" and faces_player:
			var local := global_basis.inverse() * (player.global_position - global_position)
			target_yaw = atan2(-local.x, -local.z)
		if not _waved and waves:
			_waved = true
			if hold_pose == null or hold_pose.hold in ["none", "rifle_slung", "instrument_slung"]:
				_anim.play(&"Wave", 0.25)
	if hold_pose:
		hold_pose.look_target = player.global_position + Vector3.UP * 1.5 if close and not faces_player else Vector3.INF
	turn_visual(target_yaw, delta)


func turn_visual(target_yaw: float, delta: float) -> void:
	_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, 1.0 - exp(-TURN_SPEED * delta))


## The model's facing (yaw, the node's own frame).
func visual_yaw() -> float:
	return _visual.rotation.y if _visual else 0.0


func play_once(clip: String, blend := 0.25) -> void:
	if _anim and _anim.has_animation(clip):
		_anim.play(clip, blend)


## Loops `clip` (no restart if it's already playing) at `speed`.
func play_loop(clip: String, blend := 0.3, speed := 1.0) -> void:
	if _anim == null or not _anim.has_animation(clip):
		return
	if _anim.current_animation != clip:
		_anim.play(clip, blend)
	_anim.speed_scale = speed


## A prop scene (a GLB) in the gear library's Standard-Issue look (the shared atlas on GEAR_Body).
static func _load_prop(path: String) -> Node3D:
	if path == "" or not ResourceLoader.exists(path):
		push_error("Npc3D: no prop %s" % path)
		return null
	var p := (load(path) as PackedScene).instantiate() as Node3D
	GearCatalog.apply_tier(p, "standard_issue")
	return p


func _make_line(spec: Dictionary) -> void:
	_line_to_y = float(spec.get("to_y", 0.0))
	var col: Array = spec.get("color", [0.3, 0.95, 1.0])
	var c := Color(col[0], col[1], col[2])
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.75, 0.85, 0.85, 0.7)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0018
	cm.bottom_radius = 0.0018
	cm.height = 1.0
	cm.radial_segments = 4
	cm.rings = 1
	cm.material = lm
	_line = MeshInstance3D.new()
	_line.name = "FishingLine"
	_line.mesh = cm
	_line.top_level = true
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = c * 0.4
	gm.emission_enabled = true
	gm.emission = c
	gm.emission_energy_multiplier = 4.0
	var sm := SphereMesh.new()
	sm.radius = 0.022
	sm.height = 0.06
	sm.radial_segments = 8
	sm.rings = 4
	sm.material = gm
	_lure = MeshInstance3D.new()
	_lure.name = "Lure"
	_lure.mesh = sm
	_lure.top_level = true
	add_child(_lure)
	var glow := OmniLight3D.new()
	glow.light_color = c
	glow.light_energy = 0.6
	glow.omni_range = 1.4
	glow.shadow_enabled = false
	_lure.add_child(glow)


## The line hangs from the rod's tip straight down to the water (a little sway), the lure at its end.
func _update_line() -> void:
	var tip := hold_pose.socket_global("Socket_Tip")
	if tip == Vector3.INF:
		return
	var t := Time.get_ticks_msec() * 0.001
	var end := Vector3(tip.x + sin(t * 0.7) * 0.03, _line_to_y, tip.z + cos(t * 0.5) * 0.03)
	var v := end - tip
	var length := maxf(v.length(), 0.01)
	var y := v / length
	var x := y.cross(Vector3.FORWARD).normalized() if absf(y.dot(Vector3.FORWARD)) < 0.99 else Vector3.RIGHT
	_line.global_transform = Transform3D(Basis(x, y * length, x.cross(y).normalized()), tip + v * 0.5)
	_lure.global_position = end + Vector3.UP * (0.02 + sin(t * 1.9) * 0.015)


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
