extends SceneTree
## The Ashen Reaches' level map (windowed: it renders): godot --path . --resolution 1920x1080 -s res://tools/build_leveling_doc.gd
## Writes assets/renders/quests/leveling_map.png (the zone map tinted by the three quest hubs' regions, the hubs with
## their level bands, every area's level circle, the breadcrumbs from hub to hub, the Wanted Board's lairs and the path
## through the zone; the same image goes to assets/renders/quests/hubs/hubs_map.png) and docs/LEVELING.md (the hubs,
## the level map, every quest by hub and area, the bounties, the XP check), all from data/leveling.json,
## data/quests.json and data/zone_content.json. Rerun after changing any of them.

const IMG := "res://assets/renders/quests/leveling_map.png"
const HUB_IMG := "res://assets/renders/quests/hubs/hubs_map.png"
const DOC := "res://docs/LEVELING.md"
## The image's height (its width follows MapMarkers.WORLD_RECT's aspect).
const SIZE := 1050.0
const TestEnv := preload("res://tools/test_env.gd")
## Each hub's tint on the map.
const HUB_COLORS := {"ashfall_station": Color(0.3, 0.85, 0.4), "breakers_yard": Color(1.0, 0.8, 0.25), "waystation": Color(0.95, 0.35, 0.25)}


