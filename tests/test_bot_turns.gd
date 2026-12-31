extends TestBase
## When bots think: the queue for what is dear (`BotTurns`), and that thinking less often makes them no slower to react (`PerfSwitches.bots_think_when_due`,
## `bots_take_turns`).

const SPEED: int = 16
const ROUNDS: int = 40


func _exit_tree() -> void:
	Engine.physics_ticks_per_second = 64
	Engine.max_physics_steps_per_frame = 8
	Engine.time_scale = 1.0
	_switch(PerfSwitches.LIST["bots_think_when_due"][0], PerfSwitches.LIST["bots_take_turns"][0])


func _switch(when_due: bool, turns: bool) -> void:
	PerfSwitches.bots_think_when_due = when_due
	PerfSwitches.bots_take_turns = turns


## Everybody asks in every tick until they have had their turn.
func test_first_come_first_served() -> void:
	var turns: BotTurns = BotTurns.new()
	var served: Array[int] = []
	var waiting: Array[int] = [5, 3, 9, 1]
	for i: int in 6:
		await get_tree().physics_frame
		var in_tick: int = 0
		var asking: Array[int] = waiting.duplicate()
		if i > 0:
			asking.sort() # Whoever thinks first in a tick has no advantage.
		for bot: int in asking:
			if turns.may_search(bot):
				served.append(bot)
				waiting.erase(bot)
				in_tick += 1
		check(in_tick <= 1, "one search a tick")
	check(served == [5, 3, 9, 1], "in the order in which they asked: %s" % [served])
	await get_tree().physics_frame
	check(turns.may_search(1) and not turns.may_search(2) and not turns.may_search(3), "the second and the third wait")
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(turns.may_search(3), "whoever stops asking is passed over")
	check(not turns.may_tidy_up(), "nothing else in the tick of a search")
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(turns.may_tidy_up() and not turns.may_search(4), "and no search in the tick of anything else")
	await get_tree().physics_frame
	var thoughts: int = 0
	for bot: int in 8:
		thoughts += int(turns.may_think(bot))
	check(thoughts == BotTurns.THOUGHTS, "%d thoughts in a tick" % thoughts)


## An enemy steps out in front of a bot that watches a corner. The same dice for both ways of thinking.
func test_reactions_are_as_quick() -> void:
	Game.config.time_limit_sec = 0.0
	Game.config.kill_limit = 0
	Engine.physics_ticks_per_second = 64 * SPEED
	Engine.max_physics_steps_per_frame = SPEED * 4
	Engine.time_scale = SPEED
	var means: Array[float] = []
	for on: bool in [false, true]:
		_switch(on, on)
		var sum: float = 0.0
		for i: int in ROUNDS:
			sum += await _time_reaction(i)
		means.append(sum / ROUNDS)
	print("      until the bot takes on who comes into view: %.3f s thinking all the time, %.3f s when it is due" % [means[0], means[1]])
	# 40 rounds each: the mean is good to about 0.02 s.
	check(means[1] < means[0] + 0.06, "not slower: %.3f s and %.3f s" % [means[0], means[1]])
	check(means[1] > means[0] - 0.06, "nor quicker, which would make it harder: %.3f s and %.3f s" % [means[0], means[1]])


func _time_reaction(round_number: int) -> float:
	Game.reset_match()
	var bot: Character = spawn(Vector3(0, 0, 13), 0)
	bot.set_physics_process(true)
	var enemy: Character = spawn(Vector3(0, 0, 40), 1)
	enemy.respawn(Transform3D(Basis.IDENTITY, Vector3(0, -30, 60)))
	var brain: BotBrain = BotBrain.new()
	brain.seed_value = 700 + round_number
	bot.add_child(brain)
	Game.start_match()
	for i: int in 60 + round_number:
		await get_tree().physics_frame
	# Wherever the bot is looking by now.
	var at: Vector3 = bot.global_position + Basis(Vector3.UP, bot.yaw) * Vector3(0, 0, -6)
	enemy.respawn(Transform3D(Basis.IDENTITY, at))
	var took: int = 0
	while brain.target == null and took < 200:
		if brain.senses.contacts.is_empty(): # Stays in front of it until it has been noticed.
			enemy.global_position = bot.global_position + Basis(Vector3.UP, bot.yaw) * Vector3(0, 0, -6)
		await get_tree().physics_frame
		took += 1
	bot.free()
	enemy.free()
	return took * DT
