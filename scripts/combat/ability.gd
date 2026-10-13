class_name Ability
extends Resource
## One ability-bar entry (ported subset of the 2D ability.gd; same field names so 2D ability data drops in).
## Built from data/classes.json via Ability.from_dict().

@export var ability_name := "Ability"
@export var icon_color := Color.WHITE
@export var icon_texture: Texture2D
@export var unlock_level := 1
## "power" / "precision" / "synapse" / "none": caster stat that scales amount.
@export var damage_scaling := "none"
## damage (implemented) / heal / buff / aoe_damage / heal_over_time / toggle / trap (later)
@export var type := "damage"
## enemy / ally / self
@export var target_type := "enemy"
@export var amount := 10.0
@export var amount_min := -1.0
@export var amount_max := -1.0
## metres
@export var cast_range := 30.0
@export var cooldown := 1.0
@export var cast_time := 0.0
@export var cost := 0.0
@export_multiline var description := ""


static func from_dict(d: Dictionary) -> Ability:
	var a := Ability.new()
	for key in d:
		if key == "icon_color" and d[key] is Array:
			var c: Array = d[key]
			a.icon_color = Color(c[0], c[1], c[2], c[3] if c.size() > 3 else 1.0)
		elif key in a:
			a.set(key, d[key])
	return a
