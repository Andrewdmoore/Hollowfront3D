extends Node
## Outpost-42's places to use (Outpost42City), from the .blend's markers:
##   lifts        every Elevator_* (levels: the deck heights): a panel on each level, F -> the floors (ChoiceMenu), a short
##                ride (the doors, a hum, a dip to black)
##   seats        every Sit_* (benches, sofas, stools, booths, the chess and card chairs, the ceremony and terminal seats):
##                a Sittable each, with its chunk (the crowd sits on them too: O42People)
##   discoveries  every Discovery_* (radius): "Discovered: <name>" (Secrets.discover("O42_<name>"); data/secrets.json)
##   the pond     the Arboretum pond's angling spot (FishingSpot, pool "arboretum_pond": its own catches)
##   secrets      Secret_n -> Secret_n_Exit (the Event Horizon's back-room hatch, the Pipeway's loose panel, the west
##                ladder), Secret_3 the smugglers' vault door; Cache_n: a hidden cache each (Secrets.open_city_cache)
##   for fun      chess tables (sit down and play: ChessWindow), arcade cabinets (play a round), telescopes (Ashfall,
##                close up), notice boards (the city's notices)
##   barriers     the hangar mouth's force field and the Kessler Spire's sealed gate (invisible walls); the gate tells
##                you so; the Docks' shuttle terminal home (ShuttleTerminal "docks")

const SIT_KIND := {"EventHorizon": "stool", "Lounge": "booth", "Chess": "stool", "HoloCards": "stool", "GameRoom": "stool",
	"Terminal": "bench", "Ceremony": "bench", "Diner_Stool": "stool", "Diner_Booth": "booth", "Karaoke_Booth": "booth"}
## The Gambit Lounge's cabinets (Arcade_Cabinet_n: the city's arcade), by number.
const ARCADE_GAMES := ArcadeGames.GAMES

var city: Outpost42City
var pond: FishingSpot
var _by_chunk := {}       # chunk -> [marker names of seats]


func _ready() -> void:
	name = "O42Places"
	city = get_parent() as Outpost42City
	for n in city.marker_names("Sit_"):
		var ch := city.chunk_at((city.markers[n].xform as Transform3D).origin, true)
		(_by_chunk.get_or_add(ch, []) as Array).append(n)
	city.chunk_loaded.connect(_on_chunk)
	_lifts()
	_discoveries()
	_pond()
	_secrets()
	_fun()
	_barriers()


func _on_chunk(k: String, node: Node3D) -> void:
	for n: String in _by_chunk.get(k, []):
		var xf: Transform3D = city.markers[n].xform
		var s := Sittable.new()
		s.name = "Seat_" + n
		s.seat_id = n
		var kind := "bench"
		for key: String in SIT_KIND:
			if n.contains(key):
				kind = SIT_KIND[key]
		s.kind = kind
		var fwd := -xf.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
		s.stand_pos = city.to_global(xf.origin + fwd * 0.55)
		s.transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), xf.origin)
		node.add_child(s)


## The seat at marker `n` if its chunk is in (O42People sits the crowd on them).
func seat(n: String) -> Sittable:
	for k: String in city.chunks:
		var c: Dictionary = city.chunks[k]
		if c.state == "in":
			var s := (c.node as Node3D).get_node_or_null("Seat_" + n) as Sittable
			if s:
				return s
	return null


# ------------------------------------------------------------------ lifts

func _lifts() -> void:
	for n in city.marker_names("Elevator_"):
		var levels: Array = city.marker_props(n).get("levels", [])
		if levels.size() < 2:
			continue
		var base: Transform3D = city.markers[n].xform
		for y in levels:
			var p := O42Panel.new()
			p.kind = "lift"
			p.label = "[F] Lift"
			p.data = {"levels": levels, "base": base, "here": float(y), "name": n}
			p.places = self
			p.name = "Lift_%s_%d" % [n, int(y)]
			city.add_child(p)
			p.position = Vector3(base.origin.x, float(y), base.origin.z) + (-base.basis.z).normalized() * 1.4


static func level_name(n: String, y: float) -> String:
	if n.begins_with("Elevator_Tram"):
		return "Tram platform" if y > 5.0 else "Ring Promenade"
	if n.begins_with("Elevator_Freight"):
		return "The Underdecks" if y < -5.0 else "Ring Promenade"
	return {0: "Concourse floor", 9: "Gallery", 18: "Upper terrace"}.get(int(round(y)), "Deck %d" % int(y))


