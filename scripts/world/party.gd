class_name Party
extends RefCounted
## Who is fighting together. Solo for now: the party is the player (group "player"). A shared dungeon instance later
## puts every member in that group (or replaces members()) and the dungeon's scaling, the bosses' target picks and the
## wipe checks follow -- they all ask here, never for "the player".

## Everyone in the party (alive or not).
static func members(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for n in tree.get_nodes_in_group(&"player"):
		if n is Node3D:
			out.append(n as Node3D)
	return out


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
