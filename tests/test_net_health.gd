extends NetTestBase
## Health that the dead leave in a net match: the host draws it and gives it away, a client shows it as taken at once and undoes it on a no.
## tools/net_test.py has two real machines reach for one.

const Tier = HealthDrop.Tier


func _exit_tree() -> void:
	HealthDrop.mode = HealthDrop.Mode.USUAL


func _drop(id: int, at: Vector3, tier: Tier = Tier.MEDIUM) -> PackedByteArray:
	var d: NetHealth.Drop = NetHealth.Drop.new()
	d.id = id
	d.tier = tier
	d.time_left = 12.5
	d.position = at
	return d.pack()


func _ask(id: int, life: int) -> PackedByteArray:
	var a: NetHealth.Ask = NetHealth.Ask.new()
	a.id = id
	a.life = life
	return a.pack()


func _heal(id: int, seat: int, life: int, amount: float, health_now: float) -> PackedByteArray:
	var h: NetHealth.Heal = NetHealth.Heal.new()
	h.id = id
	h.seat = seat
	h.life = life
	h.amount = amount
	h.health_now = health_now
	return h.pack()


func _gone(id: int) -> PackedByteArray:
	var g: NetHealth.Gone = NetHealth.Gone.new()
	g.id = id
	return g.pack()


func test_messages_round_trip() -> void:
	var drop: NetHealth.Drop = NetHealth.Drop.unpack(_drop(60000, Vector3(-3, 2.5, 9), Tier.LARGE))
	check(drop.id == 60000 and drop.tier == Tier.LARGE and drop.position == Vector3(-3, 2.5, 9), "what lies there")
	check_near(drop.time_left, 12.5, 0.011, "for how long")
	_check_cut(_drop(1, Vector3.ZERO), 18, NetHealth.Drop.unpack)
	var ask: NetHealth.Ask = NetHealth.Ask.unpack(_ask(300, 255))
	check(ask.id == 300 and ask.life == 255, "a question")
	_check_cut(_ask(300, 255), 4, NetHealth.Ask.unpack)
	var heal: NetHealth.Heal = NetHealth.Heal.unpack(_heal(7, 9, 4, 12.5, 77.25))
	check(heal.id == 7 and heal.seat == 9 and heal.life == 4 and heal.amount == 12.5 and heal.health_now == 77.25, "an answer")
	_check_cut(_heal(7, 9, 4, 12.5, 77.25), 13, NetHealth.Heal.unpack)
	check(NetHealth.Gone.unpack(_gone(513)).id == 513, "gone")
	_check_cut(_gone(513), 3, NetHealth.Gone.unpack)
	var odd: PackedByteArray = _drop(1, Vector3.ZERO)
	odd[3] = 9
	check(NetHealth.Drop.unpack(odd) == null, "a size that there is not")


func test_the_host_draws_and_gives() -> void:
	await _start_host()
	HealthDrop.mode = HealthDrop.Mode.MEDIUM
	var ann: Character = _join_host("Ann", 1)
	var ben: Character = _join_host("Ben", 0)
	ben.end_spawn_protection()
	ann.end_spawn_protection()
	ann.global_position = _session.player.global_position
	ben.global_position = ann.global_position
	_take_outbox(ann.seat)
	_take_outbox(ben.seat)
	_tell(_claim(ann, 500.0), ben.seat)
	check(not ann.alive and HealthDrop.all.size() == 1, "Ben's kill leaves health")
	var drop: HealthDrop = HealthDrop.all[0]
	drop.set_physics_process(false)
	var told: Array[PackedByteArray] = _of_kind(_take_outbox(ben.seat), NetCodec.Kind.HEALTH_DROP)
	check(told.size() == 1 and NetHealth.Drop.unpack(told[0]).id == drop.net_id, "and everybody hears of it")
	_take_outbox(ann.seat)

	_tell(_ask(drop.net_id, ben.life), ben.seat)
	var no: NetHealth.Heal = NetHealth.Heal.unpack(_of_kind(_take_outbox(ben.seat), NetCodec.Kind.HEAL)[0])
	check(no.amount == 0.0 and no.health_now == 100.0 and drop.available, "not for somebody who is well")
	check(_of_kind(_take_outbox(ann.seat), NetCodec.Kind.HEAL).is_empty(), "which nobody else needs to know")
	_tell(_ask(drop.net_id, ann.life), ann.seat)
	check(drop.available and NetHealth.Heal.unpack(_of_kind(_take_outbox(ann.seat), NetCodec.Kind.HEAL)[0]).amount == 0.0, "nor for the dead")
	_take_outbox(ben.seat)
	ben.health = 30.0
	_tell(_ask(drop.net_id, (ben.life + 1) & 0xff), ben.seat)
	check(drop.available and ben.health == 30.0, "nor for another life")
	_take_outbox(ben.seat)
	drop.tick(DT)
	check(drop.available, "the host does not take it for them")
	_tell(_ask(drop.net_id, ben.life), ben.seat)
	check(ben.health == 70.0 and HealthDrop.all.is_empty(), "but for whoever is hurt")
	for seat: int in [ann.seat, ben.seat]:
		var news: Array[PackedByteArray] = _take_outbox(seat)
		var yes: NetHealth.Heal = NetHealth.Heal.unpack(_of_kind(news, NetCodec.Kind.HEAL)[0])
		check(yes.seat == ben.seat and yes.amount == 40.0 and yes.health_now == 70.0, "seat %d hears who, and with how much health" % seat)
		check(_of_kind(news, NetCodec.Kind.HEALTH_GONE).size() == 1, "and that it is gone")
	_tell(_ask(drop.net_id, ben.life), ben.seat)
	check(ben.health == 70.0 and NetHealth.Heal.unpack(_of_kind(_take_outbox(ben.seat), NetCodec.Kind.HEAL)[0]).amount == 0.0, "only once")

	HealthDrop.lay(_session, Tier.LARGE, Vector3(1, 0, 1), 9.0).set_physics_process(false)
	var cid: Character = _join_host("Cid", 1)
	check(_of_kind(_take_outbox(cid.seat), NetCodec.Kind.HEALTH_DROP).size() == 1, "whoever comes late hears of what lies there")
	await _stop()
	check(HealthDrop.all.is_empty() and HealthDrop.net == null, "nothing left behind")


