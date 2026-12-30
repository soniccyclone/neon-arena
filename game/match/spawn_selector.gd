class_name SpawnSelector
extends RefCounted
## Team spawn choice: prefers markers that are free, unseen by living enemies and far from them.

const OCCUPIED_RADIUS: float = 1.4
const SIGHT_RANGE: float = 70.0
const OCCUPIED_PENALTY: float = 1000.0
const SEEN_PENALTY: float = 200.0
## The pick is random among this many of the best markers that are about as good as the best one.
const CHOICES: int = 4

## Its own stream, so that a seeded simulation is not disturbed by sounds and effects.
static var rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func pick(tree: SceneTree, team: int, who: Character = null) -> Transform3D:
	var scored: Array[Dictionary] = []
	for node: Node in tree.get_nodes_in_group("spawn_team%d" % team):
		var marker: Node3D = node as Node3D
		if marker != null:
			var xf: Transform3D = marker.get_global_transform()
			scored.append({"xf": xf, "score": _score(xf.origin, team, who)})
	if scored.is_empty():
		push_warning("No spawn markers in group spawn_team%d" % team)
		return Transform3D.IDENTITY
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.score > b.score)
	var best: float = scored[0].score
	var usable: Array[Dictionary] = scored.filter(
			func(s: Dictionary) -> bool: return s.score > best - 30.0)
	var chosen: Transform3D = usable[rng.randi() % mini(CHOICES, usable.size())].xf
	if best <= -OCCUPIED_PENALTY * 0.5:
		chosen = _nudge(chosen, who)
	return chosen


## Every marker is taken: step sideways off the marker until the spot is free.
static func _nudge(at: Transform3D, who: Character) -> Transform3D:
	for offset: Vector2 in [Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
		var spot: Vector3 = at.origin + at.basis * Vector3(offset.x, 0, offset.y)
		if not _is_occupied(spot, who):
			return Transform3D(at.basis, spot)
	return at


static func _is_occupied(position: Vector3, who: Character) -> bool:
	return Game.characters.any(func(c: Character) -> bool:
		return c != who and c.alive and c.get_global_position().distance_to(position) < OCCUPIED_RADIUS)


static func _score(position: Vector3, team: int, who: Character) -> float:
	var nearest_enemy: float = 60.0
	var score: float = 0.0
	var seen: bool = false
	for c: Character in Game.characters:
		if c == who or not c.alive:
			continue
		var distance: float = c.get_global_position().distance_to(position)
		if distance < OCCUPIED_RADIUS:
			score -= OCCUPIED_PENALTY
		if c.team != team:
			nearest_enemy = minf(nearest_enemy, distance)
			if not seen and distance < SIGHT_RANGE and c.has_line_of_sight(position + Vector3.UP * 1.3):
				seen = true
	return score + nearest_enemy - (SEEN_PENALTY if seen else 0.0)
