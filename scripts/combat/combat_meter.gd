class_name CombatMeter
extends RefCounted
## Who did what in a fight: the damage each source dealt to enemies (EnemyDrone.take_damage: what it actually took off)
## and the healing each caster did (AbilitySystem._heal: what actually landed). Tests (verify_party, verify_underdeep)
## reset it at a pull and read DPS / HPS per member after; the game doesn't show it (yet).

## source instance id -> {"name", "amount"}
static var damage := {}
static var healing := {}


static func reset() -> void:
	damage.clear()
	healing.clear()


static func add_damage(source: Node, amount: float) -> void:
	_add(damage, source, amount)


static func add_heal(source: Node, amount: float) -> void:
	_add(healing, source, amount)


static func _add(table: Dictionary, source: Node, amount: float) -> void:
	if source == null or amount <= 0.0 or not is_instance_valid(source):
		return
	var id := source.get_instance_id()
	if not table.has(id):
		table[id] = {"name": _name_of(source), "amount": 0.0}
	table[id].amount += amount


static func _name_of(n: Node) -> String:
	for k in ["display_name", "character_name"]:
		var v: Variant = n.get(k)
		if v != null and String(v) != "":
			var spec: Variant = n.call("spec_name") if n.has_method("spec_name") else ""
			return "%s (%s)" % [v, spec] if String(spec) != "" else String(v)
	return "You" if n.is_in_group(&"player") else String(n.name)


## Per source over `seconds`: [[name, dps, hps], ...], biggest damage first.
static func report(seconds: float) -> Array:
	var names := {}
	for id in damage:
		names[id] = damage[id].name
	for id in healing:
		names[id] = healing[id].name
	var rows: Array = []
	for id in names:
		rows.append([names[id], float(damage.get(id, {}).get("amount", 0.0)) / maxf(seconds, 0.01),
			float(healing.get(id, {}).get("amount", 0.0)) / maxf(seconds, 0.01)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return rows


static func report_text(seconds: float) -> String:
	return ", ".join(PackedStringArray(report(seconds).map(func(r: Array) -> String:
		return "%s %.0f dps%s" % [r[0], r[1], (" / %.0f hps" % r[2]) if r[2] > 0.5 else ""])))
