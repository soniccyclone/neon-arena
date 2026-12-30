extends TestBase
## Bots in a net match: they hold every seat that no human has, run on the host only, and fight people from other machines like anybody. Host and
## client one at a time, as in test_net_combat.gd; tools/net_test.py has the real thing.

const SPEED: int = 8
const ANN: int = 9
const SILENT: int = 1 << 40

var _session: NetSession
var _next_peer: int = 100


func setup() -> void:
	await super()
	level.free()
	level = null


func _exit_tree() -> void:
	_set_speed(1)


func _set_speed(speed: int) -> void:
	Engine.physics_ticks_per_second = 64 * speed
	Engine.max_physics_steps_per_frame = maxi(8, speed * 4)
	Engine.time_scale = speed


func _run(duration: float, each_tick: Callable = Callable()) -> void:
	for i: int in seconds(duration):
		if each_tick.is_valid():
			each_tick.call()
		await get_tree().physics_frame


func _run_until(done: Callable, limit_sec: float, each_tick: Callable = Callable()) -> bool:
	for i: int in seconds(limit_sec):
		if done.call():
			return true
		await _run(DT, each_tick)
	return false


# --- The machines -------------------------------------------------------------------------------

## The host, cyan. `frozen`: nobody moves or thinks, and nothing is sent.
func _start_host(bots: int = 15, frozen: bool = true, map: StringName = &"arena") -> void:
	Game.config = MatchConfig.new()
	Game.config.kill_limit = 0
	Game.config.time_limit_sec = 0.0
	Game.config.bot_count = bots
	Game.config.map = map
	Net.me = NetCodec.Hello.new()
	Net.me.name = "Hal"
	Net.me.team = 0
	Net.host(find_free_port())
	_session = NetSession.new()
	add_child(_session)
	if frozen:
		_session.set_physics_process(false)
		for c: Character in Game.characters:
			_freeze(c)
	await get_tree().physics_frame


func _freeze(c: Character) -> void:
	c.set_physics_process(false)
	for child: Node in c.get_children():
		if child is BotBrain:
			child.set_physics_process(false)


func _stop() -> void:
	remove_child(_session)
	_session.free()
	_session = null
	Net.close()
	Game.reset_match()
	await get_tree().physics_frame


## Says HELLO, as a machine that then loads the map. Returns its peer id.
func _connect_as(player_name: String, team: int) -> int:
	_next_peer += 1
	var hello: NetCodec.Hello = NetCodec.Hello.new()
	hello.name = player_name
	hello.team = team
	Net._on_hello(_next_peer, hello)
	return _next_peer


func _join(player_name: String, team: int) -> Character:
	var peer: int = _connect_as(player_name, team)
	Net._on_loaded(peer)
	return _session.by_seat[Net.seats.find(peer)]


func _state(seat: int, stamp: int, life: int, at: Vector3) -> NetState:
	var s: NetState = NetState.new()
	s.seat = seat
	s.stamp = stamp
	s.life = life
	s.position = at
	s.flags = NetState.ALIVE | NetState.ON_GROUND
	s.health = 100.0
	s.weapon = &"smg"
	return s


func _claim(victim: Character, amount: float) -> PackedByteArray:
	var c: NetMessages.Claim = NetMessages.Claim.new()
	c.victim = victim.seat
	c.life = victim.life
	c.amount = amount
	c.weapon = &"smg"
	return c.pack()


func _take_outbox(peer: int, kind: NetCodec.Kind) -> Array[PackedByteArray]:
	var outbox: Array[PackedByteArray] = Net._clients[peer].outbox
	var taken: Array[PackedByteArray] = outbox.filter(func(m: PackedByteArray) -> bool: return NetCodec.get_kind(m) == kind)
	outbox.clear()
	return taken


func _brain(c: Character) -> BotBrain:
	for child: Node in c.get_children():
		if child is BotBrain and not child.is_queued_for_deletion():
			return child
	return null


## 16, 8 on each side, everybody in the roster and everywhere the same.
func _check_full(what: String) -> void:
	check(Game.characters.size() == 16 and Game.get_team(0).size() == 8 and Game.get_team(1).size() == 8, "%s: 8 against 8" % what)
	check(_session.by_seat.size() == 16 and Net.roster.size() == 16, "%s: every seat taken" % what)
	var names: Dictionary = {}
	for seat: int in _session.by_seat:
		var c: Character = _session.by_seat[seat]
		var info: PlayerInfo = Net.roster[seat]
		names[c.display_name] = true
		check(c.seat == seat and c.team == NetSeats.team_of(seat) and c.display_name == info.name and c.avatar_id == info.avatar, "%s: seat %d" % [what, seat])
		check((_brain(c) != null) == info.bot and (c.puppet != null) == (not info.bot and seat != Net.seat), "%s: seat %d is played by whom it says" % [what, seat])
	check(names.size() == 16, "%s: nobody has the name of another" % what)


