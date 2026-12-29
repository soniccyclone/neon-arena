extends TestBase
## Match flow, menus and settings. Builds its own App, so `setup` adds no level.

var app: App


func setup() -> void:
	get_tree().paused = false
	Game.reset_match()
	Game.config = MatchConfig.new()
	app = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(app)
	await get_tree().process_frame


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


## A match with no warm-up.
func _start(warmup: float = 0.0) -> MatchSession:
	app.start_match()
	var session: MatchSession = app.session
	if warmup <= 0.0:
		session.warmup_left = 0.001
	await _frames(3)
	return session


func _finish() -> void:
	app.end_session()
	app.free()
	app = null
	await _frames(2)
	check(Game.characters.is_empty(), "no characters left behind")
	check(not get_tree().paused and Game.state == Game.MatchState.IDLE, "not paused, idle")


func _bot(session: MatchSession, team: int) -> Character:
	for c: Character in Game.get_team(team):
		if c != session.player:
			return c
	return null


func test_teams_are_balanced_and_names_unique() -> void:
	app.set_option(&"team", 1)
	var session: MatchSession = await _start()
	check(Game.characters.size() == 16, "16 combatants, got %d" % Game.characters.size())
	check(Game.get_team(0).size() == 8 and Game.get_team(1).size() == 8, "8 v 8")
	check(session.player.team == 1 and Game.local_player == session.player, "human on the chosen team")
	var names: Dictionary = {}
	for c: Character in Game.characters:
		names[c.display_name] = true
		check([&"male", &"female"].has(c.avatar_id), "known avatar")
		check(c.alive, "alive at the start")
	check(names.size() == 16, "unique names")
	var shown: Dictionary = {&"male": 0, &"female": 0}
	for c: Character in Game.characters:
		if c != session.player:
			shown[c.visual._model_id] += 1
			check(c.visual._model_id == c.avatar_id, "the model shown is the avatar chosen")
	check(shown[&"male"] >= 7 and shown[&"female"] >= 7, "bots are an even mix: %s" % shown)
	await _finish()


## The first seconds of a real match on the arena: everybody lands safely.
func test_nobody_dies_by_accident_at_the_start() -> void:
	var accidents: Array[String] = []
	var note: Callable = func(killer: Character, victim: Character, weapon_id: StringName, _headshot: bool) -> void:
		if killer == null:
			accidents.append("%s (%s) at %s" % [victim.display_name, weapon_id, victim.global_position])
	Game.kill_reported.connect(note)
	var session: MatchSession = await _start(3.0)
	check(Game.characters.size() == 16, "full match")
	var ticks: int = 0
	while Game.time_elapsed < 10.0 and ticks < 64 * 20:
		ticks += 1
		await get_tree().physics_frame
	Game.kill_reported.disconnect(note)
	check(Game.time_elapsed >= 10.0, "ten seconds played")
	check(accidents.is_empty(), "no deaths without a killer: %s" % [accidents])
	for c: Character in Game.characters:
		check(c.global_position.y > 0.5, "%s is above the sea" % c.display_name)
	check(session.player.alive or session.player.deaths > 0, "player accounted for")
	await _finish()


func test_warmup_blocks_input_then_starts() -> void:
	app.start_match()
	var session: MatchSession = app.session
	session.warmup_left = 0.1
	check(not session.controller.input_enabled and Game.state == Game.MatchState.IDLE, "waiting")
	await _frames(12)
	check(session.controller.input_enabled and Game.state == Game.MatchState.PLAYING, "started")
	await _finish()


func test_look_is_free_during_warmup_and_kept_at_go() -> void:
	app.start_match()
	var session: MatchSession = app.session
	var rig: PlayerController = session.controller
	session.warmup_left = 0.1
	check(rig.look_while_disabled and not rig.input_enabled, "only looking is allowed in the countdown")
	var before: Vector2 = rig.get_view()
	rig.look(Vector2(400, -150))
	var turned: Vector2 = rig.get_view()
	check(absf(angle_difference(turned.x, before.x)) > 0.05 and turned.y > before.y, "the view turns")
	await _frames(12)
	check(Game.state == Game.MatchState.PLAYING, "started")
	check(rig.get_view().is_equal_approx(turned), "the view is kept when the match starts")
	check_near(angle_difference(session.player.yaw, turned.x), 0.0, 0.001, "the character faces the same way")
	check(not rig.look_while_disabled, "back to normal input rules")
	await _finish()


