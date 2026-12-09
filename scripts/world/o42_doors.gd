class_name O42Doors
extends Node
## Outpost-42's fronts and wayfinding (Outpost42City), from the .blend's markers (tools/blender/outpost42_qol.py):
##   doors     every signed door / shop front is a Door_* marker with one role --
##               interior    a venue you walk into (The Event Horizon, The Gambit Lounge, The Retro Diner, Starlight
##                           Karaoke): its name floats over the entrance
##               storefront  an open shop front, a counter and a shopkeeper behind it (an NPC_* vendor): its name over
##                           the counter
##               closed      a rolled shutter or a locked door, a CLOSED / PRIVATE / STAFF ONLY sign: F -> "It's locked."
##                           (the marker's locked_text)
##   kiosks    the directory at every tram stop's lift (Kiosk_n): the city's map on its screen; F -> the map (ZoneMap)
##             with "You are here" and every venue and shop listed
##   the stage Starlight Karaoke's (Stage_Karaoke): F -> pick a song and sing it
## venues() / shops() feed the maps (MapMarkers.city_marks).

const ROLES := ["interior", "storefront", "closed"]
const VENUE_COLOR := Color(1.0, 0.45, 0.85)
const SHOP_COLOR := Color(1.0, 0.78, 0.35)
const SONGS := [
	["Up the Well", ["Ash on the wind and a light in the hold...", "...we climbed up the Well when the night ran cold...", "...and the stars said: stay."]],
	["Orbit of You", ["Round and round in a decaying orbit...", "...every pass a little closer...", "...burning up for you, baby!"]],
	["Ration Pack Blues", ["Woke up this cycle with a brick on my plate...", "...protein and regret, it's a quarter past eight...", "...ration pack blues, oh lord, ration pack blues."]],
]

var city: Outpost42City
var doors := {}          # marker -> {role, display, label, pos (city), out, width, venue, vendor, shop, locked_text}


func _ready() -> void:
	name = "O42Doors"
	city = get_parent() as Outpost42City
	for n in city.marker_names("Door_"):
		var xf: Transform3D = city.markers[n].xform
		var p := city.marker_props(n)
		var out := -xf.basis.z
		out.y = 0.0
		out = out.normalized() if out.length() > 0.01 else Vector3.FORWARD
		var d := {"marker": n, "role": String(p.get("role", "")), "display": String(p.get("display", "")), "label": String(p.get("label", "")),
			"pos": xf.origin, "out": out, "width": float(p.get("width", 3.0)), "venue": String(p.get("venue", "")),
			"vendor": String(p.get("vendor", "")), "shop": String(p.get("shop", "")), "locked_text": String(p.get("locked_text", ""))}
		doors[n] = d
		match d.role:
			"closed":
				_locked(d)
			"interior":
				_sign(d, d.display.to_upper(), 3.7, 88, 0.0085, VENUE_COLOR, 90.0)
			"storefront":
				_sign(d, d.display, 3.05, 54, 0.006, SHOP_COLOR, 45.0)
	for n in city.marker_names("Kiosk_"):
		_kiosk(n)
	if city.has_marker("Stage_Karaoke"):
		var st := O42Stage.new()
		st.doors = self
		st.name = "Stage_Karaoke"
		city.add_child(st)
		st.position = (city.markers["Stage_Karaoke"].xform as Transform3D).origin


## [{name, pos (world), marker, venue}] the walk-in venues.
func venues() -> Array[Dictionary]:
	return _of("interior")


## [{name, pos (world), marker, shop, vendor}] the storefronts.
func shops() -> Array[Dictionary]:
	return _of("storefront")


func _of(role: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n: String in doors:
		var d: Dictionary = doors[n]
		if d.role == role:
			out.append({"name": d.display, "pos": city.to_global(d.pos), "marker": n, "venue": d.venue, "shop": d.shop, "vendor": d.vendor})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.name) < String(b.name))
	return out


