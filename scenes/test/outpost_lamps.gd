extends Node
## Switches the outpost's point/spot lamps on at dusk and off at dawn, driven by
## DayNightCycle.time_of_day. Lamps are found by the groups the outpost import script
## assigns ("outpost_lamp_exterior" / "outpost_lamp_interior"); each lamp's imported
## energy is kept in the "on_energy" meta.
## A lamp may carry a "flicker" meta (a Callable taking the time in seconds and returning a multiplier, see
## scripts/fx/atmosphere.gd); its energy is then on_energy * fade level * flicker(t), updated every frame.

@export var day_night: DayNightCycle
## Also switch interior lights (hub, buildings, corridors). Off by default: the
## interiors have no daylight, so their lights stay on around the clock.
@export var include_interior: bool = false
@export var fade_seconds: float = 1.5

var _lamps: Array[Light3D] = []
var _on: bool = false
var _tween: Tween
## 0 = all lamps off, 1 = all on; tweened at dusk / dawn.
var _level: float = 0.0
var _time: float = 0.0


func _ready() -> void:
	var groups := [&"outpost_lamp_exterior"]
	if include_interior:
		groups.append(&"outpost_lamp_interior")
	for g in groups:
		for n in get_tree().get_nodes_in_group(g):
			if n is Light3D:
				if not n.has_meta("on_energy"):
					n.set_meta("on_energy", n.light_energy)
				_lamps.append(n)
	if day_night:
		day_night.time_of_day.connect(_on_time_of_day)
		_set_lamps(day_night.is_night(), true)


func _on_time_of_day(_hour: float, phase: StringName) -> void:
	# On through dusk and night, off through dawn and day. Checked on every update (not only on the dusk / dawn
	# transitions) so jumping the clock, e.g. with the [ ] debug keys, can't skip a switch.
	var want := phase == DayNightCycle.PHASE_DUSK or phase == DayNightCycle.PHASE_NIGHT
	if want != _on:
		_set_lamps(want, false)


func _process(delta: float) -> void:
	_time += delta
	if _level <= 0.0:
		return
	for l in _lamps:
		if l.has_meta("flicker"):
			l.light_energy = float(l.get_meta("on_energy")) * _level * float((l.get_meta("flicker") as Callable).call(_time))


func _set_lamps(on: bool, instant: bool) -> void:
	_on = on
	if _tween:
		_tween.kill()
	if instant or fade_seconds <= 0.0:
		_apply_level(1.0 if on else 0.0)
		return
	_tween = create_tween()
	_tween.tween_method(_apply_level, _level, 1.0 if on else 0.0, fade_seconds)


func _apply_level(level: float) -> void:
	_level = level
	for l in _lamps:
		l.visible = level > 0.0
		var f := float((l.get_meta("flicker") as Callable).call(_time)) if l.has_meta("flicker") else 1.0
		l.light_energy = float(l.get_meta("on_energy")) * level * f
