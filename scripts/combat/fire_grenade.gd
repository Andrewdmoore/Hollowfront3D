class_name FireGrenade
extends Node3D
## A Cinder Rat Torchman's fire grenade: a warning ring on the floor where it will land (a Telegraph decal, on the
## floor under the spot -- not on anyone standing there -- filling up over the telegraph), the grenade lobbed along an arc onto it, then the blast -- fire damage to the player if still inside
## `radius`. Lives in the scene, not on the thrower, so it still goes off if the Torchman dies mid-throw.
## Group "enemy_aoe" (tests, and anything that wants to show danger zones).

var radius := 3.2
var telegraph := 1.4
var damage := 10.0
var source_name := "Cinder Rat Torchman"
var source: Node
var color := Color(1.0, 0.45, 0.1)

var _from := Vector3.ZERO
var _t := 0.0
var _ring: Telegraph
var _shell: MeshInstance3D
var _done := false


## Adds a grenade thrown from `from` to land at `at` (snapped to the ground below) under `parent`.
static func throw(parent: Node, from: Vector3, at: Vector3, r: float, delay: float, dmg: float, who: String, by: Node,
		tint: Color) -> FireGrenade:
	var g := FireGrenade.new()
	g.name = "FireGrenade"
	g.radius = r
	g.telegraph = delay
	g.damage = dmg
	g.source_name = who
	g.source = by
	g.color = tint
	g._from = from
	parent.add_child(g)
	g.global_position = Telegraph.floor_point(g, at)
	g._ring = Telegraph.circle(parent, g.global_position, r, delay * 1.05, Color(tint, 1.4))
	return g


func _ready() -> void:
	add_to_group(&"enemy_aoe")
	_shell = MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.12
	sph.height = 0.24
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = color
	sph.material = sm
	_shell.mesh = sph
	_shell.top_level = true
	add_child(_shell)
	_shell.global_position = _from


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta
	var k := clampf(_t / telegraph, 0.0, 1.0)
	var arc := _from.lerp(global_position, k) + Vector3.UP * (4.0 * k * (1.0 - k) * (2.0 + _from.distance_to(global_position) * 0.15))
	_shell.global_position = arc
	if k >= 1.0:
		_explode()


## Is `pos` inside the blast (flat distance, about the same height)?
func covers(pos: Vector3) -> bool:
	return Vector2(pos.x - global_position.x, pos.z - global_position.z).length() <= radius \
		and absf(pos.y - global_position.y) < 3.0


func _explode() -> void:
	_done = true
	if is_instance_valid(_ring):
		_ring.queue_free()
	var scene := get_parent()
	CombatFX.sparks(scene, global_position + Vector3.UP * 0.4, 46, color, 6.5, 0.8)
	CombatFX.shockwave(scene, global_position + Vector3.UP * 0.1, radius, color)
	CombatFX.smoke(scene, global_position + Vector3.UP * 0.3, 14, 2.6)
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player and covers(player.global_position) and player.has_method("take_damage") \
			and not (player.has_method("is_dead") and player.is_dead()):
		player.take_damage(damage, source_name, source if is_instance_valid(source) else null, "fire")
	queue_free()


func _exit_tree() -> void:
	if is_instance_valid(_ring):          # an interrupted / cleared grenade takes its ring with it
		_ring.queue_free()