## The name over a venue's door / a shop's counter: holo lettering facing the street.
func _sign(d: Dictionary, text: String, y: float, size: int, px: float, col: Color, seen: float) -> void:
	var l := Label3D.new()
	l.name = "Sign_" + String(d.marker)
	l.text = text
	l.font = UIKit.font("head_bold")
	l.font_size = size
	l.pixel_size = px
	l.outline_size = int(size / 6.0)
	l.outline_modulate = Color(col.r * 0.25, col.g * 0.2, col.b * 0.3, 0.85)
	l.modulate = col
	l.shaded = false
	l.double_sided = false
	l.visibility_range_end = seen
	l.visibility_range_end_margin = 8.0
	l.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	city.add_child(l)
	var out: Vector3 = d.out
	l.transform = Transform3D(Basis.looking_at(-out, Vector3.UP), (d.pos as Vector3) + out * 0.35 + Vector3.UP * y)
	l.add_to_group(&"o42_door_sign")


func _locked(d: Dictionary) -> void:
	var door := O42LockedDoor.new()
	door.info = d
	door.name = "Locked_" + String(d.marker)
	city.add_child(door)
	door.position = (d.pos as Vector3) + (d.out as Vector3) * 0.5


func _kiosk(n: String) -> void:
	var k := O42Kiosk.new()
	k.doors = self
	k.marker = n
	k.name = n
	city.add_child(k)
	k.transform = Transform3D((city.markers[n].xform as Transform3D).basis.orthonormalized(), (city.markers[n].xform as Transform3D).origin)


## The nearest tram stop's name to world point p ("" with no tram).
func stop_near(p: Vector3) -> String:
	if city.tram == null or (city.tram.get("stations") as Array).is_empty():
		return ""
	return String(city.tram.stations[city.tram.nearest_station(p)].name)


# ------------------------------------------------------------------ a closed front

## A shuttered or locked front: F -> it's locked (and why). The reach runs the front's whole width.
class O42LockedDoor extends Node3D:
	var info := {}
	var npc_id := "o42_door"
	var display_name := ""
	var interact_range := 1.8
	var conversation_range := 4.0
	var low_priority := true
	var _hint: Label3D

	func _ready() -> void:
		npc_id = "o42_door_" + String(info.get("marker", name))
		display_name = String(info.get("display", ""))
		add_to_group(&"interactable")
		add_to_group(&"o42_door")
		_hint = Label3D.new()
		_hint.text = interact_prompt()
		_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hint.no_depth_test = true
		_hint.font_size = 22
		_hint.outline_size = 9
		_hint.pixel_size = 0.004
		_hint.position.y = 1.7
		_hint.modulate = Color(1.0, 0.62, 0.5)
		_hint.visible = false
		add_child(_hint)

	func interact_prompt() -> String:
		var what := String(info.get("label", "CLOSED"))
		return "[F] Try the door  (%s)" % what.capitalize() if what != "" else "[F] Try the door"

	## From the front's nearest point (a 12 m shutter is one door).
	func interact_distance(player: Node3D) -> float:
		var along := Vector3(-(info.out as Vector3).z, 0.0, (info.out as Vector3).x)
		var rel := player.global_position - global_position
		var a := clampf(rel.dot(along), -float(info.width) * 0.5, float(info.width) * 0.5)
		return Vector2(rel.x - along.x * a, rel.z - along.z * a).length()

	func _process(_d: float) -> void:
		var p := Interaction.instance().get_player()
		_hint.visible = p != null and absf(p.global_position.y - global_position.y) < 2.0 and interact_distance(p) <= interact_range \
			and not Interaction.instance().dialogue_active
		if _hint.visible:
			var along := Vector3(-(info.out as Vector3).z, 0.0, (info.out as Vector3).x)
			var a := clampf((p.global_position - global_position).dot(along), -float(info.width) * 0.5, float(info.width) * 0.5)
			_hint.position = Vector3(along.x * a, 1.7, along.z * a)

	func interact() -> void:
		var t := String(info.get("locked_text", ""))
		QuestLog.instance().notify.emit(t if t != "" else "It's locked.", "system")


# ------------------------------------------------------------------ directory kiosks

