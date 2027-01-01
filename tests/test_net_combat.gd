extends NetTestBase
## Shooting, death, respawn and score in a net match, one machine at a time: a real host session with a made-up client, and a real client session
## that is fed what a host would send (in some tests what the host session of the same test has just sent). Two real machines fight each other in
## tools/net_test.py.

## Kills that happened while a client was loading the map are on its scoreboard too.
func test_numbers_of_the_others_on_joining() -> void:
	await _start_client()
	Net.roster[2] = PlayerInfo.new(2, "Dee")
	var now: PlayerInfo = PlayerInfo.new(2, "Dee")
	now.kills = 5
	now.deaths = 3
	now.headshots = 2
	Net._on_player(NetCodec.unpack_player(NetCodec.pack_player(now)))
	_tell(_death(2, 9, NetMessages.NOBODY, [0, 0], &"sea"))
	_show(_state(2, 1, 9, Vector3(9, 30, 0)))
	var row: Dictionary = _session.get_rows(0)[0]
	check(row.name == "Dee" and row.kills == 5 and row.deaths == 4 and row.headshots == 2, "all there, and the death before it was seen: %s" % row)
	await _stop()


# --- Messages -----------------------------------------------------------------------------------

func test_action_round_trip() -> void:
	for what: int in Act.size():
		var a: NetMessages.Action = _action(9, what as NetMessages.Action.What, 4000000001, &"volt_rifle")
		a.reloading = what % 2 == 0
		a.slot = 4
		a.end = Vector3(-51.5, 12.25, 47.0)
		a.normal = Vector3(1, 2, -2).normalized()
		a.victim = 15
		a.headshot = true
		a.hit_world = what == Act.LANDED
		var bytes: PackedByteArray = a.pack()
		var got: NetMessages.Action = NetMessages.Action.unpack(bytes)
		check(NetCodec.get_kind(bytes) == NetCodec.Kind.ACTION and got.what == what and got.seat == 9 and got.stamp == 4000000001
				and got.weapon == &"volt_rifle" and got.magazine == 7 and got.reloading == a.reloading and got.slot == 4, "action %d" % what)
		if what == Act.FIRED:
			check(got.pellets.is_empty(), "no pellets of a weapon that has none")
		if a.has_shot():
			check(got.end == a.end and got.normal.distance_to(a.normal) < 0.02 and got.victim == 15 and got.headshot
					and got.hit_world == a.hit_world, "its shot")
		_check_cut(bytes, bytes.size(), NetMessages.Action.unpack)


## A shot with pellets, as a weapon that has them tells of it.
func _pellet_action(seat: int, stamp: int, count: int = 8) -> NetMessages.Action:
	var a: NetMessages.Action = _action(seat, Act.FIRED, stamp, &"shotgun")
	a.end = Vector3(3, 31, -40)
	for i: int in count:
		var pellet: NetMessages.Pellet = NetMessages.Pellet.new()
		pellet.end = a.end + Vector3(i * 0.3, -i * 0.21, i * 2.5)
		pellet.victim = 4 if i % 2 == 0 else NetMessages.NOBODY
		pellet.headshot = i == 2
		pellet.hit_world = i % 2 == 1
		a.pellets.append(pellet)
	return a


func test_pellets_round_trip() -> void:
	var a: NetMessages.Action = _pellet_action(9, 77)
	var bytes: PackedByteArray = a.pack()
	var got: NetMessages.Action = NetMessages.Action.unpack(bytes)
	check(got.pellets.size() == 8 and got.weapon == &"shotgun", "all eight")
	for i: int in 8:
		var pellet: NetMessages.Pellet = got.pellets[i]
		check(pellet.end.distance_to(a.pellets[i].end) < 0.02 and pellet.victim == a.pellets[i].victim and pellet.headshot == (i == 2)
				and pellet.hit_world == (i % 2 == 1), "pellet %d" % i)
	check(bytes.size() < 110, "%d bytes" % bytes.size())
	_check_cut(bytes, bytes.size(), NetMessages.Action.unpack)
	check(NetMessages.Action.unpack(_pellet_action(9, 77, NetMessages.MOST_PELLETS + 1).pack()) == null, "too many are refused")
	var c: NetMessages.Claim = NetMessages.Claim.new()
	c.pellets = 7
	c.heads = 3
	c.weapon = &"shotgun"
	var claim: NetMessages.Claim = NetMessages.Claim.unpack(c.pack())
	check(claim.pellets == 7 and claim.heads == 3 and claim.weapon == &"shotgun", "a claim says how many")


