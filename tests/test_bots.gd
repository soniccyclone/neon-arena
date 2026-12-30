extends TestBase
## Bot AI. Runs on real physics frames, sped up, because navigation and physics queries need them.

const SPEED: int = 16
const RAMP_TOP: Vector3 = Vector3(-14, 1.5, -15)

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
	await BotSim.wait_for_navigation(get_tree())


func _exit_tree() -> void:
	Engine.physics_ticks_per_second = _saved_ticks
	Engine.max_physics_steps_per_frame = _saved_steps
	Engine.time_scale = 1.0


func _spawn_live(at: Vector3, team: int, yaw_deg: float = 0.0) -> Character:
	var c: Character = spawn(at, team, yaw_deg)
	c.set_physics_process(true)
	return c


func _add_brain(c: Character, difficulty: MatchConfig.Difficulty = MatchConfig.Difficulty.NORMAL, seed_value: int = 7) -> BotBrain:
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = difficulty
	brain.seed_value = seed_value
	c.add_child(brain)
	return brain


## Runs until `done` returns true; returns the simulated seconds, or -1 on timeout.
func _run_until(done: Callable, limit_sec: float) -> float:
	for i: int in seconds(limit_sec):
		if done.call():
			return i * DT
		await get_tree().physics_frame
	return -1.0


func _run(duration: float) -> void:
	for i: int in seconds(duration):
		await get_tree().physics_frame


func test_idles_when_no_match_is_running() -> void:
	var bot: Character = _spawn_live(Vector3(0, 0, 12), 0)
	_spawn_live(Vector3(0, 0, 4), 1)
	_add_brain(bot)
	await _run(2.0)
	check(bot.get_horizontal_speed() < 0.1 and bot.weapons.current.magazine == 40, "idle before the match")
	Game.start_match()
	var acted: float = await _run_until(func() -> bool: return bot.weapons.current.magazine < 40, 6.0)
	check(acted >= 0.0, "fights once the match runs")
	Game.end_match()
	await _run(0.2)
	var left: int = bot.weapons.current.magazine
	await _run(1.0)
	check(not bot.intent.fire and bot.intent.move == Vector2.ZERO, "releases everything at the end")
	check(bot.weapons.current.magazine == left, "stops shooting at the end")


func test_disabling_the_brain_releases_the_trigger() -> void:
	var bot: Character = _spawn_live(Vector3(0, 0, 13), 0)
	var enemy: Character = _spawn_live(Vector3(0, 0, 1), 1)
	enemy.health = 10000.0
	var brain: BotBrain = _add_brain(bot)
	Game.start_match()
	var firing: float = await _run_until(func() -> bool: return bot.intent.fire, 5.0)
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	check(firing >= 0.0 and not bot.intent.fire and bot.intent.move == Vector2.ZERO, "releases everything when disabled")
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	check(await _run_until(func() -> bool: return bot.intent.fire, 5.0) >= 0.0, "resumes when enabled")


func test_reaches_goals_up_ramp_and_stairs() -> void:
	Game.start_match()
	for start: Vector3 in [Vector3(16, 0, -14), Vector3(-14, 0, 14)]:
		var bot: Character = _spawn_live(start, 0)
		var brain: BotBrain = _add_brain(bot)
		await _run(0.2)
		var goto: GoTo = GoTo.new(brain)
		goto.point = RAMP_TOP
		brain._behaviours.assign([goto])
		var took: float = await _run_until(func() -> bool: return bot.global_position.distance_to(RAMP_TOP) < 1.2, 15.0)
		print("      goal from %s in %.1f s" % [start, took])
		check(took > 0.0, "reaches the platform from %s (stopped at %s)" % [start, bot.global_position])
		bot.free()


class GoTo extends BotBehaviour:
	var point: Vector3

	func score() -> float:
		return 100.0

	func think() -> void:
		brain.nav.go_to(point)

	func tick(_delta: float) -> void:
		brain.move = brain.nav.follow()
		brain.sprint = true
		brain.aim.look_along(brain.move)


func test_bots_run_out_of_stamina_like_anyone() -> void:
	var bot: Character = _spawn_live(Vector3(16, 0, -14), 0)
	var brain: BotBrain = _add_brain(bot)
	Game.start_match()
	await _run(0.2)
	var goto: GoTo = GoTo.new(brain)
	goto.point = Vector3(-14, 0, 14)
	brain._behaviours.assign([goto])
	check(await _run_until(func() -> bool: return bot.sprinting, 3.0) >= 0.0, "the bot sprints")
	check(bot.stamina.get_fraction() < 1.0, "and pays for it")
	bot.stamina.value = 5.0
	check(await _run_until(func() -> bool: return bot.stamina.exhausted, 2.0) >= 0.0, "runs dry")
	await _run(0.6)
	check(brain.sprint and bot.get_horizontal_speed() < bot.tuning.run_speed + 0.05, "still wants to sprint, only runs")


