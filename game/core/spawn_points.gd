class_name SpawnPoints
extends RefCounted
## Picks spawn markers from the groups `spawn_team0` / `spawn_team1`.


## The team spawn that is free of bodies and farthest from living enemies, with some randomness
## among the best few so spawns are not predictable. Falls back to the origin without markers.
static func pick(tree: SceneTree, team: int) -> Transform3D:
	var markers: Array[Node] = tree.get_nodes_in_group("spawn_team%d" % team)
	var scored: Array[Dictionary] = []
	for node: Node in markers:
		var marker: Node3D = node as Node3D
		if marker != null:
			scored.append({"xf": marker.global_transform, "score": _score(marker.global_position, team)})
	if scored.is_empty():
		push_warning("No spawn markers in group spawn_team%d" % team)
		return Transform3D.IDENTITY
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	# Never randomise into an occupied marker while a free one exists.
	var usable: Array[Dictionary] = scored.filter(func(s: Dictionary) -> bool: return s.score > 0.0)
	if usable.is_empty():
		return scored[0].xf
	return usable[randi() % mini(3, usable.size())].xf


static func _score(position: Vector3, team: int) -> float:
	var nearest_enemy: float = 60.0
	for c: Character in Game.characters:
		if not c.alive:
			continue
		var distance: float = c.global_position.distance_to(position)
		if distance < 1.2:
			return -1.0
		if c.team != team:
			nearest_enemy = minf(nearest_enemy, distance)
	return nearest_enemy
