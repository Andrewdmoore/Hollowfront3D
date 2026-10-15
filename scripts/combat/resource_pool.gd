class_name ResourcePool
extends RefCounted
## A class resource (ported from the 2D player.gd resource handling), configured by the class's "resource" data:
##   regen  (Focus, Energy): starts at start_fraction of max, regenerates regen_rate per second
##   build  (Rage): starts empty, builds build_on_damage_dealt / build_on_damage_taken per hit, and after decay_delay
##          seconds out of combat drains decay_rate per second
## Abilities spend it (AbilitySystem); the HUD bar shows it.

signal changed(current: float, maximum: float)

var display_name := "Focus"
var color := Color(0.9, 0.8, 0.3)
var current := 0.0
var maximum := 100.0
var _data: Dictionary = {}
## Regeneration speed (the owner's Recovery: 1.25 = 25% faster).
var regen_multiplier := 1.0
var _since_combat := 99.0


func _init(data: Dictionary = {}, max_value := 100.0) -> void:
	_data = data
	display_name = String(data.get("name", "Focus"))
	var c: Array = data.get("color", [0.9, 0.8, 0.3])
	color = Color(c[0], c[1], c[2])
	maximum = max_value
	current = maximum * float(data.get("start_fraction", 1.0))


func refill_type() -> String:
	return String(_data.get("refill_type", "regen"))


func process(delta: float) -> void:
	_since_combat += delta
	var before := current
	match refill_type():
		"regen":
			current = minf(current + float(_data.get("regen_rate", 0.0)) * regen_multiplier * delta, maximum)
		"build":
			if _since_combat > float(_data.get("decay_delay", 0.0)):
				current = maxf(current - float(_data.get("decay_rate", 0.0)) * delta, 0.0)
	if current != before:
		changed.emit(current, maximum)


## New max (stats changed: level, gear, Synapse); the current value is kept, capped.
func set_maximum(value: float) -> void:
	maximum = value
	current = minf(current, maximum)
	changed.emit(current, maximum)


func has(amount: float) -> bool:
	return current >= amount - 0.0001


func spend(amount: float) -> void:
	if amount <= 0.0:
		return
	current = maxf(current - amount, 0.0)
	changed.emit(current, maximum)


func on_damage_dealt() -> void:
	_build(float(_data.get("build_on_damage_dealt", 0.0)))


func on_damage_taken() -> void:
	_build(float(_data.get("build_on_damage_taken", 0.0)))


## Sets the value directly (tests, respawn).
func set_current(value: float) -> void:
	current = clampf(value, 0.0, maximum)
	changed.emit(current, maximum)


## Rage builds from combat (and resets the decay timer); regen resources ignore it, as 2D.
func _build(amount: float) -> void:
	if refill_type() != "build":
		return
	_since_combat = 0.0
	current = minf(current + amount, maximum)
	changed.emit(current, maximum)
