class_name RecallBeacon
extends RefCounted
## The Recall Beacon (Item.CONSUMABLES "recall_beacon": Director Crane presents one at the Outpost-42 ceremony;
## the Concierge replaces a lost one): use it from the bags -- a CHANNEL s channel (moving, fighting or using it again
## stops it) and you're back where it's keyed, then COOLDOWN s before it works again. Never used up.
## Keyed by an innkeeper (BINDERS: talk to them, then "Key it here"): Ashfall Station (Tamsin's galley -- the default)
## or Outpost-42 (Concierge Okoro, on the Grand Concourse). Kept in QuestLog flags: recall_bind ("ashfall" /
## "outpost42"), recall_ready_at (unix time).

const CHANNEL := 10.0
const COOLDOWN := 900.0
## Innkeepers: roster id -> the place they key the beacon to.
const BINDERS := {"O42_Concierge": "outpost42", "NPC_Tamsin": "ashfall"}
const PLACES := {"ashfall": "Ashfall Station", "outpost42": "Outpost-42"}

static var _channel := false
static var _listening := false
## Tests: skip the channel's wait.
static var instant := false


static func bind() -> String:
	return String(QuestLog.instance().flags.get("recall_bind", "ashfall"))


static func set_bind(place: String) -> void:
	QuestLog.instance().set_flag("recall_bind", place)
	QuestLog.instance().notify.emit("Your Recall Beacon is keyed to %s." % PLACES.get(place, place), "system")


static func cooldown_left() -> float:
	return maxf(float(QuestLog.instance().flags.get("recall_ready_at", 0.0)) - Time.get_unix_time_from_system(), 0.0)


## Gives the player a beacon if they haven't one (the ceremony, the Concierge). True if one was given.
static func grant() -> bool:
	var ql := QuestLog.instance()
	for i in ql.bags.slots.size():
		var it: Item = ql.bags.slots[i]
		if it and it.effect_type == "recall":
			return false
	var b := Item.create_consumable("recall_beacon")
	if b and ql.bags.add_item(b):
		ql.notify.emit("Received: Recall Beacon.", "loot")
		return true
	return false


static func has_beacon() -> bool:
	for it: Item in QuestLog.instance().bags.slots:
		if it and it.effect_type == "recall":
			return true
	return false


## The innkeepers' offer: talking to one opens "Key it here" (Interaction.npc_interacted; connected once, by the player).
static func listen(tree: SceneTree) -> void:
	if _listening:
		return
	_listening = true
	Interaction.instance().npc_interacted.connect(func(npc: Node) -> void:
		var id := String(npc.get("npc_id"))
		if not BINDERS.has(id) or not npc.is_inside_tree():
			return
		var place: String = BINDERS[id]
		var opts: Array[String] = ["Key my Recall Beacon to %s" % PLACES[place]]
		var dis: Array[int] = []
		if bind() == place and has_beacon():
			dis.append(0)
		if id == "O42_Concierge" and not has_beacon():
			opts = ["Replace my Recall Beacon (keyed here)"]
			dis = []
		ChoiceMenu.open(npc.get_tree(), "Recall Beacon", "Keyed to %s now." % PLACES.get(bind(), bind()) if has_beacon() else "You have no beacon.",
			opts, func(i: int) -> void:
				if i == 0:
					if not has_beacon():
						grant()
					set_bind(place), npc as Node3D, dis))


## Starts the channel (the bags' use). False if it can't now (nothing is used up either way).
static func activate(player: Node) -> bool:
	var ql := QuestLog.instance()
	if _channel:
		_channel = false
		ql.notify.emit("Recall cancelled.", "system")
		return false
	if cooldown_left() > 0.0:
		ql.notify.emit("Recall Beacon recharging: %d min %02d s." % [int(cooldown_left()) / 60, int(cooldown_left()) % 60], "system")
		return false
	if player.get("abilities") and player.abilities.in_combat():
		ql.notify.emit("Can't recall in combat.", "system")
		return false
	_channel = true
	ql.notify.emit("Recall Beacon: returning to %s in %d s. Stand still." % [PLACES.get(bind(), bind()), int(CHANNEL)], "system")
	_run(player)
	return false


static func _run(player: Node) -> void:
	var tree := player.get_tree()
	var start: Vector3 = (player as Node3D).global_position
	var t := 0.0
	while _channel and t < CHANNEL and not instant:
		await tree.create_timer(0.2).timeout
		t += 0.2
		if not is_instance_valid(player) or (player as Node3D).global_position.distance_to(start) > 0.4 \
				or (player.get("abilities") and player.abilities.in_combat()):
			if _channel:
				QuestLog.instance().notify.emit("Recall interrupted.", "system")
			_channel = false
			return
	if not _channel:
		return
	_channel = false
	QuestLog.instance().set_flag("recall_ready_at", Time.get_unix_time_from_system() + COOLDOWN)
	await recall(player)


## Takes the player to the beacon's place at once (no channel): the city in or out as needed.
static func recall(player: Node) -> void:
	var tree := player.get_tree()
	var place := bind()
	var u := Underdeep.current(tree)
	if u:
		u.leave(player as Node3D)
	var city := Outpost42City.current(tree)
	if place == "outpost42":
		if city and city.inside:
			Outpost42City._put(player as Node3D, ShuttleFlight.concierge_point(city))
		else:
			await ShuttleFlight.beacon_to_city(tree, player as Node3D)
	else:
		var to := ashfall_point(tree)
		if city and city.inside:
			await ShuttleFlight.beacon_to_ashfall(tree, player as Node3D, to)
		else:
			Outpost42City._put(player as Node3D, to)
	QuestLog.instance().notify.emit("The beacon flares, and you're back at %s." % PLACES.get(place, place), "story")


## Where the beacon brings you home: in front of Tamsin's galley (or the gate).
static func ashfall_point(tree: SceneTree) -> Transform3D:
	var t := tree.current_scene.get_node_or_null("Npcs/NPC_Tamsin") as Node3D
	if t:
		var f := -t.global_basis.z
		f.y = 0.0
		f = f.normalized()
		var at := t.global_position + f * 2.2
		return Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), at)
	var g := tree.current_scene.get_node_or_null("PlayerSpawn_Gate") as Node3D
	return g.global_transform if g else Transform3D(Basis(), IntroCinematic.ARRIVAL)
