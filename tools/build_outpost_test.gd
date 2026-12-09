extends SceneTree
## Builds res://scenes/test/outpost_test.tscn (environment, outpost + terrain, the Ashen Reaches zone around them, lamps,
## player, NPCs, dialogue UI, atmosphere effects, quest HUD / journal, zone point-of-interest triggers and quest
## pickups, navigation mesh, drone camps and wild mobs, the Cinder Rats (camps in the Workers' Block and Pump Station,
## roaming patrols, Vex Harrow), the canyon cave's rare elite, discovery triggers, the secrets you inspect (Ash Echoes,
## caches, Kassius' verses, easter eggs, Vex's ledger), the seats you can sit on (data/seats.json -> Sittable), combat
## HUD, minimap and zone map, spellbook, bags, loot window and the collections journal).
## The player scene (test_player_3d.tscn) is maintained by hand and only instanced here; _build_player() is the
## original capsule prototype and is no longer called.
## Run: godot --headless --path . -s res://tools/build_outpost_test.gd

const GATE_SPAWN := Vector3(33.5, 0.05, 8.0)   # just outside the east gate (Blender 33.5, -8)
## Zone points of interest: POI_<key> empty in ashen_reaches.glb -> [location_id, display name, aliases, box size,
## (optional) metres the box reaches below the marker (default 8), (optional) approach message].
## Each becomes a QuestTrigger3D. Aliases are the 2D quests' own location ids: frontier_far_edge = Mira's "What the
## Drones Saw", static_ridge = Kassius' "Static" (the signal), camp_one_lookout = Sana's "The Empty Bunk" (the lookout).
## Mira's kill quests point at their camps through their "poi" field in data/quests.json (supply_camp, foundry).
const POIS := {
	"SupplyCamp": ["supply_camp", "Supply Camp", [], Vector3(34, 40, 34)],
	"WorkerCamp": ["worker_camp", "Worker Camp", ["camp_one_lookout"], Vector3(28, 40, 28)],
	"Foundry": ["foundry", "Foundry Ruins", [], Vector3(40, 40, 40)],
	"MiningRig": ["mining_rig", "Mining Rig", [], Vector3(36, 40, 36)],
	"Hauler": ["hauler_wreck", "Hauler Wreck", [], Vector3(40, 40, 40)],
	"SensorArray": ["sensor_array", "Sensor Array", ["static_ridge"], Vector3(36, 50, 36)],
	"PerimeterEdge": ["perimeter_edge", "Perimeter's Edge", ["frontier_far_edge"], Vector3(30, 40, 40)],
	"KassiusRig": ["kassius_rig", "Kassius' Rig", [], Vector3(30, 40, 30)],
	# the Underdeep cave under Perimeter's Edge (markers on the cave floor; boxes stay underground)
	"Cavern": ["brood_cavern", "The Breach", [], Vector3(34, 11, 34), 1.0],
	"UnderdeepEntrance": ["underdeep_entrance", "Sealed Tunnel", [], Vector3(9, 7, 9), 1.0, "The way is sealed."],
	# the enterable buildings (tools/blender/zone_buildings.py; markers just inside their doors)
	"WorkersBlock": ["workers_block", "Ashwright Workers' Block", [], Vector3(30, 20, 30), 2.0],
	"PumpStation": ["pump_station", "Pump Station 3", [], Vector3(34, 22, 30), 7.0],
	"RelayStation": ["relay_station", "Old Relay Station", [], Vector3(26, 16, 24), 2.0],
	"QuarantineClinic": ["quarantine_clinic", "Quarantine Clinic", [], Vector3(30, 16, 26), 2.0, "Warning signs everywhere: QUARANTINE."],
	# the field quest hubs (tools/blender/zone_field_hubs.py)
	"BreakersYard": ["breakers_yard", "Breaker's Yard", [], Vector3(42, 30, 38)],
	"Waystation": ["waystation", "Waystation Four", [], Vector3(44, 30, 38)],
}
## Quest camps, bounty lairs, quest pickups and the hubs' rest spots (Batch 7a): data/zone_content.json.
const ZONE_CONTENT := "res://data/zone_content.json"
## Brood in the cavern (never on the surface): BroodSpawn_<n> marker -> [enemy_type, count, scatter radius].
const CAVE_CAMPS := {1: ["skitter", 2, 1.5], 3: ["skitter", 2, 1.5], 6: ["spitter", 1, 0.0]}
## Drone camps at the zone's DroneSpawn_<area>_<n> empties: area -> one [enemy_type, count, scatter radius] per marker.
## Supply Camp (Mira's "Hold the Line": 4 Gun Drones) and Mining Rig are Sentry / Gun mixes, the Foundry holds the
## Heavy ("Ghosts in the Machine") with Gun Drones and Sentries, the Sensor Array is Gun Drones. Levels rise with
## distance from the station (see _camp_level()).
const ZONE_CAMPS := {
	"SupplyCamp": [["gun_drone", 2, 3.0], ["sentry_drone", 2, 3.0], ["gun_drone", 2, 3.0], ["sentry_drone", 2, 3.0]],
	"MiningRig": [["sentry_drone", 3, 4.0], ["gun_drone", 1, 0.0], ["sentry_drone", 2, 3.0]],
	"Foundry": [["heavy_drone", 1, 0.0], ["gun_drone", 2, 3.0], ["sentry_drone", 2, 3.0], ["gun_drone", 1, 0.0]],
	"SensorArray": [["gun_drone", 1, 0.0], ["gun_drone", 2, 3.0], ["gun_drone", 1, 0.0], ["gun_drone", 1, 0.0]],
}
## Cinder Rat camps at the buildings' LooterSpawn_<area>_<n> empties: area -> one [enemy_type, count, scatter radius,
## (old level, unused: data/leveling.json's area bands level them)] per marker.
## Indoor spawn points sit just above their floor (the drop ray must start under the floor above).
const LOOTER_CAMPS := {
	"WB": [["cinder_scavenger", 2, 1.5, 5], ["cinder_gunner", 1, 0.0, 5], ["cinder_torchman", 1, 0.0, 6],
		["cinder_gunner", 1, 0.0, 6], ["cinder_bruiser", 1, 0.0, 7]],
	"PS": [["cinder_scavenger", 2, 1.5, 6], ["cinder_gunner", 2, 1.5, 7], ["cinder_torchman", 1, 0.0, 7],
		["cinder_bruiser", 1, 0.0, 8]],
}
## Roaming Cinder Rat groups: [name, [[enemy_type, count, level], ...], patrol route (world X / Z; dropped onto the
## ground at runtime)]. Each member type is a spawn point at the route's first point walking the same route.
## Near the station (east of the Worker Camp) levels 3-4; out east on the flats between Waystation Four and the
## Workers' Block, their nest, 10-11 (their area / hub region bands, data/leveling.json).
const ROAMING_RATS := [
	["Roam_EastRoad", [["cinder_scavenger", 2, 3], ["cinder_gunner", 1, 4]],
		[Vector2(92, 50), Vector2(118, 40), Vector2(112, 20), Vector2(90, 28)]],
	["Roam_EastFlats", [["cinder_scavenger", 2, 8], ["cinder_torchman", 1, 9]],
		[Vector2(368, -118), Vector2(388, -132), Vector2(380, -104), Vector2(362, -100)]],
]
## Named and rare enemies at single markers: [marker, enemy_type, level (0: its area's, data/leveling.json), respawn seconds].
const SPECIAL_SPAWNS := [["BossSpawn_Vex", "cinder_vex", 0, 600.0], ["RareSpawn_1", "ashjaw", 11, 1800.0]]
## Inspectables (scripts/world/inspectable.gd) at the zone's markers: marker prefix -> kind (caches: the marker's number
## is the index; echoes and verses: the one data/secrets.json puts at that marker), Lore_<key> (Kessler's traces), and
## the easter eggs: [zone mesh, at (Godot; null: the mesh's own origin -- the fisher's seat on the dry reservoir's rim,
## wherever zone_buildings.py puts the reservoir; "aabb": the middle of the mesh -- the graffiti on the pump hall's wall),
## drop to the ground below at runtime].
const INSPECT_MARKERS := {"EchoLog_": "echo", "Cache_": "cache", "KassiusVerse_": "verse"}
const EGGS := [["PumpStation_Graffiti_NoCol", "aabb", true],
	["Easter_SkeletonFisher", null, false], ["Easter_LoneDrone_Body", Vector3(-95.0, 3.6, 125.0), false]]
