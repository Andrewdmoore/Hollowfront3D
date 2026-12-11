extends "res://tools/mmo_verify_base.gd"
## Mounts (Mount, assets/models/mounts/, docs/MMO_SYSTEMS.md):
##   godot --headless --path . -s res://tools/verify_mount.gd
## Runs in the test sandbox. Covers: both models load and are low-poly; Ashfall's speeder post by the gate; Z with no
## mount says where to get one; renting: level 10 and 25 Credits, then the speeder for 30 real minutes (faster on
## foot by SPEEDER_SPEED), its end sends it home; buying the hoverbike: level 20 and 1500 Credits (refused under
## either), owned for good, the faster one, kept over a save and load; riding rules: not indoors (the station), not in
## Outpost-42's streets, off the bike on taking damage or entering combat, off when you die; the rider sits on the deck
## (no running animation), the bike bobs and leans.


func _initialize() -> void:
	if not begin("verify_mount", "mount"):
		return
	_run()


const OPEN := Vector2(-120.0, -45.0)          # open ground east of the Supply Camp


func _run() -> void:
	await load_zone()
	_models()
	await _post()
	await _rent()
	await _buy()
	await _rules()
	await _save()
	finish()


func _to_open() -> void:
	teleport(MmoWorld._ground(self, OPEN.x, OPEN.y) + Vector3.UP * 0.2)
	(_player.get_node("CameraPivot") as Node3D).global_rotation.y = -PI / 2.0
	await frames(10)


func _run_metres() -> float:
	await _to_open()
	Input.action_press("move_up")
	await frames(30)                               # (up to speed first: a faster mount takes longer to get there)
	var t0 := _player.global_position
	await frames(60)
	Input.action_release("move_up")
	await frames(2)
	return Vector2(_player.global_position.x - t0.x, _player.global_position.z - t0.z).length()


func _press_z() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_Z
	ev.physical_keycode = KEY_Z
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(2)
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	await frames(2)