# --- Seats --------------------------------------------------------------------------------------

func test_sixteen_through_join_leave_and_rejoin() -> void:
	await _start_host()
	_check_full("at the start")
	for seat: int in range(8, 16):
		_session.by_seat[seat].kills = 5
	var weakest: Character = _session.by_seat[12]
	weakest.kills = 1
	weakest.deaths = 2
	_session.by_seat[10].kills = 1
	Game.scores = [3, 36]
	weakest.life = 7
	var peer: int = _connect_as("Ann", 1)
	check(Net.seats.find(peer) == 12, "she gets the seat of the bot with the fewest kills and the most deaths")
	_check_full("while she loads")
	check(_session.by_seat[12] == weakest and Net.count_people() == 1, "the bot plays on meanwhile")
	Net._on_loaded(peer)
	var ann: Character = _session.by_seat[12]
	await get_tree().physics_frame
	_check_full("with Ann")
	check(ann.display_name == "Ann" and not is_instance_valid(weakest) and Net.count_people() == 2, "she is there, the bot is gone")
	check(ann.alive and ann.health == 100.0 and ann.kills == 0 and ann.deaths == 0 and Game.scores == [3, 36], "a fresh start for her, the score of the team stays")
	check(ann.life == 8 and _take_outbox(peer, NetCodec.Kind.RESPAWN).size() == 1, "her life counts on from that of the bot")
	Net._on_peer_disconnected(peer)
	await get_tree().physics_frame
	_check_full("without Ann")
	var bot: Character = _session.by_seat[12]
	check(bot.kills == 0 and bot.alive and bot.life == 9 and _brain(bot).process_mode == Node.PROCESS_MODE_INHERIT, "a new bot, ready to play")
	peer = _connect_as("Ann", 1)
	Net._on_peer_disconnected(peer)
	check(_session.by_seat[12] == bot, "whoever leaves before they are in changes nothing")
	check(_join("Ann", 1).display_name == "Ann" and _join("Ben", -1).team == 0, "back again; without a wish it is the team with fewer people")
	await get_tree().physics_frame
	_check_full("with two")
	await _stop()


func test_dead_bot_goes_first_and_the_full_match() -> void:
	await _start_host()
	_session.by_seat[14].kill()
	_session.by_seat[14].deaths = 0
	check(NetSeats.team_of(Net.seats.find(_connect_as("Ann", 1))) == 1 and Net.seats.get_peer(14) != 0, "of equals the one who is dead")
	check(_session._respawns.has(_session.by_seat[14]), "who would have come back")
	for i: int in 14:
		_join("P%d" % i, -1)
	await get_tree().physics_frame
	check(Net.count_people() == 15 and Game.characters.size() == 16, "15 people in, one loading")
	check(Net.seats.take(999) == NetSeats.NONE, "and no seat left")
	await _stop()


## What the JOIN list of somebody on the network shows: people, not bots. Otherwise every match would look full.
func test_the_list_counts_people_only() -> void:
	await _start_host()
	var beacon: LanBeacon = LanBeacon.new() # Without a socket.
	var entry: LanBeacon.Entry = LanBeacon.unpack_reply(LanBeacon.pack_reply(beacon._describe()))
	check(Game.characters.size() == 16 and entry.humans == 1 and entry.seats == 16, "a host with 15 bots: %d/%d" % [entry.humans, entry.seats])
	check(entry.get_problem().is_empty() and JoinMenu.get_line(entry).contains("1/16"), "can be joined: " + JoinMenu.get_line(entry))
	var peer: int = _connect_as("Ann", 1)
	Net._on_loaded(peer)
	check(beacon._describe().humans == 2, "with Ann")
	Net._on_peer_disconnected(peer)
	check(beacon._describe().humans == 1, "and without her")
	for i: int in 15:
		_join("P%d" % i, -1)
	check(beacon._describe().get_problem() == "full", "16 people are full")
	beacon.free()
	await _stop()