func test_other_messages_round_trip() -> void:
	var c: NetMessages.Claim = NetMessages.Claim.new()
	c.victim = 3
	c.life = 255
	c.amount = 25.625
	c.weapon = &"katana"
	c.headshot = true
	c.at = Vector3(1, 2, 3)
	var claim: NetMessages.Claim = NetMessages.Claim.unpack(c.pack())
	check(claim.victim == 3 and claim.life == 255 and claim.amount == 25.625 and claim.weapon == &"katana" and claim.headshot
			and claim.at == c.at, "claim")
	_check_cut(c.pack(), c.pack().size(), NetMessages.Claim.unpack)

	var w: NetMessages.WorldDeath = NetMessages.WorldDeath.new()
	w.life = 7
	w.cause = &"sea"
	var world: NetMessages.WorldDeath = NetMessages.WorldDeath.unpack(w.pack())
	check(world.life == 7 and world.cause == &"sea", "death by the world")

	var damage: NetMessages.Damage = NetMessages.Damage.unpack(_damage(4, 9, NetMessages.NOBODY, 33.5, 0.25))
	check(damage.victim == 4 and damage.life == 9 and damage.attacker == NetMessages.NOBODY and damage.amount == 33.5
			and damage.health_left == 0.25 and not damage.headshot, "damage")
	_check_cut(_damage(4, 9, 2, 33.5, 0.25), 13, NetMessages.Damage.unpack)

	var death: NetMessages.Death = NetMessages.Death.unpack(_death(2, 5, 11, [49, 300], &"heavy_pistol"))
	check(death.victim == 2 and death.life == 5 and death.killer == 11 and death.scores == [49, 300] and death.cause == &"heavy_pistol", "death")

	var respawn: NetMessages.Respawn = NetMessages.Respawn.unpack(_respawn(6, 200, Vector3(-4, 0.5, 60)))
	check(respawn.seat == 6 and respawn.life == 200 and respawn.position == Vector3(-4, 0.5, 60) and respawn.yaw == 1.25, "respawn")
	_check_cut(_respawn(6, 200, Vector3.ONE), 23, NetMessages.Respawn.unpack)

	var m: NetMessages.MatchNews = NetMessages.MatchNews.new()
	m.phase = Game.MatchState.ENDED
	m.time_left = 1.5
	m.time_elapsed = 598.5
	m.scores = [12, 50]
	var news: NetMessages.MatchNews = NetMessages.MatchNews.unpack(m.pack())
	check(news.phase == Game.MatchState.ENDED and news.time_left == 1.5 and news.time_elapsed == 598.5 and news.scores == [12, 50], "match")
	_check_cut(m.pack(), m.pack().size(), NetMessages.MatchNews.unpack)


func test_batch_round_trip() -> void:
	var one: Array[PackedByteArray] = [NetCodec.pack_left(3)]
	check(NetCodec.pack_batch(one) == one[0], "a single message goes as it is")
	var three: Array[PackedByteArray] = [NetCodec.pack_left(3), _damage(1, 1, 2, 5.0, 95.0), NetCodec.pack_loaded()]
	var bytes: PackedByteArray = NetCodec.pack_batch(three)
	check(NetCodec.get_kind(bytes) == NetCodec.Kind.BATCH and NetCodec.unpack_batch(bytes) == three, "three come out as they went in")
	check(NetCodec.unpack_batch(bytes.slice(0, -1)).size() == 2, "a broken end does not take the rest along")


func test_lives_go_round() -> void:
	check(NetState.is_newer_life(1, 0) and NetState.is_newer_life(0, 255) and NetState.is_newer_life(3, 250), "newer")
	check(not NetState.is_newer_life(5, 5) and not NetState.is_newer_life(255, 0) and not NetState.is_newer_life(4, 5), "not newer")


# --- Host ---------------------------------------------------------------------------------------

func test_joining_player_gets_a_place_and_the_score() -> void:
	await _start_host()
	Game.scores = [3, 4]
	var ann: Character = _join_host("Ann", 1)
	var sent: Array[PackedByteArray] = _take_outbox(ann.seat)
	var respawns: Array[PackedByteArray] = _of_kind(sent, NetCodec.Kind.RESPAWN)
	check(respawns.size() == 1 and ann.life == 1 and ann.team == 1, "a life of its own")
	var r: NetMessages.Respawn = NetMessages.Respawn.unpack(respawns[0])
	check(r.seat == ann.seat and r.position.distance_to(ann.global_position) < 0.01 and r.protection_sec == 1.0, "where the host has put it")
	var news: Array[PackedByteArray] = _of_kind(sent, NetCodec.Kind.MATCH)
	check(news.size() == 1 and NetMessages.MatchNews.unpack(news[0]).scores == [3, 4], "how the match stands")
	await _stop()


func test_claim_lowers_health_and_everybody_hears() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	var ben: Character = _join_host("Ben", 0)
	ben.end_spawn_protection()
	_session.player.end_spawn_protection()
	_take_outbox(ann.seat)
	_take_outbox(ben.seat)
	_tell(_claim(ben, 24.0, -1, &"pistol", true), ann.seat)
	check(ben.health == 76.0, "a client hit a client: %.0f" % ben.health)
	for seat: int in [ann.seat, ben.seat]:
		var told: Array[PackedByteArray] = _of_kind(_take_outbox(seat), NetCodec.Kind.DAMAGE)
		check(told.size() == 1, "seat %d is told once" % seat)
		var d: NetMessages.Damage = NetMessages.Damage.unpack(told[0])
		check(d.victim == ben.seat and d.attacker == ann.seat and d.amount == 24.0 and d.health_left == 76.0 and d.headshot, "who, whom, how much")
	_tell(_claim(_session.player, 12.0), ann.seat)
	check(_session.player.health == 88.0, "and the host")
	ann.end_spawn_protection()
	check(ann.take_damage(12.0, _session.player, &"smg") == 12.0 and ann.health == 88.0, "the host's own shots need no claim")
	_take_outbox(ann.seat)
	_tell(_claim(_session.player, 100.0, -1, &"hammer"), ann.seat)
	check(not _session.player.alive, "a lethal blow kills whatever health there is")
	await _stop()


