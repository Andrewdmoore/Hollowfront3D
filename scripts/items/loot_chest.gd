class_name LootChest
extends LootCorpse
## A dungeon chest (The Underdeep's Chest_n markers; DungeonLoot.chest_roll): a battered Kessler crate that glints
## while it holds something and opens like a corpse (right-click: the loot window). Emptied, its lid stays open --
## it doesn't fade away like a body.

var index := 1
var _lid: Node3D


## Call before adding to the tree.
func setup_chest(chest_index: int, level: int) -> void:
	index = chest_index
	setup(_build_model(), DungeonLoot.chest_roll(chest_index, level), DungeonLoot.chest_name(chest_index), 0.6, 1.1)


func _ready() -> void:
	add_child(model)
	super()
	add_to_group(&"dungeon_chest")


func _build_model() -> Node3D:
	var root := Node3D.new()
	root.name = "Chest"
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.33, 0.35, 0.3)
	body_mat.roughness = 0.8
	body_mat.metallic = 0.3
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color(0.85, 0.6, 0.15)
	band_mat.roughness = 0.6
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.3, 0.6, 0.8)
	body.mesh = bm
	body.material_override = body_mat
	body.position.y = 0.3
	root.add_child(body)
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(1.32, 0.1, 0.82)
	band.mesh = bb
	band.material_override = band_mat
	band.position.y = 0.42
	root.add_child(band)
	_lid = Node3D.new()
	_lid.name = "LidHinge"
	_lid.position = Vector3(0.0, 0.6, 0.4)
	root.add_child(_lid)
	var lid := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(1.32, 0.16, 0.82)
	lid.mesh = lm
	lid.material_override = body_mat
	lid.position = Vector3(0.0, 0.08, -0.4)
	_lid.add_child(lid)
	return root


## Emptied (or left long enough): the lid swings open and it stays, no longer lootable.
func fade() -> void:
	if _fading or not is_inside_tree():
		return
	_fading = true
	remove_from_group(&"loot")
	if _area:
		_area.queue_free()
	if _sparkle:
		_sparkle.emitting = false
	if _lid:
		create_tween().tween_property(_lid, "rotation:x", -1.9, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