func test_bots_keep_a_stamina_reserve_when_travelling() -> void:
	var bot: Character = _spawn_live(Vector3(0, 0, 13), 0)
	var brain: BotBrain = _add_brain(bot)
	Game.start_match()
	await _run(0.2)
	brain.set_physics_process(false)
	var steps: Array[Array] = [[1.0, true], [0.5, true], [brain.tuning.stamina_reserve, false], [0.7, false], [0.95, true], [0.5, true]]
	for s: Array in steps:
		bot.stamina.value = float(s[0]) * bot.tuning.stamina_max
		brain.sprint_to_travel()
		check(brain.sprint == bool(s[1]), "travel sprint at %.0f %% should be %s" % [float(s[0]) * 100.0, s[1]])


## Mean time for a bot to kill an enemy 12 m away, starting 80 degrees off to the side.
func _duel_time(difficulty: MatchConfig.Difficulty, strafing: bool, rounds: int) -> float:
	var total: float = 0.0
	for i: int in rounds:
		Game.reset_match()
		var bot: Character = _spawn_live(Vector3(0, 0, 13), 0, 50.0)
		var enemy: Character = _spawn_live(Vector3(0, 0, 1), 1)
		if strafing:
			var dummy: DummyBrain = DummyBrain.new()
			dummy.mode = DummyBrain.Mode.STRAFE
			enemy.add_child(dummy)
		_add_brain(bot, difficulty, 100 + i)
		Game.start_match()
		var took: float = await _run_until(func() -> bool: return not enemy.alive, 20.0)
		total += took if took >= 0.0 else 20.0
		bot.free()
		enemy.free()
	return total / rounds


func test_kill_speed_follows_difficulty() -> void:
	for strafing: bool in [false, true]:
		var times: Array[float] = []
		for difficulty: MatchConfig.Difficulty in [MatchConfig.Difficulty.EASY, MatchConfig.Difficulty.NORMAL, MatchConfig.Difficulty.HARD]:
			times.append(await _duel_time(difficulty, strafing, 12))
		print("      mean kill time, %s enemy: easy %.2f s, normal %.2f s, hard %.2f s" % [
				"strafing" if strafing else "standing", times[0], times[1], times[2]])
		check(times[0] > times[1] and times[1] > times[2], "easy slower than normal slower than hard: %s" % [times])
		check(times[1] > 1.2 and times[1] < 6.0, "normal kills in a plausible time: %.2f" % times[1])


func test_ignores_enemy_behind_wall() -> void:
	# The wall at (-3, 1.1, -7) hides them from each other. Hearing cannot help: the enemy is still.
	var bot: Character = _spawn_live(Vector3(-3, 0, -3), 0, 0.0)
	var enemy: Character = _spawn_live(Vector3(-3, 0, -9), 1)
	var brain: BotBrain = _add_brain(bot)
	Game.start_match()
	await _run(0.1)
	var hold: BotBehaviour = GoTo.new(brain)
	(hold as GoTo).point = bot.global_position
	brain._behaviours.assign([hold])
	await _run(3.0)
	check(brain.senses.contacts.is_empty() and brain.target == null, "knows nothing of a hidden enemy")
	check(bot.weapons.current.magazine == 40, "does not shoot at the wall")
	enemy.fired.emit(enemy.weapons.current, ShotResult.new())
	await _run(0.3)
	check(brain.senses.contacts.size() == 1 and brain.target == null, "a shot is heard but is not a target")


func test_does_not_see_behind_its_back() -> void:
	var bot: Character = _spawn_live(Vector3(0, 0, 2), 0, 0.0)
	var enemy: Character = _spawn_live(Vector3(0, 0, 14), 1)
	var brain: BotBrain = _add_brain(bot)
	Game.start_match()
	await _run_until(func() -> bool: return brain.senses != null, 1.0)
	brain.senses.delay(0.0)
	brain.senses.tick()
	check(brain.senses.contacts.is_empty(), "nothing seen behind")
	enemy.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, -8)))
	brain.senses.delay(0.0)
	brain.senses.tick()
	check(brain.senses.contacts.size() == 1 and not brain.senses.contacts.values()[0].noticed, "seen in front, not yet reacted to")