func test_claims_that_do_not_count() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	var ben: Character = _join_host("Ben", 0)
	_tell(_claim(ben, 24.0), ann.seat)
	check(ben.health == 100.0, "protected after the spawn")
	step([ben], seconds(1.1))
	_tell(_claim(ben, 24.0), ann.seat)
	check(ben.health == 76.0, "for a second")
	ann.end_spawn_protection()
	_tell(_claim(ben, 24.0), _session.player.seat)
	_tell(_claim(_session.player, 24.0), ben.seat)
	check(ben.health == 76.0 and _session.player.health == 100.0, "not among team-mates")
	_tell(_claim(ben, 24.0, ben.life - 1), ann.seat)
	check(ben.health == 76.0, "not from an earlier life")
	_take_outbox(ann.seat)
	_tell(_claim(ben, 200.0), ann.seat)
	_tell(_claim(ben, 200.0), ann.seat)
	check(not ben.alive and ben.deaths == 1 and ann.kills == 1 and Game.scores == [0, 1], "the dead die once")
	check(_of_kind(_take_outbox(ann.seat), NetCodec.Kind.DEATH).size() == 1, "and that is told once")
	_tell(NetMessages.Claim.new().pack().slice(0, 5), ann.seat)
	_tell(_claim(ann, 5.0), 14)
	check(ann.health == 100.0, "nor broken ones, nor from nobody")
	await _stop()


func test_shooting_ends_the_protection() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	var ben: Character = _join_host("Ben", 0)
	_take_outbox(ann.seat)
	_take_outbox(ben.seat)
	_tell(_action(3, Act.RELOAD_STARTED, 5).pack(), ann.seat)
	check(ann.is_spawn_protected(), "a reload does not")
	_tell(_action(3, Act.FIRED, 6).pack(), ann.seat)
	check(not ann.is_spawn_protected(), "a shot does")
	var passed_on: Array[PackedByteArray] = _of_kind(_take_outbox(ben.seat), NetCodec.Kind.ACTION)
	check(passed_on.size() == 2 and NetMessages.Action.unpack(passed_on[0]).seat == ann.seat, "the others get it, under the seat it came from")
	check(_take_outbox(ann.seat).is_empty(), "not the one who did it")
	await _stop()


## The dead come back where and when the host says, and what is still on its way from the old life changes nothing.
func test_respawn_and_late_states() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	ann.end_spawn_protection()
	Net.own_state_received.emit(ann.seat, _state(ann.seat, 10, 1, Vector3(5, 30, 5)))
	step([ann], 4)
	check(ann.global_position == Vector3(5, 30, 5), "follows its owner")
	_take_outbox(ann.seat)
	Net._clients[Net.seats.get_peer(ann.seat)].playing = false # Nothing really goes out.
	ann.take_damage(500.0, _session.player, &"smg")
	var ticks: int = 0
	while not ann.alive and ticks < 1000:
		ticks += 1
		_session._physics_process(DT)
	check_near(ticks * DT, Game.config.respawn_delay_sec, 0.05, "after the usual time")
	check(ann.life == 2 and ann.health == 100.0 and ann.is_spawn_protected(), "a new life")
	var spawn_at: Vector3 = ann.global_position
	check(spawn_at.distance_to(Vector3(5, 30, 5)) > 1.0, "elsewhere")
	for stamp: int in range(400, 440):
		Net.own_state_received.emit(ann.seat, _state(ann.seat, stamp, 1, Vector3(5, 30, 5)))
		step([ann], 1)
	check(ann.alive and ann.global_position == spawn_at and not _session._latest.has(ann.seat), "states of the old life do not drag it back")
	for stamp: int in range(440, 460):
		Net.own_state_received.emit(ann.seat, _state(ann.seat, stamp, 2, spawn_at + Vector3(1, 0, 0)))
		step([ann], 1)
	check(ann.global_position.is_equal_approx(spawn_at + Vector3(1, 0, 0)), "those of the new one move it")
	await _stop()


func test_one_fall_is_one_death_on_the_host() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	_take_outbox(ann.seat)
	var fall: NetMessages.WorldDeath = NetMessages.WorldDeath.new()
	fall.life = 1
	fall.cause = &"sea"
	_tell(fall.pack(), ann.seat)
	_tell(fall.pack(), ann.seat)
	check(not ann.alive and ann.deaths == 1 and Game.scores == [0, 0], "one death, nobody's kill")
	_session._respawn(ann, _session._spawn_transform(ann), 0.0)
	_tell(fall.pack(), ann.seat)
	check(ann.alive and ann.deaths == 1, "nor again after the respawn")
	var deaths: Array[PackedByteArray] = _of_kind(_take_outbox(ann.seat), NetCodec.Kind.DEATH)
	check(deaths.size() == 1, "told once")
	var d: NetMessages.Death = NetMessages.Death.unpack(deaths[0])
	check(d.killer == NetMessages.NOBODY and d.cause == &"sea", "with the cause")
	await _stop()


func test_player_who_leaves_in_a_fight() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	_session.player.end_spawn_protection()
	_tell(_action(0, Act.FIRED, 2).pack(), ann.seat)
	_tell(_claim(_session.player, 12.0), ann.seat)
	ann.end_spawn_protection()
	ann.take_damage(500.0, _session.player, &"smg")
	var info: PlayerInfo = Net.roster[ann.seat]
	Net.roster.erase(info.seat)
	Net.seats.release(_next_peer)
	Net._clients.erase(_next_peer)
	Net.player_left.emit(info)
	for i: int in 3:
		_session._physics_process(DT)
		await get_tree().physics_frame
	check(_session.by_seat.size() == 1 and _session._respawns.is_empty() and Game.characters.size() == 1, "nothing of it is left")
	check(Game.scores == [1, 0], "but the kill")
	var next: Character = _join_host("Cid", 1)
	check(next.seat == info.seat and next.alive and next.kills == 0, "the seat is free for the next one")
	await _stop()


