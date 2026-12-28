extends TestBase
## Jumping over low cover: what the jump clears, and bots that use it. The bot tests run on real physics frames, sped up.

const Bots: GDScript = preload("res://tests/test_bots.gd")
const SPEED: int = 16
const COVER: float = MovementTuning.LOW_COVER_HEIGHT

var _saved_ticks: int
var _saved_steps: int


func setup() -> void:
	_saved_ticks = Engine.physics_ticks_per_second
	_saved_steps = Engine.max_physics_steps_per_frame
	Engine.physics_ticks_per_second = 64 * SPEED
	Engine.max_physics_steps_per_frame = SPEED * 4
	Engine.time_scale = SPEED
	await super.setup()
	Game.config.time_limit_sec = 0.0
	Game.config.kill_limit = 0


func _exit_tree() -> void:
	Engine.physics_ticks_per_second = _saved_ticks
	Engine.max_physics_steps_per_frame = _saved_steps
	Engine.time_scale = 1.0


## Loads the level again with a slab standing at `at`, so that its navmesh leads round it.
func _add_slab(at: Vector3, size: Vector3) -> void:
	level.free()
	level = GREYBOX.instantiate() as Node3D
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = at + Vector3.UP * size.y * 0.5
	level.get_node("Geometry").add_child(body)
	add_child(level)
	var map: RID = get_world_3d().navigation_map
	for i: int in 300:
		await get_tree().physics_frame
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, Vector3(0, 0, 18), Vector3(0, 0, -18), true)
		if i > 10 and not path.is_empty() and path[-1].z < -17.0:
			break


## Runs from z = 18 at a slab whose front is at z = 5.3 and jumps `before` metres ahead of it. Returns where it ends up.
func _run_and_jump(height: float, sprint: bool, before: float, crouch: bool = false) -> Character:
	await _add_slab(Vector3(0, 0, 5), Vector3(8, height, 0.6))
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = sprint
	for i: int in seconds(4.0):
		c.intent.jump = c.global_position.z < 5.3 + c.tuning.hull_radius + before
		c.intent.crouch = crouch and c.intent.jump and not c.is_on_floor() and c.global_position.z > 4.0
		step([c], 1)
		if c.global_position.z < 0.0:
			break
	return c


func test_running_jump_clears_low_cover() -> void:
	var c: Character = await _run_and_jump(COVER, false, 1.7)
	check(c.global_position.z < 0.0, "across at a run, stopped at %s" % c.global_position)


func test_sprint_jump_clears_low_cover() -> void:
	var c: Character = await _run_and_jump(COVER, true, 2.9)
	check(c.global_position.z < 0.0, "across at a sprint, stopped at %s" % c.global_position)
	check(c.get_horizontal_speed() > c.tuning.run_speed + 1.0, "without being stopped by it: %.2f" % c.get_horizontal_speed())


func test_taller_cover_takes_a_crouch_jump() -> void:
	var c: Character = await _run_and_jump(1.6, false, 1.9)
	check(c.global_position.z > 5.3, "1.6 m stops a plain jump, at %s" % c.global_position)


func test_crouch_jump_clears_taller_cover() -> void:
	var c: Character = await _run_and_jump(1.6, false, 1.9, true)
	check(c.global_position.z < 5.0, "1.6 m is cleared by a crouch-jump, at %s" % c.global_position)


func test_bunny_hop_carries_its_speed_over_low_cover() -> void:
	# A hop at this speed is 10 m long, so the slab is under the middle of the second one.
	await _add_slab(Vector3(0, 0, 4), Vector3(8, COVER, 0.6))
	var c: Character = spawn(Vector3(0, 0, 19))
	c.intent.move = Vector2(0, 1)
	c.velocity = Vector3(0, 0, -13)
	var jumps: Array[int] = [0]
	c.jumped.connect(func() -> void: jumps[0] += 1)
	c.intent.jump = true
	step([c], 1)
	var speed: float = c.get_horizontal_speed()
	check_near(speed, 13.0, 0.05, "speed at the start")
	var slowest: float = speed
	while c.global_position.z > -8.0 and jumps[0] < 5:
		c.intent.jump = c.is_on_floor()
		step([c], 1)
		slowest = minf(slowest, c.get_horizontal_speed())
	check(jumps[0] >= 2 and c.global_position.z <= -8.0, "hops across: %d jumps, at %s" % [jumps[0], c.global_position])
	check_near(slowest, speed, 0.05, "slowest on the way")
	check_near(c.get_horizontal_speed(), speed, 0.05, "speed behind it")