## The host starts another match: all start from nothing, and bots play for the people until they have loaded it.
func test_rematch() -> void:
	await _start_host()
	var peer: int = _connect_as("Ann", 1)
	Net._on_loaded(peer)
	var seat: int = Net.seats.find(peer)
	_session.by_seat[seat].kills = 4
	Net.shut_match()
	remove_child(_session)
	_session.free()
	check(Net.roster.keys() == [Net.seat], "between two matches only the host is in it")
	_session = NetSession.new()
	add_child(_session)
	_session.set_physics_process(false)
	_check_full("the next match")
	check(Net.roster[seat].bot and not Net._clients[peer].playing, "a bot in Ann's seat")
	Net._on_loaded(peer)
	await get_tree().physics_frame
	_check_full("with Ann")
	check(_session.by_seat[seat].display_name == "Ann" and _session.by_seat[seat].kills == 0, "in the same seat")
	Game.end_match()
	Net._on_peer_disconnected(peer)
	check(not _session.by_seat.has(seat) and not Net.roster.has(seat), "on the results nobody takes over")
	await _stop()


func test_match_without_bots() -> void:
	await _start_host(0)
	check(Game.characters.size() == 1 and Net.roster.size() == 1, "--no-bots: alone")
	var peer: int = _connect_as("Ann", 1)
	Net._on_loaded(peer)
	check(Game.characters.size() == 2, "two")
	Net._on_peer_disconnected(peer)
	check(_session.by_seat.size() == 1, "and alone again")
	await _stop()


# --- On the wire --------------------------------------------------------------------------------

## What the host sends makes the same 16 on a client, who thinks for none of them; then a human takes over a bot's seat, and leaves.
func test_client_shows_the_bots_of_the_host() -> void:
	await _start_host()
	for seat: int in _session.by_seat:
		_session.by_seat[seat].global_position = Vector3(seat * 3, 30, 0)
	_session.by_seat[3].health = 40.0
	_session.by_seat[4].kill()
	_session._own.capture(_session.player, 0, 5)
	_session._send_snapshot()
	var bytes: PackedByteArray = _session._snapshot.duplicate()
	check(bytes.size() == 590 and NetCodec.read_header(bytes, _session._header) and _session._header.count == 16, "all 16 in %d bytes" % bytes.size())
	var welcome: NetCodec.Welcome = NetCodec.Welcome.new()
	welcome.seat = ANN
	welcome.config = Game.config
	welcome.players.assign(Net.roster.values().filter(func(p: PlayerInfo) -> bool: return p.seat != ANN))
	welcome = NetCodec.unpack_welcome(NetCodec.pack_welcome(welcome))
	var in_seat: Dictionary[int, String] = {}
	for seat: int in Net.roster:
		in_seat[seat] = Net.roster[seat].name
	await _stop()

	Net.join("127.0.0.1", 1)
	Net._on_welcome(welcome)
	Game.config = welcome.config
	Game.config.player_team = 1
	_session = NetSession.new()
	add_child(_session)
	_session.set_physics_process(false)
	Net._on_player(PlayerInfo.new(ANN, "Ann"))
	Net.snapshot_received.emit(bytes)
	check(_session.by_seat.size() == 16 and Game.get_team(0).size() == 8 and Game.get_team(1).size() == 8, "16 here too, 8 on each side")
	for seat: int in _session.by_seat:
		var c: Character = _session.by_seat[seat]
		check(_brain(c) == null, "seat %d: no bot AI" % seat)
		if seat != ANN:
			check(c.puppet != null and c.display_name == in_seat[seat] and c.global_position == Vector3(seat * 3, 30, 0), "seat %d: who and where" % seat)
	check(_session._brains.is_empty(), "none at all")
	check(_session.by_seat[3].health == 40.0, "health")
	step([_session.by_seat[4]], 2)
	check(not _session.by_seat[4].alive, "the dead are dead")
	check(_session.get_rows(0).filter(func(r: Dictionary) -> bool: return r.bot).size() == 7 and _session.get_rows(1).size() == 8, "marked as bots, but for Hal")

	# Ben takes over seat 5.
	Net._on_player(PlayerInfo.new(5, "Ben"))
	check(not _session.by_seat.has(5) and Net.roster[5].name == "Ben", "the bot is gone")
	var order: NetMessages.Respawn = NetMessages.Respawn.new()
	order.seat = 5
	order.life = 1
	order.position = Vector3(50, 30, 0)
	Net.match_message_received.emit(NetSeats.NONE, order.pack())
	var ben: Character = _session.by_seat.get(5)
	check(ben != null and ben.display_name == "Ben" and ben.life == 1 and ben.alive and ben.global_position == Vector3(50, 30, 0), "Ben at once in its place")
	_session._show(_state(5, 999, 0, Vector3(15, 30, 0)))
	step([ben], 10)
	check(ben.global_position == Vector3(50, 30, 0), "what the bot last did does not move him")
	Net._forget(5) # LEFT.
	var back: PlayerInfo = PlayerInfo.new(5, "Vector")
	back.bot = true
	Net._on_player(back)
	order.life = 2
	Net.match_message_received.emit(NetSeats.NONE, order.pack())
	check(_session.by_seat[5].display_name == "Vector" and _session.get_rows(0).any(func(r: Dictionary) -> bool: return r.name == "Vector" and r.bot), "and a bot again")

	# Her own first life, in a seat whose bot had died very often.
	order.seat = ANN
	order.life = 200
	Net.match_message_received.emit(NetSeats.NONE, order.pack())
	check(_session.player.life == 200 and _session.player.global_position == order.position, "the first order always counts")
	order.life = 100
	Net.match_message_received.emit(NetSeats.NONE, order.pack())
	check(_session.player.life == 200, "an older one after it does not")
	await _stop()


