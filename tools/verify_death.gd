extends "res://tools/mmo_verify_base.gd"
## Death and resurrection (GhostRun, docs/MMO_SYSTEMS.md):
##   godot --headless --path . -s res://tools/verify_death.gd
## Runs in the test sandbox. Covers: the med-stations placed round the Reaches (on the ground, ten of them); dying
## leaves the body where it fell and the death panel offers RELEASE SPIRIT (no auto-respawn); a released spirit is at
## the nearest med-station, the world grey, a pillar over the body, faster on foot, ignored by enemies, unable to talk
## to NPCs but able to use the med-station; the death and corpse-run counters; running back: RESURRECT at half health,
## the grey gone; the medic: full health where you stand, Resurrection Sickness (-25% max health, timed) from level 6,
## none below; a companion (/party) out of combat offers to resurrect you on the spot (ACCEPT); a save made mid-run
## comes back as a ghost; respawn() (old tools) clears it all.


func _initialize() -> void:
	if not begin("verify_death", "death"):
		return
	_run()


func _run() -> void:
	await load_zone()
	await _stations()
	await _die_and_release()
	await _run_back()
	await _medic()
	await _companion()
	await _reload_mid_run()
	finish()


var _alive_run := 0.0
const OPEN_GROUND := Vector3(-120.0, 0.0, -45.0)


## Metres run forward in a second from OPEN_GROUND, facing +X.
func _run_distance() -> float:
	var at := MmoWorld._ground(self, OPEN_GROUND.x, OPEN_GROUND.z)
	teleport(at + Vector3.UP * 0.2)
	(_player.get_node("CameraPivot") as Node3D).global_rotation.y = -PI / 2.0
	await frames(10)
	var t0 := _player.global_position
	Input.action_press("move_up")
	await frames(60)
	Input.action_release("move_up")
	await frames(2)
	return Vector2(_player.global_position.x - t0.x, _player.global_position.z - t0.z).length()


func _kill_player() -> void:
	_player.set("god_mode", false)
	_player.call("take_damage", 999999.0, "Test", null, "energy")
	await frames(3)


func _stations() -> void:
	print("[death] ---- med-stations")
	var ms := get_nodes_in_group(&"med_stations").filter(func(m: Node) -> bool: return not m.indoor)
	check(ms.size() == GhostRun.GRAVEYARDS.size(), "%d med-stations round the Ashen Reaches" % ms.size())
	var grounded := ms.filter(func(m: Node3D) -> bool:
		var q := PhysicsRayQueryParameters3D.create(m.global_position + Vector3.UP * 0.5, m.global_position + Vector3.DOWN * 0.6, 1)
		return not _scene.get_world_3d().direct_space_state.intersect_ray(q).is_empty())
	check(grounded.size() == ms.size(), "each stands on the ground (%d / %d)" % [grounded.size(), ms.size()])


func _die_and_release() -> void:
	print("[death] ---- dying")
	var spot := Vector3(-150.0, 0.0, -30.0)          # by the Supply Camp
	spot = MmoWorld._ground(self, spot.x, spot.z)
	teleport(spot + Vector3.UP * 0.2)
	await frames(10)
	_alive_run = await _run_distance()
	teleport(spot + Vector3.UP * 0.2)
	await frames(10)
	var body_at := _player.global_position
	var deaths := Mmo.stat("deaths")
	await _kill_player()
	var panel := get_first_node_in_group(&"death_panel") as DeathPanel
	check(_player.is_dead() and panel != null and panel.mode() == "dead", "dead: the death panel is up")
	check((panel.find_child("ReleaseButton", true, false) as Button).visible, "with RELEASE SPIRIT")
	check(Mmo.stat("deaths") == deaths + 1, "the deaths counter ticks")
	await frames(60 * 4)
	check(_player.is_dead() and not _player.ghost and _player.global_position.distance_to(body_at) < 1.0,
		"no automatic respawn: four seconds on, still lying where you fell")
	await shot("death_panel")
	GhostRun.release(self)
	await frames(5)
	var near := GhostRun.graveyard_for(self, body_at)
	check(_player.ghost and _player.global_position.distance_to(near.origin) < 1.5, "released: a ghost at the nearest med-station (%.1f m)" % _player.global_position.distance_to(near.origin))
	var supply_ms := get_nodes_in_group(&"med_stations").filter(func(m: Node) -> bool: return String(m.display_name).begins_with("Supply Camp"))
	check(not supply_ms.is_empty() and (supply_ms[0] as Node3D).global_position.distance_to(_player.global_position) < 4.0, "the Supply Camp's (nearest to where you died)")
	check(GhostScreen.is_on(self), "the world turns grey")
	var marker := CorpseMarker.current(self)
	check(marker != null and marker.global_position.distance_to(body_at) < 0.5, "a pillar of light over your body")
	check(panel.mode() == "ghost" and panel.line_text().contains("m away"), "the panel says how far: %s" % panel.line_text())
	check(_player.is_dead(), "a ghost counts as dead (enemies leave it alone, no fighting)")
	var npc := _scene.get_node("Npcs/NPC_Vendor") as Node3D
	var keep := _player.global_position
	teleport(npc.global_position + Vector3(0.8, 0, 0))
	await frames(3)
	var focus := Interaction.instance().nearest_in_range()
	check(focus == null or focus.get("ghost_ok") == true, "a ghost can't talk to Trader Sol (focus: %s)" % (focus.name if focus else "none"))
	teleport(keep)
	await frames(3)
	var f2 := Interaction.instance().nearest_in_range()
	check(f2 is MedStation, "but the med-station's medic is there to talk to")
	# faster on foot (the same stretch of open ground as the living run before dying)
	var ghost_run := await _run_distance()
	check(ghost_run > _alive_run * 1.3, "a ghost runs faster (%.1f m in a second; alive %.1f m)" % [ghost_run, _alive_run])
	teleport(keep)
	await frames(3)


