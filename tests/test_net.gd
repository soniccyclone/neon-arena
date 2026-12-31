extends TestBase
## Net matches without a network: messages, seats, the buffer of states, puppets, and the menus around it. Two real machines talk to each other
## in tools/net_test.py.

const HIGH: Vector3 = Vector3(100, 50, 0)
const TOP: float = 50.5


func _state(stamp: int, at: Vector3, flags: int = NetState.ALIVE | NetState.ON_GROUND) -> NetState:
	var s: NetState = NetState.new()
	s.seat = 9
	s.stamp = stamp
	s.position = at
	s.flags = flags
	s.health = 100.0
	s.weapon = &"smg"
	return s


# --- Messages -----------------------------------------------------------------------------------

func _check_state(got: NetState, sent: NetState, what: String) -> void:
	check(got.seat == sent.seat and got.life == sent.life and got.flags == sent.flags and got.stamp == sent.stamp, what + ": numbers")
	check(got.position.is_equal_approx(sent.position), what + ": place")
	check(got.velocity.distance_to(sent.velocity) < 0.01, "%s: velocity %s" % [what, got.velocity])
	check(absf(angle_difference(got.yaw, sent.yaw)) < 0.0002 and absf(got.pitch - sent.pitch) < 0.0002, what + ": view")
	check(got.weapon == sent.weapon and got.health == ceilf(sent.health), what + ": weapon and health")
	check(got.dodge_direction.distance_to(sent.dodge_direction) < 0.001 and absf(got.dodge_progress - sent.dodge_progress) < 0.0001, what + ": roll")


func _busy_state(seat: int) -> NetState:
	var s: NetState = _state(4000000000 + seat, Vector3(-51.37, 12.03, 47.9), NetState.ALIVE | NetState.DODGING | NetState.CROUCHING | NetState.SPRINTING)
	s.seat = seat
	s.life = 255 - seat
	s.yaw = -3.1 + seat * 0.4
	s.pitch = -1.5 + seat * 0.2
	s.velocity = Vector3(-13.99, 7.8, 0.004 * seat)
	s.health = 0.4 + seat
	s.weapon = NetCodec.WEAPONS[seat % NetCodec.WEAPONS.size()]
	s.dodge_direction = Vector3(sin(seat), 0, cos(seat))
	s.dodge_progress = seat / 15.0
	return s


func test_own_state_round_trip() -> void:
	var bytes: PackedByteArray = []
	bytes.resize(NetCodec.STATE_SIZE)
	var got: NetState = NetState.new()
	for seat: int in NetSeats.COUNT:
		var sent: NetState = _busy_state(seat)
		NetCodec.write_state(bytes, 0, sent)
		check(NetCodec.read_state(bytes, 0, got), "readable")
		_check_state(got, sent, "seat %d" % seat)
	check(not NetCodec.read_state(bytes.slice(0, -1), 0, got), "too short is refused")
	bytes.encode_float(8, NAN)
	check(not NetCodec.read_state(bytes, 0, got), "a place that is no number is refused")


func test_every_weapon_has_a_number() -> void:
	for id: String in SandboxKit.get_weapon_ids():
		check(NetCodec.WEAPONS.has(StringName(id)), "%s is in NetCodec.WEAPONS" % id)


func test_snapshot_round_trip() -> void:
	var sent: NetCodec.Header = NetCodec.Header.new()
	sent.tick = 123456
	sent.phase = Game.MatchState.ENDED
	sent.time_left = 12.5
	sent.time_elapsed = 587.5
	sent.count = NetSeats.COUNT
	var bytes: PackedByteArray = []
	bytes.resize(NetCodec.get_snapshot_size(sent.count))
	NetCodec.write_header(bytes, sent)
	for i: int in sent.count:
		NetCodec.write_state(bytes, NetCodec.get_snapshot_size(i), _busy_state(i))
	check(bytes.size() < 1200, "a full match fits into one packet of the network: %d bytes" % bytes.size())
	var got: NetCodec.Header = NetCodec.Header.new()
	check(NetCodec.read_header(bytes, got), "readable")
	check(got.tick == sent.tick and got.phase == sent.phase and got.time_left == sent.time_left and got.time_elapsed == sent.time_elapsed
			and got.count == sent.count, "the state of the match")
	var state: NetState = NetState.new()
	for i: int in got.count:
		check(NetCodec.read_state(bytes, NetCodec.get_snapshot_size(i), state), "character %d" % i)
		_check_state(state, _busy_state(i), "character %d" % i)
	check(not NetCodec.read_header(bytes.slice(0, 100), got) and not NetCodec.read_header(PackedByteArray(), got), "a part of one is refused")