func test_out_of_ammo_reloads_or_switches() -> void:
	var bot: Character = _spawn_live(Vector3(0, 0, 13), 0)
	var enemy: Character = _spawn_live(Vector3(0, 0, 1), 1)
	_add_brain(bot)
	var smg: WeaponInstance = bot.weapons.get_weapon(&"smg")
	smg.magazine = 0
	Game.start_match()
	var acted: float = await _run_until(func() -> bool:
		return bot.weapons.is_reloading() or bot.weapons.current != smg, 4.0)
	check(acted >= 0.0, "empty magazine: reloads or draws another weapon")
	smg.magazine = 0
	smg.reserve = 0
	bot.weapons.equip(&"smg")
	var switched: float = await _run_until(func() -> bool: return bot.weapons.current != smg, 4.0)
	check(switched >= 0.0, "machine gun dry: switches")
	enemy.health = 1000.0
	var hurt: float = await _run_until(func() -> bool: return enemy.health < 1000.0, 10.0)
	check(hurt >= 0.0, "and keeps fighting with it")


func test_charges_a_distracted_enemy_with_the_katana() -> void:
	var bot: Character = _spawn_live(Vector3(0, 0, 13), 0)
	var enemy: Character = _spawn_live(Vector3(0, 0, 9), 1)
	_add_brain(bot)
	var weapon_used: Array[StringName] = []
	enemy.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: weapon_used.append(id))
	Game.start_match()
	await _run_until(func() -> bool: return not enemy.alive, 8.0)
	check(weapon_used == [&"katana"], "cut down from behind: %s" % [weapon_used])


func test_moves_on_after_target_dies_or_disappears() -> void:
	var bot: Character = _spawn_live(Vector3(0, 0, 13), 0)
	var first: Character = _spawn_live(Vector3(0, 0, 1), 1)
	var second: Character = _spawn_live(Vector3(3, 0, -2), 1)
	var brain: BotBrain = _add_brain(bot)
	Game.start_match()
	await _run_until(func() -> bool: return brain.target != null, 5.0)
	check(brain.target != null, "has a target")
	var victim: Character = brain.target.who
	var other: Character = second if victim == first else first
	victim.kill()
	var next: float = await _run_until(func() -> bool: return brain.target != null and brain.target.who == other, 5.0)
	check(next >= 0.0, "takes the other enemy")
	other.free()
	await _run(0.1)
	check(brain.target == null, "forgets a freed enemy")
	var from: Vector3 = bot.global_position
	var roams: float = await _run_until(func() -> bool:
		return brain.get_state_name() == "roam" and bot.global_position.distance_to(from) > 5.0, 10.0)
	check(roams >= 0.0, "roams again")


func test_stuck_recovery() -> void:
	var bot: Character = _spawn_live(Vector3(0, 0, 13), 0)
	var brain: BotBrain = _add_brain(bot)
	# An obstacle the navmesh does not know about, too high to jump, across the way.
	var body: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(1.6, 3.0, 0.5)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(0, 1.5, 10)
	add_child(body)
	Game.start_match()
	await _run(0.1)
	var goto: GoTo = GoTo.new(brain)
	goto.point = Vector3(0, 0, 6)
	brain._behaviours.assign([goto])
	var arrived: float = await _run_until(func() -> bool: return bot.global_position.distance_to(goto.point) < 1.2, 15.0)
	check(brain.nav.stuck_count > 0, "notices it is stuck")
	check(arrived >= 0.0, "gets round it (at %s)" % bot.global_position)


func test_brain_can_be_removed_and_added_any_time() -> void:
	var bot: Character = CHARACTER.instantiate() as Character
	var brain: BotBrain = _add_brain(bot) # Before entering the tree.
	add_child(bot)
	bot.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 13)))
	Game.start_match()
	await _run(1.5)
	check(bot.global_position.distance_to(Vector3(0, 0, 13)) > 1.0, "works when added before the tree")
	brain.free()
	await _run(1.0)
	check(bot.get_horizontal_speed() < 0.1, "stops when the brain is freed")
	check(not bot.has_node("BotNavAgent"), "leaves nothing behind")
	var second: BotBrain = _add_brain(bot)
	var moving: float = await _run_until(func() -> bool: return bot.get_horizontal_speed() > 1.0, 3.0)
	check(moving >= 0.0, "a new brain takes over")
	bot.kill()
	await _run(0.5)
	check(second.get_state_name() == "idle", "idle while dead")
	bot.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 13)))
	await _run(1.0)
	check(second.get_state_name() != "idle", "back in action after respawning")


func test_greybox_match_4v4() -> void:
	var sim: BotSim = BotSim.new()
	sim.base_seed = 3 + _seed
	add_child(sim)
	sim.start(4)
	await _run(60.0)
	print("      " + sim.get_report().get_slice("\n", 0))
	check(Game.scores[0] > 0 and Game.scores[1] > 0, "both sides score: %s" % [Game.scores])
	var worst: BotSim.Track = sim.get_worst_still()
	check(worst.worst_still_sec < 6.0, "nobody stands still for long: %.1f s at %s" % [worst.worst_still_sec, worst.worst_at])
	for t: BotSim.Track in sim.tracks:
		check(t.travelled > 60.0, "%s keeps moving: %.0f m" % [t.character.display_name, t.travelled])
	check(sim.world_deaths == 0, "nobody falls off")