func ride_lift(p: O42Panel, to_y: float) -> void:
	var player := Interaction.instance().get_player()
	if player == null:
		return
	var base: Transform3D = p.data.base
	var fade := ColorRect.new()
	var layer := CanvasLayer.new()
	layer.layer = 50
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(fade)
	city.add_child(layer)
	var tw := city.create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.35)
	await tw.finished
	var at := city.to_global(Vector3(base.origin.x, to_y, base.origin.z))
	Outpost42City._put(player, Transform3D(Basis(Vector3.UP, atan2((base.basis.z).x, (base.basis.z).z)), at))
	await city.get_tree().create_timer(0.6).timeout
	var tw2 := city.create_tween()
	tw2.tween_property(fade, "color:a", 0.0, 0.35)
	await tw2.finished
	layer.queue_free()


# ------------------------------------------------------------------ discoveries, the pond

func _discoveries() -> void:
	for n in city.marker_names("Discovery_"):
		var d := DiscoveryTrigger3D.new()
		d.key = "O42_" + String(n).trim_prefix("Discovery_")
		d.radius = float(city.marker_props(n).get("radius", 14.0))
		d.name = "Discovery_" + d.key
		city.add_child(d)
		d.position = (city.markers[n].xform as Transform3D).origin


func _pond() -> void:
	var spots := city.marker_names("Fishing_Spot_")
	if spots.is_empty():
		return
	var c := Vector3.ZERO
	for n in spots:
		c += (city.markers[n].xform as Transform3D).origin
	c /= spots.size()
	var r := 0.0
	for n in spots:
		var o: Vector3 = (city.markers[n].xform as Transform3D).origin
		r += Vector2(o.x - c.x, o.z - c.z).length()
	r = r / spots.size() - 2.5
	pond = FishingSpot.new()
	pond.name = "FishingSpot_ArboretumPond"
	pond.water_mesh = ""
	pond.display_name = "The Arboretum Pond"
	pond.pool = "arboretum_pond"
	pond.npc_id = "ArboretumPond"
	pond.radius = maxf(r, 3.0)
	pond.centre = city.to_global(Vector3(c.x, 0.25, c.z))
	city.add_child(pond)


# ------------------------------------------------------------------ secrets and caches

func _secrets() -> void:
	for n in city.marker_names("Secret_"):
		var tail := String(n).trim_prefix("Secret_")
		if not tail.is_valid_int():
			continue
		var exit := "Secret_%s_Exit" % tail
		var p := O42Panel.new()
		p.places = self
		p.name = "Secret_%s" % tail
		if city.has_marker(exit):
			p.kind = "passage"
			p.label = "[F] " + ("Pry the loose panel" if tail != "1" else "Open the hatch")
			p.data = {"to": exit, "leads_to": String(city.marker_props(n).get("leads_to", ""))}
			var back := O42Panel.new()
			back.places = self
			back.kind = "passage"
			back.label = "[F] Climb back up"
			back.data = {"to": n, "leads_to": "back the way you came"}
			back.name = "Secret_%s_Back" % tail
			city.add_child(back)
			back.position = (city.markers[exit].xform as Transform3D).origin
		else:
			p.kind = "vault"
			p.label = "[F] Try the vault door"
			p.data = {"leads_to": String(city.marker_props(n).get("leads_to", ""))}
		city.add_child(p)
		p.position = (city.markers[n].xform as Transform3D).origin
	for n in city.marker_names("Cache_"):
		var i := Inspectable.new()
		i.kind = "o42cache"
		i.index = int(String(n).trim_prefix("Cache_"))
		i.name = "Inspect_" + n
		city.add_child(i)
		i.position = (city.markers[n].xform as Transform3D).origin


func use_passage(p: O42Panel) -> void:
	var player := Interaction.instance().get_player()
	if player == null:
		return
	var to := String(p.data.to)
	var first: bool = not QuestLog.instance().flags.get("o42_passage:" + String(p.name), false)
	QuestLog.instance().set_flag("o42_passage:" + String(p.name))
	if first and to.ends_with("_Exit"):
		QuestLog.instance().record_secret("o42_passage")
		QuestLog.instance().notify.emit("A hidden way: %s." % String(p.data.leads_to), "story")
	await ride_to(player, city.marker_xform(to))