func test_reliable_messages_round_trip() -> void:
	var hello: NetCodec.Hello = NetCodec.Hello.new()
	hello.name = "Jörg\n 2"
	hello.team = 1
	hello.avatar = &"female"
	var bytes: PackedByteArray = NetCodec.pack_hello(hello)
	var got_hello: NetCodec.Hello = NetCodec.unpack_hello(bytes)
	check(NetCodec.get_kind(bytes) == NetCodec.Kind.HELLO and got_hello.protocol == NetCodec.PROTOCOL, "hello")
	check(got_hello.name == "Jörg 2" and got_hello.team == 1 and got_hello.avatar == &"female", "who it is: %s" % got_hello.name)
	hello.team = -1
	hello.name = ""
	got_hello = NetCodec.unpack_hello(NetCodec.pack_hello(hello))
	check(got_hello.team == -1 and got_hello.name == "", "no wishes, no name")

	var ann: PlayerInfo = PlayerInfo.new(3, "Ann", &"female")
	ann.kills = 12
	ann.deaths = 700
	ann.headshots = 11
	var bob: PlayerInfo = PlayerInfo.new(15, "Bob")
	bob.bot = true
	var welcome: NetCodec.Welcome = NetCodec.Welcome.new()
	welcome.seat = 8
	welcome.config.map = &"rooftops"
	welcome.config.kill_limit = 75
	welcome.config.time_limit_sec = 300.0
	welcome.config.respawn_delay_sec = 2.5
	welcome.config.spawn_protection_sec = 1.5
	welcome.config.difficulty = MatchConfig.Difficulty.HARD
	welcome.players = [ann, bob]
	bytes = NetCodec.pack_welcome(welcome)
	var got: NetCodec.Welcome = NetCodec.unpack_welcome(bytes)
	check(NetCodec.get_kind(bytes) == NetCodec.Kind.WELCOME and got.seat == 8, "welcome")
	check(got.config.map == &"rooftops" and got.config.kill_limit == 75 and got.config.time_limit_sec == 300.0
			and got.config.respawn_delay_sec == 2.5 and got.config.spawn_protection_sec == 1.5
			and got.config.difficulty == MatchConfig.Difficulty.HARD, "the match")
	check(got.players.size() == 2 and got.players[0].name == "Ann" and got.players[1].bot, "the others")
	for length: int in bytes.size():
		if NetCodec.unpack_welcome(bytes.slice(0, length)) != null:
			check(false, "cut off after %d bytes it is refused" % length)

	bytes = NetCodec.pack_player(ann)
	var got_ann: PlayerInfo = NetCodec.unpack_player(bytes)
	check(NetCodec.get_kind(bytes) == NetCodec.Kind.PLAYER and got_ann.seat == 3 and got_ann.name == "Ann" and got_ann.avatar == &"female"
			and not got_ann.bot and got_ann.kills == 12 and got_ann.deaths == 700 and got_ann.headshots == 11 and got_ann.get_team() == 0, "player")
	bytes = NetCodec.pack_left(11)
	check(NetCodec.get_kind(bytes) == NetCodec.Kind.LEFT and NetCodec.unpack_left(bytes) == 11, "left")
	bytes = NetCodec.pack_refused("The match is full")
	check(NetCodec.get_kind(bytes) == NetCodec.Kind.REFUSED and NetCodec.unpack_refused(bytes) == "The match is full", "refused")
	check(NetCodec.get_kind(NetCodec.pack_loaded()) == NetCodec.Kind.LOADED, "loaded")
	check(NetCodec.get_kind(PackedByteArray()) == 0, "nothing is no message")


## Whatever a build of another age says after its number, the number is read.
func test_hello_of_another_build() -> void:
	var hello: NetCodec.Hello = NetCodec.Hello.new()
	hello.protocol = 77
	var bytes: PackedByteArray = NetCodec.pack_hello(hello).slice(0, 3)
	bytes.append_array([1, 2, 3, 255, 255, 255, 255])
	check(NetCodec.unpack_hello(bytes).protocol == 77, "understood")


# --- Seats --------------------------------------------------------------------------------------

func test_seats() -> void:
	var seats: NetSeats = NetSeats.new()
	check(seats.take(1, 1) == 8, "the team asked for")
	check(NetSeats.team_of(seats.take(20)) == 0, "no wish: the smaller team")
	check(NetSeats.team_of(seats.take(21, 0)) == 0 and NetSeats.team_of(seats.take(22)) == 1, "and again")
	check(seats.get_people(0) == 2 and seats.get_people(1) == 2, "two and two")
	check(seats.find(21) == 1 and seats.get_peer(1) == 21, "who sits where")
	check(seats.release(21) == 1 and seats.get_peer(1) == 0 and seats.find(21) == NetSeats.NONE, "free again")
	check(seats.release(21) == NetSeats.NONE, "only once")
	check(seats.take(23, 0) == 1, "the next one gets it")
	for peer: int in range(100, 106):
		check(NetSeats.team_of(seats.take(peer, 0)) == 0, "cyan has room")
	check(NetSeats.team_of(seats.take(106, 0)) == 1, "cyan is full: the other team")
	check(seats.take(107, 1, func(seat: int) -> float: return absf(seat - 13)) == 13, "of the free seats the one that is ranked first")
	for peer: int in range(108, 112):
		seats.take(peer)
	check(seats.take(200) == NetSeats.NONE, "all 16 taken")


