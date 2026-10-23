class_name UIIcons
extends RefCounted
## The HUD's icon art (tools/build_icons.gd draws it: 64x64, dark rounded frame, colour-coded symbol), by name:
##   UIIcons.ability("Rail Shot")   assets/icons/abilities/rail_shot.png (Ability.from_dict sets icon_texture from it)
##   UIIcons.status("Frozen")       assets/icons/status/frozen.png (the buff / debuff rows' states)
##   UIIcons.ui("Character")        assets/icons/ui/character.png (micro-menu, bag slots)
##   UIIcons.talent("talent:crit")  assets/icons/talents/crit.png (talent nodes; "ability:<name>" for ability nodes)
## null when there is no icon for that name (callers fall back to drawing the name's initials).

const ROOT := "res://assets/icons"

static var _cache := {}


static func slug(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		out += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	while out.contains("__"):
		out = out.replace("__", "_")
	return out.trim_suffix("_").trim_prefix("_")


static func ability(ability_name: String) -> Texture2D:
	return _load("abilities", ability_name)


static func status(state_name: String) -> Texture2D:
	return _load("status", state_name)


static func ui(icon_name: String) -> Texture2D:
	return _load("ui", icon_name)


## A talent node's icon (data/talents.json "icon"): "ability:<name>" (an ability node: the ability's icon) or
## "talent:<symbol>" (assets/icons/talents/<symbol>.png).
static func talent(ref: String) -> Texture2D:
	if ref.begins_with("ability:"):
		return ability(ref.substr(8))
	return _load("talents", ref.trim_prefix("talent:"))


## An aura's icon: the ability's own, else a state's ("Slowed", "Shield"...).
static func aura(aura_name: String) -> Texture2D:
	var t := ability(aura_name)
	return t if t else status(aura_name)


static func _load(folder: String, icon_name: String) -> Texture2D:
	var path := "%s/%s/%s.png" % [ROOT, folder, slug(icon_name)]
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]
