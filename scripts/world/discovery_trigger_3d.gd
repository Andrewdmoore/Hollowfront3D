class_name DiscoveryTrigger3D
extends Area3D
## A named location's discovery sphere (tools/build_outpost_test.gd puts one on every Discovery_<key> empty of the
## zone model). Entering it the first time: Secrets.discover(key) -- "Discovered: <name>", exploration XP, and the
## place shows on the zone map from then on (MapMarkers.discoveries).

@export var key := ""
@export var radius := 14.0


func _ready() -> void:
	monitorable = false
	collision_mask = 2       # the player's own layer (test_player_3d.gd PLAYER_LAYER)
	add_to_group(&"discovery")
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	cs.shape = sphere
	add_child(cs)
	body_entered.connect(_on_body_entered)


func display_name() -> String:
	return Secrets.discovery_name(key)


func is_discovered() -> bool:
	return Secrets.is_discovered(key)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group(&"player"):
		Secrets.discover(key)