## Sends a bot from `from` to `to`. Returns [seconds or -1, jumps, highest point above the start].
func _send_bot(from: Vector3, to: Vector3, vault_use: float) -> Array:
	var bot: Character = spawn(from)
	bot.set_physics_process(true)
	var brain: BotBrain = BotBrain.new()
	brain.seed_value = 7
	brain.skill_override = BotBrain.TUNING.hard.duplicate() as BotSkill
	brain.skill_override.vault_use = vault_use
	bot.add_child(brain)
	Game.start_match()
	while brain.nav == null:
		await get_tree().physics_frame
	var errand: BotBehaviour = Bots.GoTo.new(brain)
	errand.set("point", to)
	brain._behaviours.assign([errand])
	var jumps: Array[int] = [0]
	bot.jumped.connect(func() -> void: jumps[0] += 1)
	var highest: float = 0.0
	var took: float = -1.0
	for i: int in seconds(12.0):
		await get_tree().physics_frame
		highest = maxf(highest, bot.global_position.y - from.y)
		if bot.is_on_floor() and bot.global_position.distance_to(to) < 1.3:
			took = i * DT
			break
	print("      %.2f s, %d jumps, %d across, %d failed" % [took, jumps[0], brain.nav.vault.done_count, brain.nav.vault.miss_count])
	return [took, jumps[0], highest, brain.nav.vault.done_count]


func test_bot_jumps_over_low_cover() -> void:
	await _add_slab(Vector3(0, 0, 8), Vector3(9, COVER, 0.6))
	var over: Array = await _send_bot(Vector3(0, 0, 15), Vector3(0, 0, 2), 1.0)
	check(over[0] > 0.0 and over[1] == 1 and over[3] == 1, "one jump and it is there: %s" % [over])
	var round_it: Array = await _send_bot(Vector3(0, 0, 15), Vector3(0, 0, 2), 0.0)
	check(round_it[0] > 0.0 and round_it[1] == 0, "without the skill it walks round: %s" % [round_it])
	check(over[0] < round_it[0], "the jump is quicker: %.2f s against %.2f s" % [over[0], round_it[0]])


func test_bot_does_not_jump_at_a_wall() -> void:
	await _add_slab(Vector3(0, 0, 8), Vector3(9, 2.5, 0.6))
	var result: Array = await _send_bot(Vector3(0, 0, 15), Vector3(0, 0, 2), 1.0)
	check(result[0] > 0.0 and result[1] == 0, "walks round 2.5 m: %s" % [result])


func test_bot_does_not_jump_at_cover_just_too_high() -> void:
	await _add_slab(Vector3(0, 0, 8), Vector3(9, 1.6, 0.6))
	var result: Array = await _send_bot(Vector3(0, 0, 15), Vector3(0, 0, 2), 1.0)
	check(result[0] > 0.0 and result[1] == 0, "walks round 1.6 m: %s" % [result])


## Cover on the edge of the 1.5 m platform: the straight way leads over it and down.
func test_bot_does_not_jump_over_cover_into_a_drop() -> void:
	await _add_slab(Vector3(-14, 1.5, -12.3), Vector3(8, COVER, 0.5))
	var result: Array = await _send_bot(Vector3(-17, 1.5, -17), Vector3(-17, 0, -8), 1.0)
	check(result[0] > 0.0 and result[1] == 0, "takes the ramp: %s" % [result])


func test_bot_height_follows_the_jump() -> void:
	var tuning: BotTuning = BotBrain.TUNING
	var bot: Character = spawn(Vector3(0, 0, 15))
	var limit: float = bot.tuning.jump_height - tuning.vault_margin
	check(tuning.vault_margin > 0.0 and limit > COVER, "low cover (%.2f m) is within the %.2f m bots try" % [COVER, limit])
	check(tuning.easy.vault_use < tuning.normal.vault_use and tuning.normal.vault_use < tuning.hard.vault_use, "scales with difficulty")
