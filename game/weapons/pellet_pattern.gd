class_name PelletPattern
## Where the pellets of one shot go (`WeaponDef.pellets`): always one in the middle and the others in a ring just inside the edge of the cone, the first one
## straight up. A little jitter moves each of them, but never out of the cone, so that the crosshair tells the truth.


## One direction per pellet. `aim`: the view of the shooter.
static func get_directions(aim: Basis, def: WeaponDef, half_angle_deg: float, rng: RandomNumberGenerator) -> PackedVector3Array:
	var directions: PackedVector3Array = PackedVector3Array()
	for offset: Vector2 in get_offsets(def.pellets, def.pellet_jitter, tan(deg_to_rad(half_angle_deg)), rng):
		directions.append((aim * Vector3(offset.x, offset.y, -1.0)).normalized())
	return directions


## On a plane one metre away, where the cone has that `radius`. Without a `jitter` always the same, whatever the dice.
static func get_offsets(count: int, jitter: float, radius: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var offsets: PackedVector2Array = PackedVector2Array()
	for i: int in count:
		var at: Vector2 = Vector2.ZERO
		if i > 0:
			at = Vector2.from_angle(PI * 0.5 + TAU * (i - 1) / (count - 1)) * radius * (1.0 - jitter)
		if jitter > 0.0:
			at += Vector2.from_angle(rng.randf() * TAU) * radius * jitter * rng.randf()
		offsets.append(at)
	return offsets
