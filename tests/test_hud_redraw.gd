extends ControllerTestBase
## The parts of the HUD that seldom change are only drawn again when they do, and then at once.

var _draws: int = 0


func _count(part: CanvasItem) -> void:
	part.draw.connect(func() -> void: _draws += 1)


## How often the part was drawn in the next few frames.
func _draws_in(frames: int) -> int:
	_draws = 0
	await _frames(frames)
	return _draws


func test_score_bar_and_vitals() -> void:
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.001
	await _frames(10)
	for brain: Node in app.session.find_children("*", "BotBrain", true, false):
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(60)
	var bar: ScoreBar = app.session.find_children("*", "ScoreBar", true, false)[0]
	_count(bar)
	check(await _draws_in(20) <= 2, "the score bar rests while only the clock runs: %d" % _draws)
	Game.scores[0] += 1
	check(await _draws_in(3) >= 1, "a new score is drawn")
	bar.show_notice("TEST")
	check(await _draws_in(3) >= 1, "and a notice")
	var vitals: Vitals = app.session.find_children("*", "Vitals", true, false)[0]
	_count(vitals)
	var player: Character = app.session.player
	await _frames(40)
	Game.scores[0] -= 1
	await _frames(3)
	check(await _draws_in(20) <= 2, "health and rounds rest too: %d" % _draws)
	player.health -= 10.0
	check(await _draws_in(3) >= 1, "less health is drawn")
	player.weapons.current.magazine -= 1
	check(await _draws_in(3) >= 1, "a round less as well")
	player.weapons.start_reload()
	check(await _draws_in(10) >= 5, "and reloading in every frame: %d" % _draws)
	await _done()