## Seats (tools/build_seats.gd finds them in the furniture): a Sittable each.
const SEATS := "res://data/seats.json"
## The Relay Station screen's empty (the ScreenLoop sits on it; not an inspectable: Lore_KesslerHandshake is).
const SCREEN_MARKER := "Lore_KesslerScreen"
## Vex's ledger: on his office desk (WorkersBlock_Office_Desk's top).
const LEDGER_MESH := "WorkersBlock_Office_Desk"
## [collect_type, display name, position] for the quest Gatherables (scripts/quests/gatherable.gd: the item's own
## model and name from data/quest_items.json; dropped onto the floor / dunes below at startup).
## pump_filter: Pip's "The Pool Filter", on the Trade Deck (as 2D). sporeleaf: Tamsin's "Comfort Food", in the
## wastes past the gate (2D had them in the Ashen Reaches zone).
## Starter drone camps out past the gate: [name, enemy_type, centre (placed high, dropped to the ground), count,
## scatter radius]. Sentries only (Mira's "Welcome to Ashfall"); the Gun Drones and the Heavy that used to sit here
## moved out to the zone camps their quests now point at. MOB_SPAWNS "starter" moves the centres off the main road
## and away from the gate campfire (tools/place_mobs.gd); these are the fallbacks.
const DRONE_CAMPS := [
	["Camp_NorthWreck_Sentries", "sentry_drone", Vector3(60, 30, 20.5), 3, 4.0],
	["Camp_RoadWreck_Sentries", "sentry_drone", Vector3(71, 30, -6.5), 3, 4.0],
	["Camp_EastWreck_Sentries", "sentry_drone", Vector3(84, 30, 15.5), 2, 3.0],
]
## Wild mobs all over the Ashen Reaches and the starter camps' centres, from tools/place_mobs.gd (off the roads, away
## from the campfire / worker camp, denser and tougher further from the station). Optional: without it only the quest
## and starter camps spawn.
const MOB_SPAWNS := "res://data/mob_spawns.json"
const QUEST_PICKUPS := [
	["pump_filter", "Pump Filter Cartridge", Vector3(-28.6, 1.5, -2.9)],      # on a crate in the Trade Deck's back corner
	["sporeleaf", "Sporeleaf", Vector3(39, 30, -3)], ["sporeleaf", "Sporeleaf", Vector3(45, 30, -9)],
	["sporeleaf", "Sporeleaf", Vector3(53, 30, 3)], ["sporeleaf", "Sporeleaf", Vector3(60, 30, -5)],
	["sporeleaf", "Sporeleaf", Vector3(56, 30, 24)],
]


