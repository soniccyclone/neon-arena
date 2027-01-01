class_name Hitscan
extends RefCounted
## Stateless attack queries shared by every weapon.

## A shockwave spreads from this far above its centre, so that kerbs and bumps do not stop it.
const BLAST_LIFT: float = 0.4

## Set by `Perf`, see there.
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted

## Used again and again; whoever asks fills them in just before.
static var _shot: PhysicsRayQueryParameters3D = _make_ray(Layers.WORLD | Layers.HITBOXES, true)
static var _line: PhysicsRayQueryParameters3D = _make_ray(Layers.WORLD, false)


static func _make_ray(mask: int, areas: bool) -> PhysicsRayQueryParameters3D:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
	query.collision_mask = mask
	query.collide_with_areas = areas
	return query


## Ray from `from` along `direction`. Passes through the shooter and living teammates.
static func shoot(shooter: Character, from: Vector3, direction: Vector3, distance: float) -> ShotResult:
	_prepare(shooter)
	return _cast_shot(shooter, from, direction, distance)


## The same for several pellets fired at once, one ray each.
static func shoot_pellets(shooter: Character, from: Vector3, directions: PackedVector3Array, distance: float) -> ShotResult:
	_prepare(shooter)
	var hits: Array[ShotResult] = []
	for direction: Vector3 in directions:
		hits.append(_cast_shot(shooter, from, direction, distance))
	return ShotResult.of_pellets(hits)


## The hitboxes stand where their owners are, and `_shot` passes through those who cannot be hit.
static func _prepare(shooter: Character) -> void:
	var exclude: Array[RID] = []
	for c: Character in Game.characters:
		if c.team == shooter.team or not c.alive:
			exclude.append(c.head_hitbox.get_rid())
			exclude.append(c.body_hitbox.get_rid())
		else:
			c.sync_hitboxes()
	_shot.exclude = exclude


static func _cast_shot(shooter: Character, from: Vector3, direction: Vector3, distance: float) -> ShotResult:
	var result: ShotResult = ShotResult.new()
	result.from = from
	result.end = from + direction * distance
	_shot.from = from
	_shot.to = result.end
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_SHOT)
	var hit: Dictionary = shooter.get_world_3d().get_direct_space_state().intersect_ray(_shot)
	if perf_asks: perf_core.leave()
	if hit.is_empty():
		return result
	result.end = hit.position
	result.normal = hit.normal
	var hitbox: Hitbox = hit.collider as Hitbox
	if hitbox != null:
		result.victim = hitbox.character
		result.headshot = hitbox.is_head
	else:
		result.hit_world = true
	return result


## Every living enemy within `reach` and the horizontal `arc_deg` in front, with clear line of sight.
static func swing(attacker: Character, reach: float, arc_deg: float) -> Array[Character]:
	var hits: Array[Character] = []
	var eye: Vector3 = attacker.get_eye_position()
	var aim: Vector3 = Basis(Vector3.UP, attacker.yaw) * Vector3.FORWARD
	for enemy: Character in Game.get_living_enemies(attacker.team):
		var radius: float = enemy.tuning.hull_radius
		var feet: float = enemy.get_global_position().y
		var point: Vector3 = enemy.get_global_position()
		point.y = clampf(eye.y, feet + 0.2, feet + enemy.get_hull_height() - 0.1)
		var to: Vector3 = point - eye
		if to.length() - radius > reach:
			continue
		var flat: Vector3 = Vector3(to.x, 0.0, to.z)
		if flat.length() > radius:
			# A body is wide: count it when any part of it is inside the arc.
			var angular_radius: float = asin(clampf(radius / flat.length(), 0.0, 1.0))
			if aim.angle_to(flat) - angular_radius > deg_to_rad(arc_deg) * 0.5:
				continue
		if attacker.has_line_of_sight(point):
			hits.append(enemy)
	return hits


## The living enemy whose body is nearest beside a line, within `tolerance` metres of it and `distance` along it, in sight. Null if there is none.
static func find_beside(shooter: Character, from: Vector3, direction: Vector3, distance: float, tolerance: float) -> Character:
	var best: Character = null
	var nearest: float = tolerance
	var flat: Vector2 = Vector2(direction.x, direction.z)
	for enemy: Character in Game.get_living_enemies(shooter.team):
		var feet: Vector3 = enemy.get_global_position()
		var to: Vector2 = Vector2(feet.x - from.x, feet.z - from.z)
		var along: float = to.dot(flat) / maxf(flat.length_squared(), 0.0001) # To where the line passes them.
		if along < 0.0 or along - enemy.tuning.hull_radius > distance:
			continue
		var height: float = from.y + direction.y * along
		var level: float = clampf(height, feet.y, feet.y + enemy.get_hull_height())
		var beside: float = Vector2(maxf(0.0, (to - flat * along).length() - enemy.tuning.hull_radius), height - level).length()
		if beside <= nearest and is_open(shooter, from, Vector3(feet.x, clampf(level, feet.y + 0.2, feet.y + enemy.get_hull_height() - 0.1), feet.z)):
			nearest = beside
			best = enemy
	return best


## Every living enemy whose body is within `radius` of `centre`, with no level geometry between it and their chest or knees.
static func blast(attacker: Character, centre: Vector3, radius: float) -> Array[Character]:
	var hits: Array[Character] = []
	var from: Vector3 = centre + Vector3.UP * BLAST_LIFT
	for enemy: Character in Game.get_living_enemies(attacker.team):
		var feet: Vector3 = enemy.get_global_position()
		var nearest: Vector3 = Vector3(feet.x, clampf(centre.y, feet.y, feet.y + enemy.get_hull_height()), feet.z)
		if nearest.distance_to(centre) > radius:
			continue
		if is_open(attacker, from, enemy.get_aim_point()) or is_open(attacker, from, feet + Vector3.UP * BLAST_LIFT):
			hits.append(enemy)
	return hits


## No level geometry between two points.
static func is_open(anyone: Character, from: Vector3, to: Vector3) -> bool:
	return cast_world(anyone, from, to).is_empty()


static func cast_world(anyone: Character, from: Vector3, to: Vector3) -> Dictionary:
	_line.from = from
	_line.to = to
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_LINE)
	var hit: Dictionary = anyone.get_world_3d().get_direct_space_state().intersect_ray(_line)
	if perf_asks: perf_core.leave()
	return hit