func test_shots_of_bots_are_told() -> void:
	await _start_host()
	var peer: int = _connect_as("Ann", 1)
	Net._on_loaded(peer)
	Net._clients[peer].outbox.clear()
	var bot: Character = _session.by_seat[3]
	step([bot], seconds(1.0))
	bot.intent.fire = true
	step([bot], 1)
	bot.intent.fire = false
	bot.intent.reload = true
	step([bot], 1)
	bot.intent.reload = false
	equip(bot, &"katana")
	bot.intent.fire = true
	step([bot], 1)
	var told: Array = _take_outbox(peer, NetCodec.Kind.ACTION).map(func(m: PackedByteArray) -> Array:
		var a: NetMessages.Action = NetMessages.Action.unpack(m)
		return [a.seat, a.what])
	const Act = NetMessages.Action.What
	check(told == [[3, Act.FIRED], [3, Act.RELOAD_STARTED], [3, Act.SWUNG]], "shot, reload, swing: %s" % [told])
	await _stop()


# --- The fight ----------------------------------------------------------------------------------

func test_a_claim_hurts_and_kills_a_bot() -> void:
	await _start_host()
	var ann: Character = _join("Ann", 1)
	var peer: int = _next_peer
	var bot: Character = _session.by_seat[3]
	bot.end_spawn_protection()
	Net._clients[peer].outbox.clear()
	Net.match_message_received.emit(ann.seat, _claim(bot, 30.0))
	var told: Array[PackedByteArray] = _take_outbox(peer, NetCodec.Kind.DAMAGE)
	check(bot.health == 70.0 and told.size() == 1 and NetMessages.Damage.unpack(told[0]).victim == 3, "hurt, and told")
	Net.match_message_received.emit(ann.seat, _claim(bot, 90.0))
	check(not bot.alive and Game.scores == [0, 1] and ann.kills == 1 and Net.roster[ann.seat].kills == 1 and Net.roster[3].deaths == 1, "killed, and it counts")
	var death: NetMessages.Death = NetMessages.Death.unpack(_take_outbox(peer, NetCodec.Kind.DEATH)[0])
	check(death.victim == 3 and death.killer == ann.seat and death.scores == [0, 1], "the same is told to all")
	Net._clients[peer].playing = false # Nothing really goes out.
	for i: int in seconds(Game.config.respawn_delay_sec) + 2:
		_session._physics_process(DT)
	check(bot.alive and bot.life == 1, "it comes back")
	await _stop()


## One bot of `team` alone on the arena against a human of the other team, near `marker`. The host's own player is out of the way.
func _duel(marker: String) -> Array[Character]:
	await _start_host(0)
	_session.player.global_position = Vector3(0, 200, 0)
	await BotSim.wait_for_navigation(get_tree())
	var ann: Character = _join("Ann", 0)
	Game.config.bot_count = 1
	var bot: Character = _session._add_bot(8)
	var place: Node3D = null
	for node: Node in get_tree().get_nodes_in_group("spawn_team1"):
		place = node if node.name == marker else place
	# Turned to where there is room in front of it and behind.
	for turn: int in 16:
		bot.respawn(place.global_transform.rotated_local(Vector3.UP, turn * TAU / 16.0))
		await get_tree().physics_frame
		if [-9.0, 3.0].all(func(z: float) -> bool: return bot.has_line_of_sight(bot.global_position + bot.global_basis.z * z + Vector3.UP * 1.2)):
			break
	ann.end_spawn_protection()
	_set_speed(SPEED)
	return [ann, bot]


