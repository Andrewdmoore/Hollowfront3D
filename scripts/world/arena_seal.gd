class_name ArenaSeal
extends Node3D
## A door that seals an arena behind the party while its boss fight is on (BossEncounter), or a corridor until a boss
## falls (The Underdeep's quarantine shutter): a wall across the way (an ArenaDoor_* / QuarantineShutter marker's
## `width` x `height`, its -Z facing the way in) that blocks bodies when closed. "energy": a humming red field
## (Kessler's quarantine); "resin": a membrane of Brood resin that grows shut and peels back.

@export_enum("energy", "resin") var look := "energy"
var width := 5.0
var height := 4.4
var closed := false
var _body: StaticBody3D
var _shape: CollisionShape3D
var _wall: MeshInstance3D
var _mat: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	add_to_group(&"arena_seal")
	_body = StaticBody3D.new()
	_body.name = "Body"
	_body.collision_layer = 1
	_body.collision_mask = 0
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, 0.6)
	_shape.shape = box
	_shape.position.y = height * 0.5
	_body.add_child(_shape)
	add_child(_body)
	_wall = MeshInstance3D.new()
	_wall.name = "Wall"
	var q := BoxMesh.new()
	q.size = Vector3(width, height, 0.12 if look == "energy" else 0.5)
	_wall.mesh = q
	_wall.position.y = height * 0.5
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if look == "energy":
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.albedo_color = Color(1.0, 0.22, 0.15, 0.32)
		_mat.emission_enabled = true
		_mat.emission = Color(1.0, 0.25, 0.15)
	else:
		_mat.albedo_color = Color(0.32, 0.36, 0.16, 0.94)
		_mat.roughness = 0.35
		_mat.emission_enabled = true
		_mat.emission = Color(0.25, 0.75, 0.6) * 0.25
	_wall.material_override = _mat
	_wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wall)
	_apply(false)


func close() -> void:
	if closed:
		return
	_apply(true)
	_wall.scale = Vector3(1.0, 0.05, 1.0)
	_wall.create_tween().tween_property(_wall, "scale", Vector3.ONE, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	CombatFX.sparks(get_parent(), global_position + Vector3.UP * 1.2, 20, _mat.emission, 3.0, 0.6)


func open() -> void:
	if not closed:
		return
	_apply(false)


func _apply(on: bool) -> void:
	closed = on
	_wall.visible = on
	_shape.disabled = not on


func _process(delta: float) -> void:
	if not closed:
		return
	_t += delta
	if look == "energy":
		_mat.albedo_color.a = 0.26 + 0.1 * sin(_t * 6.0)