func test_kill_updates_scores_and_rows() -> void:
	app.set_option(&"team", 0)
	var session: MatchSession = await _start()
	var victim: Character = _bot(session, 1)
	victim.end_spawn_protection()
	victim.take_damage(500.0, session.player, &"pistol", true)
	check(Game.scores == [1, 0], "team score %s" % [Game.scores])
	var mine: Dictionary = session.get_rows(0)[0]
	check(mine.you and mine.kills == 1 and mine.headshots == 1, "player row leads with 1 kill, 1 headshot")
	check(session.get_rows(1).any(func(r: Dictionary) -> bool: return r.character == victim and r.deaths == 1), "victim row")
	await _finish()


func test_respawn_after_delay_at_own_spawn() -> void:
	var session: MatchSession = await _start()
	var victim: Character = _bot(session, 1)
	Game.config.respawn_delay_sec = 0.5
	victim.kill()
	await _frames(seconds(0.35))
	check(not victim.alive, "still down before the delay")
	check(session.get_respawn_left(victim) > 0.0, "countdown running")
	await _frames(seconds(0.3))
	check(victim.alive, "back after the delay")
	var nearest: float = INF
	for marker: Node in get_tree().get_nodes_in_group("spawn_team1"):
		var at: Vector3 = (marker as Node3D).global_position
		nearest = minf(nearest, Vector2(at.x - victim.global_position.x, at.z - victim.global_position.z).length())
	check(nearest < 2.5, "at a team 1 spawn (%.1f m away)" % nearest)
	await _finish()


func test_spawn_avoids_occupied_markers() -> void:
	await _start()
	for team: int in 2:
		var members: Array[Character] = Game.get_team(team)
		for i: int in members.size():
			for j: int in range(i + 1, members.size()):
				check(members[i].global_position.distance_to(members[j].global_position) > 0.7,
						"team %d members %d and %d do not stack" % [team, i, j])
	await _finish()


func test_kill_limit_ends_with_winner() -> void:
	app.set_option(&"team", 1)
	app.set_option(&"kill_limit", 25)
	var session: MatchSession = await _start()
	Game.config.kill_limit = 2
	for i: int in 2:
		var victim: Character = Game.get_team(0)[i]
		victim.end_spawn_protection()
		victim.take_damage(500.0, session.player, &"smg")
	await _frames(3)
	check(session.is_over() and Game.state == Game.MatchState.ENDED, "ended")
	check(app.screen == &"results", "results screen, got %s" % app.screen)
	var results: ResultsScreen = app._menu as ResultsScreen
	check(results != null and results.winning_team == 1 and results.headline == "VICTORY", "amber won")
	check(not session.controller.input_enabled, "input off")
	await _finish()


func test_time_limit_ends_match() -> void:
	var session: MatchSession = await _start()
	Game.config.time_limit_sec = 0.2
	Game.time_left = 0.2
	await _frames(seconds(0.4))
	check(session.is_over() and app.screen == &"results", "ended on time")
	check((app._menu as ResultsScreen).headline == "DRAW", "0-0 is a draw")
	await _finish()


func test_pause_stops_the_clock() -> void:
	var session: MatchSession = await _start()
	app.do_action(&"back")
	check(app.screen == &"pause" and get_tree().paused, "Esc pauses")
	var clock: float = Game.time_left
	var at: Vector3 = _bot(session, 1).global_position
	await _frames(20)
	check(Game.time_left == clock, "clock frozen")
	check(_bot(session, 1).global_position == at, "bots frozen")
	app.do_action(&"settings")
	check(app.screen == &"pause_settings" and get_tree().paused, "settings keep the pause")
	app.do_action(&"back")
	check(app.screen == &"pause", "back to the pause menu")
	app.do_action(&"resume")
	await _frames(5)
	check(app.screen == &"match" and not get_tree().paused and Game.time_left < clock, "resumed")
	await _finish()