func test_bots_notice_and_fight_a_human_of_another_machine() -> void:
	var both: Array[Character] = await _duel("spawn_t1_03")
	var ann: Character = both[0]
	var bot: Character = both[1]
	var peer: int = _next_peer
	var behind: Vector3 = bot.global_position + bot.global_basis.z * 3.0
	check(bot.has_line_of_sight(behind + Vector3.UP * 1.2), "an open place")
	var tick: Array[int] = [0]
	var side: Vector3 = bot.global_basis.x
	var shot: NetMessages.Action = NetMessages.Action.new()
	shot.what = NetMessages.Action.What.FIRED
	shot.weapon = &"smg"
	shot.end = Vector3(0, 90, 0)
	var next_shot: Array[int] = [SILENT]
	# Ann's machine sends where she is: behind it, going from side to side. Once she shoots she goes on, twice a second, up into the air: a bot
	# goes where it thinks it heard one shot, may walk past her with its back to her, and then rightly forgets about it.
	var play: Callable = func() -> void:
		tick[0] += 1
		var s: NetState = _state(ann.seat, tick[0], ann.life, behind + side * sin(tick[0] * 0.04) * 1.0)
		s.velocity = side * cos(tick[0] * 0.04) * 0.04 * 64.0
		Net.own_state_received.emit(ann.seat, s)
		if tick[0] >= next_shot[0]:
			next_shot[0] = tick[0] + 32
			shot.stamp = tick[0]
			Net.match_message_received.emit(ann.seat, shot.pack())
	var brain: BotBrain = _brain(bot)
	await _run(0.6, play)
	check(ann.puppet != null and ann.global_position.distance_to(behind) < 1.5, "Ann is behind it, quietly")
	check(brain.target == null and brain.senses.contacts.is_empty(), "it does not know")
	next_shot[0] = tick[0]
	check(await _run_until(func() -> bool: return brain.senses.contacts.has(ann.get_instance_id()), 1.0, play), "it hears her shot")
	check(await _run_until(func() -> bool: return brain.target != null and brain.target.who == ann, 6.0, play), "it turns and notices her")
	check(await _run_until(func() -> bool: return ann.health < 100.0 or not ann.alive, 10.0, play), "and hits her")
	var told: Array[PackedByteArray] = _take_outbox(peer, NetCodec.Kind.DAMAGE)
	check(not told.is_empty() and NetMessages.Damage.unpack(told[0]).victim == ann.seat and NetMessages.Damage.unpack(told[0]).attacker == bot.seat, "which her machine is told")
	check(await _run_until(func() -> bool: return not ann.alive, 30.0, play), "until she is dead")
	check(Game.scores == [0, 1] and bot.kills == 1, "a kill for the bot")
	# She leaves while it still looks at her.
	var contact: BotContact = brain.senses._get_or_add(ann)
	brain.target = contact
	brain.aim.track(contact)
	brain.nav._ghost = ann
	brain.nav._next_ghost = INF
	Net._on_peer_disconnected(peer)
	check(brain.nav.keep_apart(Vector3.RIGHT) == Vector3.RIGHT and not ann.is_inside_tree(), "nor does it make room for her any more")
	check(brain.target == null and brain.senses.contacts.is_empty() and brain.aim._contact == null, "it lets go of somebody who leaves")
	await _run(0.5)
	await _stop()


func test_being_hit_from_far_wakes_a_bot() -> void:
	var both: Array[Character] = await _duel("spawn_t1_03")
	var bot: Character = both[1]
	var brain: BotBrain = _brain(bot)
	await _run(0.6)
	check(brain.senses.contacts.is_empty(), "nothing known")
	Net.match_message_received.emit(both[0].seat, _claim(bot, 20.0))
	var contact: BotContact = brain.senses.contacts.get(both[0].get_instance_id())
	check(bot.health == 80.0 and contact != null and brain.was_hurt_recently(1.0), "the claim tells it by whom")
	await _stop()