# --- Both, one after the other ------------------------------------------------------------------

func _get_table() -> Array:
	var table: Array = [Game.scores.duplicate()]
	for team: int in 2:
		for row: Dictionary in _session.get_rows(team):
			table.append([row.name, row.kills, row.deaths, row.headshots])
	return table


func _get_feed() -> Array:
	return _session.controller.hud.kill_feed._rows.map(func(r: Dictionary) -> Array: return [r.killer, r.victim, r.headshot, r.sea, r.def])


## The same fight on the host and, from what it has sent, on Ann's machine: same scoreboard, same feed, same end.
func test_kills_count_the_same_everywhere_up_to_the_limit() -> void:
	await _start_host(2)
	var ended: Array[int] = []
	var note: Callable = func(winner: int) -> void: ended.append(winner)
	Game.match_ended.connect(note)
	var ben: Character = _join_host("Ben", 0)
	var ann: Character = _join_host("Ann", 1)
	for c: Character in [ann, ben, _session.player]:
		c.end_spawn_protection()
	_tell(_claim(ben, 48.0, -1, &"pistol", true), ann.seat)
	_tell(_claim(ben, 60.0, -1, &"pistol", true), ann.seat)
	var fall: NetMessages.WorldDeath = NetMessages.WorldDeath.new()
	fall.life = 1
	fall.cause = &"sea"
	_tell(fall.pack(), ann.seat)
	check(Game.state == Game.MatchState.PLAYING, "goes on")
	_tell(_claim(_session.player, 100.0), ann.seat) # Fired before she fell.
	check(Game.state == Game.MatchState.ENDED and ended == [1], "over at the limit: %s" % [ended])
	_tell(_claim(_session.player, 100.0), ann.seat)
	var table: Array = _get_table()
	var feed: Array = _get_feed()
	check(table == [[0, 2], ["Ben", 0, 1, 0], ["Hal", 0, 1, 0], ["Ann", 2, 1, 1]], "the host's table: %s" % [table])
	check(feed.size() == 3, "three in the feed")
	var sent: Array[PackedByteArray] = _take_outbox(ann.seat)
	await _stop()

	ended.clear()
	await _start_client()
	Game.config.kill_limit = 2
	check(not Game.authority, "a client decides nothing")
	for bytes: PackedByteArray in sent:
		if NetCodec.get_kind(bytes) not in [NetCodec.Kind.ITEM, NetCodec.Kind.HEALTH_DROP]: # What the last one leaves behind comes after the end.
			check(Game.state == Game.MatchState.PLAYING, "not over before the host says so")
		_tell(bytes)
	check(ended == [1] and Game.state == Game.MatchState.ENDED and _session.is_over(), "over here too, same winner")
	check(_get_table() == table, "same table: %s" % [_get_table()])
	check(_get_feed() == feed, "same feed: %s" % [_get_feed()])
	Game.match_ended.disconnect(note)
	await _stop()


func test_only_the_host_ends_the_match_by_the_clock() -> void:
	await _start_client()
	Game.time_left = 0.05
	for i: int in 10:
		await get_tree().physics_frame
	check(Game.state == Game.MatchState.PLAYING, "a client's clock ends nothing")
	Game.report_kill(_session.player, _session.by_seat[0], &"smg", false)
	check(Game.scores == [0, 0], "nor does it score")
	await _stop()
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	_take_outbox(ann.seat)
	Game.time_left = 0.05
	for i: int in 10:
		await get_tree().physics_frame
	check(Game.state == Game.MatchState.ENDED, "the host's does")
	var news: Array[PackedByteArray] = _of_kind(_take_outbox(ann.seat), NetCodec.Kind.MATCH)
	check(news.size() == 1 and NetMessages.MatchNews.unpack(news[0]).phase == Game.MatchState.ENDED, "and tells")
	await _stop()


# --- Client -------------------------------------------------------------------------------------

## One claim for all the pellets that hit somebody, and only what they can do from there.
func test_claims_of_a_shotgun() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	var ben: Character = _join_host("Ben", 0)
	ben.end_spawn_protection()
	ann.end_spawn_protection()
	# metres between them, pellets, heads, damage, whether it counts
	for row: Array in [[5.0, 8, 0, 128.0, true], [5.0, 8, 8, 160.0, true], [5.0, 3, 1, 52.0, true], [19.0, 8, 0, 128.0, true], [40.0, 2, 0, 19.2, true],
			[5.0, 9, 0, 128.0, false], [5.0, 255, 0, 16.0, false], [5.0, 0, 0, 16.0, false], [5.0, 2, 3, 40.0, false], [5.0, 3, 0, 60.0, false],
			[5.0, 8, 0, 160.0, false], [5.0, 8, 8, 1e30, false], [45.0, 8, 0, 128.0, false], [5.0, 8, 0, -5.0, false]]:
		if not ben.alive:
			ben.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 30, 0)))
			ben.end_spawn_protection()
		ben.health = 100.0
		ben.global_position = Vector3(0, 30, 0)
		ann.global_position = Vector3(row[0], 30, 0)
		var c: NetMessages.Claim = NetMessages.Claim.new()
		c.victim = ben.seat
		c.life = ben.life
		c.weapon = &"shotgun"
		c.pellets = row[1]
		c.heads = row[2]
		c.amount = row[3]
		_take_outbox(ann.seat)
		_tell(c.pack(), ann.seat)
		check((ben.health < 100.0) == row[4], "%s: health %.0f" % [row, ben.health])
		check(_of_kind(_take_outbox(ann.seat), NetCodec.Kind.DAMAGE).size() == int(row[4]), "%s: told once or not at all" % [row])
	await _stop()