# --- Buffer -------------------------------------------------------------------------------------

## 10 m/s along x, as somebody sees it who gets the packets `order` (stamps, by tick of arrival). Returns the largest error in metres.
func _play(buffer: SnapshotBuffer, arrivals: Dictionary[int, Array], ticks: int) -> float:
	var out: NetState = NetState.new()
	var worst: float = 0.0
	var last: float = -INF
	for tick: int in ticks:
		for stamp: int in arrivals.get(tick, []):
			buffer.push(_state(stamp, Vector3(stamp * DT * 10.0, 0, 0)), tick * DT)
		if buffer.sample(tick * DT, out) and tick > 10:
			worst = maxf(worst, absf(out.position.x - (tick * DT - buffer.delay) * 10.0))
			check(out.position.x >= last, "tick %d: never backwards" % tick)
			last = out.position.x
	return worst


func test_buffer_is_smooth_with_every_packet() -> void:
	var buffer: SnapshotBuffer = SnapshotBuffer.new(0.08)
	check(not buffer.sample(0.0, NetState.new()) and buffer.is_empty(), "nothing to show yet")
	var arrivals: Dictionary[int, Array] = {}
	for tick: int in range(0, 300, 2):
		arrivals[tick] = [tick]
	check(_play(buffer, arrivals, 300) < 0.01, "exactly %d ms back" % roundi(buffer.delay * 1000.0))
	check(buffer.missed == 0 and buffer.late == 0, "nothing missed")


func test_buffer_with_lost_doubled_and_swapped_packets() -> void:
	var buffer: SnapshotBuffer = SnapshotBuffer.new(0.08)
	var arrivals: Dictionary[int, Array] = {}
	for tick: int in range(0, 600, 2):
		if tick % 14 == 6:
			continue # Lost.
		var at: int = tick + (3 if tick % 10 == 4 else 0) # Overtaken by the next one.
		arrivals.get_or_add(at, []).append(tick)
		if tick % 6 == 0:
			arrivals.get_or_add(at + 1, []).append(tick) # Twice.
	var worst: float = _play(buffer, arrivals, 600)
	check(worst < 0.12, "still even: off by %.3f m at most" % worst)
	check(buffer.missed == 0, "one lost packet is never missed: %d" % buffer.missed)


func test_buffer_when_nothing_comes() -> void:
	var buffer: SnapshotBuffer = SnapshotBuffer.new(0.08)
	var out: NetState = NetState.new()
	for tick: int in 60:
		if tick % 2 == 0:
			var s: NetState = _state(tick, Vector3(tick * DT * 10.0, 0, 0))
			s.velocity = Vector3(10, 0, 0)
			buffer.push(s, tick * DT)
		buffer.sample(tick * DT, out)
	for tick: int in range(60, 120):
		buffer.sample(tick * DT, out)
	check(buffer.missed > 40, "counted: %d" % buffer.missed)
	check_near(out.position.x, 58 * DT * 10.0 + SnapshotBuffer.EXTRAPOLATE_SEC * 10.0, 0.05, "moves on for a moment, then waits")
	check(out.velocity == Vector3.ZERO, "and stands still")
	# The sender had stopped altogether, its clock too: it goes on from its tick 60.
	for tick: int in range(120, 180):
		if tick % 2 == 0:
			buffer.push(_state(tick - 60, Vector3((tick - 60) * DT * 10.0, 0, 0)), tick * DT)
		buffer.sample(tick * DT, out)
	check_near(out.position.x, (179 - 60) * DT * 10.0 - 0.8, 0.1, "follows again, as far back as before")


func test_buffer_does_not_glide_to_a_new_life() -> void:
	var buffer: SnapshotBuffer = SnapshotBuffer.new(0.05)
	var out: NetState = NetState.new()
	for tick: int in 40:
		if tick % 4 == 0:
			var s: NetState = _state(tick, Vector3.ZERO if tick < 20 else Vector3(3, 0, 0))
			s.life = 1 if tick < 20 else 2
			buffer.push(s, tick * DT)
		buffer.sample(tick * DT, out)
		check(out.position == (Vector3.ZERO if out.life == 1 else Vector3(3, 0, 0)), "tick %d: here or there" % tick)
	check(out.life == 2, "arrived")


# --- Puppets ------------------------------------------------------------------------------------

func _add_plank() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(60, 1, 200)
	body.add_child(shape)
	body.position = HIGH
	add_child(body)
	await get_tree().physics_frame
	await get_tree().physics_frame


func _make_puppet(first: NetState, delay: float) -> Character:
	var c: Character = CHARACTER.instantiate() as Character
	c.team = 1
	c.position = first.position
	add_child(c)
	c.set_physics_process(false)
	c.follow(CharacterPuppet.new(c, first, delay))
	return c