## People from other machines are not solid. A bot with the blade reaches one all the same, never stands in one, and steps out of one who runs into it.
func test_katana_against_somebody_who_is_not_solid() -> void:
	var both: Array[Character] = await _duel("spawn_t1_03")
	var ann: Character = both[0]
	var bot: Character = both[1]
	var brain: BotBrain = _brain(bot)
	for w: WeaponInstance in bot.weapons.weapons:
		if w.def.slot != WeaponDef.Slot.MELEE:
			w.magazine = 0
			w.reserve = 0
			w.def = w.def.duplicate()
			w.def.infinite_reserve = false
	var spot: Array[Vector3] = [bot.global_position - bot.global_basis.z * 4.0]
	var tick: Array[int] = [0]
	var cuts: Array[int] = [0]
	ann.damaged.connect(func(_a: float, by: Character, _f: Vector3, _h: bool) -> void: cuts[0] += int(by == bot and bot.weapons.current.def.id == &"katana"))
	var nearest: Array[float] = [INF]
	var play: Callable = func() -> void:
		tick[0] += 1
		ann.health = 100.0
		if bot.alive and bot.weapons.current.def.id != &"katana":
			bot.weapons.equip(&"katana") # By itself it may first back off, out of reach, with an empty gun.
		if not bot.is_queued_for_deletion() and bot.alive:
			nearest[0] = minf(nearest[0], Vector2(ann.global_position.x - bot.global_position.x, ann.global_position.z - bot.global_position.z).length())
		Net.own_state_received.emit(ann.seat, _state(ann.seat, tick[0], ann.life, spot[0]))
	check(await _run_until(func() -> bool: return cuts[0] > 0 or not ann.alive, 12.0, play), "it cuts her: %d cuts in %d ticks, nearest %.2f m, now %.2f m, bot at %s from %s, holds %s, sees her %s" % [cuts[0], tick[0], nearest[0],
			bot.global_position.distance_to(ann.global_position), bot.global_position, spot[0], bot.weapons.current.def.id, bot.has_line_of_sight(ann.get_aim_point())])
	check(nearest[0] > 0.55, "without running into her: %.2f m" % nearest[0])
	# She jumps right into it.
	if ann.alive:
		spot[0] = bot.global_position
		await _run(0.2, play)
		var apart: Callable = func() -> bool: return bot.global_position.distance_to(ann.global_position) > 0.7
		check(await _run_until(apart, 1.5, play), "it steps out of her: %.2f m" % bot.global_position.distance_to(ann.global_position))
	check(brain.nav != null, "still thinking")
	await _stop()


# --- Tactics ------------------------------------------------------------------------------------

func test_people_count_in_the_balance_of_a_team() -> void:
	await _start_host(15, false)
	await _run(0.1)
	var ann: Character = _join("Ann", 0)
	var ben: Character = _join("Ben", 0)
	for peer: int in Net._clients:
		Net._clients[peer].playing = false # Nothing really goes out.
	await _run(0.5)
	for squad: BotSquad in (_brain(_session.by_seat[15]) as BotBrain).world.squads:
		squad._next_review = 0.0 # Not only in some seconds.
	await _run(0.5)
	var brains: Array = Game.get_team(0).map(_brain).filter(func(b: BotBrain) -> bool: return b != null)
	var squad: BotSquad = brains[0].world.squads[0]
	check(brains.size() == 5 and squad.members.size() == 5 and squad._people.size() == 3, "5 bots, 3 people: %d, %d, %d" % [brains.size(), squad.members.size(), squad._people.size()])
	check(squad.get_share(BotRole.Kind.CLOSE, BotBrain.TUNING) == 2, "as many flankers as in any team of 8")
	check(squad.count(BotRole.Kind.CLOSE) <= 2 and squad.count(BotRole.Kind.LONG) <= squad.get_share(BotRole.Kind.LONG, BotBrain.TUNING), "and no more for the rifles")
	# All three people in one lane: the bots take the others.
	var world: BotWorld = brains[0].world
	var lane: int = world.get_lane_at(ann.global_position)
	for c: Character in [ann, ben, _session.player]:
		c.set_physics_process(false)
		c.global_position = ann.global_position
	squad._find_people()
	world._sightings = [[], []]
	var member: BotSquad.Member = BotSquad.Member.new()
	member.brain = brains[0]
	check(squad._find_lane(member) != lane, "nobody joins three people in their lane")
	await _stop()
	squad._find_people()
	check(squad._people.is_empty(), "alone nobody is counted")