func test_client_claims_a_shotgun_hit_once() -> void:
	await _start_client()
	var me: Character = _session.player
	var hal: Character = _session.by_seat[0]
	var shotgun: WeaponDef = WeaponDef.find(&"shotgun")
	step([hal], 2)
	me.weapons.take(shotgun, 6, 12)
	step([me], seconds(shotgun.draw_time) + 2)
	me.global_position = hal.global_position + Vector3(0, 0, 4)
	me.velocity = Vector3.ZERO
	await get_tree().physics_frame
	aim(me, hal.get_aim_point())
	Net._outbox.clear()
	me.intent.fire_pressed = true
	step([me], 1)
	var claims: Array[NetMessages.Claim] = []
	var shots: Array[NetMessages.Action] = []
	for bytes: PackedByteArray in Net._outbox:
		if NetCodec.get_kind(bytes) == NetCodec.Kind.CLAIM:
			claims.append(NetMessages.Claim.unpack(bytes))
		elif NetMessages.Action.unpack(bytes).what == Act.FIRED:
			shots.append(NetMessages.Action.unpack(bytes))
	check(claims.size() == 1 and shots.size() == 1 and shots[0].pellets.size() == 8, "one shot of eight, one claim")
	if claims.size() == 1:
		check(claims[0].pellets == 8 and claims[0].heads == 0 and claims[0].amount == 128.0 and claims[0].weapon == &"shotgun", "for all of them: %d, %.0f" % [claims[0].pellets, claims[0].amount])
	await _stop()


func test_client_claims_what_it_hits() -> void:
	await _start_client()
	var me: Character = _session.player
	var hal: Character = _session.by_seat[0]
	step([hal], 2)
	step([me], seconds(me.weapons.current.def.draw_time) + 1)
	make_precise(me)
	me.global_position = Vector3(0, 30, 8)
	me.velocity = Vector3.ZERO
	await get_tree().physics_frame
	aim(me, hal.get_aim_point())
	Net._outbox.clear()
	me.intent.fire = true
	step([me], 1)
	var kinds: Array = Net._outbox.map(func(b: PackedByteArray) -> int: return NetCodec.get_kind(b))
	check(kinds == [NetCodec.Kind.ACTION, NetCodec.Kind.CLAIM], "on the tick of the shot: what others see, and the claim: %s" % [kinds])
	var claim: NetMessages.Claim = NetMessages.Claim.unpack(Net._outbox[1])
	var shot: NetMessages.Action = NetMessages.Action.unpack(Net._outbox[0])
	check(claim.victim == 0 and claim.life == 1 and claim.weapon == &"smg" and claim.amount == 12.0 and claim.at == shot.end, "whom, how much, where")
	check(shot.what == Act.FIRED and shot.victim == 0 and shot.seat == ANN and shot.magazine == me.weapons.current.magazine, "the shot")
	check(hal.health == 100.0, "nothing happens to him here")
	var marks: Array[bool] = []
	me.hit_landed.connect(func(_v: Character, _a: float, _h: bool, killed: bool) -> void: marks.append(killed))
	_tell(_damage(0, 1, ANN, 12.0, 88.0))
	check(marks == [false] and hal.health == 88.0, "the host's word makes the hit marker")
	_tell(_damage(0, 1, BEN, 12.0, 76.0))
	check(marks.size() == 1, "not for what others hit")
	await _stop()


func test_client_lunges_and_claims_the_blow() -> void:
	var hammer: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
	await _start_client()
	var me: Character = _session.player
	var hal: Character = _session.by_seat[0]
	step([hal], 2)
	me.weapons.take(hammer, 5, 0)
	equip(me, &"hammer")
	me.end_spawn_protection()
	me.global_position = Vector3(0, 30, 3.7)
	me.velocity = Vector3.ZERO
	await get_tree().physics_frame
	aim(me, hal.get_aim_point())
	Net._outbox.clear()
	var lunges: Array[Character] = []
	me.lunged.connect(func(target: Character, _distance: float) -> void: lunges.append(target))
	me.intent.fire_pressed = true
	step([me], ceili(hammer.melee_hit_delay / DT) + 1)
	check(lunges == [hal] and me.global_position.z < 1.5, "at somebody whom another machine moves: %s" % me.global_position)
	var actions: Array = []
	var claims: Array[NetMessages.Claim] = []
	for bytes: PackedByteArray in Net._outbox:
		if NetCodec.get_kind(bytes) == NetCodec.Kind.ACTION:
			actions.append(NetMessages.Action.unpack(bytes).what)
		elif NetCodec.get_kind(bytes) == NetCodec.Kind.CLAIM:
			claims.append(NetMessages.Claim.unpack(bytes))
	claims = claims.filter(func(claim: NetMessages.Claim) -> bool: return claim.victim == 0) # The wave reaches Ben too.
	check(actions == [Act.SWUNG, Act.LANDED, Act.SHOCKWAVE], "a swing, a blow and a wave, as ever: %s" % [actions])
	check(claims.size() == 1 and claims[0].weapon == &"hammer" and claims[0].amount == 100.0, "and the claim")
	await _stop()