## What the keys do on that tick: a sprint with bunny hops, a slide and a jump out of it, a roll that another one cancels, crouch
## in a jump, and a stop.
func _steer(intent: CharacterIntent, tick: int) -> void:
	intent.move = Vector2(0, 1) if tick < 420 else Vector2.ZERO
	intent.sprint = tick < 300
	intent.yaw = 0.3 * sin(tick * 0.02)
	intent.pitch = 0.2 * sin(tick * 0.05)
	intent.jump = (tick >= 40 and tick < 180 and tick % 50 > 1) or (tick >= 235 and tick < 240) or (tick >= 350 and tick < 354)
	intent.crouch = (tick >= 215 and tick < 235) or (tick >= 356 and tick < 375)
	intent.dodge = tick == 290 or tick == 302


func test_puppet_follows_a_recorded_run() -> void:
	await _add_plank()
	var runner: Character = spawn(Vector3(100, TOP, 90))
	var run: Array[NetState] = []
	var counts: Array[Dictionary] = [{}, {}]
	var stances: Dictionary[int, bool] = {}
	_count_signals(runner, counts[0])
	for tick: int in 520:
		_steer(runner.intent, tick)
		step([runner], 1)
		var s: NetState = NetState.new()
		s.capture(runner, 1, tick)
		s.seat = 9
		run.append(s)
		for flag: int in [NetState.CROUCHING, NetState.SLIDING, NetState.DODGING, NetState.ON_GROUND, NetState.SPRINTING]:
			if s.has(flag):
				stances[flag] = true
	check(stances.size() == 5, "the run has every stance in it")
	check(counts[0].get("jumped", 0) >= 4 and counts[0].get("rolled", 0) == 2, "and jumps and two rolls: %s" % counts[0])

	# Every second state, packed, two ticks under way, and some lost.
	const TRAVEL: int = 2
	var puppet: Character = _make_puppet(run[0], 0.08)
	_count_signals(puppet, counts[1])
	var bytes: PackedByteArray = []
	bytes.resize(NetCodec.STATE_SIZE)
	var got: NetState = NetState.new()
	var back: float = 0.08 / DT + TRAVEL
	var worst: float = 0.0
	var wrong: int = 0
	for tick: int in range(1, run.size()):
		if tick % 2 == 0 and tick >= TRAVEL and tick % 22 != 8:
			NetCodec.write_state(bytes, 0, run[tick - TRAVEL])
			NetCodec.read_state(bytes, 0, got)
			puppet.puppet.push(got)
		step([puppet], 1)
		var at: float = tick - back
		if at < 20:
			continue
		var here: Vector3 = run[floori(at)].position.lerp(run[ceili(at)].position, at - floorf(at))
		worst = maxf(worst, puppet.global_position.distance_to(here))
		# A stance may begin some ticks early or late, as not every state arrives.
		for flag: int in [NetState.CROUCHING, NetState.SLIDING, NetState.DODGING, NetState.ON_GROUND]:
			var near: bool = false
			for i: int in range(floori(at) - 4, ceili(at) + 3):
				near = near or run[clampi(i, 0, run.size() - 1)].has(flag) == _has(puppet, flag)
			wrong += int(not near)
	check(worst < 0.75, "stays within %.2f m" % worst)
	check(wrong == 0, "stance right at all times, wrong %d times" % wrong)
	check(puppet.global_position.distance_to(run[-1].position) < 0.01 and puppet.on_ground and not puppet.crouching, "ends where the run ends")
	for what: String in ["jumped", "landed", "rolled", "slid"]:
		check(counts[1].get(what, 0) == counts[0].get(what, 0), "%s %d times, the runner %d" % [what, counts[1].get(what, 0), counts[0].get(what, 0)])
	check(absi(counts[1].get("stepped", 0) - counts[0].get("stepped", 0)) <= 2, "steps: %s and %s" % [counts[1], counts[0]])


func _has(c: Character, flag: int) -> bool:
	match flag:
		NetState.CROUCHING: return c.crouching
		NetState.SLIDING: return c.sliding
		NetState.DODGING: return c.dodging
	return c.on_ground


func _count_signals(c: Character, counts: Dictionary) -> void:
	var add: Callable = func(what: String) -> void: counts[what] = counts.get(what, 0) + 1
	c.jumped.connect(add.bind("jumped"))
	c.landed.connect(func(_speed: float) -> void: add.call("landed"))
	c.footstep.connect(add.bind("stepped"))
	c.dodge_changed.connect(func(on: bool) -> void: if on: add.call("rolled"))
	c.slide_changed.connect(func(on: bool) -> void: if on: add.call("slid"))


## A puppet that is put right into somebody, tick by tick, must not move them; and they run through it without losing speed.
func test_puppets_never_push_anybody() -> void:
	await _add_plank()
	var me: Character = spawn(Vector3(100, TOP, 50))
	var puppet: Character = _make_puppet(_state(0, Vector3(98, TOP, 50)), 0.03)
	check(puppet.team != me.team, "an enemy")
	var from: Vector3 = me.global_position
	for tick: int in range(1, 60):
		puppet.puppet.push(_state(tick, Vector3(98 + tick * 0.1, TOP, 50)))
		step([puppet, me], 1)
		await get_tree().physics_frame
	check(puppet.global_position.x > 102.0, "it went through")
	check(me.global_position.distance_to(from) < 0.001, "nobody was moved: %s" % (me.global_position - from))
	me.intent.move = Vector2(0, 1)
	puppet.puppet.push(_state(80, Vector3(100, TOP, 48)))
	step([puppet], 30)
	await get_tree().physics_frame
	step([me], seconds(1.0))
	check(me.global_position.z < 46.0 and absf(me.global_position.x - 100.0) < 0.001, "runs straight through: %s" % me.global_position)