## The host's bots fetch what lies on the map and use it, the roles follow from that: on both maps, without an error.
func test_bots_use_the_weapons_on_the_map() -> void:
	for map: StringName in [&"arena", &"rooftops"]:
		await _start_host(15, false, map)
		_set_speed(SPEED)
		_session.player.add_child(BotBrain.new())
		var taken: Dictionary = {}
		var used: Dictionary = {}
		var roles: Dictionary = {}
		for c: Character in Game.characters:
			c.weapon_picked_up.connect(func(w: WeaponInstance) -> void: taken[w.def.id] = taken.get(w.def.id, 0) + 1)
			c.fired.connect(func(w: WeaponInstance, _s: ShotResult) -> void: used[w.def.id] = used.get(w.def.id, 0) + 1)
		await _run(40.0, func() -> void:
			for c: Character in Game.characters:
				var brain: BotBrain = _brain(c)
				if brain != null:
					roles[brain.role] = true)
		print("      %s: %d kills in 40 s, taken %s" % [map, Game.scores[0] + Game.scores[1], taken])
		var special: Callable = func(from: Dictionary) -> bool: return [&"sniper", &"volt_rifle", &"heavy_pistol"].any(func(id: StringName) -> bool: return from.has(id))
		check(special.call(taken) and special.call(used), "%s: taken and used" % map)
		check(roles.has(BotRole.Kind.LONG), "%s: some look for the long view" % map)
		check(Game.scores[0] + Game.scores[1] > 0, "%s: and they fight" % map)
		check(Game.characters.all(func(c: Character) -> bool: return c.life < 40), "%s: lives count up one at a time" % map)
		_set_speed(1)
		await _stop()


# --- BOTS in HOST A MATCH -----------------------------------------------------------------------

func _make_app() -> App:
	var app: App = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(app)
	await get_tree().process_frame
	return app


func _close_app(app: App) -> void:
	_session = null
	app.show_main()
	app.free()
	CmdArgs.extra.erase("port")
	await get_tree().physics_frame
	check(not Net.is_active() and Game.characters.is_empty(), "nothing left")


func _host_from_menu(app: App) -> void:
	CmdArgs.extra["port"] = str(find_free_port())
	app.start_match()
	_session = app.session as NetSession
	_session.set_physics_process(false)
	await get_tree().physics_frame


func _skill_is_active(menu: SetupMenu, active: bool) -> bool:
	return menu.buttons[&"difficulty"].all(func(b: Button) -> bool:
		return b.disabled != active and b.focus_mode == (Control.FOCUS_ALL if active else Control.FOCUS_NONE))


## Leaves the choice as it was, on disk too.
func _restore_choice(remembered: bool) -> void:
	UserSettings.host_bots = remembered
	UserSettings.save_settings()


func test_the_bots_row_is_for_hosting() -> void:
	var remembered: bool = UserSettings.host_bots
	UserSettings.host_bots = true
	var app: App = await _make_app()
	app.do_action(&"host")
	var menu: SetupMenu = app._menu as SetupMenu
	check(menu.buttons.has(&"bots") and (menu.buttons[&"bots"][0] as Button).button_pressed and _skill_is_active(menu, true), "ON unless told otherwise")
	(menu.buttons[&"bots"][1] as Button).pressed.emit()
	check(app.options[&"bots"] == false and UserSettings.host_bots == false, "OFF is chosen and kept")
	check(_skill_is_active(menu, false), "their skill is greyed out and gets no focus")
	await get_tree().process_frame
	var bots_off: Button = menu.buttons[&"bots"][1]
	var team: Array = menu.buttons[&"team"]
	check(bots_off.find_valid_focus_neighbor(SIDE_BOTTOM) in team and team[2].find_valid_focus_neighbor(SIDE_TOP) in menu.buttons[&"bots"],
			"keys and pad go past the row, down and up")
	app.do_action(&"back")
	app.do_action(&"host")
	menu = app._menu as SetupMenu
	check((menu.buttons[&"bots"][1] as Button).button_pressed and _skill_is_active(menu, false), "the same when the screen comes back")
	(menu.buttons[&"bots"][0] as Button).pressed.emit()
	check(app.options[&"bots"] == true and _skill_is_active(menu, true), "and ON again")
	app.set_option(&"bots", false)
	app.do_action(&"back")
	app.do_action(&"play")
	menu = app._menu as SetupMenu
	check(not menu.buttons.has(&"bots") and _skill_is_active(menu, true), "a match alone has no such row")
	app.start_match()
	await get_tree().physics_frame
	check(Game.config.bot_count == 15 and Game.characters.size() == 16, "and has its bots")
	_restore_choice(remembered)
	await _close_app(app)