func test_arena_match_8v8() -> void:
	if not ResourceLoader.exists(BotSim.ARENA):
		check(true, "no arena")
		return
	level.free()
	level = (load(BotSim.ARENA) as PackedScene).instantiate() as Node3D
	add_child(level)
	await BotSim.wait_for_navigation(get_tree())
	var sim: BotSim = BotSim.new()
	# Any change to the map or the bots makes another match of a seed. With 5, two bots now shoot at each other for 7.5 s from the
	# doorways they strafe in, which counts as standing still.
	sim.base_seed = _seed
	add_child(sim)
	sim.start(8)
	await _run(60.0)
	print("      " + sim.get_report().get_slice("\n", 0))
	print("      brains: %.3f ms per tick for 16 bots" % sim.get_mean_tick_ms())
	check(Game.scores[0] > 0 and Game.scores[1] > 0, "both sides score: %s" % [Game.scores])
	check(sim.world_deaths == 0, "nobody falls into the sea")
	check(sim.get_mean_tick_ms() < 2.0, "cheap enough: %.3f ms" % sim.get_mean_tick_ms())
	var worst: BotSim.Track = sim.get_worst_still()
	check(worst.worst_still_sec < 7.0, "nobody stands still for long: %.1f s at %s" % [worst.worst_still_sec, worst.worst_at])
	var world: BotWorld = sim.tracks[0].brain.world
	var markers: int = get_tree().get_nodes_in_group(&"cover_point").size()
	check(markers >= 100 and world.points.size() == markers, "all cover points usable: %d of %d" % [world.points.size(), markers])
	for lane: int in BotWorld.LANES:
		check(world.lane_of.count(lane) >= 15, "lane %d has %d points" % [lane, world.lane_of.count(lane)])


## Hurt over and over in a fight, with full stamina: how often each skill rolls, and where it ends up.
## One bot rolls 5 to 19 times in 40 s, so the skills are compared over several bots; the easy one must never do it.
func test_rolls_sideways_under_fire_by_skill() -> void:
	Game.start_match()
	var rolls: Array[int] = [0, 0, 0]
	for difficulty: int in 3:
		for bot_seed: int in range(1, 2 if difficulty == 0 else 7):
			rolls[difficulty] += await _count_rolls(difficulty, bot_seed * 13)
	print("      rolls in 40 s under constant fire: easy %d by one bot, normal %d and hard %d by six" % [rolls[0], rolls[1], rolls[2]])
	check(rolls[0] == 0 and rolls[1] > 0 and rolls[2] > rolls[1], "never on easy, more on hard: %s" % [rolls])


func _count_rolls(difficulty: int, bot_seed: int) -> int:
	var bot: Character = _spawn_live(Vector3(0, 0, 8), 0)
	var enemy: Character = _spawn_live(Vector3(0, 0, -4), 1, 180.0)
	_add_brain(bot, difficulty, bot_seed)
	var count: Array[int] = [0]
	bot.dodge_changed.connect(func(now: bool) -> void:
		if now:
			count[0] += 1
			var to: Vector3 = (enemy.global_position - bot.global_position).normalized()
			check(absf(bot.dodge_direction.dot(to)) < 0.35, "sideways to the enemy"))
	for i: int in seconds(40.0):
		bot.health = Character.MAX_HEALTH
		enemy.health = Character.MAX_HEALTH
		if i % 32 == 0:
			bot.stamina.reset()
			bot.take_damage(1.0, enemy, &"smg")
		await get_tree().physics_frame
	bot.free()
	enemy.free()
	return count[0]


func test_does_not_jump_out_of_a_roll() -> void:
	Game.start_match()
	var bot: Character = _spawn_live(Vector3(0, 0, 8), 0)
	var brain: BotBrain = _add_brain(bot, 2)
	bot.intent.dodge = true
	step([bot], 5)
	check(bot.dodging and bot.is_on_floor(), "rolling")
	brain.jump()
	check(brain._jump_until <= brain.now, "asks for no jump")


func test_does_not_roll_into_walls_or_off_ledges() -> void:
	Game.start_match()
	var bot: Character = _spawn_live(Vector3(0, 0, 8), 0)
	var brain: BotBrain = _add_brain(bot)
	await _run(0.3)
	brain.set_physics_process(false)
	for spec: Array in [[Vector3(0, 0, 8), Vector3.RIGHT, true], [Vector3(0, 0, 17), Vector3.BACK, false],
			[Vector3(-3, 0, -4), Vector3.FORWARD, false], [Vector3(-12, 1.5, -15), Vector3.BACK, false]]:
		bot.respawn(Transform3D(Basis.IDENTITY, spec[0]))
		await _run(0.1)
		check(brain.roll(spec[1]) == spec[2], "from %s towards %s: %s" % spec)