## The shooter's machine works the falloff out, the host takes its word for it.
func test_claim_carries_the_falloff_and_the_host_agrees() -> void:
	var claims: Array[NetMessages.Claim] = []
	await _start_client()
	var me: Character = _session.player
	var hal: Character = _session.by_seat[0]
	step([hal], 2)
	step([me], seconds(me.weapons.current.def.draw_time) + 1)
	make_precise(me)
	var def: WeaponDef = me.weapons.current.def
	for metres: float in [10.0, 25.0, 45.0]:
		me.global_position = Vector3(0, 30, metres)
		me.velocity = Vector3.ZERO
		await get_tree().physics_frame
		aim(me, hal.get_aim_point())
		Net._outbox.clear()
		me.intent.fire = true
		step([me], 1)
		me.intent.fire = false
		var sent: Array[PackedByteArray] = _of_kind(Net._outbox, NetCodec.Kind.CLAIM)
		check(sent.size() == 1, "%.0f m: a hit" % metres)
		if sent.size() == 1:
			claims.append(NetMessages.Claim.unpack(sent[0]))
			check_near(claims[-1].amount, def.get_damage_at(me.get_eye_position().distance_to(claims[-1].at)), 0.001, "%.0f m: claimed" % metres)
		step([me], seconds(def.fire_interval) + 1)
	await _stop()
	check(claims.size() == 3 and claims[0].amount == 12.0 and claims[1].amount < 9.5 and is_equal_approx(claims[2].amount, 4.8), "less with the distance")
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	_session.player.end_spawn_protection()
	for claim: NetMessages.Claim in claims:
		var before: float = _session.player.health
		_tell(_claim(_session.player, claim.amount), ann.seat)
		check_near(before - _session.player.health, claim.amount, 0.001, "the host takes off what was claimed")
	await _stop()


## A client with its pause menu open, in the real App: hurt, killed, respawned, and the menu stays.
func test_paused_client_is_killed() -> void:
	var app: App = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(app)
	await get_tree().process_frame
	Net.join("127.0.0.1", 1)
	_seat_client()
	app.net_role = &"join"
	app._welcome = NetCodec.Welcome.new()
	app.start_match()
	_session = app.session as NetSession
	_show(_state(0, 1, 1, Vector3(0, 30, 0)))
	_tell(_respawn(ANN, 1, _session.player.global_position))
	await _check_hurt_in_menu(app, func() -> void:
		_tell(_damage(ANN, 1, 0, 30.0, 70.0)))
	_tell(_damage(ANN, 1, 0, 70.0, 0.0))
	_tell(_death(ANN, 1, 0, [1, 0]))
	_check_dead_in_menu(app)
	_tell(_respawn(ANN, 2, Vector3(0, 30, 8)))
	check(_session.player.alive and _session.player.health == 100.0 and app.screen == &"pause", "back in the match, the menu still there")
	app.do_action(&"resume")
	check(_session.controller.input_enabled, "and then plays on")
	_session = null
	app.free()
	await _stop()


## The same for the host, hit by a claim.
func test_paused_host_is_killed() -> void:
	var app: App = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(app)
	await get_tree().process_frame
	app.net_role = &"host"
	app.set_option(&"team", 0)
	CmdArgs.extra["port"] = str(find_free_port())
	app.options[&"bots"] = false
	app.start_match()
	CmdArgs.extra.erase("port")
	_session = app.session as NetSession
	_session.set_physics_process(false)
	var ann: Character = _join_host("Ann", 1)
	_session.player.end_spawn_protection()
	await _check_hurt_in_menu(app, func() -> void: _tell(_claim(_session.player, 30.0), ann.seat))
	_tell(_claim(_session.player, 70.0), ann.seat)
	check(Game.scores == [0, 1], "it counts")
	_check_dead_in_menu(app, "Ann")
	_session = null
	app.free()
	await _stop()


func _check_hurt_in_menu(app: App, hurt: Callable) -> void:
	app.do_action(&"back")
	check(app.screen == &"pause" and not _session.controller.input_enabled and not get_tree().paused, "the menu is open")
	var hits: Array[float] = []
	_session.player.damaged.connect(func(amount: float, _by: Character, _from: Vector3, _h: bool) -> void: hits.append(amount))
	hurt.call()
	check(_session.player.health == 70.0 and hits == [30.0], "hit: %.0f" % _session.player.health)
	await get_tree().physics_frame


func _check_dead_in_menu(app: App, killer: String = "Hal") -> void:
	check(not _session.player.alive and _session.player.deaths == 1, "killed")
	var hud: MatchHud = null
	for child: Node in _session.get_children():
		hud = child as MatchHud if child is MatchHud else hud
	check(hud.death_overlay.message == "Eliminated by %s" % killer, "by whom: %s" % hud.death_overlay.message)
	check(_session.get_respawn_left(_session.player) > 4.0, "the countdown runs")
	check(app.screen == &"pause", "the menu stays")