## [flight, foot (open ground before its first step), its landing] (Godot coordinates)
const WALKWAY_LINKS := [["Walkway_Stair_East", Vector3(28.0, 0.1, 10.0), Vector3(28.0, 3.2, 18.4)],
	["Walkway_Stair_North", Vector3(7.4, 0.1, -25.0), Vector3(15.8, 3.2, -25.0)],
	["Walkway_Stair_West", Vector3(-37.0, 0.1, -7.0), Vector3(-37.0, 3.2, 1.4)]]


func _init() -> void:
	_save(_build_outpost(load("res://scenes/test/test_player_3d.tscn")), "res://scenes/test/outpost_test.tscn")
	quit()


func _save(root: Node, path: String) -> void:
	var ps := PackedScene.new()
	var err := ps.pack(root)
	assert(err == OK)
	err = ResourceSaver.save(ps, path)
	print("saved ", path, " -> ", error_string(err))
	root.free()


func _own(node: Node, parent: Node, root: Node) -> Node:
	parent.add_child(node, true)
	node.owner = root
	return node


func _build_player() -> Node:
	var body := CharacterBody3D.new()
	body.name = "TestPlayer3D"
	body.set_script(load("res://scenes/test/test_player_3d.gd"))

	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	col.shape = cap
	col.position.y = 0.9
	_own(col, body, body)

	var visual := Node3D.new()
	visual.name = "Visual"
	_own(visual, body, body)
	var mesh := MeshInstance3D.new()
	mesh.name = "Body"
	var cm := CapsuleMesh.new()
	cm.radius = 0.3
	cm.height = 1.8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.45, 0.15)
	cm.material = mat
	mesh.mesh = cm
	mesh.position.y = 0.9
	_own(mesh, visual, body)
	var visor := MeshInstance3D.new()
	visor.name = "Visor"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.36, 0.12, 0.12)
	var vmat := StandardMaterial3D.new()
	vmat.albedo_color = Color(0.2, 0.9, 1.0)
	vmat.emission_enabled = true
	vmat.emission = Color(0.2, 0.9, 1.0)
	bm.material = vmat
	visor.mesh = bm
	visor.position = Vector3(0, 1.55, -0.26)
	_own(visor, visual, body)

	var pivot := Node3D.new()
	pivot.name = "CameraPivot"
	pivot.position.y = 1.6
	_own(pivot, body, body)
	var arm := SpringArm3D.new()
	arm.name = "SpringArm3D"
	arm.spring_length = 4.0
	arm.margin = 0.15
	var sph := SphereShape3D.new()
	sph.radius = 0.2
	arm.shape = sph
	arm.rotation.x = deg_to_rad(-15.0)
	_own(arm, pivot, body)
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov = 70.0
	cam.near = 0.05
	cam.far = 1500.0
	_own(cam, arm, body)
	return body