func _models() -> void:
	print("[mount] ---- models")
	for k: String in Mount.MODELS:
		var ps := load(Mount.MODELS[k]) as PackedScene
		var tris := 0
		if ps:
			var n := ps.instantiate()
			for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				for s in m.mesh.get_surface_count():
					tris += (m.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			n.free()
		check(ps != null and tris > 100 and tris < 3000, "%s.glb loads, low-poly (%d triangles)" % [k, tris])


func _post() -> void:
	print("[mount] ---- Ashfall's speeder post")
	var ks := get_nodes_in_group(&"interactable").filter(func(n: Node) -> bool: return n is MmoKiosk and n.kind == "speeder")
	var gate := _scene.get_node_or_null("PlayerSpawn_Gate") as Node3D
	check(ks.size() == 1 and gate and (ks[0] as Node3D).global_position.distance_to(gate.global_position) < 12.0, "a speeder rental post by Ashfall's gate")
	await _to_open()
	_messages.clear()
	await _press_z()
	check(not Mount.is_mounted(_player) and heard("Hoverbikes are sold at Outpost-42's Docks"), "Z with no mount: where to get one")


func _rent() -> void:
	print("[mount] ---- renting")
	set_level(8)
	_ql.credits = 500
	check(Mount.rent_speeder() != "" and _ql.credits == 500, "level 8: no rental (level %d)" % Mount.SPEEDER_LEVEL)
	set_level(10)
	_ql.credits = 10
	check(Mount.rent_speeder() != "", "short of %d Credits: no rental" % Mount.RENT_COST)
	_ql.credits = 500
	var walk := await _run_metres()
	check(Mount.rent_speeder() == "" and _ql.credits == 500 - Mount.RENT_COST and absf(Mount.rental_left() - Mount.RENT_MINUTES * 60.0) < 5.0,
		"level 10, %d Credits: a speeder for %d minutes" % [Mount.RENT_COST, int(Mount.RENT_MINUTES)])
	await _to_open()
	await _press_z()
	check(Mount.is_mounted(_player) and Mount.available() == "speeder", "Z summons it")
	var ride := await _run_metres()
	check(ride > walk * (Mount.SPEEDER_SPEED - 0.15), "faster: %.1f m in a second against %.1f on foot" % [ride, walk])
	await shot("speeder")
	Mmo.clock_override = Mmo.now() + Mount.RENT_MINUTES * 60.0 + 5.0
	_messages.clear()
	Mount.tick(self)
	check(not Mount.is_mounted(_player) and heard("flies itself home"), "when the rental runs out it goes home")
	Mmo.clock_override = -1.0
	_walk = walk


var _walk := 0.0


func _buy() -> void:
	print("[mount] ---- the hoverbike")
	set_level(19)
	_ql.credits = 5000
	check(Mount.buy_hoverbike() != "" and not Mount.owned(), "level 19: refused (level %d)" % Mount.HOVERBIKE_LEVEL)
	set_level(20)
	_ql.credits = 1000
	check(Mount.buy_hoverbike() != "" and not Mount.owned(), "1000 Credits: refused (%d)" % Mount.HOVERBIKE_COST)
	_ql.credits = 2000
	check(Mount.buy_hoverbike() == "" and Mount.owned() and _ql.credits == 2000 - Mount.HOVERBIKE_COST, "level 20 and %d Credits: yours" % Mount.HOVERBIKE_COST)
	check(Mount.buy_hoverbike() != "", "you can't buy it twice")
	await _to_open()
	await _press_z()
	check(Mount.is_mounted(_player) and Mount.available() == "hoverbike", "Z summons the hoverbike")
	var ride := await _run_metres()
	check(ride > _walk * (Mount.HOVERBIKE_SPEED - 0.2), "the faster one: %.1f m in a second against %.1f" % [ride, _walk])
	var bike := Mount.bike_of(_player)
	var vis := _player.get_node("Visual") as Node3D
	check(bike != null and absf(bike.position.y + Mount.DECK_Z) < 0.01, "the rider stands on its deck")
	Input.action_press("move_up")
	await frames(20)
	var ground: float = _player.get("anim_ground_speed")
	var moving := Vector2(_player.velocity.x, _player.velocity.z).length()
	Input.action_release("move_up")
	check(moving > 3.0 and ground == 0.0, "no running on the bike: the legs stand still (ground speed fed to the animation %.1f, moving at %.1f m/s)" % [ground, moving])
	await shot("hoverbike")
	await _press_z()
	check(not Mount.is_mounted(_player) and absf(vis.position.y) < 0.05, "Z again: back on foot, at ground height")


func _rules() -> void:
	print("[mount] ---- where and when")
	var bar := _scene.get_node("Npcs/NPC_Bartender") as Node3D
	teleport(bar.global_position + Vector3(2.0, 0, 0))
	await frames(10)
	check(Mount.ride_problem(_player).contains("indoors"), "not inside the station: %s" % Mount.ride_problem(_player))
	await _to_open()
	var city := Outpost42City.instance(self)
	var was: bool = city.inside
	city.inside = true
	check(Mount.ride_problem(_player).contains("Outpost-42"), "not in Outpost-42's streets: %s" % Mount.ride_problem(_player))
	city.inside = was
	check(Mount.ride_problem(_player) == "", "but out in the Reaches, yes")
	Mount.mount(_player, "hoverbike")
	_player.call("take_damage", 5.0, "Test", null, "energy")
	await frames(2)
	check(not Mount.is_mounted(_player), "taking damage knocks you off")
	Mount.mount(_player, "hoverbike")
	var mob: EnemyDrone = null
	for e in get_nodes_in_group(&"enemies"):
		if e is EnemyDrone:
			mob = e
			break
	mob.add_threat(_player, 10.0)                 # (an enemy has you on its threat table: in combat)
	var fighting: bool = _player.abilities.in_combat()
	Mount.tick(self)
	check(fighting and not Mount.is_mounted(_player), "entering combat dismounts")
	check(Mount.ride_problem(_player).contains("combat"), "and you can't summon it mid-fight")
	mob.drop_aggro_on(_player)
	await frames(2)
	Mount.mount(_player, "hoverbike")
	_player.call("take_damage", 999999.0, "Test", null, "energy")
	await frames(3)
	check(not Mount.is_mounted(_player), "dying puts you on the ground")
	GhostRun.res_at_body(self) if GhostRun.can_res_at_body(self) else _player.respawn()
	if _player.is_dead():
		_player.respawn()
	await frames(3)


func _save() -> void:
	print("[mount] ---- save")
	_ql.save_game()
	_ql.use_save(QuestLog.save_path)
	check(Mount.owned(), "the hoverbike is still yours after a save and load")
