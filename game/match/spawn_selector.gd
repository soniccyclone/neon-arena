class_name SpawnSelector
extends RefCounted
## Team spawn choice: prefers markers that are free, unseen by living enemies and far from them.

const OCCUPIED_RADIUS: float = 1.4
const SIGHT_RANGE: float = 70.0
const OCCUPIED_PENALTY: float = 1000.0
const SEEN_PENALTY: float = 200.0
## The pick is random among this many of the best markers that are about as good as the best one.
const CHOICES: int = 4
const AS_GOOD: float = 30.0

## Its own stream, so that a seeded simulation is not disturbed by sounds and effects.
static var rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func pick(tree: SceneTree, team: int, who: Character = null) -> Transform3D:
	var scored: Array[Dictionary] = []
	var best_unseen: float = -INF
	for node: Node in tree.get_nodes_in_group("spawn_team%d" % team):
		var marker: Node3D = node as Node3D
		if marker != null:
			var xf: Transform3D = marker.get_global_transform()
			scored.append({"xf": xf, "score": _score(xf.origin, team, who)})
	# Whether enemies see a marker takes up to eight rays. Being seen only makes it worse, so there is no need to know of those that are out anyway,
	# nor of those that come after as many as there are to choose from.
	var unseen: int = 0
	for s: Dictionary in _by_score(scored):
		if s.score <= best_unseen - AS_GOOD:
			break
		if _is_seen(s.xf.origin, team, who):
			s.score -= SEEN_PENALTY
		else:
			best_unseen = maxf(best_unseen, s.score)
			unseen += 1
			if unseen == CHOICES:
				break
	if scored.is_empty():
		push_warning("No spawn markers in group spawn_team%d" % team)
		return Transform3D.IDENTITY
	scored = _by_score(scored)
	var best: float = scored[0].score
	var usable: Array[Dictionary] = scored.filter(
			func(s: Dictionary) -> bool: return s.score > best - AS_GOOD)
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
	for c: Character in Game.characters:
		if c == who or not c.alive:
			continue
		var distance: float = c.get_global_position().distance_to(position)
		if distance < OCCUPIED_RADIUS:
			score -= OCCUPIED_PENALTY
		if c.team != team:
			nearest_enemy = minf(nearest_enemy, distance)
	return score + nearest_enemy


static func _is_seen(position: Vector3, team: int, who: Character) -> bool:
	for c: Character in Game.characters:
		if c != who and c.alive and c.team != team and c.get_global_position().distance_to(position) < SIGHT_RANGE \
				and c.has_line_of_sight(position + Vector3.UP * 1.3):
			return true
	return false


## The best first, equal ones in the order in which they came.
static func _by_score(markers: Array[Dictionary]) -> Array[Dictionary]:
	var sorted: Array[Dictionary] = []
	for marker: Dictionary in markers:
		var at: int = sorted.size()
		while at > 0 and marker.score > sorted[at - 1].score:
			at -= 1
		sorted.insert(at, marker)
	return sorted