func test_a_client_shows_it_at_once() -> void:
	await _start_client()
	var me: Character = _session.player
	var here: Vector3 = me.global_position
	_tell(_drop(5, here))
	_tell(_drop(5, here))
	check(HealthDrop.all.size() == 1 and HealthDrop.all[0].tier == Tier.MEDIUM, "there, once")
	var drop: HealthDrop = HealthDrop.all[0]
	drop.set_physics_process(false)
	_tell(_damage(ANN, me.life, 0, 60.0, 40.0))
	Net._outbox.clear()
	drop.tick(DT)
	drop.tick(DT)
	check(not drop.available and not drop._look.visible and me.health == 80.0, "taken on the tick")
	check(_of_kind(Net._outbox, NetCodec.Kind.HEALTH_ASK).size() == 1, "and asked for once")
	_tell(_heal(5, ANN, me.life, 0.0, 40.0))
	check(drop.available and drop._look.visible and me.health == 40.0, "a no puts everything back")
	check(_session.controller.hud.pickup_notice._left <= 0.02, "the notice too")
	var heard: Array[float] = []
	me.healed.connect(func(amount: float) -> void: heard.append(amount))
	drop.tick(DT)
	_tell(_heal(5, ANN, me.life, 40.0, 75.0))
	_tell(_gone(5))
	check(HealthDrop.all.is_empty() and me.health == 75.0 and heard == [40.0], "a yes: the health the host says, without a second sound: %s" % [heard])

	# Somebody else gets one.
	var ben: Character = _session.by_seat[BEN]
	ben.health = 20.0
	_tell(_drop(6, here + Vector3(20, 0, 0), Tier.SMALL))
	_tell(_heal(6, BEN, ben.life, 20.0, 40.0))
	_tell(_gone(6))
	check(ben.health == 40.0 and HealthDrop.all.is_empty(), "his health, and it is gone")
	_tell(_heal(7, BEN, (ben.life + 1) & 0xff, 20.0, 99.0))
	check(ben.health == 40.0, "nothing from another life")

	# Somebody new, healed in the same moment as they appear: a slow machine gets both at once.
	const EVE: int = 9
	Net.roster[EVE] = PlayerInfo.new(EVE, "Eve")
	_tell(_respawn(EVE, 5, Vector3(9, 30, 9)))
	_tell(_heal(9, EVE, 5, 40.0, 76.0))
	check(_session.by_seat[EVE].alive and _session.by_seat[EVE].health == 76.0, "healed as soon as they are there")
	_freeze(_session.by_seat[EVE])

	# It never goes by its own clock, and a death here draws nothing.
	_tell(_drop(8, here + Vector3(20, 0, 0)))
	HealthDrop.all[0].set_physics_process(false)
	for i: int in seconds(14.0):
		HealthDrop.all[0].tick(DT)
	check(HealthDrop.all.size() == 1, "gone only when the host says so")
	HealthDrop.mode = HealthDrop.Mode.LARGE
	_tell(_death(BEN, ben.life, ANN, [0, 1]))
	check(not ben.alive and HealthDrop.all.size() == 1, "nor does it draw what falls")
	await _stop()