## Shots find it, but what they do is for the host to say.
func test_puppet_is_hit_but_not_hurt() -> void:
	await _add_plank()
	var me: Character = spawn(Vector3(100, TOP, 50))
	var puppet: Character = _make_puppet(_state(0, Vector3(100, TOP, 40)), 0.03)
	step([puppet], 2)
	await get_tree().physics_frame
	aim(me, puppet.get_aim_point())
	step([me], 1)
	var shot: ShotResult = Hitscan.shoot(me, me.get_eye_position(), me.get_aim_direction(), 100.0)
	check(shot.victim == puppet, "the ray ends at it")
	var claims: Array[float] = []
	var note: Callable = func(who: Character, amount: float, by: Character, _w: StringName, _h: bool) -> void:
		claims.append(amount if who == puppet and by == me else -1.0)
	Game.damage_claimed.connect(note)
	Game.authority = false
	check(puppet.take_damage(50.0, me, &"smg") == 0.0 and puppet.health == 100.0 and claims == [50.0], "no damage here, but a claim: %s" % [claims])
	puppet.apply_knockback(Vector3(10, 5, 0), me)
	puppet.kill_by_world(&"sea")
	check(puppet.alive and puppet.velocity == Vector3.ZERO, "nor a throw, nor the sea")
	Game.authority = true
	Game.damage_claimed.disconnect(note)


func test_puppet_dies_and_returns_as_told() -> void:
	await _add_plank()
	var puppet: Character = _make_puppet(_state(0, Vector3(100, TOP, 40)), 0.03)
	var seen: Array[String] = []
	puppet.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: seen.append("died"))
	puppet.respawned.connect(func() -> void: seen.append("respawned"))
	for tick: int in range(1, 120):
		var s: NetState = _state(tick, Vector3(100, TOP, 40))
		s.weapon = &"pistol" if tick < 80 else &"sniper"
		if tick >= 20:
			s.health = 0.0
			s.flags = 0
		if tick >= 80:
			s = _state(tick, Vector3(110, TOP, -40))
			s.life = 1
			s.weapon = &"sniper"
		puppet.puppet.push(s)
		step([puppet], 1)
		if tick == 15:
			check(puppet.alive and puppet.weapons.current.def.id == &"pistol", "alive, with the weapon it holds")
		elif tick == 35:
			check(puppet.alive, "the host has not said how yet")
		elif tick == 75:
			check(not puppet.alive and seen == ["died"], "dead: %s" % [seen])
	check(puppet.alive and seen == ["died", "respawned"] and puppet.health == 100.0, "back: %s" % [seen])
	check(puppet.global_position.is_equal_approx(Vector3(110, TOP, -40)), "elsewhere, at once")
	check(puppet.weapons.current.def.id == &"sniper", "with a weapon that nobody starts with")


# --- Match and menus ----------------------------------------------------------------------------

func _make_app() -> App:
	level.free()
	level = null
	var app: App = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(app)
	await get_tree().process_frame
	return app


func _host(app: App) -> NetSession:
	app.do_action(&"host")
	check(app.screen == &"setup" and (app._menu as SetupMenu).buttons.has(&"difficulty"), "HOST leads to the setup, with the skill of the bots")
	app.set_option(&"difficulty", MatchConfig.Difficulty.HARD)
	app.set_option(&"team", 1)
	app.set_option(&"avatar", &"female")
	app.do_action(&"to_character")
	CmdArgs.extra["port"] = str(find_free_port())
	app.start_match()
	for i: int in 3:
		await get_tree().physics_frame
	return app.session as NetSession


func _close(app: App) -> void:
	app.show_main()
	CmdArgs.extra.erase("port")
	check(not Net.is_active() and Net.roster.is_empty(), "nothing left of the connection")
	app.free()
	await get_tree().physics_frame
	check(Game.characters.is_empty(), "nor of the match")


func test_host_match_never_freezes() -> void:
	var app: App = await _make_app()
	var session: NetSession = await _host(app)
	check(session != null and Net.is_host(), "hosting")
	check(Game.characters.size() == 16 and Net.count_people() == 1 and WeaponPickup.all.size() > 5, "with 15 bots, and the weapons on the map")
	check(Game.config.difficulty == MatchConfig.Difficulty.HARD and session._brains.all(func(b: BotBrain) -> bool:
		return b.difficulty == MatchConfig.Difficulty.HARD), "of the skill chosen")
	check(session.player.team == 1 and session.player.seat == 8 and session.player.avatar_id == &"female", "as chosen")
	check(session.player.display_name == "Player 1" and Game.state == Game.MatchState.PLAYING, "running at once")
	var clock: float = Game.time_left
	app.do_action(&"back")
	check(app.screen == &"pause" and not get_tree().paused and not session.controller.input_enabled, "the menu only takes the keys")
	for i: int in 5:
		await get_tree().physics_frame
	check(Game.time_left < clock, "the clock runs on")
	app.do_action(&"resume")
	check(session.controller.input_enabled and app.screen == &"match", "and gives them back")
	await _close(app)