class MapView extends Control:
	var tex: Texture2D
	var content: Dictionary

	func w2s(x: float, z: float) -> Vector2:
		return Vector2((x - MapMarkers.WORLD_RECT.position.x) / MapMarkers.WORLD_RECT.size.x * size.x,
			(z - MapMarkers.WORLD_RECT.position.y) / MapMarkers.WORLD_RECT.size.y * size.y)

	func band_color(lo: int) -> Color:
		var t := clampf((lo - 1) / 12.0, 0.0, 1.0)
		return Color(0.35, 0.85, 0.35).lerp(Color(1.0, 0.85, 0.25), minf(t * 2.0, 1.0)).lerp(Color(0.95, 0.25, 0.2), maxf(t * 2.0 - 1.0, 0.0))

	func _label(font: Font, p: Vector2, text: String, fsize: int, col: Color, bg := Color(0, 0, 0, 0.65)) -> void:
		var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		draw_rect(Rect2(p + Vector2(-tw / 2 - 5, -fsize - 4), Vector2(tw + 10, fsize + 8)), bg)
		draw_string(font, p + Vector2(-tw / 2, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)

	func _arrow(a: Vector2, b: Vector2, col: Color) -> void:
		var d := (b - a).normalized()
		var s := 0.0
		var L := a.distance_to(b)
		while s < L - 28.0:                                 # dashed
			draw_line(a + d * s, a + d * minf(s + 16.0, L - 28.0), col, 4.0)
			s += 26.0
		var tip := b - d * 22.0
		var n := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([tip + d * 14.0, tip - d * 6.0 + n * 10.0, tip - d * 6.0 - n * 10.0]), col)

	func _draw() -> void:
		var font := UIKit.font("bold")
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false, Color(0.8, 0.8, 0.8))
		var k := size.x / MapMarkers.WORLD_RECT.size.x
		# the hubs' regions: every 10 m cell tinted by the hub whose region it lies in (Leveling.hub_at)
		var cell := 10.0
		var x := MapMarkers.WORLD_RECT.position.x
		while x < MapMarkers.WORLD_RECT.end.x:
			var z := MapMarkers.WORLD_RECT.position.y
			while z < MapMarkers.WORLD_RECT.end.y:
				var h := Leveling.hub_at(Vector3(x + cell * 0.5, 0.0, z + cell * 0.5))
				draw_rect(Rect2(w2s(x, z), Vector2(cell * k, cell * k) + Vector2.ONE), Color(HUB_COLORS.get(h, Color.WHITE), 0.13))
				z += cell
			x += cell
		# the path
		var pts := PackedVector2Array()
		for id in Leveling.path():
			var c := Leveling.centre(id)
			pts.append(w2s(c.x, c.z))
		draw_polyline(pts, Color(1, 1, 1, 0.3), 2.0)
		# the areas
		for id in Leveling.path():
			var a := Leveling.area(id)
			if String(a.kind) == "hub":
				continue
			var c := Leveling.centre(id)
			var p := w2s(c.x, c.z)
			var l := Leveling.levels(id)
			var col := band_color(l.x)
			draw_circle(p, Leveling.radius(id) * k, Color(col, 0.18))
			draw_arc(p, Leveling.radius(id) * k, 0, TAU, 64, Color(col, 0.9), 3.0)
			_label(font, p + Vector2(0, -Leveling.radius(id) * k - 4.0), "%s  %s" % [String(a.name), ("%d-%d" % [l.x, l.y]) if l.x != l.y else str(l.x)], 15, col.lightened(0.3))
		# the breadcrumbs from hub to hub
		var crumbs := {}
		for qid in QuestData.get_quest_ids():
			var d := QuestData.get_quest_data(qid)
			if d.has("breadcrumb"):
				var from := Leveling.hub_of_giver(String(d.giver))
				crumbs["%s>%s" % [from, d.breadcrumb]] = [from, String(d.breadcrumb)]
		for key: String in crumbs:
			var pair: Array = crumbs[key]
			var ca := Leveling.centre(String(Leveling.hub(pair[0]).area))
			var cb := Leveling.centre(String(Leveling.hub(pair[1]).area))
			_arrow(w2s(ca.x, ca.z), w2s(cb.x, cb.z), Color(0.55, 0.9, 1.0, 0.85))
		# the hubs
		for h: String in Leveling.hubs():
			var hd := Leveling.hub(h)
			var c := Leveling.centre(String(hd.area))
			var p := w2s(c.x, c.z)
			var col: Color = HUB_COLORS.get(h, Color.WHITE)
			draw_circle(p, Leveling.radius(String(hd.area)) * k + 4.0, Color(0, 0, 0, 0.5))
			draw_arc(p, Leveling.radius(String(hd.area)) * k + 4.0, 0, TAU, 48, col, 5.0)
			draw_colored_polygon(MapMarkers.diamond(p, 14.0), Color(0, 0, 0, 0.85))
			draw_colored_polygon(MapMarkers.diamond(p, 10.0), col)
			_label(font, p + Vector2(0, 44), "HUB: %s  %d-%d" % [String(hd.name).to_upper(), int(hd.levels[0]), int(hd.levels[1])], 19, col.lightened(0.35), Color(0, 0, 0, 0.8))
			var sc := Leveling.centre("ashfall_station")
			var d := Vector2(c.x - sc.x, c.z - sc.z).length()
			if d > 1.0:
				_label(font, p + Vector2(0, 66), "%.0f m from the station" % d, 14, UIKit.TEXT)
		# the bounties
		for qid: String in content.get("bounties", {}):
			var b: Dictionary = content.bounties[qid]
			var p := w2s(float(b.position[0]), float(b.position[2]))
			draw_colored_polygon(MapMarkers.diamond(p, 9.0), Color(0, 0, 0, 0.8))
			draw_colored_polygon(MapMarkers.diamond(p, 6.5), Color(0.95, 0.2, 0.2))
			var name := "%s (%d)" % [EnemyTypes.get_enemy_data(String(b.enemy_type)).get("display_name", b.enemy_type), int(b.level)]
			_label(font, p + Vector2(0, 26), name, 13, Color(1.0, 0.55, 0.5), Color(0, 0, 0, 0.75))
		# legend
		var y := size.y - 92.0
		draw_rect(Rect2(Vector2(10, y - 26), Vector2(760, 110)), Color(0, 0, 0, 0.72))
		draw_string(font, Vector2(20, y), "THE ASHEN REACHES, LEVELS 1-13: THREE HUBS", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, UIKit.AMBER)
		draw_string(font, Vector2(20, y + 26), "Tint: each hub's region (green Ashfall Station 1-4, gold Breaker's Yard 4-8, red Waystation Four 8-13)", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIKit.TEXT)
		draw_string(font, Vector2(20, y + 47), "Circles: areas and their levels   Blue arrows: breadcrumb quests from hub to hub", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIKit.TEXT)
		draw_string(font, Vector2(20, y + 68), "Red diamonds: Wanted Board bounties (level)   White line: the way through", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIKit.TEXT)


