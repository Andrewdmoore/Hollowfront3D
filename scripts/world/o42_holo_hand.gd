extends Node3D
## A holo-card table's hand (O42Places._holo_cards): the standing cards bob and sway a little, each on its own phase.

var _t := 0.0
var _base: Array[float] = []


func _ready() -> void:
	_t = fmod(position.x * 0.37 + position.z * 0.11, TAU)
	for c in get_children():
		_base.append((c as Node3D).position.y)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	var i := 0
	for c in get_children():
		var n := c as Node3D
		if n.position.y > 0.1:                 # (the standing ones; the dealer's lie on the felt)
			n.position.y = _base[i] + sin(_t * 1.3 + i * 1.7) * 0.025
		i += 1