func ride_to(player: Node3D, xf: Transform3D) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(fade)
	city.add_child(layer)
	var tw := city.create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.4)
	await tw.finished
	city.stream(city.to_local(xf.origin))
	for i in 30:                                 # (the far end's chunk in: its floor to stand on)
		if city.chunk_at(city.to_local(xf.origin), true) == "" or city.is_loaded(city.chunk_at(city.to_local(xf.origin), true)):
			break
		await city.get_tree().process_frame
		city.stream(city.to_local(xf.origin))
	await city.get_tree().physics_frame
	Outpost42City._put(player, Transform3D(xf.basis, landing(xf.origin, player)))
	await city.get_tree().create_timer(0.5).timeout
	var tw2 := city.create_tween()
	tw2.tween_property(fade, "color:a", 0.0, 0.4)
	await tw2.finished
	layer.queue_free()


## A floor to stand on at `at`'s height: there, or the nearest within LANDING_REACH m (a passage's end marker over a
## gap or a pipe: the compact pass moved the Underdecks' pieces round it).
const LANDING_REACH := 10.0


func landing(at: Vector3, who: Node3D = null) -> Vector3:
	var space := city.get_world_3d().direct_space_state
	var skip: Array[RID] = []
	if who is CollisionObject3D:
		skip.append((who as CollisionObject3D).get_rid())
	for r in [0.0, 1.0, 2.0, 3.0, 4.5, 6.0, 8.0, LANDING_REACH]:
		for k in (1 if r == 0.0 else 12):
			var a := TAU * k / 12.0
			var p := at + Vector3(cos(a) * r, 0.0, sin(a) * r)
			var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.6, p + Vector3.DOWN * 1.6, 1, skip)
			var hit := space.intersect_ray(q)
			if not hit.is_empty() and (hit.normal as Vector3).y > 0.7:
				return hit.position
	return at


# ------------------------------------------------------------------ for fun

const NOTICES := ["MAGLEV SERVICE: all eight stations, all cycle. Mind the gap.",
	"THE ARBORETUM POND is open to licensed anglers. Catch and release the Moonscale Koi, please -- Conservator Moreau",
	"LOST: one Kessler survey badge, grey and amber. Reward. Ask at the Embassy. No questions.",
	"THE EVENT HORIZON: open every cycle. The stage awaits a voice from down the Well.",
	"KESSLER SPIRE: closed to visitors by order of the Directorate.",
	"THE GAMBIT LOUNGE: chess tables open to all. Take a seat: the house computer plays at three strengths, or bring a friend."]


func _fun() -> void:
	for n in city.marker_names("Chess_Table_"):
		_panel(n, "chess", "[F] Chess table")
	for n in city.marker_names("Arcade_Cabinet_"):
		_panel(n, "arcade", "[F] Play %s" % _game(n))
	for n in city.marker_names("HoloCard_Table_"):
		_panel(n, "holocards", "[F] Play holo-cards")
		_holo_cards(n)
	for n in city.marker_names("Telescope_"):
		_panel(n, "telescope", "[F] Look through the telescope")
	for n in city.marker_names("NoticeBoard_"):
		_panel(n, "notices", "[F] Notices & odd-jobs")


## Over each holo-card table: a hand of the house deck's cards (T_O42_HoloCards.png, tools/o42_holocards_tex.py), one
## standing over the felt facing each seat, and the dealer's two face up on the felt -- readable cards, lit but not
## glaring (unshaded at the texture's own brightness: under the glow threshold). They turn and bob slowly.
const CARD_SIZE := Vector2(0.26, 0.39)
const CARD_TEX := "res://assets/models/zones/outpost42/T_O42_HoloCards.png"
static var _card_mats: Array[StandardMaterial3D] = []


static func card_material(i: int) -> StandardMaterial3D:
	if _card_mats.is_empty():
		var tex := load(CARD_TEX) as Texture2D
		for c in 8:
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_texture = tex
			m.albedo_color = Color(1.1, 1.1, 1.1, 0.92)
			m.uv1_scale = Vector3(0.25, 0.5, 1.0)
			m.uv1_offset = Vector3((c % 4) * 0.25, (c / 4) * 0.5, 0.0)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			_card_mats.append(m)
	return _card_mats[i % 8]


