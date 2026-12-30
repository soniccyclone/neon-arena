extends RefCounted
## A long run of every move a player has, for `test_movement_record.gd`: one character on the greybox, with inputs drawn from a fixed seed: running,
## sprinting, bunny hops with air strafes, crouching, slides, dodge rolls alone, chained and cancelled, bullet jumps, iron sights, shots, throws.

const TICKS: int = 64 * 90
const STARTS: Array[Vector3] = [Vector3(0, 0, 15), Vector3(-14, 0, -6), Vector3(-8, 0, 17), Vector3(8, 0, 12), Vector3(15.5, 0, -3)]


## Where the character is after each tick, and next to it its velocity. `c` must not tick by itself.
## Every six seconds it goes on from the next of `starts`. Another `seed_value` is another 90 seconds; `after` is called after each tick with its number.
static func play(c: Character, delta: float, starts: Array[Vector3] = STARTS, seed_value: int = 64, after: Callable = Callable()) -> PackedVector3Array:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	c.weapons.seed_spread(64)
	var way: PackedVector3Array = []
	var turn: float = 0.0
	var hopping: bool = false
	c.respawn(Transform3D(Basis.IDENTITY, starts[0]))
	for i: int in 8:
		c._physics_process(delta) # Down on the floor, wherever it was before.
	for tick: int in TICKS:
		if tick % (64 * 6) == 0:
			var start: Vector3 = starts[(tick / (64 * 6)) % starts.size()]
			c.respawn(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), start))
			turn = 0.0
			hopping = not hopping # Every other stretch stays on the ground, with its slides and steps.
		var intent: CharacterIntent = c.intent
		if tick % 24 == 0:
			intent.move = Vector2(rng.randi_range(-1, 1), rng.randi_range(-1, 1) if rng.randf() < 0.5 else 1)
			if rng.randf() < 0.1:
				intent.move *= rng.randf()
			intent.sprint = rng.randf() < 0.85
			turn = rng.randf_range(-2.5, 2.5) if rng.randf() < 0.6 else 0.0
			intent.aim = rng.randf() < 0.2
			intent.fire = rng.randf() < 0.2
		if rng.randf() < (0.08 if intent.crouch else 0.05):
			intent.crouch = not intent.crouch
		intent.jump = rng.randf() < (0.2 if hopping else 0.006)
		intent.dodge = rng.randf() < 0.008
		intent.yaw = wrapf(intent.yaw + turn * delta, -PI, PI)
		if rng.randf() < 0.004:
			c.apply_knockback(Vector3(rng.randf_range(-14, 14), rng.randf_range(2, 7), rng.randf_range(-14, 14)))
		c._physics_process(delta)
		way.append(c.global_position)
		way.append(c.velocity)
		if after.is_valid():
			after.call(tick)
	return way