## A directory at a tram stop: a pedestal and two screens showing the city's map. F -> the map, you-are-here.
class O42Kiosk extends Node3D:
	var doors: Node
	var marker := ""
	var npc_id := "o42_kiosk"
	var display_name := "City directory"
	var interact_range := 2.2
	var conversation_range := 5.0
	var _hint: Label3D

	func _ready() -> void:
		npc_id = "o42_kiosk_" + marker
		add_to_group(&"interactable")
		add_to_group(&"o42_kiosk")
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 1.9, 0.3)
		body.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.13, 0.15, 0.18)
		mat.metallic = 0.6
		mat.roughness = 0.4
		body.material_override = mat
		body.position.y = 0.95
		add_child(body)
		var tex := MapMarkers.city_texture()
		for s in [-1.0, 1.0]:
			var scr := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.78, 0.78)
			scr.mesh = q
			var sm := StandardMaterial3D.new()
			sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.albedo_texture = tex
			sm.albedo_color = Color(0.8, 0.95, 1.0)
			scr.material_override = sm
			scr.position = Vector3(0.0, 1.25, s * 0.155)
			scr.rotation.y = 0.0 if s > 0.0 else PI
			add_child(scr)
		var cap := Label3D.new()
		cap.text = "DIRECTORY"
		cap.font = UIKit.font("head_bold")
		cap.font_size = 40
		cap.pixel_size = 0.005
		cap.modulate = Color(0.45, 0.9, 1.0)
		cap.outline_size = 6
		cap.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		cap.position.y = 2.1
		cap.shaded = false
		cap.visibility_range_end = 40.0
		add_child(cap)
		var col := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.9, 1.9, 0.3)
		cs.shape = box
		cs.position.y = 0.95
		col.add_child(cs)
		add_child(col)
		_hint = Label3D.new()
		_hint.text = "[F] City directory"
		_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hint.no_depth_test = true
		_hint.font_size = 24
		_hint.outline_size = 10
		_hint.pixel_size = 0.004
		_hint.position.y = 2.45
		_hint.modulate = Color(0.6, 0.9, 1.0)
		_hint.visible = false
		add_child(_hint)

	func _process(_d: float) -> void:
		var p := Interaction.instance().get_player()
		_hint.visible = p != null and absf(p.global_position.y - global_position.y) < 2.0 and Interaction.flat_distance(self, p) <= interact_range \
			and not Interaction.instance().dialogue_active

	func interact() -> void:
		var zm := ZoneMap.find(get_tree())
		if zm:
			zm.open_directory(global_position)


# ------------------------------------------------------------------ the karaoke stage

## Starlight Karaoke's stage: F -> pick a song (ChoiceMenu), the lyrics come up line by line, the room cheers.
class O42Stage extends Node3D:
	var doors: Node
	var npc_id := "o42_stage"
	var display_name := "Karaoke stage"
	var interact_range := 2.6
	var conversation_range := 6.0
	var _hint: Label3D
	var _singing := false

	func _ready() -> void:
		add_to_group(&"interactable")
		_hint = Label3D.new()
		_hint.text = "[F] Sing"
		_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_hint.no_depth_test = true
		_hint.font_size = 24
		_hint.outline_size = 10
		_hint.pixel_size = 0.004
		_hint.position.y = 1.9
		_hint.modulate = Color(1.0, 0.55, 0.9)
		_hint.visible = false
		add_child(_hint)

	func can_interact() -> bool:
		return not _singing

	func _process(_d: float) -> void:
		var p := Interaction.instance().get_player()
		_hint.visible = not _singing and p != null and absf(p.global_position.y - global_position.y) < 2.0 \
			and Interaction.flat_distance(self, p) <= interact_range and not Interaction.instance().dialogue_active

	func interact() -> void:
		var titles: Array[String] = []
		for s: Array in SONGS:
			titles.append(String(s[0]))
		ChoiceMenu.open(get_tree(), "Starlight Karaoke", "Pick a song. The mic's live.", titles, func(i: int) -> void:
			if i >= 0:
				sing(i), self)

	func sing(i: int) -> void:
		_singing = true
		var player := Interaction.instance().get_player()
		if player and player.has_method("play_emote"):
			player.play_emote("dance")
		var song: Array = SONGS[i]
		QuestLog.instance().notify.emit("You take the mic: \"%s\"" % song[0], "system")
		for line: String in song[1]:
			await get_tree().create_timer(2.6).timeout
			if not is_inside_tree():
				return
			QuestLog.instance().notify.emit("♪ " + line, "story")
		await get_tree().create_timer(2.0).timeout
		QuestLog.instance().set_flag("o42_karaoke_sung")
		QuestLog.instance().notify.emit(["The room whoops and whistles. Someone throws a napkin.", "Polite applause -- and one very enthusiastic Kessler clerk.",
			"A standing ovation from the booth at the back!"][randi() % 3], "system")
		if player and player.has_method("stop_emote"):
			player.stop_emote()
		_singing = false