func test_client_respawns_only_on_order() -> void:
	await _start_client()
	var me: Character = _session.player
	var count: Array[int] = [0]
	me.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: count[0] += 1)
	_tell(_death(ANN, 1, BEN, [1, 0]))
	check(not me.alive and count[0] == 1 and _session.by_seat[BEN].kills == 1, "dead")
	for i: int in seconds(6.0):
		_session._physics_process(DT)
	check(not me.alive and me.life == 1, "waits for the host, however long")
	_tell(_respawn(ANN, 1, Vector3(9, 30, 9)))
	check(not me.alive, "an order for the old life is none")
	_tell(_respawn(ANN, 2, Vector3(9, 30, 9)))
	check(me.alive and me.life == 2 and me.global_position == Vector3(9, 30, 9) and is_equal_approx(me.yaw, 1.25), "there, looking that way")
	_tell(_damage(ANN, 1, 0, 30.0, 0.0))
	_tell(_death(ANN, 1, 0, [2, 0]))
	check(me.alive and me.health == 100.0 and count[0] == 1, "what was said about the old life does not hurt the new one")
	await _stop()


## Somebody else's death and return: at once when the host says so, or by a state that was faster. One entry in the feed either way.
func test_client_sees_others_die_once() -> void:
	await _start_client()
	for early: bool in [false, true]:
		var ben: Character = _session.by_seat[BEN]
		var life: int = ben.life
		var deaths: int = ben.deaths
		var base: int = 100 if early else 2
		var dead: NetState = _state(BEN, base, life, Vector3(3, 30, 0))
		dead.flags = 0
		if early:
			for i: int in 60: # It waits a moment for the word of the host.
				dead.stamp = base + i
				_show(dead)
				step([ben], 1)
			check(not ben.alive and ben.deaths == deaths, "lies there, but nothing is counted yet")
		_tell(_death(BEN, life, ANN, [0, deaths + 1]))
		check(not ben.alive and ben.deaths == deaths + 1 and _get_feed().size() == deaths + 1, "dead, and counted once")
		_tell(_respawn(BEN, life + 1, Vector3(-6, 30, 0)))
		check(ben.alive and ben.global_position == Vector3(-6, 30, 0), "back at the place of the host")
		for i: int in 20:
			_show(_state(BEN, base + 30 + i, life, Vector3(3, 30, 0)))
			step([ben], 1)
		check(ben.alive and ben.global_position == Vector3(-6, 30, 0), "late states of the old life do nothing")
	check(_session.player.kills == 2 and Game.scores == [0, 2], "two kills")
	await _stop()


## In real physics, with the sea of the map: the fall is reported once, the death shown once, and the respawn is not another one.
func test_one_fall_is_one_death_on_the_client() -> void:
	await _start_client()
	var me: Character = _session.player
	var falls: Array[StringName] = []
	var deaths: Array[StringName] = []
	var note: Callable = func(who: Character, cause: StringName) -> void: falls.append(cause if who == me else &"other")
	Game.world_death_claimed.connect(note)
	me.died.connect(func(_k: Character, cause: StringName, _h: bool) -> void: deaths.append(cause))
	var home: Vector3 = SpawnSelector.pick(get_tree(), 1).origin
	me.set_physics_process(true)
	me.respawn(Transform3D(Basis.IDENTITY, Vector3(300, KillZone.sea_level + 6.0, 0)))
	for i: int in 200:
		await get_tree().physics_frame
		if not falls.is_empty():
			break
	check(falls == [&"sea"] and me.alive, "reported, and still alive until the host has spoken")
	for i: int in 5:
		await get_tree().physics_frame
	_tell(_death(ANN, 1, NetMessages.NOBODY, [0, 0], &"sea"))
	check(not me.alive and me.deaths == 1, "dead")
	for i: int in 30:
		await get_tree().physics_frame
	_tell(_respawn(ANN, 2, home))
	for i: int in 30:
		await get_tree().physics_frame
	check(falls.size() == 1 and deaths == [&"sea"] and me.alive and me.deaths == 1, "once: %s, %s" % [falls, deaths])
	Game.world_death_claimed.disconnect(note)
	await _stop()


# --- What others see and hear -------------------------------------------------------------------

## Runs Ben's clock from tick `from` to `to` with a state each tick, all with the same weapon.
func _run(ben: Character, from: int, to: int, weapon: StringName = &"smg") -> void:
	for stamp: int in range(from, to):
		_show(_state(BEN, stamp, ben.life, Vector3(3, 30, 0), weapon))
		step([ben], 1)


## The others see every pellet, and nothing of a made-up number of them.
func test_puppet_fires_pellets() -> void:
	await _start_client()
	var ben: Character = _session.by_seat[BEN]
	_run(ben, 2, 40, &"shotgun")
	var shots: Array[ShotResult] = []
	ben.fired.connect(func(_w: WeaponInstance, shot: ShotResult) -> void: shots.append(shot))
	var action: NetMessages.Action = _pellet_action(BEN, 40)
	action.pellets[0].victim = ANN
	var before: int = Fx._next_tracer
	_tell(action.pack())
	_tell(_pellet_action(BEN, 41, 3).pack())
	_run(ben, 40, 70, &"shotgun")
	check(shots.size() == 2 and shots[0].pellets.size() == 8 and shots[1].pellets.is_empty(), "eight, and none of a wrong number")
	check(shots[0].pellets[0].victim == _session.player and shots[0].pellets[7].end.distance_to(action.pellets[7].end) < 0.02, "where they went")
	check(posmod(Fx._next_tracer - before, Fx.TRACER_POOL) == 9, "with a tracer each")
	await _stop()