func _initialize() -> void:
	if not TestEnv.start(self, "build_leveling_doc", ""):
		return
	_run()


func _run() -> void:
	var content: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/zone_content.json"))
	var w := roundf(SIZE * MapMarkers.WORLD_RECT.size.x / MapMarkers.WORLD_RECT.size.y)
	var view := MapView.new()
	view.tex = MapMarkers.map_texture()
	view.content = content
	view.position = Vector2.ZERO
	view.size = Vector2(w, SIZE)
	root.size = Vector2i(int(w), int(SIZE))
	root.add_child(view)
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image().get_region(Rect2i(0, 0, int(w), int(SIZE)))
	for path in [IMG, HUB_IMG]:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
		img.save_png(path)
		print("[leveling] wrote ", path)
	_write_doc(content)
	quit()


func _quest_row(id: String) -> String:
	var d := QuestData.get_quest_data(id)
	var o: Dictionary = d.objective
	var what := String(o.type)
	match what:
		"kill", "kill_collect":
			what = "kill %d %s" % [int(o.count), QuestData.enemy_display_name(String(o.target))]
		"collect":
			what = "collect %d %s" % [int(o.count), String(o.target).replace("_", " ")]
		"location":
			what = "reach %s" % String(o.id).replace("_", " ")
		"talk", "deliver":
			what = "%s %s" % [what, String(o.npc)]
		"secret":
			what = "find %d of Kassius' verses" % int(o.count)
	var needs := String(d.get("prerequisite", ""))
	var tag := " *(main)*" if String(d.quest_type) == "main" else ""
	if d.has("breadcrumb"):
		tag += " *(breadcrumb to %s)*" % Leveling.hub(String(d.breadcrumb)).name
	return "| %d%s | %s%s | %s | %s | %s | %d |" % [int(d.level), (" (from %d)" % int(d.min_level)) if int(d.min_level) > maxi(int(d.level) - 2, 1) else "", d.title,
		tag, d.giver, what, QuestData.get_quest_data(needs).get("title", "") if needs != "" else "", int(d.rewards.xp)]


## The hub a quest belongs to: its area's hub, or for a breadcrumb the hub its giver stands in.
static func quest_hub(id: String) -> String:
	var d := QuestData.get_quest_data(id)
	if d.has("breadcrumb"):
		return Leveling.hub_of_giver(String(d.giver))
	return Leveling.hub_of_area(String(d.area))


