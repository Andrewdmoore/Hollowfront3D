class_name Underdeep
extends Node3D
## The Underdeep, the first dungeon (levels 12-14; tools/blender/underdeep_build.py, docs: tools/blender/README.md): its own
## level file (assets/models/zones/underdeep.glb, scenes/dungeons/underdeep.tscn), loaded into the world on first entry
## at ORIGIN -- far from the zone in every direction, so nothing up there (interactables go by flat distance, mobs and
## NPCs sleep past 95 m) reaches it -- and entered through the sealed tunnel at the back of The Breach (a DungeonPortal at
## POI_UnderdeepEntrance, built by tools/build_outpost_test.gd).
## While the player is inside: the sun is off (nothing from the sky reaches in), the shell's bounds are underground for
## the atmosphere (cave ambience, no ash, the player's own light: Atmosphere.add_cave_box), and only the nearest
## MAX_SHADOWED lights cast shadows, those past LIGHT_HIDE metres are off. Outside, every one of its lights is off.
## Markers (the .blend's empties, by name): DungeonEntrance, DungeonExit, BossArena_Matron, BossArena_Maw, TrashPack_n,
## Lore_n (lore_key), Chest_n, DeeperPassage; marker() / markers() find them.

const SCENE := "res://scenes/dungeons/underdeep.tscn"
const ORIGIN := Vector3(1500.0, -200.0, 1500.0)
const MAX_SHADOWED := 8
const LIGHT_HIDE := 45.0
const LIGHT_TICK := 0.4
## The lore markers' keys (the markers carry them as lore_key too).
const LORE_KEYS := {"Lore_1": "UD_HaleOrder", "Lore_2": "UD_SampleLog", "Lore_3": "UD_SurveyLog", "Lore_4": "UD_HeadOffice",
	"Lore_5": "UD_OkonkwoNotes", "Lore_6": "UD_OkonkwoLast"}
## Shells whose bounds count as underground.
const SHELL_PREFIX := "Terrain_Cave_Underdeep_"

## Where leaving puts the player back (the Breach portal's spot), set by the portal that brought them in.
var return_point := Transform3D.IDENTITY
var inside := false
var _lights: Array[OmniLight3D] = []
var _tick := 0.0
var _sun: Node3D


## The dungeon in `tree`'s current scene, loaded (at ORIGIN) if it isn't yet.
static func instance(tree: SceneTree) -> Underdeep:
	var u := tree.get_first_node_in_group(&"underdeep") as Underdeep
	if u == null:
		u = (load(SCENE) as PackedScene).instantiate() as Underdeep
		tree.current_scene.add_child(u)
		u.global_position = ORIGIN
	return u


func _ready() -> void:
	add_to_group(&"underdeep")
	for l in find_children("Light_UD_*", "OmniLight3D", true, false):
		_lights.append(l as OmniLight3D)
		(l as OmniLight3D).visible = false
	for m in markers("Lore_"):                          # Kessler's logs and Dara Okonkwo's notes (data/secrets.json lore)
		var key := String((m.get_meta("extras", {}) as Dictionary).get("lore_key", LORE_KEYS.get(String(m.name), "")))
		if key != "":
			var ins := Inspectable.new()
			ins.name = "Inspect_" + String(m.name)
			ins.kind = "lore"
			ins.key = key
			add_child(ins)
			ins.global_position = m.global_position
	var exit := marker("DungeonExit")
	if exit:
		var portal := DungeonPortal.new()
		portal.name = "ExitPortal"
		portal.mode = "exit"
		add_child(portal)
		portal.global_transform = exit.global_transform
	await get_tree().process_frame
	_sun = get_tree().current_scene.get_node_or_null("Sun") as Node3D
	var atmo := get_tree().get_first_node_in_group(&"atmosphere")
	if atmo and atmo.has_method("add_cave_box"):
		for mi in find_children(SHELL_PREFIX + "*", "MeshInstance3D", true, false):
			atmo.add_cave_box((mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb())


## A marker by name (null if there's none).
func marker(marker_name: String) -> Node3D:
	return find_child(marker_name, true, false) as Node3D


## Every marker whose name starts with `prefix`, in number order (TrashPack_1, TrashPack_2...).
func markers(prefix: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in find_children(prefix + "*", "Node3D", true, false):
		out.append(n as Node3D)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	return out


## Into the dungeon: the player at DungeonEntrance, the sun off.
func enter(player: Node3D, back_to: Transform3D) -> void:
	return_point = back_to.translated(-back_to.basis.z.normalized() * 1.6)      # a step out from the seal
	var at := marker("DungeonEntrance")
	_put(player, at.global_transform if at else global_transform)
	inside = true
	if _sun == null:
		_sun = get_tree().current_scene.get_node_or_null("Sun") as Node3D
	if _sun:
		_sun.visible = false
	_tick = 0.0
	_update_lights(player)
	QuestLog.instance().notify.emit("You squeeze through Hale's seal into the Underdeep.", "story")


## Out again: back at the portal that brought the player in, the sky back on.
func leave(player: Node3D) -> void:
	inside = false
	_put(player, return_point)
	if _sun:
		_sun.visible = true
	for l in _lights:
		l.visible = false
	QuestLog.instance().notify.emit("You climb back out into The Breach.", "story")


func _put(player: Node3D, xf: Transform3D) -> void:
	player.global_position = xf.origin + Vector3.UP * 0.1
	var fwd := -xf.basis.z
	fwd.y = 0.0
	if fwd.length() > 0.01:
		player.rotation.y = atan2(-fwd.x, -fwd.z)
	if "velocity" in player:
		player.velocity = Vector3.ZERO
	if player.has_method("reset_camera"):
		player.reset_camera()


func _process(delta: float) -> void:
	if not inside:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = LIGHT_TICK
		_update_lights(Interaction.instance().get_player())


## The nearest MAX_SHADOWED lights shadowed, the rest unshadowed, those past LIGHT_HIDE off.
func _update_lights(player: Node3D) -> void:
	if player == null:
		return
	var p := player.global_position
	var near := _lights.duplicate()
	near.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool: return a.global_position.distance_squared_to(p) < b.global_position.distance_squared_to(p))
	for i in near.size():
		var l: OmniLight3D = near[i]
		var d := l.global_position.distance_to(p)
		l.visible = d < LIGHT_HIDE + l.omni_range
		l.shadow_enabled = i < MAX_SHADOWED