func _tell_focus(focused: bool) -> void:
	UserSettings.notification(NOTIFICATION_WM_WINDOW_FOCUS_IN if focused else NOTIFICATION_WM_WINDOW_FOCUS_OUT)


## A window that is played in keeps the player's own settings; only one in the background stops waiting for the screen.
func test_frame_pacing_is_the_players_own() -> void:
	var before: int = Engine.max_fps
	var vsync: bool = UserSettings.vsync
	_tell_focus(true)
	for limit: int in [0, 144]:
		for wanted: bool in [true, false]:
			var what: String = "vsync %s, limit %d" % [wanted, limit]
			var own: DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED if wanted else DisplayServer.VSYNC_DISABLED
			UserSettings.set_value(&"vsync", wanted)
			Engine.max_fps = limit
			_tell_focus(false)
			check(UserSettings.get_vsync_mode() == own and Engine.max_fps == limit, what + ": without a net match focus changes nothing")
			_tell_focus(true)
			Net.host(find_free_port())
			check(UserSettings.get_vsync_mode() == own and Engine.max_fps == limit, what + ": as set, in a net match")
			_tell_focus(false)
			check(UserSettings.get_vsync_mode() == DisplayServer.VSYNC_DISABLED, what + ": no waiting in the background")
			check(Engine.max_fps == (64 if wanted and limit == 0 else limit), what + ": %d fps there" % Engine.max_fps)
			_tell_focus(true)
			check(UserSettings.get_vsync_mode() == own and Engine.max_fps == limit, what + ": as set again")
			_tell_focus(false)
			Net.close()
			check(UserSettings.get_vsync_mode() == own and Engine.max_fps == limit, what + ": also when the match ends in the background")
			_tell_focus(true)
	UserSettings.set_value(&"vsync", vsync)
	Engine.max_fps = before


func test_no_cheats_in_a_net_match() -> void:
	UserSettings.set_value(&"developer_tools", true)
	var app: App = await _make_app()
	await _host(app)
	check(not app.console.execute("cheats 1").ok and not app.console.may_cheat(), "refused")
	check(not app.console.execute("god").ok and not app.console.execute("timescale 0.5").ok and not app.console.execute("noclip").ok, "all of them")
	var bot: Character = (app.session as NetSession).by_seat[0]
	for line: String in ["bot_add", "bot_dummy", "bot_kick all", "bot_do all hold", "bot_do \"%s\" clear" % bot.display_name, "bot_god all", "show roles 1",
			"respawn_delay 0", "give sniper", "pad hammer 5"]:
		check(not app.console.execute(line).ok, "nobody gives orders to bots or the match: %s" % line)
	check(Game.characters.size() == 16 and not bot.invulnerable and app.console.execute("bot_list").ok, "looking at the list is no order")
	check(app.session.get_children().filter(func(n: Node) -> bool: return n is SandboxTools).is_empty(), "no tools in the match")
	check(app.console.execute("net_stats").ok, "the numbers of the connection are none")
	await _close(app)
	UserSettings.set_value(&"developer_tools", false)


## Somebody joins, moves, is looked at and leaves, as the host's session hears it from `Net`.
func test_host_shows_who_joins_and_frees_the_seat() -> void:
	var app: App = await _make_app()
	var session: NetSession = await _host(app)
	var ann: PlayerInfo = PlayerInfo.new(2, "Ann")
	var state: NetState = _state(5, session.player.global_position + Vector3(0, 0, 3))
	state.seat = 2
	state.life = 1
	Net.own_state_received.emit(2, state)
	check(session.by_seat[2].puppet == null, "nobody but the bot without a name in the roster")
	Net.roster[2] = ann
	Net.player_joined.emit(ann)
	Net.own_state_received.emit(2, state)
	var c: Character = session.by_seat.get(2)
	check(c != null and c.puppet != null and c.display_name == "Ann" and c.team == 0 and c.seat == 2, "there")
	check(session.get_rows(0).size() == 8 and session.get_rows(0).any(func(r: Dictionary) -> bool: return r.name == "Ann" and not r.bot), "on the scoreboard")
	Net.roster.erase(2)
	Net.player_left.emit(ann)
	check(session.by_seat.size() == 16 and Game.characters.size() == 16 and session.by_seat[2].puppet == null and Net.roster[2].bot, "gone, and a bot is there")
	await _close(app)