func _write_doc(content: Dictionary) -> void:
	var md := PackedStringArray()
	md.append("# The Ashen Reaches: levels 1-13")
	md.append("")
	md.append("Generated by `tools/build_leveling_doc.gd` from `data/leveling.json`, `data/quests.json` and `data/zone_content.json` -- edit the data, then rerun it (windowed). Where every site stands: `tools/blender/zone_layout.py`.")
	md.append("")
	md.append("![The level map: hubs, regions and level bands](../assets/renders/quests/leveling_map.png)")
	md.append("")
	md.append("## Three hubs, three regions")
	md.append("")
	md.append("The zone runs 840 m east-west by 600 m north-south. Each quest hub owns a region and a level band: every quest its people hand out happens in its own region and is turned in back at the hub, and a breadcrumb quest hands you on to the next hub. No hub's quests reach into another hub's region (`tools/verify_zone_quests.gd` checks it), and each hub's Wanted Board posts only its own region's bounties. Screenshots of each hub: `assets/renders/quests/hubs/`.")
	md.append("")
	var quests_by_hub := {}
	for id in QuestData.get_quest_ids():
		if not QuestData.get_quest_data(id).get("requires_systems", []).is_empty():
			continue
		var h := quest_hub(id)
		if not quests_by_hub.has(h):
			quests_by_hub[h] = []
		quests_by_hub[h].append(id)
	var station_c := Leveling.centre("ashfall_station")
	for h: String in Leveling.hubs():
		var hd := Leveling.hub(h)
		var c := Leveling.centre(String(hd.area))
		var areas := PackedStringArray()
		for a: String in hd.areas:
			if a != String(hd.area):
				var l := Leveling.levels(a)
				areas.append("%s (%d-%d)" % [Leveling.area(a).name, l.x, l.y])
		var crumbs := PackedStringArray()
		for id in quests_by_hub.get(h, []):
			var d := QuestData.get_quest_data(id)
			if d.has("breadcrumb"):
				crumbs.append("*%s* (%s, to %s)" % [d.title, d.giver, Leveling.hub(String(d.breadcrumb)).name])
		md.append("### %s (levels %d-%d)" % [hd.name, int(hd.levels[0]), int(hd.levels[1])])
		md.append("")
		if h == "ashfall_station":
			md.append("- **Where:** the walled station at the zone's centre.")
		else:
			md.append("- **Where:** %.0f m from the station (centre %d, %d)." % [Vector2(c.x - station_c.x, c.z - station_c.z).length(), int(c.x), int(c.z)])
		md.append("- **Region:** %s." % ", ".join(areas))
		md.append("- **Quest givers:** %s; the hub's Wanted Board." % ", ".join(PackedStringArray(hd.givers)))
		md.append("- **Breadcrumbs out:** %s." % (", ".join(crumbs) if not crumbs.is_empty() else "none (the last hub: *Into the Underdeep* points at the dungeon)"))
		var wild := PackedStringArray()
		for b: Array in hd.wild:
			wild.append(("up to %d m from the station: %d-%d" % [b[0], b[1][0], b[1][1]]) if b[0] < 9000 else ("further out: %d-%d" % [b[1][0], b[1][1]]))
		md.append("- **Wild mobs** outside the region's areas: %s." % ", ".join(wild))
		md.append("")
	md.append("- **Breaker's Yard** is a fortified camp of scrappers and ship-breakers at the end of the west road: a patchwork wall of hull plates, three gates with guards, a gantry over a hull section, the scrap heap, a repair shack and its bench, Quartermaster Nell's stall, Vosk's still, bunk tents, the Watch's radio table, a watchtower, the fire (a rest spot). The Worker Camp's crews moved out here when the drones turned; the Worker Camp is a plain, empty location again.")
	md.append("- **Waystation Four** is an old Kessler roadside post the Watch and a handful of Ashfall people took back and walled in, out beyond the Foundry and the crevasse: the company cabin and its mark, Quill's counter, the comms mast, the infirmary, a concrete T-wall with three guarded gates, a watchtower, floodlights, the fire (a rest spot).")
	md.append("- Mira's story follows you out over the hubs' radios (Sergeant Wren's at the yard, Lieutenant Cole's mast at the waystation); Kael's Cinder Rat chain, Iri's Deep Fever files and the Hale brothers' Shaft Nine go to the waystation's people.")
	md.append("")
	md.append("## The level map")
	md.append("")
	md.append("Every camp and wild mob takes its area's level band (`scripts/world/leveling.gd`): the band's low end plus its type's `band_offset`, wild mobs +0 or +1, elites the low end + %d. Outside every area its hub region's wild band applies (above)." % int(Leveling.data().elite_bonus))
	md.append("")
	md.append("| Order | Area | Hub | Levels | Kind | Centre (x, z) | Radius |")
	md.append("|---|---|---|---|---|---|---|")
	var i := 1
	for id in Leveling.path():
		var a := Leveling.area(id)
		var l := Leveling.levels(id)
		md.append("| %d | %s | %s | %s | %s | %s, %s | %d m |" % [i, a.name, Leveling.hub(Leveling.hub_of_area(id)).get("name", "-"), ("%d-%d" % [l.x, l.y]) if l.x != l.y else str(l.x), a.kind, a.centre[0], a.centre[1], int(a.radius)])
		i += 1
	var u: Dictionary = Leveling.data().underdeep
	md.append("| -- | %s | Waystation Four | %d-%d | dungeon | (under The Breach) | -- |" % [u.name, int(u.levels[0]), int(u.levels[1])])
	md.append("")
	md.append("## Quests by hub and area")
	md.append("")
	var total_xp := 0.0
	var n := 0
	for h: String in Leveling.hubs():
		md.append("### %s" % Leveling.hub(h).name)
		md.append("")
		var by_area := {}
		for id in quests_by_hub.get(h, []):
			var d := QuestData.get_quest_data(id)
			if d.get("repeatable", false):
				continue
			if not by_area.has(String(d.area)):
				by_area[String(d.area)] = []
			by_area[String(d.area)].append(id)
			total_xp += float(d.rewards.xp)
			n += 1
		for area in Leveling.path():
			if not by_area.has(area):
				continue
			md.append("#### %s (%d-%d)" % [Leveling.area(area).name, Leveling.levels(area).x, Leveling.levels(area).y])
			md.append("")
			md.append("| Level | Quest | Giver | Objective | Needs | XP |")
			md.append("|---|---|---|---|---|---|")
			var list: Array = by_area[area]
			list.sort_custom(func(a: String, b: String) -> bool: return int(QuestData.get_quest_data(a).level) < int(QuestData.get_quest_data(b).level))
			for id in list:
				md.append(_quest_row(id))
			md.append("")
	md.append("## The Wanted Boards (daily bounties)")
	md.append("")
	md.append("Named elites at their lairs, about 2 levels above their area; each hub's board posts its own region's bounties, and every bounty can be claimed once a day (`QuestLog.today()`).")
	md.append("")
	md.append("| Bounty | Board | Level | Tag | Last seen | Mechanic |")
	md.append("|---|---|---|---|---|---|")
	for qid: String in content.bounties:
		var d := QuestData.get_quest_data(qid)
		var t := EnemyTypes.get_enemy_data(String(content.bounties[qid].enemy_type))
		md.append("| %s | %s | %d | %s | %s | %s |" % [String(d.title).trim_prefix("Wanted: "), Leveling.hub(Leveling.hub_of_area(String(d.area))).get("name", "-"), int(d.level), String(d.bounty.tag), String(d.bounty.location), String(t.get("mechanic", {}).get("type", ""))])
	md.append("")
	md.append("## The XP check")
	md.append("")
	var to13 := PlayerStats.xp_for_level(13)
	md.append("%d quests give %.0f XP; level 13 takes %.0f XP (Classic WoW's table). With the kills their objectives need (each worth 45 + 5 x level) and a couple of travel kills per quest, a new character who takes every quest leaves the station at about level 6-7, the yard at about 10 (each a level or two past the hub's band: every quest is worth 8-12 same-level kills, `tools/verify_balance.gd`) and reaches 13 as the waystation's last quests are turned in -- `tools/verify_zone_quests.gd` walks it, checks each hub's exit level and that no quest is out of reach at the level its prerequisites leave you." % [n, total_xp, to13])
	var f := FileAccess.open(DOC, FileAccess.WRITE)
	f.store_string("\n".join(md) + "\n")
	f.close()
	print("[leveling] wrote ", DOC)