func _run_back() -> void:
	print("[death] ---- running back")
	var body := GhostRun.corpse()
	var panel := get_first_node_in_group(&"death_panel") as DeathPanel
	teleport(body + Vector3(12, 0.3, 0))
	await frames(5)
	check(not (panel.find_child("ResurrectButton", true, false) as Button).visible, "12 m away: no RESURRECT yet")
	teleport(body + Vector3(2.5, 0.3, 0))
	await frames(5)
	check((panel.find_child("ResurrectButton", true, false) as Button).visible, "at your body: RESURRECT")
	var runs := Mmo.stat("corpse_runs")
	check(GhostRun.res_at_body(self), "resurrected at the body")
	await frames(3)
	check(not _player.is_dead() and absf(_player.health - _player.max_health * 0.5) < 1.0, "alive at half health (%.0f / %.0f)" % [_player.health, _player.max_health])
	check(not GhostScreen.is_on(self) and CorpseMarker.current(self) == null and panel.mode() == "", "the grey, the pillar and the panel are gone")
	check(Mmo.stat("corpse_runs") == runs + 1 and not GhostRun.is_sick(_player), "a corpse run counted; no sickness for running back")


func _medic() -> void:
	print("[death] ---- the medic")
	set_level(3)
	await frames(2)
	await _kill_player()
	GhostRun.release(self)
	await frames(3)
	GhostRun.res_by_medic(self)
	await frames(3)
	check(not _player.is_dead() and not GhostRun.is_sick(_player) and is_equal_approx(_player.health, _player.max_health),
		"level 3: the medic brings you back at full health, no sickness")
	set_level(12)
	await frames(3)
	var full_max: float = _player.max_health
	await _kill_player()
	GhostRun.release(self)
	await frames(3)
	var where := _player.global_position
	GhostRun.res_by_medic(self)
	await frames(5)
	var secs := GhostRun.sickness_seconds(12)
	check(not _player.is_dead() and _player.global_position.distance_to(where) < 0.5, "level 12: back on your feet at the med-station")
	check(GhostRun.is_sick(_player) and secs >= 60.0 and secs <= 300.0, "with Resurrection Sickness for %d s" % int(secs))
	check(absf(_player.max_health - full_max * 0.75) < full_max * 0.05, "-25%% max health while it lasts (%.0f of %.0f)" % [_player.max_health, full_max])
	await shot("resurrection_sickness")
	_player.abilities.buffs.clear()
	_player.abilities.buffs_changed.emit()
	Mmo.section("death").erase("sick_until")
	await frames(5)


func _companion() -> void:
	print("[death] ---- a companion's resurrection")
	set_level(10)
	Chat.instance().submit("/party")
	await frames(30)
	var comps := get_nodes_in_group(&"companions")
	check(not comps.is_empty(), "/party: %d companions" % comps.size())
	for c in comps:
		c.teleport(_player.global_position + Vector3(2, 0, 2))
	await frames(10)
	var body := _player.global_position
	var n := Mmo.stat("res_by_party")
	await _kill_player()
	var ok := await until(func() -> bool: return GhostRun.pending_offer() != null, 60 * 6)
	var panel := get_first_node_in_group(&"death_panel") as DeathPanel
	check(ok and (panel.find_child("AcceptButton", true, false) as Button).visible, "a companion offers to resurrect you (ACCEPT): %s" % panel.line_text())
	await shot("companion_res_offer")
	GhostRun.accept_offer(self)
	await frames(3)
	check(not _player.is_dead() and _player.global_position.distance_to(body) < 1.0 and Mmo.stat("res_by_party") == n + 1,
		"accepted: up where you fell, at %.0f%% health" % (100.0 * _player.health / _player.max_health))
	Chat.instance().submit("/party dismiss")
	await frames(10)


func _reload_mid_run() -> void:
	print("[death] ---- a save made mid-run")
	await _kill_player()
	GhostRun.release(self)
	await frames(3)
	_ql.save_game()
	_player.respawn()                          # (as an old tool would: everything cleared)
	await frames(3)
	check(not _player.is_dead() and not GhostScreen.is_on(self) and not GhostRun.is_ghost(), "respawn() clears the ghost run")
	_ql.use_save(QuestLog.save_path)          # the save still says: a ghost
	await frames(90)
	check(_player.ghost and GhostScreen.is_on(self), "loading a save made mid-run puts you back as a ghost at the med-station")
	await shot("ghost_world")
	GhostRun.res_by_medic(self)
	await frames(3)