func test_port_in_use_is_said() -> void:
	var app: App = await _make_app()
	await _host(app)
	var blocker: PacketPeerUDP = PacketPeerUDP.new()
	var port: int = Net.port + 1
	check(blocker.bind(port) == OK, "a port that is taken")
	check(Net.host(port).contains(str(port)) and not Net.is_active(), "named in the message")
	blocker.close()
	await _close(app)


func test_join_menu() -> void:
	var remembered: String = UserSettings.join_address
	UserSettings.join_address = ""
	var app: App = await _make_app()
	app.do_action(&"join")
	check(app.screen == &"join", "JOIN asks for the address")
	var menu: JoinMenu = app._menu as JoinMenu
	menu._go_on()
	check(app.screen == &"join", "not without one")
	menu.address.text = " 127.0.0.1:1 "
	menu._go_on()
	check(app.screen == &"character" and UserSettings.join_address == "127.0.0.1:1", "then the character, and it is remembered")
	app.do_action(&"back")
	check(app.screen == &"join" and (app._menu as JoinMenu).address.text == "127.0.0.1:1", "still there")
	app.do_action(&"to_character")
	app.do_action(&"deploy")
	check(app.screen == &"connecting" and Net.mode == Net.Mode.CLIENT, "connecting")
	Net._fail("Nobody there")
	await get_tree().process_frame
	await get_tree().process_frame
	check(app.screen == &"join" and not Net.is_active(), "back to try another address")
	app.do_action(&"back")
	check(app.screen == &"main", "and out")
	app.do_action(&"play")
	check(app.net_role == &"" and app.screen == &"setup", "PLAY is a match alone again")
	UserSettings.join_address = remembered
	await _close(app)


# --- Looking for matches on the local network ---------------------------------------------------

func _offer(changes: Dictionary = {}) -> LanBeacon.Entry:
	var entry: LanBeacon.Entry = LanBeacon.Entry.new()
	entry.name = "Ann"
	entry.map = &"arena"
	entry.humans = 2
	for key: String in changes:
		entry.set(key, changes[key])
	return entry


func test_discovery_packets_round_trip() -> void:
	check(LanBeacon.is_query(LanBeacon.pack_query()), "a question")
	var sent: LanBeacon.Entry = _offer({"protocol": 7, "port": 40000, "phase": LanBeacon.Phase.RESULTS, "name": "Zoë ✓", "map": &"rooftops"})
	var bytes: PackedByteArray = LanBeacon.pack_reply(sent)
	var got: LanBeacon.Entry = LanBeacon.unpack_reply(bytes)
	check(got != null and got.protocol == 7 and got.port == 40000 and got.humans == 2 and got.seats == 16 and got.phase == sent.phase
			and got.name == sent.name and got.map == sent.map, "the answer")
	var longest: PackedByteArray = LanBeacon.pack_reply(_offer({"name": "😀".repeat(99), "map": StringName("a".repeat(99))}))
	check(longest.size() <= LanBeacon.MAX_REPLY and longest.size() < LanBeacon.QUERY_SIZE, "no answer is longer than the question")
	check(LanBeacon.unpack_reply(longest).name.length() == NetCodec.NAME_LENGTH, "a long name is cut")


func test_discovery_ignores_what_is_not_a_reply() -> void:
	var good: PackedByteArray = LanBeacon.pack_reply(_offer())
	check(LanBeacon.unpack_reply(good) != null, "the one to spoil")
	var bad: Array[PackedByteArray] = [[], good.slice(0, -1), good + PackedByteArray([0]), LanBeacon.pack_query()]
	for spoil: Array in [[0, 88], [3, 50], [9, 0], [8, 17], [10, 3], [11, 200], [11, 0], [good.size() - 1, 32], [12, 0xff], [12, 0]]:
		var copy: PackedByteArray = good.duplicate()
		copy[spoil[0]] = spoil[1]
		bad.append(copy)
	var no_port: PackedByteArray = good.duplicate()
	no_port.encode_u16(6, 0)
	bad.append(no_port)
	var huge: PackedByteArray = good.duplicate()
	huge.resize(2000)
	bad.append(huge)
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 60
	for i: int in 300:
		var noise: PackedByteArray = good.slice(0, 4) if i % 2 == 0 else PackedByteArray()
		for k: int in random.randi_range(0, 150):
			noise.append(random.randi_range(0, 255))
		bad.append(noise)
	for i: int in bad.size():
		check(LanBeacon.unpack_reply(bad[i]) == null, "packet %d is ignored" % i)
	check(not LanBeacon.is_query(good) and not LanBeacon.is_query(LanBeacon.pack_query().slice(0, 4)), "nor is that a question")


func test_discovery_cleans_names() -> void:
	var name: String = "  A\tn\nn" + String.chr(0x1b) + String.chr(0x202e) + String.chr(0x85) + "  "
	check(LanBeacon.unpack_reply(LanBeacon.pack_reply(_offer({"name": name}))).name == "Ann", "no control characters")
	for ip: String in ["127.0.0.1", "192.168.1.20", "10.1.2.3", "172.31.0.1", "100.64.0.1"]:
		check(LanBeacon.is_local_network(ip), ip)
	for ip: String in ["8.8.8.8", "172.32.0.1", "192.169.0.1", "fe80::1", ""]:
		check(not LanBeacon.is_local_network(ip), "not " + ip)


