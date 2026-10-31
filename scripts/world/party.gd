class_name Party
extends RefCounted
## Who is fighting together: the player (group "player") and their AI companions (group "companions": Companion,
## CompanionParty -- /party). A shared dungeon instance later puts other players in here too, and the dungeon's
## scaling, the bosses' target picks and the wipe checks follow -- they all ask here, never for "the player".

## Everyone in the party (alive or not): the player first.
static func members(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for g in [&"player", &"companions"]:
		for n in tree.get_nodes_in_group(g):
			if n is Node3D and not n.is_queued_for_deletion():
				out.append(n as Node3D)
	return out


## Is `n` one of the party (the player or a companion)?
static func is_member(n: Variant) -> bool:
	return n != null and is_instance_valid(n) and n is Node and ((n as Node).is_in_group(&"player") or (n as Node).is_in_group(&"companions"))


## The members still standing.
static func alive(tree: SceneTree) -> Array[Node3D]:
	return members(tree).filter(func(n: Node3D) -> bool: return not (n.has_method("is_dead") and n.is_dead()))


## The members standing within `radius` (flat) of `at`.
static func near(tree: SceneTree, at: Vector3, radius: float) -> Array[Node3D]:
	return alive(tree).filter(func(n: Node3D) -> bool: return Vector2(n.global_position.x - at.x, n.global_position.z - at.z).length() <= radius)


## The member a predator goes for: the lowest health fraction, a healer (a Corpsman) counted as a fifth lower.
static func weakest(list: Array[Node3D]) -> Node3D:
	var best: Node3D = null
	var best_f := INF
	for n in list:
		var f := float(n.get("health")) / maxf(float(n.get("max_health")), 1.0)
		if n.get("stats") and String(n.stats.get("class_id")) == "corpsman":
			f -= 0.2
		if f < best_f:
			best_f = f
			best = n
	return best