func _build_outpost(player_scene: PackedScene) -> Node:
	var root := Node3D.new()
	root.name = "OutpostTest"

	# --- environment
	var shader := load("res://scenes/test/outpost_sky.gdshader") as Shader
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = shader
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.68)
	env.ambient_light_energy = 0.8
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	# glow: only the brightest emissives (exterior beacons and lamps, the cave's work lamps and resin) bloom, into a
	# tight halo; interior ceiling panels stay under the threshold (scenes/test/outpost_import.gd EMISSION_TIERS)
	env.glow_intensity = 0.32
	env.glow_strength = 0.8
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 2.0
	for level in 7:
		env.set_glow_level(level, [0.0, 0.6, 0.2, 0.0, 0.0, 0.0, 0.0][level])
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0035
	env.fog_light_color = Color(0.79, 0.73, 0.65)
	env.fog_sky_affect = 0.25
	env.fog_aerial_perspective = 0.25
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	_own(we, root, root)

	# --- sun / day-night cycle
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.set_script(load("res://scenes/test/DayNightCycle.gd"))
	sun.shadow_enabled = true
	# (docs/PERFORMANCE.md: two cascades to 100 m -- four to 150 m cost ~7 ms a frame; the fog hides what's past it)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 100.0
	_own(sun, root, root)
	sun.set("world_environment", we)

	# --- models
	var terrain := (load("res://assets/models/ashen_reaches_terrain.glb") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	terrain.name = "Terrain"
	_own(terrain, root, root)
	var outpost := (load("res://assets/models/hollowfront_outpost.glb") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	outpost.name = "Outpost"
	_own(outpost, root, root)
	# the Ashen Reaches ring around the local terrain, same origin (assets/models/zones/ashen_reaches.glb, imported
	# with outpost_import.gd: trimesh terrain chunks, box / convex props, invisible boundary walls)
	var zone := (load("res://assets/models/zones/ashen_reaches.glb") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	zone.name = "Zone"
	_own(zone, root, root)

	# --- lamps
	var lamps := Node.new()
	lamps.name = "OutpostLamps"
	lamps.set_script(load("res://scenes/test/outpost_lamps.gd"))
	_own(lamps, root, root)
	lamps.set("day_night", sun)

	# --- player at the gate, facing west into the outpost
	var spawn := Marker3D.new()
	spawn.name = "PlayerSpawn_Gate"
	spawn.position = GATE_SPAWN
	spawn.rotation.y = PI / 2.0
	_own(spawn, root, root)
	var player := player_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	player.name = "TestPlayer3D"
	player.position = GATE_SPAWN
	player.rotation.y = PI / 2.0
	_own(player, root, root)

	# --- NPCs from data/npc_roster.cfg at the outpost's NPC_* empties, and the dialogue UI
	var npcs := Node3D.new()
	npcs.name = "Npcs"
	npcs.set_script(load("res://scripts/npc/npc_spawner.gd"))
	_own(npcs, root, root)
	var dialogue := (load("res://scenes/ui/dialogue_box.tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	dialogue.name = "DialogueBox"
	_own(dialogue, root, root)

	# --- ash, dust, smoke, fire, light pulses, ambient audio, dusk haze (built at runtime)
	var atmo := Node3D.new()
	atmo.name = "Atmosphere"
	atmo.set_script(load("res://scripts/fx/atmosphere.gd"))
	_own(atmo, root, root)
	atmo.set("day_night", sun)
	atmo.set("world_environment", we)

	# --- performance: draw distance, occluders, sleeping far mobs / NPCs, the shadow budget, far particles / audio
	var perf := Node.new()
	perf.name = "PerfManager"
	perf.set_script(load("res://scripts/world/perf_manager.gd"))
	_own(perf, root, root)

	# --- quests: HUD (tracker, messages) and journal (L)
	var hud := CanvasLayer.new()
	hud.name = "QuestHud"
	hud.set_script(load("res://scripts/quests/quest_hud.gd"))
	_own(hud, root, root)
	var journal := CanvasLayer.new()
	journal.name = "QuestLogPanel"
	journal.set_script(load("res://scripts/quests/quest_log_panel.gd"))
	_own(journal, root, root)
	# reach-location triggers (QuestData "location" objectives) and quest pickups ("collect" objectives)
	var quest_world := Node3D.new()
	quest_world.name = "QuestWorld"
	_own(quest_world, root, root)
	for key in POIS:
		var poi: Array = POIS[key]
		var marker := zone.get_node("POI_" + key) as Node3D
		var trig := Area3D.new()
		trig.name = "Trigger_" + poi[0]
		trig.set_script(load("res://scripts/quests/quest_trigger_3d.gd"))
		var below: float = poi[4] if poi.size() > 4 else 8.0
		trig.position = marker.position + Vector3.UP * (poi[3].y * 0.5 - below)    # reaches `below` m under the marker
		_own(trig, quest_world, root)
		trig.set("location_id", poi[0])
		trig.set("display_name", poi[1])
		trig.set("aliases", PackedStringArray(poi[2]))
		trig.set("size", poi[3])
		if poi.size() > 5:
			trig.set("approach_message", poi[5])
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ZONE_CONTENT))
	var pickups: Array = QUEST_PICKUPS.duplicate()
	for c: Array in content.get("pickups", []):
		pickups.append([c[0], c[1], Vector3(c[2][0], c[2][1], c[2][2])])
	for i in pickups.size():
		var c: Array = pickups[i]
		var pick := Node3D.new()
		pick.name = "Gather_%s_%02d" % [c[0], i + 1]
		pick.set_script(load("res://scripts/quests/gatherable.gd"))
		pick.position = c[2]
		pick.rotation.y = fposmod(float(i) * 2.399, TAU)        # (each lies its own way)
		_own(pick, quest_world, root)
		pick.set("collect_type", c[0])
	# Pip's pool: fishable (scripts/fishing/fishing_spot.gd finds its Pool_Water mesh and sits on the surface)
	var fishing := Node3D.new()
	fishing.name = "FishingSpot_PipsPool"
	fishing.set_script(load("res://scripts/fishing/fishing_spot.gd"))
	_own(fishing, quest_world, root)
	# the field hubs' fires (RestSpot_<name> markers)
	for key: String in content.get("rest_spots", {}):
		var m := zone.get_node_or_null(key) as Node3D
		if m == null:
			continue
		var rs := Node3D.new()
		rs.name = key
		rs.set_script(load("res://scripts/world/rest_spot.gd"))
		rs.position = m.position
		_own(rs, quest_world, root)
		rs.set("radius", float(content["rest_spots"][key]))

	# discovery triggers (a Discovery_<key> empty per named location: "Discovered: <name>", XP, the zone map)
	for m: Node3D in zone.find_children("Discovery_*", "Node3D", false, false):
		var dt := Area3D.new()
		dt.name = String(m.name)
		dt.set_script(load("res://scripts/world/discovery_trigger_3d.gd"))
		dt.position = m.position + Vector3.UP * 1.0
		_own(dt, quest_world, root)
		dt.set("key", String(m.name).trim_prefix("Discovery_"))
		var key := String(m.name).trim_prefix("Discovery_")
		dt.set("radius", 6.0 if key == "CanyonCave" else 9.0 if key in ["Cavern", "UnderdeepEntrance"] else 14.0)
	# the professions' resource nodes (a ProfNode_<node id>_NN empty each: tools/blender/zone_nodes.py; scrap heaps,
	# veins, wrecks, Sporeleaf, Dune Thistle, Ashblossom, Glowcap -- scripts/professions/resource_node.gd)
	var resource_nodes := Node3D.new()
	resource_nodes.name = "ResourceNodes"
	_own(resource_nodes, quest_world, root)
	for m: Node3D in zone.find_children("ProfNode_*", "Node3D", false, false):
		var rn := Node3D.new()
		rn.name = String(m.name)
		rn.set_script(load("res://scripts/professions/resource_node.gd"))
		rn.position = m.position
		rn.rotation.y = m.rotation.y
		_own(rn, resource_nodes, root)
		var parts := String(m.name).trim_prefix("ProfNode_").rsplit("_", true, 1)
		rn.set("node_type", parts[0])
	# the way into The Underdeep: Hale's seal at the back of The Breach (scripts/world/dungeon_portal.gd)
	var seal := zone.get_node_or_null("POI_UnderdeepEntrance") as Node3D
	if seal:
		var portal := Node3D.new()
		portal.name = "UnderdeepPortal"
		portal.set_script(load("res://scripts/world/dungeon_portal.gd"))
		portal.transform = seal.transform
		_own(portal, quest_world, root)
	# secrets you press F on: Ash Echo datapads, caches, Kassius' verses, the easter eggs, Vex's ledger
	var secrets := Node3D.new()
	secrets.name = "Secrets"
	_own(secrets, quest_world, root)
	for m: Node3D in zone.find_children("*", "Node3D", false, false):
		for prefix in INSPECT_MARKERS:
			var idx := String(m.name).trim_prefix(prefix)
			if String(m.name).begins_with(prefix) and idx.is_valid_int():
				var n := int(idx)
				if prefix == "EchoLog_":
					n = Secrets.echo_for_marker(n)
				elif prefix == "KassiusVerse_":
					n = Secrets.verse_for_marker(n)
				_inspectable(secrets, root, String(m.name), INSPECT_MARKERS[prefix], n, "", m.position)
		if String(m.name).begins_with("Lore_") and String(m.name) != SCREEN_MARKER:
			_inspectable(secrets, root, String(m.name), "lore", 0, String(m.name).trim_prefix("Lore_"), m.position)
	# the Relay Station's live screen: the Kessler handshake loop
	var screen_at := zone.get_node(SCREEN_MARKER) as Node3D
	var screen := Label3D.new()
	screen.name = "KesslerScreen"
	screen.set_script(load("res://scripts/world/screen_loop.gd"))
	screen.transform = screen_at.transform
	_own(screen, secrets, root)
	for egg in EGGS:
		var mesh := zone.get_node(String(egg[0])) as Node3D
		var at: Vector3 = egg[1] if egg[1] is Vector3 else mesh.position
		if egg[1] is String and mesh is MeshInstance3D:
			at = (mesh.transform * (mesh as MeshInstance3D).get_aabb()).get_center()
		var e := _inspectable(secrets, root, "Egg_" + String(egg[0]).trim_suffix("_NoCol"), "egg", 0, egg[0], at)
		e.set("snap_to_ground", egg[2])
	var desk := zone.get_node(LEDGER_MESH) as MeshInstance3D
	var top := desk.transform * desk.get_aabb()
	_inspectable(secrets, root, "VexLedger", "ledger", 0, "", Vector3(top.get_center().x, top.end.y, top.get_center().z))

	# seats: chairs, stools, benches, the cantina booths, crates (F / right-click to sit; scripts/world/sittable.gd)
	var seats := Node3D.new()
	seats.name = "Seats"
	_own(seats, root, root)
	var seat_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SEATS)) if FileAccess.file_exists(SEATS) else {}
	for sd: Dictionary in seat_data.get("seats", []):
		var st := Node3D.new()
		st.name = String(sd.id)
		st.set_script(load("res://scripts/world/sittable.gd"))
		var sp: Array = sd.pos
		st.position = Vector3(sp[0], sp[1], sp[2])
		st.rotation.y = float(sd.yaw)
		_own(st, seats, root)
		st.set("kind", String(sd.kind))
		st.set("seat_id", String(sd.id))
		var stp: Array = sd.get("stand", sp)
		st.set("stand_pos", Vector3(stp[0], stp[1], stp[2]))

	# breakable walls (a cracked *_Breakable panel in the zone model: F kicks it in, scripts/world/breakable_wall.gd)
	for wall: MeshInstance3D in zone.find_children("*_Breakable", "MeshInstance3D", true, false):
		var bw := Node3D.new()
		bw.name = "Breakable_" + String(wall.name).trim_suffix("_Breakable")
		bw.set_script(load("res://scripts/world/breakable_wall.gd"))
		var aabb := wall.transform * wall.get_aabb()          # (the zone sits at the origin, its meshes flat under it)
		bw.position = Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
		_own(bw, quest_world, root)
		bw.set("wall_path", bw.get_path_to(wall))

	# --- combat: navigation mesh (tools/bake_navmesh.gd), drone camps, combat HUD
	var nav := NavigationRegion3D.new()
	nav.name = "Navigation"
	nav.navigation_mesh = load("res://assets/navigation/outpost_navmesh.res")
	_own(nav, root, root)
	# the wall walk's three flights (1.75 m between their rails) are narrower than the bake's 0.75 m agent radius leaves
	# a path on: a link from each foot to its landing (tools/blender/station_integrity_fix.py) puts the walk on the map
	var nav_links := Node3D.new()
	nav_links.name = "NavLinks"
	_own(nav_links, root, root)
	for l: Array in WALKWAY_LINKS:
		var link := NavigationLink3D.new()
		link.name = "NavLink_%s" % l[0]
		link.bidirectional = true
		link.start_position = l[1]
		link.end_position = l[2]
		_own(link, nav_links, root)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	_own(enemies, root, root)
	var mobs: Dictionary = {}
	if FileAccess.file_exists(MOB_SPAWNS):
		mobs = JSON.parse_string(FileAccess.get_file_as_string(MOB_SPAWNS))
	var starter: Dictionary = mobs.get("starter", {})
	for camp in DRONE_CAMPS:
		var sp := Node3D.new()
		sp.name = camp[0]
		sp.set_script(load("res://scripts/combat/enemy_spawn_point.gd"))
		sp.position = camp[2]
		if starter.has(camp[0]):
			var c: Array = starter[camp[0]]
			sp.position = Vector3(c[0], c[1] + 1.5, c[2])      # dropped onto the ground below at runtime
		_own(sp, enemies, root)
		sp.set("enemy_type", camp[1])
		sp.set("count", camp[3])
		sp.set("radius", camp[4])
		sp.set("level_override", _camp_level(camp[1], sp.position))
	for area in ZONE_CAMPS:
		var slots: Array = ZONE_CAMPS[area]
		for i in slots.size():
			var marker := zone.get_node("DroneSpawn_%s_%d" % [area, i + 1]) as Node3D
			var slot: Array = slots[i]
			var sp := Node3D.new()
			sp.name = "Camp_%s_%d_%s" % [area, i + 1, String(slot[0]).trim_suffix("_drone").capitalize()]
			sp.set_script(load("res://scripts/combat/enemy_spawn_point.gd"))
			sp.position = marker.position + Vector3.UP * 1.5      # dropped onto the ground below at runtime
			_own(sp, enemies, root)
			sp.set("enemy_type", slot[0])
			sp.set("count", slot[1])
			sp.set("radius", slot[2])
			sp.set("level_override", _camp_level(slot[0], marker.position))
	for n in CAVE_CAMPS:
		var marker := zone.get_node("BroodSpawn_%d" % n) as Node3D
		var slot: Array = CAVE_CAMPS[n]
		var sp := Node3D.new()
		sp.name = "Brood_Cavern_%d_%s" % [n, String(slot[0]).capitalize()]
		sp.set_script(load("res://scripts/combat/enemy_spawn_point.gd"))
		sp.position = marker.position + Vector3.UP * 1.5      # dropped onto the cave floor at runtime
		_own(sp, enemies, root)
		sp.set("enemy_type", slot[0])
		sp.set("count", slot[1])
		sp.set("radius", slot[2])
		sp.set("level_override", _camp_level(slot[0], marker.position))
	# the Cinder Rats: building camps, roaming patrols; Vex Harrow and the canyon cave's rare elite
	for area in LOOTER_CAMPS:
		var slots: Array = LOOTER_CAMPS[area]
		for i in slots.size():
			var marker := zone.get_node("LooterSpawn_%s_%d" % [area, i + 1]) as Node3D
			var slot: Array = slots[i]
			var sp := _spawn_point(enemies, root, "Rats_%s_%d_%s" % [area, i + 1, String(slot[0]).trim_prefix("cinder_").capitalize()],
				marker.position + Vector3.UP * 0.5, slot[0], slot[1], slot[2], _camp_level(slot[0], marker.position))
			# (respawn: the type's respawn_time)
	for group: Array in ROAMING_RATS:
		var route: Array[Vector3] = []
		for xz: Vector2 in group[2]:
			route.append(Vector3(xz.x, 40.0, xz.y))
		for member: Array in group[1]:
			var sp := _spawn_point(enemies, root, "%s_%s" % [group[0], String(member[0]).trim_prefix("cinder_").capitalize()],
				route[0], member[0], member[1], 2.0, _camp_level(member[0], route[0]))
			sp.set("patrol_points", route)
			sp.set("respawn_time", 120.0)
	for special: Array in SPECIAL_SPAWNS:
		var marker := zone.get_node(String(special[0])) as Node3D
		var lvl: int = special[2] if int(special[2]) > 0 else _camp_level(special[1], marker.position)
		var sp := _spawn_point(enemies, root, "Special_" + String(special[1]).capitalize().replace(" ", ""),
			marker.position + Vector3.UP * 0.5, special[1], 1, 0.0, lvl)
		sp.set("respawn_time", special[3])
		sp.set("wander_radius", 0.5)
	# the quests' extra camps and the Wanted Board's named elites (data/zone_content.json)
	for c: Array in content.get("camps", []):
		var at := Vector3(c[5][0], c[5][1], c[5][2])
		var sp := _spawn_point(enemies, root, String(c[0]), at, c[1], int(c[2]), float(c[3]), _camp_level(c[1], at))
		sp.set("wander_radius", float(c[4]))
	for quest_id: String in content.get("bounties", {}):
		var b: Dictionary = content["bounties"][quest_id]
		var at := Vector3(b.position[0], b.position[1], b.position[2])
		var sp := _spawn_point(enemies, root, "Bounty_" + quest_id.trim_prefix("bounty_").to_pascal_case(), at, String(b.enemy_type),
			int(b.get("count", 1)), float(b.get("radius", 0.0)), int(b.level))
		sp.set("wander_radius", float(b.get("wander", 0.0)))
		sp.set_meta(&"bounty", quest_id)
	for w: Dictionary in mobs.get("wild", []):
		var c: Array = w["position"]
		var sp := Node3D.new()
		sp.name = String(w["name"])
		sp.set_script(load("res://scripts/combat/enemy_spawn_point.gd"))
		sp.position = Vector3(c[0], c[1] + 1.5, c[2])          # dropped onto the ground below at runtime
		_own(sp, enemies, root)
		sp.set("enemy_type", w["enemy_type"])
		sp.set("count", int(w["count"]))
		sp.set("radius", float(w["radius"]))
		sp.set("wander_radius", float(w["wander_radius"]))
		sp.set("level_override", _camp_level(String(w["enemy_type"]), sp.position, true))
	var combat_hud := CanvasLayer.new()
	combat_hud.name = "CombatHud"
	combat_hud.set_script(load("res://scripts/combat/combat_hud.gd"))
	_own(combat_hud, root, root)

	# --- minimap (top right) and the full zone map (M)
	var minimap := CanvasLayer.new()
	minimap.name = "Minimap"
	minimap.set_script(load("res://scripts/ui/minimap.gd"))
	_own(minimap, root, root)
	var zone_map := CanvasLayer.new()
	zone_map.name = "ZoneMap"
	zone_map.set_script(load("res://scripts/ui/zone_map.gd"))
	_own(zone_map, root, root)
	# --- character sheet (C): stats, XP, Credits, bags
	var sheet := CanvasLayer.new()
	sheet.name = "CharacterSheet"
	sheet.set_script(load("res://scripts/ui/character_sheet.gd"))
	_own(sheet, root, root)
	# --- spellbook (P): drag abilities onto the action bar
	var book := CanvasLayer.new()
	book.name = "Spellbook"
	book.set_script(load("res://scripts/ui/spellbook.gd"))
	_own(book, root, root)
	# --- bags (B) and the loot window (right-click a corpse)
	var bags := CanvasLayer.new()
	bags.name = "Bags"
	bags.set_script(load("res://scripts/ui/bags_panel.gd"))
	_own(bags, root, root)
	var shop := CanvasLayer.new()
	shop.name = "ShopWindow"
	shop.set_script(load("res://scripts/ui/shop_window.gd"))
	_own(shop, root, root)
	var loot := CanvasLayer.new()
	loot.name = "LootWindow"
	loot.set_script(load("res://scripts/ui/loot_window.gd"))
	_own(loot, root, root)
	# --- collections journal (J): Ash Echoes, Kassius' verses, caches, discoveries
	var collections := CanvasLayer.new()
	collections.name = "Collections"
	collections.set_script(load("res://scripts/ui/collections_panel.gd"))
	_own(collections, root, root)
	return root


func _spawn_point(parent: Node, root: Node, sp_name: String, pos: Vector3, type: String, count: int, radius: float,
		level: int) -> Node3D:
	var sp := Node3D.new()
	sp.name = sp_name
	sp.set_script(load("res://scripts/combat/enemy_spawn_point.gd"))
	sp.position = pos
	_own(sp, parent, root)
	sp.set("enemy_type", type)
	sp.set("count", count)
	sp.set("radius", radius)
	sp.set("level_override", level)
	return sp


func _inspectable(parent: Node, root: Node, node_name: String, kind: String, index: int, key: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.set_script(load("res://scripts/world/inspectable.gd"))
	n.position = pos
	_own(n, parent, root)
	n.set("kind", kind)
	n.set("index", index)
	n.set("key", key)
	return n


## The level of `enemy_type` spawned at `pos`: its area's band (data/leveling.json, Leveling.level_for(); jitter: wild
## mobs vary by a level within the band).
func _camp_level(enemy_type: String, pos: Vector3, jitter := false) -> int:
	return Leveling.level_for(enemy_type, pos, jitter)