func test_full_cycle_twice() -> void:
	check(app.screen == &"main", "starts at the main menu")
	app.do_action(&"settings")
	app.do_action(&"back")
	app.do_action(&"play")
	app.set_option(&"kill_limit", 25)
	app.set_option(&"time_limit_min", 5)
	app.set_option(&"difficulty", MatchConfig.Difficulty.HARD)
	app.set_option(&"team", -1)
	app.do_action(&"to_character")
	check(app.screen == &"character", "character select")
	app.set_option(&"avatar", &"female")
	for round_number: int in 2:
		app.do_action(&"deploy" if round_number == 0 else &"rematch")
		await _frames(8)
		check(app.screen == &"match" and app.session != null, "in a match")
		check(Game.characters.size() == 16, "16 again, got %d" % Game.characters.size())
		check(Game.config.kill_limit == 25 and Game.config.time_limit_sec == 300.0, "setup applied")
		check(Game.config.difficulty == MatchConfig.Difficulty.HARD, "difficulty applied")
		check(app.session.player.avatar_id == &"female", "avatar applied")
		check(Game.scores == [0, 0], "fresh scores")
		app.session.warmup_left = 0.001
		await _frames(20)
		Game.end_match()
		await _frames(3)
		check(app.screen == &"results", "results")
	app.do_action(&"menu")
	await _frames(3)
	check(app.screen == &"main" and app.session == null, "back at the menu")
	check(Game.characters.is_empty() and Game.local_player == null, "nothing left over")
	app.do_action(&"play")
	app.do_action(&"to_character")
	app.do_action(&"deploy")
	await _frames(8)
	app.do_action(&"back")
	app.do_action(&"restart")
	await _frames(8)
	check(app.screen == &"match" and not get_tree().paused and Game.characters.size() == 16, "restart from pause")
	app.do_action(&"back")
	app.do_action(&"menu")
	await _frames(2)
	await _finish()


func test_settings_round_trip() -> void:
	var real_path: String = UserSettings.path
	UserSettings.path = "user://test_settings.cfg"
	var before: Dictionary = {}
	for key: StringName in UserSettings.KEYS:
		before[key] = UserSettings.get(key)
	var wanted: Dictionary = {&"mouse_sensitivity": 4.2, &"invert_y": true, &"fov": 81.0, &"master_volume": 0.5,
			&"sfx_volume": 0.25, &"music_volume": 0.0, &"fullscreen": true, &"vsync": false, &"render_height": 720, &"aim_toggle": true, &"developer_tools": true}
	for key: StringName in wanted:
		UserSettings.set_value(key, wanted[key])
	var view: ViewTuning = load("res://game/tuning/view.tres") as ViewTuning
	check(view.mouse_sensitivity == 4.2 and view.invert_y and view.camera_fov == 81.0, "applied to the view")
	check(UserSettings.get_render_scale(1440.0) == 0.5 and UserSettings.get_render_scale(600.0) == 1.0, "720 rows, never upsampled")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")), "zero volume mutes")
	UserSettings.save_settings()
	for key: StringName in before:
		UserSettings.set(key, before[key])
	UserSettings.load_settings()
	for key: StringName in wanted:
		check(UserSettings.get(key) == wanted[key], "%s survives save/load" % key)
	for key: StringName in before:
		UserSettings.set_value(key, before[key])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(UserSettings.path))
	UserSettings.path = real_path
	await _finish()


func test_third_person_debug_view() -> void:
	var session: MatchSession = await _start()
	var controller: PlayerController = session.controller
	var eye: Vector3 = controller.camera.global_position
	check(not session.player.visual.model.visible and controller.viewmodel.visible, "first person: arms, no body")
	controller.third_person = true
	controller._update_camera(0.0)
	check(session.player.visual.model.visible and not controller.viewmodel.visible, "third person: body, no arms")
	var back: float = controller.camera.global_position.distance_to(eye)
	check(back > 0.2 and back < 3.6, "camera pulled back %.2f m" % back)
	controller.third_person = false
	controller._update_camera(0.0)
	check(controller.camera.global_position.distance_to(eye) < 0.15 and not session.player.visual.model.visible, "and back")
	await _finish()