func _holo_cards(n: String) -> void:
	var xf: Transform3D = city.markers[n].xform
	var hand := Node3D.new()
	hand.name = "HoloCards_" + n
	hand.set_script(preload("res://scripts/world/o42_holo_hand.gd"))
	city.add_child(hand)
	hand.position = Vector3(xf.origin.x, xf.origin.y, xf.origin.z)
	var t := int(n.trim_prefix("HoloCard_Table_"))
	var quad := QuadMesh.new()
	quad.size = CARD_SIZE
	for j in 5:                            # (the seats stand round the table every 72 degrees: Sit_HoloCards_<t>_<j>)
		var a := deg_to_rad(j * 72.0)
		var dir := Vector3(cos(a), 0.0, -sin(a))       # (Blender polar(r, deg) -> Godot: x, -y)
		var card := MeshInstance3D.new()
		card.mesh = quad
		card.material_override = card_material(t * 3 + j)
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card.position = dir * 0.62 + Vector3.UP * 0.42
		card.basis = Basis.looking_at(-dir, Vector3.UP)    # (-Z inward: the quad's face, +Z, out to the seat)
		hand.add_child(card)
	for k in 2:                            # the dealer's two, face up on the felt
		var card := MeshInstance3D.new()
		card.mesh = quad
		card.material_override = card_material(t + 5 + k)
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		card.position = Vector3(-0.17 + k * 0.34, 0.02, 0.0)
		card.rotation = Vector3(-PI / 2, 0.0, 0.0)
		hand.add_child(card)


func _panel(n: String, kind: String, label: String) -> O42Panel:
	var p := O42Panel.new()
	p.places = self
	p.kind = kind
	p.label = label
	p.data = {"marker": n}
	p.name = "Panel_" + n
	city.add_child(p)
	var xf: Transform3D = city.markers[n].xform
	var f := -xf.basis.z
	f.y = 0.0
	p.position = Vector3(xf.origin.x, xf.origin.y if kind != "chess" else xf.origin.y - 0.8, xf.origin.z) + (f.normalized() * (0.9 if kind == "arcade" else 0.0))
	return p


func use_fun(p: O42Panel) -> void:
	var player := Interaction.instance().get_player()
	var reader := ReaderPanel.instance()
	match p.kind:
		"chess":
			QuestLog.instance().set_flag("o42_chess_seen")
			sit_at_chess(String(p.data.get("marker", "")), player)
		"arcade":
			ArcadeWindow.instance().open(_game(String(p.data.get("marker", ""))))
		"holocards":
			HoloCardsWindow.instance().open(String(p.data.get("marker", "")))
		"telescope":
			reader.open("Telescope", "The Observation Lounge", "Ashfall fills the eyepiece: the ash bands, the dark scar of the Reaches, and -- if you know where to look -- a pinprick of light that is Ashfall Station, still burning its lamps.", p)
		"notices":
			ChoiceMenu.open(get_tree(), "Notice Board", "Outpost-42", ["Today's odd-jobs", "Read the notices"] as Array[String], func(i: int) -> void:
				if i == 0:
					JobsWindow.instance().open()
				elif i == 1:
					reader.open("Notice Board", "Outpost-42", "\n\n".join(NOTICES), p), p)


static func _game(cabinet: String) -> String:
	var k := cabinet.trim_prefix("Arcade_Cabinet_")
	return ARCADE_GAMES[(int(k) - 1) % ARCADE_GAMES.size()] if k.is_valid_int() else ARCADE_GAMES[0]


## Chess_Table_n: the player takes the nearer free chair (Sit_Chess_n_0 / _1) and the board opens (ChessWindow); held
## in the seat while it's open, stood up when it closes.
func sit_at_chess(table: String, player: Node3D) -> void:
	var n := table.trim_prefix("Chess_Table_")
	var chair: Sittable = null
	var best := 1e9
	for k in ["0", "1"]:
		var s := seat("Sit_Chess_%s_%s" % [n, k])
		if s and player and (s.is_free() or s.occupant == player) and s.global_position.distance_to(player.global_position) < best:
			best = s.global_position.distance_to(player.global_position)
			chair = s
	if chair and player and player.has_method("sit_on"):
		player.sit_on(chair)
		player.set("seat_locked", true)
	var w := ChessWindow.instance()
	w.open(table, chair)
	if not w.closed.is_connected(_chess_closed):
		w.closed.connect(_chess_closed)


