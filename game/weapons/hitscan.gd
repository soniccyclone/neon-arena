class_name Hitscan
extends RefCounted
## Stateless attack queries shared by every weapon.


## Ray from `from` along `direction`. Passes through the shooter and living teammates.
static func shoot(shooter: Character, from: Vector3, direction: Vector3, distance: float) -> ShotResult:
	var result: ShotResult = ShotResult.new()
	result.from = from
	result.end = from + direction * distance
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			from, result.end, Layers.WORLD | Layers.HITBOXES)
	query.collide_with_areas = true
	var exclude: Array[RID] = []
	for c: Character in Game.characters:
		if c.team == shooter.team or not c.alive:
			exclude.append_array(c.get_hitbox_rids())
		else:
			c.sync_hitboxes()
	query.exclude = exclude
	var hit: Dictionary = shooter.get_world_3d().direct_space_state.intersect_ray(query)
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
		var feet: float = enemy.global_position.y
		var point: Vector3 = enemy.global_position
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