func test_puppet_shoots_when_it_is_there() -> void:
	await _start_client()
	var ben: Character = _session.by_seat[BEN]
	_run(ben, 2, 40)
	var shots: Array[ShotResult] = []
	ben.fired.connect(func(_w: WeaponInstance, shot: ShotResult) -> void: shots.append(shot))
	var action: NetMessages.Action = _action(BEN, Act.FIRED, 40)
	action.end = Vector3(3, 31, -40)
	action.victim = ANN
	var before: int = Fx._next_tracer
	_tell(action.pack())
	check(shots.is_empty(), "not on arrival")
	var ticks: int = 0
	while shots.is_empty() and ticks < 20:
		_run(ben, 40 + ticks, 41 + ticks)
		ticks += 1
	check(absi(ticks - roundi(NetSession.CLIENT_DELAY / DT)) <= 2, "with the picture of that moment, %d ticks later" % ticks)
	check(shots.size() == 1 and shots[0].end == action.end and shots[0].victim == _session.player and shots[0].from == ben.get_eye_position(), "the shot")
	var tracer: Fx.Tracer = Fx._tracers[before]
	check(Fx._next_tracer == (before + 1) % Fx.TRACER_POOL and tracer.from.distance_to(ben.visual.get_muzzle_position()) < 0.01,
			"a tracer from the muzzle that is drawn")
	check((tracer.from + tracer.direction * tracer.length).distance_to(action.end) < 0.01, "to where it hit")
	check(ben.weapons.current.magazine == 7, "one round less")
	await _stop()


func test_puppet_reloads_and_switches() -> void:
	await _start_client()
	var ben: Character = _session.by_seat[BEN]
	var heard: Array[String] = []
	ben.reload_started.connect(func(_w: WeaponInstance) -> void: heard.append("start"))
	ben.reload_finished.connect(func(_w: WeaponInstance) -> void: heard.append("end"))
	ben.weapon_changed.connect(func(w: WeaponInstance, _p: WeaponInstance) -> void: heard.append(String(w.def.id)))
	ben.melee_swung.connect(func(_w: WeaponInstance) -> void: heard.append("swing"))
	ben.round_loaded.connect(func(_w: WeaponInstance, slot: int) -> void: heard.append("cell %d" % slot))
	_run(ben, 2, 20)
	var start: NetMessages.Action = _action(BEN, Act.RELOAD_STARTED, 10)
	start.reloading = true
	_tell(start.pack())
	step([ben], 1)
	check(heard == ["start"] and ben.weapons.is_reloading() and ben.weapons.get_reload_progress() < 0.1, "a reload begins")
	var half: int = seconds(ben.weapons.current.def.reload_time * 0.5)
	_run(ben, 21, 21 + half)
	check_near(ben.weapons.get_reload_progress(), 0.5, 0.05, "and goes on")
	var end: NetMessages.Action = _action(BEN, Act.RELOAD_FINISHED, 20 + half)
	end.magazine = 40
	_tell(end.pack())
	_run(ben, 21 + half, 40 + half)
	check(heard == ["start", "end"] and not ben.weapons.is_reloading() and ben.weapons.current.magazine == 40, "until it is over")

	heard.clear()
	var at: int = 40 + half
	_run(ben, at, at + 20, &"katana")
	check(ben.weapons.current.def.id == &"katana", "another weapon")
	_tell(_action(BEN, Act.SWUNG, at + 15, &"katana").pack())
	_run(ben, at + 20, at + 40, &"katana")
	check(heard == ["katana", "swing"], "and a cut: %s" % [heard])

	heard.clear()
	at += 40
	var cell: NetMessages.Action = _action(BEN, Act.ROUND_LOADED, at, &"volt_rifle")
	cell.reloading = true
	cell.slot = 3
	_tell(cell.pack())
	_run(ben, at, at + 20, &"volt_rifle")
	check(heard == ["volt_rifle", "cell 3"] and ben.weapons.is_reloading(), "cell by cell, the next one is on its way: %s" % [heard])
	_tell(_action(BEN, Act.FIRED, at + 15, &"volt_rifle").pack())
	_run(ben, at + 20, at + 40, &"volt_rifle")
	check(not ben.weapons.is_reloading(), "a shot breaks it off")
	var aimed: NetState = _state(BEN, at + 40, 1, Vector3(3, 30, 0), &"volt_rifle")
	aimed.flags |= NetState.AIMING
	for i: int in 30:
		aimed.stamp += 1
		_show(aimed)
		step([ben], 1)
	check(ben.weapons.aim.active and ben.weapons.aim.progress == 1.0, "and the sights are up")
	await _stop()


## The shot that somebody fired right before their death is seen all the same.
func test_last_shot_of_the_dead() -> void:
	await _start_client()
	var ben: Character = _session.by_seat[BEN]
	_run(ben, 2, 20)
	var seen: Array[String] = []
	ben.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: seen.append("shot"))
	ben.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: seen.append("death"))
	_tell(_action(BEN, Act.FIRED, 20).pack())
	_tell(_death(BEN, 1, ANN, [0, 1]))
	_run(ben, 20, 40)
	check(seen == ["shot", "death"], "in this order: %s" % [seen])
	_tell(_action(BEN, Act.FIRED, 21).pack())
	_run(ben, 40, 60)
	check(seen.size() == 2, "the dead do not shoot")
	await _stop()