func _chess_closed() -> void:
	var player := Interaction.instance().get_player()
	if player:
		player.set("seat_locked", false)
		if player.has_method("stand_up") and player.get("seat") != null:
			player.stand_up()


# ------------------------------------------------------------------ barriers

func _barriers() -> void:
	if city.has_marker("Shield_Docks"):
		var pr := city.marker_props("Shield_Docks")
		_wall("Barrier_DocksShield", city.markers["Shield_Docks"].xform, Vector3(float(pr.get("width", 240.0)), float(pr.get("height", 55.0)), 1.0))
	for n in city.marker_names("Spire_SealedGate"):
		var xf: Transform3D = city.markers[n].xform
		_wall("Barrier_SpireGate", Transform3D(xf.basis, xf.origin + Vector3.UP * 8.0), Vector3(22.0, 16.0, 1.2))
		var p := O42Panel.new()
		p.places = self
		p.kind = "sealed"
		p.label = "[F] The sealed gate"
		p.name = "SpireGate"
		city.add_child(p)
		p.position = xf.origin + (xf.basis.z).normalized() * 1.5
	if city.has_marker("Spawn_Arrival"):
		var t := ShuttleTerminal.new()
		t.mode = "docks"
		t.name = "ShuttleTerminal_Docks"
		city.add_child(t)
		t.position = (city.markers["Spawn_Arrival"].xform as Transform3D).origin + Vector3(3.5, 0.0, -5.0)


func _wall(n: String, xf: Transform3D, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.name = n
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	city.add_child(b)
	b.transform = Transform3D(xf.basis.orthonormalized(), xf.origin)


## Something in the city you press F on (lifts, passages, the fun things, the sealed gate).
class O42Panel extends Node3D:
	var places: Node
	var kind := ""
	var label := ""
	var data := {}
	var npc_id := "o42_panel"
	var display_name := ""
	var interact_range := 2.4
	var conversation_range := 6.0
	var low_priority := true
	var _hint: Label3D

	func _ready() -> void:
		npc_id = "o42_%s_%s" % [kind, name]
		add_to_group(&"interactable")
		add_to_group(&"o42_panel")
		_hint = Label3D.new()
		_hint.text = label
		_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hint.no_depth_test = true
		_hint.font_size = 24
		_hint.outline_size = 10
		_hint.pixel_size = 0.004
		_hint.position.y = 1.5
		_hint.modulate = Color(0.6, 0.9, 1.0) if kind != "sealed" else Color(1.0, 0.7, 0.35)
		_hint.visible = false
		add_child(_hint)

	func _process(_d: float) -> void:
		var p := Interaction.instance().get_player()
		var level := p != null and absf(p.global_position.y - global_position.y) <= 2.0
		interact_range = 2.4 if level else 0.0
		_hint.visible = level and Interaction.flat_distance(self, p) <= interact_range and not Interaction.instance().dialogue_active

	func interact() -> void:
		match kind:
			"lift":
				var opts: Array[String] = []
				var dis: Array[int] = []
				var levels: Array = data.levels
				for i in levels.size():
					opts.append(places.level_name(String(data.name), float(levels[i])))
					if is_equal_approx(float(levels[i]), float(data.here)):
						dis.append(i)
				ChoiceMenu.open(get_tree(), "Lift", "Where to?", opts, func(i: int) -> void:
					if i >= 0:
						places.ride_lift(self, float(levels[i])), self, dis)
			"passage":
				places.use_passage(self)
			"vault":
				QuestLog.instance().set_flag("o42_vault_found")
				ReaderPanel.instance().open("The Smugglers' Vault", "The Underdecks", "A heavy door with a Kessler lock -- stripped, rewired, and padlocked over with something older. Scratched beside the handle: VEX WAS HERE. DON'T BOTHER.\n\nWhatever was inside left in a hurry: the crates in the passage are empty, but someone's been hiding things all down the Pipeway.", self)
			"sealed":
				QuestLog.instance().set_flag("o42_spire_sealed_seen")
				ReaderPanel.instance().open("KESSLER DEEPWORKS", "The Spire's gate", "AUTHORIZED PERSONNEL ONLY.\n\nThe gate doesn't even have a handle on this side. Behind the dark glass, a lift light blinks down, and down, and down -- far further than the Spire is tall.", self)
			_:
				places.use_fun(self)