func test_the_bots_choice_is_remembered_and_the_arguments_win() -> void:
	var remembered: bool = UserSettings.host_bots
	var app: App = await _make_app()
	app.set_option(&"bots", false)
	app.free()
	UserSettings.host_bots = true
	UserSettings.load_settings()
	check(UserSettings.host_bots == false, "saved")
	app = await _make_app()
	check(app.options[&"bots"] == false, "and read at the next start")
	app.free()
	CmdArgs.extra["bots"] = ""
	app = await _make_app()
	check(app.options[&"bots"] == true and UserSettings.host_bots == false, "--bots for this run only")
	app.free()
	CmdArgs.extra.erase("bots")
	UserSettings.host_bots = true
	CmdArgs.extra["no-bots"] = ""
	app = await _make_app()
	check(app.options[&"bots"] == false and UserSettings.host_bots == true, "--no-bots wins over the saved choice")
	app.net_role = &"host"
	await _host_from_menu(app)
	check(Game.config.bot_count == 0 and Game.characters.size() == 1, "none in the match")
	CmdArgs.extra.erase("no-bots")
	_restore_choice(remembered)
	await _close_app(app)


func test_hosting_with_bots_off_through_join_leave_and_rematch() -> void:
	var remembered: bool = UserSettings.host_bots
	var app: App = await _make_app()
	app.do_action(&"host")
	app.set_option(&"bots", false)
	app.set_option(&"team", 0)
	app.do_action(&"to_character")
	await _host_from_menu(app)
	check(Game.characters.size() == 1 and Net.roster.size() == 1, "alone")
	var peer: int = _connect_as("Ann", 1)
	Net._on_loaded(peer)
	var seat: int = Net.seats.find(peer)
	check(seat == 8 and _session.by_seat[seat].team == 1 and Game.characters.size() == 2, "the first seat of the team she wished for")
	check(_session.get_rows(0).size() == 1 and _session.get_rows(1).size() == 1, "one a side on the scoreboard")
	Net._on_peer_disconnected(peer)
	await get_tree().physics_frame
	check(not _session.by_seat.has(seat) and not Net.roster.has(seat) and Game.characters.size() == 1, "her seat stays empty")
	peer = _connect_as("Ben", 0)
	Net._on_loaded(peer)
	Game.end_match()
	await get_tree().process_frame
	await get_tree().process_frame
	check(app.screen == &"results" and _session.get_rows(0).size() == 2 and _session.get_rows(1).is_empty(), "results with one team empty")
	app.do_action(&"rematch")
	for i: int in 10:
		await get_tree().process_frame
	_session = app.session as NetSession
	check(app.screen == &"match" and Game.config.bot_count == 0 and Game.characters.size() == 1, "the rematch has no bots either")
	Net._on_loaded(peer)
	check(Game.characters.size() == 2 and _session.by_seat[Net.seats.find(peer)].team == 0, "Ben is back on his team")
	_restore_choice(remembered)
	await _close_app(app)


## The team asked for is given while fewer than 8 people are on it, and otherwise the other one.
func test_the_team_wished_for() -> void:
	for bots: int in [15, 0]:
		await _start_host(bots)
		for i: int in 8:
			var c: Character = _join("P%d" % i, 1)
			check(c.team == 1 and c.puppet != null, "%d bots, wish %d for amber: there" % [bots, i + 1])
		check(_join("Full", 1).team == 0, "%d bots: amber is full of people, so cyan" % bots)
		check(_join("Cyan", 0).team == 0 and Net.seats.get_people(1) == 8, "%d bots: cyan has room" % bots)
		check(Game.characters.size() == (16 if bots > 0 else 11), "%d bots: in the seats of bots, or in empty ones" % bots)
		await _stop()


## The TEAM row of the JOIN screen is what the host hears.
func test_the_join_screen_sends_the_team() -> void:
	var app: App = await _make_app()
	app.do_action(&"join")
	var menu: JoinMenu = app._menu as JoinMenu
	check(not menu.buttons.has(&"bots"), "no BOTS row here")
	for i: int in 3:
		(menu.buttons[&"team"][i] as Button).pressed.emit()
		app._introduce_ourselves()
		check(Net.me.team == App.CHOICES[&"team"][i], "team wish %d" % Net.me.team)
	await _close_app(app)