func test_discovery_list() -> void:
	var list: LanBeacon = LanBeacon.new()
	add_child(list)
	var ann: PackedByteArray = LanBeacon.pack_reply(_offer())
	list.take(ann, "192.168.1.20", 10.0)
	list.take(ann, "8.8.8.8", 10.0)
	list.take(LanBeacon.pack_reply(_offer({"protocol": NetCodec.PROTOCOL + 1, "name": "Old"})), "192.168.1.21", 11.0)
	check(list.entries.size() == 2, "two hosts, none from outside")
	var first: LanBeacon.Entry = list.entries.values()[0]
	check(first.get_problem().is_empty() and first.get_address() == "192.168.1.20" and first.get_address(true) == "192.168.1.20:24680", "joinable")
	check(list.entries.values()[1].get_problem().contains("different version"), "another build is marked")
	list.take(LanBeacon.pack_reply(_offer({"humans": 16})), "192.168.1.20", 12.0)
	check(list.entries.size() == 2 and list.entries.values()[0].get_problem() == "full", "updated in place")
	list.expire(11.0 + LanBeacon.EXPIRE_SEC + 0.1)
	check(list.entries.size() == 1 and list.entries.values()[0].name == "Ann", "who is silent is gone")
	list.expire(30.0)
	check(list.entries.is_empty(), "all of them")
	for i: int in 40:
		list.take(ann, "10.0.0.%d" % i, 30.0)
	check(list.entries.size() == LanBeacon.MAX_ENTRIES, "no endless list")
	list.free()


func test_a_reply_says_nothing_personal() -> void:
	CmdArgs.extra.erase("no-announce")
	CmdArgs.extra["discovery-port"] = str(find_free_port())
	var app: App = await _make_app()
	await _host(app)
	var entry: LanBeacon.Entry = Net.beacon._describe() if Net.beacon != null else null
	check(entry != null and entry.name == "Player 1" and entry.humans == 1 and entry.seats == 16 and entry.port == Net.port
			and entry.phase == LanBeacon.Phase.PLAYING and MapList.SCENES.has(entry.map), "what the host says")
	var text: String = LanBeacon.pack_reply(entry).get_string_from_ascii().to_lower() if entry != null else ""
	var host_name: Array = []
	OS.execute("hostname", [], host_name)
	var personal: Array = [OS.get_environment("USER"), OS.get_environment("USERNAME"), OS.get_environment("HOME"),
			OS.get_environment("HOSTNAME"), OS.get_environment("COMPUTERNAME"), OS.get_user_data_dir()]
	personal.append_array(host_name)
	for secret: String in personal:
		if secret.strip_edges().length() > 2:
			check(not text.contains(secret.strip_edges().to_lower()), "the reply holds nothing of this computer")
	await _close(app)
	check(Net.beacon == null, "silent once the match is over")
	CmdArgs.extra["no-announce"] = ""
	CmdArgs.extra.erase("discovery-port")


func test_join_menu_lists_matches() -> void:
	CmdArgs.extra["discovery-port"] = str(find_free_port()) # Where nobody is.
	var remembered: String = UserSettings.join_address
	UserSettings.join_address = ""
	var app: App = await _make_app()
	app.do_action(&"join")
	var menu: JoinMenu = app._menu as JoinMenu
	await get_tree().process_frame
	check(menu.found.is_empty() and menu._empty.visible, "says that there is nothing yet")
	var now: float = Time.get_ticks_usec() / 1000000.0
	menu.finder.take(LanBeacon.pack_reply(_offer({"protocol": NetCodec.PROTOCOL + 1})), "192.168.1.21", now)
	menu.finder.take(LanBeacon.pack_reply(_offer({"port": 1234})), "192.168.1.20", now)
	check(menu.found.size() == 2 and not menu._empty.visible, "listed")
	var old: Button = menu.found["192.168.1.21:24680"]
	var ann: Button = menu.found["192.168.1.20:1234"]
	check(old.disabled and old.text.contains("different version"), "another build cannot be joined")
	check(not ann.disabled and ann.text.contains("Ann") and ann.text.contains("ARENA") and ann.text.contains("2/16"), ann.text)
	check(ann.has_focus(), "the first match has the focus")
	menu.finder.take(LanBeacon.pack_reply(_offer({"name": "Cid"})), "192.168.1.22", now)
	check(ann.has_focus(), "and keeps it when another one shows up")
	check((menu.body.get_combined_minimum_size().y) <= 700.0, "fits 720 rows: %.0f" % menu.body.get_combined_minimum_size().y)
	ann.pressed.emit()
	check(app.screen == &"character" and UserSettings.join_address == "192.168.1.20:1234", "picked: on to the character")
	UserSettings.join_address = remembered
	CmdArgs.extra.erase("discovery-port")
	await _close(app)
