extends NetTestBase
## Weapons on the map in a net match: pads, drops, who gets what, and the hammer across machines. One machine at a time, as in test_net_combat.gd; where two
## matter, what the one has sent is given to the other. tools/net_test.py has the real thing.

const SNIPER: WeaponDef = preload("res://game/weapons/defs/sniper.tres")
const HAMMER: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
const HEAVY_PISTOL: WeaponDef = preload("res://game/weapons/defs/heavy_pistol.tres")
const SMG: WeaponDef = preload("res://game/weapons/defs/smg.tres")
const KATANA: WeaponDef = preload("res://game/weapons/defs/katana.tres")


# --- Helpers ------------------------------------------------------------------------------------

func _pad(def: WeaponDef) -> WeaponPickup:
	for pickup: WeaponPickup in WeaponPickup.all:
		if pickup.def == def and not pickup.dropped:
			return pickup
	return null


func _drop_of(def: WeaponDef) -> WeaponPickup:
	for pickup: WeaponPickup in WeaponPickup.get_drops():
		if pickup.def == def:
			return pickup
	return null


## The own character of this machine right on a pickup, for a press of E.
func _press_use(at: WeaponPickup) -> void:
	var me: Character = _session.player
	me.global_position = at.global_position
	me.velocity = Vector3.ZERO
	await get_tree().physics_frame
	aim(me, at.get_centre())
	me.intent.use = true
	step([me], 1)


func _ask(c: Character, pickup: WeaponPickup, number: int = 1, rounds: int = 0, left: WeaponInstance = null) -> PackedByteArray:
	var a: NetItemMessages.Ask = NetItemMessages.Ask.new()
	a.number = number
	a.life = c.life
	a.item = pickup.net_id
	a.rounds = rounds
	if left != null:
		a.left = NetItemMessages.Dropped.of(left, pickup.global_position)
	return a.pack()


func _answer(number: int, granted: int, magazine: int = 0, reserve: int = 0) -> PackedByteArray:
	var a: NetItemMessages.Answer = NetItemMessages.Answer.new()
	a.number = number
	a.granted = granted
	a.magazine = magazine
	a.reserve = reserve
	return a.pack()


func _state_of(pickup: WeaponPickup, available: bool, time_left: float = 0.0) -> PackedByteArray:
	var i: NetItemMessages.Item = NetItemMessages.Item.new()
	i.id = pickup.net_id
	i.weapon = pickup.def.id
	i.available = available
	i.magazine = pickup.def.magazine_size
	i.reserve = pickup.def.reserve_ammo
	i.time_left = time_left
	return i.pack()


func _answers(seat: int) -> Array:
	return _of_kind(_take_outbox(seat), NetCodec.Kind.ANSWER).map(func(b: PackedByteArray) -> int: return NetItemMessages.Answer.unpack(b).granted)


func _posted(kind: NetCodec.Kind) -> Array[PackedByteArray]:
	return _of_kind(Net._outbox, kind)


# --- Messages -----------------------------------------------------------------------------------

func test_messages_round_trip() -> void:
	var i: NetItemMessages.Item = NetItemMessages.Item.new()
	i.id = 40000
	i.weapon = &"volt_rifle"
	i.available = false
	i.dropped = true
	i.magazine = 9
	i.reserve = 300
	i.time_left = 44.98
	i.left_by = 13
	i.retake_left = 0.75
	i.position = Vector3(-51.5, 12.25, 47.0)
	var item: NetItemMessages.Item = NetItemMessages.Item.unpack(i.pack())
	check(item.id == 40000 and item.weapon == &"volt_rifle" and not item.available and item.dropped and item.magazine == 9 and item.reserve == 300
			and item.left_by == 13 and item.position == i.position, "a weapon on the ground")
	check_near(item.time_left, 44.98, 0.011, "its clock")
	check_near(item.retake_left, 0.75, 0.011, "the wait")
	_check_cut(i.pack(), i.pack().size(), NetItemMessages.Item.unpack)
	i.dropped = false
	check(i.pack().size() == 13 and i.pack().size() + 12 == item.pack().size(), "a pad needs no place: %d bytes" % i.pack().size())
	_check_cut(i.pack(), i.pack().size(), NetItemMessages.Item.unpack)

	var a: NetItemMessages.Ask = NetItemMessages.Ask.new()
	a.number = 200
	a.life = 255
	a.item = 3
	a.left.weapon = &"smg"
	a.left.magazine = 11
	a.left.reserve = 120
	a.left.position = Vector3(1, 2, 3)
	var ask: NetItemMessages.Ask = NetItemMessages.Ask.unpack(a.pack())
	check(ask.number == 200 and ask.life == 255 and ask.item == 3 and ask.rounds == 0 and ask.left.weapon == &"smg" and ask.left.magazine == 11
			and ask.left.reserve == 120 and ask.left.position == a.left.position, "a question")
	_check_cut(a.pack(), a.pack().size(), NetItemMessages.Ask.unpack)
	a.rounds = 24
	check(NetItemMessages.Ask.unpack(a.pack()).rounds == 24 and a.pack().size() == 7, "for rounds")
	var answer: NetItemMessages.Answer = NetItemMessages.Answer.unpack(_answer(7, 1, 4, 8))
	check(answer.number == 7 and answer.granted == 1 and answer.magazine == 4 and answer.reserve == 8, "an answer")
	_check_cut(_answer(7, 1, 4, 8), 7, NetItemMessages.Answer.unpack)

	var d: NetItemMessages.Drops = NetItemMessages.Drops.new()
	d.life = 4
	d.weapons = [a.left, a.left]
	var drops: NetItemMessages.Drops = NetItemMessages.Drops.unpack(d.pack())
	check(drops.life == 4 and drops.weapons.size() == 2 and drops.weapons[1].magazine == 11, "what the dead leave")
	_check_cut(d.pack(), d.pack().size(), NetItemMessages.Drops.unpack)

	var k: NetMessages.Knock = NetMessages.Knock.new()
	k.victim = 8
	k.life = 3
	k.by = 1
	k.weapon = &"hammer"
	k.impulse = Vector3(11, 5.5, -2)
	var knock: NetMessages.Knock = NetMessages.Knock.unpack(k.pack())
	check(knock.victim == 8 and knock.life == 3 and knock.by == 1 and knock.weapon == &"hammer" and knock.impulse == k.impulse, "a throw")
	_check_cut(k.pack(), k.pack().size(), NetMessages.Knock.unpack)


# --- Host: who gets what ------------------------------------------------------------------------

func test_two_reach_for_one_weapon() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	var ben: Character = _join_host("Ben", 0)
	var pad: WeaponPickup = _pad(SNIPER)
	_take_outbox(ann.seat)
	_take_outbox(ben.seat)
	var mine: WeaponInstance = WeaponInstance.new(SMG)
	mine.magazine = 3
	_tell(_ask(ann, pad, 1, 0, mine), ann.seat)
	_tell(_ask(ben, pad, 9, 0, mine), ben.seat)
	var to_ann: Array[PackedByteArray] = _take_outbox(ann.seat)
	var to_ben: Array[PackedByteArray] = _take_outbox(ben.seat)
	var yes: NetItemMessages.Answer = NetItemMessages.Answer.unpack(_of_kind(to_ann, NetCodec.Kind.ANSWER)[0])
	var no: NetItemMessages.Answer = NetItemMessages.Answer.unpack(_of_kind(to_ben, NetCodec.Kind.ANSWER)[0])
	check(yes.number == 1 and yes.granted == 1 and yes.magazine == SNIPER.magazine_size and yes.reserve == SNIPER.reserve_ammo, "the first one has it")
	check(no.number == 9 and no.granted == 0, "the second one does not")
	check(not pad.available and WeaponPickup.get_drops().size() == 1 and WeaponPickup.get_drops()[0].magazine == 3, "one weapon is left in its place, not two")
	var last: NetItemMessages.Item = NetItemMessages.Item.unpack(_of_kind(to_ben, NetCodec.Kind.ITEM)[-1])
	check(last.id == pad.net_id and not last.available, "and Ben hears how it is with the pad")
	# The host's own player is one of those who reach for things.
	_session.player.global_position = pad.global_position
	check(not WeaponPickup.use(_session.player) or _session.player.weapons.get_weapon(&"sniper") == null, "nor does the host's player get it")
	await _stop()


## The same as seen by Ben: he has it on the tick of the press, and gives it back.
func test_a_press_acts_at_once_and_a_no_undoes_it() -> void:
	await _start_client()
	var me: Character = _session.player
	var pad: WeaponPickup = _pad(SNIPER)
	step([me], seconds(1.0))
	me.weapons.current.magazine = 17
	var smg: WeaponInstance = me.weapons.current
	Net._outbox.clear()
	await _press_use(pad)
	check(me.weapons.current.def == SNIPER and not pad.available, "in the hands on the tick of the press")
	var asked: Array[PackedByteArray] = _posted(NetCodec.Kind.ASK)
	check(asked.size() == 1, "and asked for once")
	var ask: NetItemMessages.Ask = NetItemMessages.Ask.unpack(asked[0])
	check(ask.item == pad.net_id and ask.left.weapon == &"smg" and ask.left.magazine == 17 and ask.left.position.distance_to(pad.global_position) < 0.6, "with what is left there")
	check(WeaponPickup.get_drops().is_empty(), "which the host is to lay down")
	step([me], 2)
	check(not me.weapons.is_ready_to_fire(), "not ready to fire yet when the answer comes")
	_tell(_state_of(pad, false, 20.0))
	_tell(_answer(ask.number, 0))
	_tell(_state_of(pad, false, 20.0))
	check(me.weapons.current == smg and smg.magazine == 17 and me.weapons.get_weapon(&"sniper") == null, "back to what it was")
	check(me.weapons.is_ready_to_fire(), "ready to fire, without drawing it again")
	check(not pad.available and not _session.controller.hud.pickup_notice._left > 0.02, "the pad is empty, and the notice is gone")

	# And with a yes.
	_tell(_state_of(pad, true))
	Net._outbox.clear()
	await _press_use(pad)
	ask = NetItemMessages.Ask.unpack(_posted(NetCodec.Kind.ASK)[0])
	_tell(_state_of(pad, false, 30.0))
	_tell(_answer(ask.number, 1, 2, 5))
	var got: WeaponInstance = me.weapons.current
	check(got.def == SNIPER and got.magazine == 2 and got.reserve == 5, "with the rounds that the host found in it")
	check(not pad.available and not _session.items.is_waiting(), "and the pad is empty")
	await _stop()


func test_an_undone_reload_goes_on() -> void:
	await _start_client()
	var me: Character = _session.player
	step([me], seconds(1.0))
	me.weapons.current.magazine = 5
	me.weapons.start_reload()
	await _press_use(_pad(SNIPER))
	check(not me.weapons.is_reloading(), "a swap ends it")
	_tell(_answer(NetItemMessages.Ask.unpack(_posted(NetCodec.Kind.ASK)[0]).number, 0))
	check(me.weapons.is_reloading(), "a swap that was none does not")
	step([me], seconds(SMG.reload_time) + 2)
	check(me.weapons.current.magazine == SMG.magazine_size, "and it is done in its time")
	await _stop()


func test_asks_that_do_not_count() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	var pad: WeaponPickup = _pad(SNIPER)
	_take_outbox(ann.seat)
	ann.life += 1
	var early: PackedByteArray = _ask(ann, pad)
	ann.life -= 1
	_tell(early, ann.seat)
	check(_answers(ann.seat) == [0] and pad.available, "of another life")
	ann.end_spawn_protection()
	ann.kill()
	_tell(_ask(ann, pad), ann.seat)
	check(_answers(ann.seat) == [0] and pad.available, "by the dead")
	_tell(_ask(ann, pad).slice(0, 4), ann.seat)
	_tell(_ask(ann, pad), 14)
	check(pad.available, "broken, or from nobody")
	await _stop()


## Rounds that somebody walks over come with the answer. What does not fit stays.
func test_rounds() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	var lying: WeaponPickup = WeaponPickup.lay(_session, HEAVY_PISTOL, 7, 21, Vector3(0, 30, 0))
	_take_outbox(ann.seat)
	_tell(_ask(ann, lying, 5, 10), ann.seat)
	check(_answers(ann.seat) == [10] and lying.get_rounds() == 18 and lying.available, "ten of them")
	_tell(_ask(ann, lying, 6, 100), ann.seat)
	check(_answers(ann.seat) == [18] and WeaponPickup.get_drops().is_empty(), "and the rest, not more")
	ann.global_position = _pad(SNIPER).global_position
	ann.weapons.carry(SNIPER, 0, 0)
	ann.weapons.weapons.append(WeaponInstance.new(SNIPER))
	ann.weapons.get_weapon(&"sniper").reserve = 0
	_pad(SNIPER).tick(DT)
	check(_pad(SNIPER).get_rounds() == 12, "the host gives nothing to somebody else's puppet unasked")
	await _stop()

	await _start_client()
	var me: Character = _session.player
	var pad: WeaponPickup = _pad(SNIPER)
	me.weapons.take(SNIPER, 4, 2)
	me.global_position = pad.global_position
	Net._outbox.clear()
	pad.tick(DT)
	pad.tick(DT)
	var asked: Array[PackedByteArray] = _posted(NetCodec.Kind.ASK)
	check(asked.size() == 1 and NetItemMessages.Ask.unpack(asked[0]).rounds == 6, "a client asks once, for what fits")
	check(me.weapons.get_weapon(&"sniper").reserve == 2, "and waits")
	_tell(_answer(NetItemMessages.Ask.unpack(asked[0]).number, 6))
	check(me.weapons.get_weapon(&"sniper").reserve == 8, "there they are")
	await _stop()


# --- Pads and drops on every machine ------------------------------------------------------------

func test_a_pads_timer_on_a_late_joiner() -> void:
	await _start_host()
	var pad: WeaponPickup = _pad(HAMMER)
	_session.player.global_position = pad.global_position
	pad.give(_session.player)
	WeaponPickup.lay(_session, SNIPER, 1, 3, Vector3(5, 30, 5))
	for i: int in seconds(10.0):
		pad.tick(DT)
	var left: float = pad.time_left
	var ann: Character = _join_host("Ann", 1)
	var sent: Array[PackedByteArray] = _of_kind(_take_outbox(ann.seat), NetCodec.Kind.ITEM)
	check(sent.size() == WeaponPickup.all.size(), "all of them are told: %d" % sent.size())
	while not pad.available:
		pad.tick(DT)
	var back: Array[PackedByteArray] = _of_kind(_take_outbox(ann.seat), NetCodec.Kind.ITEM)
	check(back.size() == 1, "and once when it is back")
	var ids: Dictionary = {}
	for pickup: WeaponPickup in WeaponPickup.all:
		ids[pickup.net_id] = [pickup.def.id, pickup.global_position]
	await _stop()

	await _start_client()
	pad = _pad(HAMMER)
	for bytes: PackedByteArray in sent:
		_tell(bytes)
	check(not pad.available and not pad._look.visible, "empty here too")
	check_near(pad.time_left, left, 0.02, "with the same time to go")
	check(WeaponPickup.all.size() == ids.size() and WeaponPickup.all.all(func(p: WeaponPickup) -> bool:
		return ids[p.net_id][0] == p.def.id and p.global_position.distance_to(ids[p.net_id][1]) < 0.01), "the same weapons in the same places")
	var lying: WeaponPickup = _drop_of(SNIPER)
	check(lying != null and lying.magazine == 1 and lying.reserve == 3, "with their rounds")
	for i: int in seconds(60.0):
		pad.tick(DT)
		lying.tick(DT)
	check(not pad.available and lying.available, "nothing comes or goes by the client's own clock")
	_tell(back[0])
	check(pad.available and pad._look.visible and pad.magazine == HAMMER.magazine_size, "it is back when the host says so")
	await _stop()


func test_drop_and_retake() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	var ben: Character = _join_host("Ben", 0)
	var smg: WeaponInstance = WeaponInstance.new(SMG)
	smg.magazine = 12
	_tell(_ask(ann, _pad(SNIPER), 1, 0, smg), ann.seat)
	var left: WeaponPickup = _drop_of(SMG)
	check(left != null and left.magazine == 12 and left.is_held_back(ann), "the old weapon lies there, with its rounds")
	var told: NetItemMessages.Item = NetItemMessages.Item.unpack(_of_kind(_take_outbox(ann.seat), NetCodec.Kind.ITEM)[-1])
	check(told.left_by == ann.seat and is_equal_approx(told.retake_left, 1.0), "and whose it was")
	_tell(_ask(ann, left, 2), ann.seat)
	check(_answers(ann.seat) == [0] and left.available, "she has to wait")
	for i: int in seconds(1.0) + 1:
		left.tick(DT)
	_tell(_ask(ann, left, 3), ann.seat)
	check(_answers(ann.seat) == [1] and not left.available, "for a second")
	_tell(_ask(ann, _pad(HEAVY_PISTOL), 4, 0, smg), ann.seat)
	_take_outbox(ben.seat)
	_tell(_ask(ben, _drop_of(SMG), 1), ben.seat)
	check(_answers(ben.seat) == [1], "anybody else can have it at once")
	await _stop()

	await _start_client()
	told.position = _session.player.global_position
	_tell(told.pack())
	var here: WeaponPickup = _drop_of(SMG)
	check(here.is_held_back(_session.player) and not here.is_held_back(_session.by_seat[BEN]), "her machine knows of the wait")
	for i: int in seconds(1.0) + 2:
		here.tick(DT)
	check(not here.is_held_back(_session.player), "and when it is over")
	var gone: NetItemMessages.ItemGone = NetItemMessages.ItemGone.new()
	gone.id = here.net_id
	_tell(gone.pack())
	check(WeaponPickup.get_drops().is_empty(), "gone for everybody")
	await _stop()


## The machine of the dead says what they leave, the host lays it down, once.
func test_what_the_dead_leave() -> void:
	await _start_client()
	var me: Character = _session.player
	me.weapons.take(SNIPER, 2, 1)
	me.global_position = _pad(SNIPER).global_position + Vector3.UP * 0.1
	Net._outbox.clear()
	_tell(_death(ANN, 1, BEN, [1, 0]))
	var said: Array[PackedByteArray] = _posted(NetCodec.Kind.DROPS)
	check(said.size() == 1 and WeaponPickup.get_drops().is_empty(), "told, not dropped")
	var drops: NetItemMessages.Drops = NetItemMessages.Drops.unpack(said[0])
	check(drops.life == 1 and drops.weapons.any(func(w: NetItemMessages.Dropped) -> bool: return w.weapon == &"sniper" and w.magazine == 2 and w.reserve == 1), "with its rounds")
	_tell(_death(BEN, 1, ANN, [1, 1]))
	check(_posted(NetCodec.Kind.DROPS).size() == 1, "of others it says nothing")
	await _stop()

	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	_tell(said[0], ann.seat)
	check(WeaponPickup.get_drops().is_empty(), "the living leave nothing")
	ann.kill()
	check(WeaponPickup.get_drops().is_empty(), "the host waits for the word of her machine")
	_tell(said[0], ann.seat)
	_tell(said[0], ann.seat)
	check(WeaponPickup.get_drops().size() == drops.weapons.size() and _drop_of(SNIPER).magazine == 2, "and lays it down once")
	_take_outbox(ann.seat)
	_session.player.kill()
	check(_of_kind(_take_outbox(ann.seat), NetCodec.Kind.ITEM).size() >= 2, "what the host's own people leave everybody is told")
	await _stop()


## Killed between the press and the answer: never two of the same weapon.
func test_dying_with_a_question_open() -> void:
	for granted: int in [0, 1]:
		await _start_client()
		await _press_use(_pad(SNIPER))
		var number: int = NetItemMessages.Ask.unpack(_posted(NetCodec.Kind.ASK)[0]).number
		_tell(_death(ANN, 1, BEN, [1, 0]))
		check(_posted(NetCodec.Kind.DROPS).is_empty(), "nothing is said before the answer")
		_tell(_answer(number, granted, 4, 8))
		var said: Array[PackedByteArray] = _posted(NetCodec.Kind.DROPS)
		check(said.size() == 1, "then it is")
		var ids: Array = NetItemMessages.Drops.unpack(said[0]).weapons.map(func(w: NetItemMessages.Dropped) -> StringName: return w.weapon)
		check(ids.has(&"sniper") == (granted == 1) and ids.has(&"smg") == (granted == 0), "one or the other: %s" % [ids])
		await _stop()


func test_who_leaves_the_match_leaves_the_weapon() -> void:
	await _start_host()
	for charges: int in [-1, 0, 3]: # None: the machine gun that everybody has.
		var def: WeaponDef = SMG if charges < 0 else HAMMER
		var ann: Character = _join_host("Ann", 1)
		ann.global_position = _pad(SNIPER).global_position + Vector3.UP * 0.1
		if def == HAMMER:
			ann.weapons.take(HAMMER, charges, 0)
			ann.weapons.equip(&"hammer")
		var info: PlayerInfo = Net.roster[ann.seat]
		Net.roster.erase(info.seat)
		Net.seats.release(_next_peer)
		Net._clients.erase(_next_peer)
		Net.player_left.emit(info)
		check(WeaponPickup.get_drops().size() == int(charges > 0), "%s, %d charges" % [def.id, charges])
	check(_drop_of(HAMMER).magazine == 3, "with its charges")
	await _stop()


# --- In the hands of others ---------------------------------------------------------------------

func _run(ben: Character, from: int, to: int, weapon: StringName) -> void:
	for stamp: int in range(from, to):
		_show(_state(BEN, stamp, ben.life, Vector3(3, 30, 0), weapon))
		step([ben], 1)


func test_others_see_and_hear_it() -> void:
	await _start_client()
	var ben: Character = _session.by_seat[BEN]
	var heard: Array[String] = []
	ben.weapon_picked_up.connect(func(w: WeaponInstance) -> void: heard.append("took %s" % w.def.id))
	ben.ammo_picked_up.connect(func(w: WeaponInstance, _n: int) -> void: heard.append("rounds %s" % w.def.id))
	_run(ben, 2, 20, &"smg")
	var took: NetMessages.Action = _action(BEN, Act.TOOK_WEAPON, 18, &"volt_rifle")
	took.magazine = 3
	took.reserve = 2
	_tell(took.pack())
	_run(ben, 20, 40, &"volt_rifle")
	check(heard == ["took volt_rifle"] and ben.weapons.current.def.id == &"volt_rifle" and ben.weapons.current.magazine == 3, "a volt rifle with three rounds: %s" % [heard])
	heard.clear()
	_tell(_action(BEN, Act.TOOK_WEAPON, 40, &"hammer").pack())
	_run(ben, 40, 60, &"volt_rifle")
	check(heard == ["took hammer"] and ben.weapons.current.def.id == &"volt_rifle" and ben.weapons.get_in_slot(3).def == HAMMER, "a hammer on his back: %s" % [heard])
	_tell(_action(BEN, Act.TOOK_ROUNDS, 60, &"volt_rifle").pack())
	_run(ben, 60, 80, &"volt_rifle")
	check(heard == ["took hammer", "rounds volt_rifle"], "rounds: %s" % [heard])
	heard.clear()
	_run(ben, 80, 100, &"hammer")
	var waves: Array[Vector3] = []
	ben.shockwave_released.connect(func(_w: WeaponInstance, at: Vector3, _v: Array[Character]) -> void: waves.append(at))
	var smash: NetMessages.Action = _action(BEN, Act.SHOCKWAVE, 100, &"hammer")
	smash.magazine = 0
	smash.end = Vector3(3, 30, -1)
	_tell(smash.pack())
	_run(ben, 100, 120, &"hammer")
	check(waves == [Vector3(3, 30, -1)], "its shockwave, where it was")
	_run(ben, 120, 140, &"volt_rifle")
	var spent: WeaponInstance = ben.weapons.get_in_slot(3)
	check(spent != null and spent.def == HAMMER and spent.is_depleted(), "spent after the last charge, and on his back")
	_run(ben, 140, 160, &"hammer")
	check(ben.weapons.current == spent and spent.is_depleted(), "in his hands again it is the same spent one")
	check(heard.is_empty(), "nothing was taken: %s" % [heard])
	await _stop()


## A spent weapon that a client leaves for another one lies there for everybody, and can be taken again. One of the dead does not.
func test_a_spent_weapon_is_left_and_taken() -> void:
	await _start_host()
	var ann: Character = _join_host("Ann", 1)
	var ben: Character = _join_host("Ben", 0)
	_take_outbox(ben.seat)
	var spent: WeaponInstance = WeaponInstance.new(HAMMER)
	spent.magazine = 0
	_tell(_ask(ann, _pad(SNIPER), 1, 0, spent), ann.seat)
	var left: WeaponPickup = _drop_of(HAMMER)
	check(left != null and left.is_spent() and left.is_held_back(ann), "it lies there, spent, and she has to wait")
	var told: Array[PackedByteArray] = _of_kind(_take_outbox(ben.seat), NetCodec.Kind.ITEM)
	var item: NetItemMessages.Item = NetItemMessages.Item.unpack(told[-1])
	check(item.weapon == &"hammer" and item.magazine == 0 and item.reserve == 0, "everybody hears of it")
	_take_outbox(ann.seat)
	_tell(_ask(ben, left, 1), ben.seat)
	var answer: NetItemMessages.Answer = NetItemMessages.Answer.unpack(_of_kind(_take_outbox(ben.seat), NetCodec.Kind.ANSWER)[0])
	check(answer.granted == 1 and answer.magazine == 0 and _drop_of(HAMMER) == null, "and can have it, as it is")
	ann.kill()
	var drops: NetItemMessages.Drops = NetItemMessages.Drops.new()
	drops.life = ann.life
	drops.weapons = [NetItemMessages.Dropped.of(spent, Vector3(0, 30, 0)), NetItemMessages.Dropped.of(WeaponInstance.new(KATANA), Vector3(1, 30, 0))]
	_tell(drops.pack(), ann.seat)
	check(_drop_of(HAMMER) == null and _drop_of(KATANA) != null, "the dead leave no spent weapon, but a katana")
	await _stop()

	await _start_client()
	var me: Character = _session.player
	item.position = me.global_position
	item.left_by = BEN
	_tell(item.pack())
	left = _drop_of(HAMMER)
	check(left != null and left.is_spent(), "the same on a client")
	Net._outbox.clear()
	left.tick(DT)
	check(_posted(NetCodec.Kind.ASK).is_empty(), "nobody asks for rounds that are not there")
	await _press_use(left)
	check(me.weapons.get_in_slot(3).def == HAMMER and me.weapons.get_in_slot(3).is_depleted(), "taken on the tick of the press, spent")
	_tell(_answer(NetItemMessages.Ask.unpack(_posted(NetCodec.Kind.ASK)[0]).number, 0))
	check(me.weapons.get_in_slot(3).def == KATANA, "and given back after a no")
	await _stop()


# --- The hammer across machines -----------------------------------------------------------------

func test_a_throw_goes_to_who_moves_the_victim() -> void:
	# Ann's machine: she smashes next to Ben, whom she only sees.
	await _start_client()
	var me: Character = _session.player
	var ben: Character = _session.by_seat[BEN]
	me.weapons.take(HAMMER, 5, 0)
	equip(me, &"hammer")
	me.global_position = Vector3(3, 30, 3.5)
	me.velocity = Vector3.ZERO
	step([ben], 2)
	await get_tree().physics_frame
	Net._outbox.clear()
	me.weapons._release_shockwave(HAMMER, [])
	var order: Array = Net._outbox.map(func(b: PackedByteArray) -> int: return NetCodec.get_kind(b))
	check(order.has(NetCodec.Kind.KNOCK) and order.find(NetCodec.Kind.KNOCK) < order.find(NetCodec.Kind.CLAIM) and order[-1] == NetCodec.Kind.ACTION, "throw, damage, and the wave to see: %s" % [order])
	check(ben.velocity == Vector3.ZERO, "her machine does not move him")
	var claim: PackedByteArray = _posted(NetCodec.Kind.KNOCK).filter(func(b: PackedByteArray) -> bool: return NetMessages.Knock.unpack(b).victim == BEN)[0]
	var wanted: Vector3 = NetMessages.Knock.unpack(claim).impulse
	await _stop()

	# The host passes it on to Ben's machine, and throws who is its own.
	await _start_host()
	var ben_there: Character = _join_host("Ben", 0)
	var ann: Character = _join_host("Ann", 1)
	check(ben_there.seat == BEN and ann.seat == ANN, "the same seats")
	_take_outbox(BEN)
	_tell(claim, ANN)
	check(_of_kind(_take_outbox(BEN), NetCodec.Kind.KNOCK).is_empty(), "not while he is protected")
	ben_there.end_spawn_protection()
	_tell(claim, ANN)
	var passed: Array[PackedByteArray] = _of_kind(_take_outbox(BEN), NetCodec.Kind.KNOCK)
	check(passed.size() == 1 and NetMessages.Knock.unpack(passed[0]).by == ANN, "passed on, with who did it")
	check(_of_kind(_take_outbox(ANN), NetCodec.Kind.KNOCK).is_empty(), "to him only")
	_tell(claim, 2)
	check(_of_kind(_take_outbox(BEN), NetCodec.Kind.KNOCK).is_empty(), "not from nobody")
	var hal: Character = _session.player
	hal.end_spawn_protection()
	var k: NetMessages.Knock = NetMessages.Knock.unpack(claim)
	k.victim = hal.seat
	k.life = hal.life
	_tell(k.pack(), ANN)
	check(hal.knocked_by == ann and hal.velocity.y > 3.0, "the host's player flies at once")
	await _stop()

	# The machine of the thrown one: here Ann's, thrown by Ben.
	await _start_client()
	me = _session.player
	me.set_physics_process(false)
	me.global_position = Vector3(0, 30, 8) # High above everything.
	me.velocity = Vector3.ZERO
	await get_tree().physics_frame
	k.victim = ANN
	k.life = 1
	k.by = BEN
	k.impulse = Vector3(0, 5.5, -11)
	_tell(k.pack())
	me.intent.yaw = 0.0
	me.intent.move = Vector2(0, -1) # Straight against it.
	step([me], 1)
	check(me.velocity.z < -10.0, "thrown on the tick it comes: %.1f" % me.velocity.z)
	for i: int in seconds(0.3):
		me.intent.move = Vector2(0, -1)
		step([me], 1)
	check(me.velocity.z < -9.0, "and walking against it does nothing: %.1f" % me.velocity.z)
	k.life = 9
	me.velocity = Vector3.ZERO
	_tell(k.pack())
	check(me.velocity == Vector3.ZERO, "a throw from another life is none")
	check(wanted.length() > 5.0, "as hard as alone")
	await _stop()


func test_the_sea_counts_for_who_threw() -> void:
	# Ann's machine, thrown by Ben, falls into the sea.
	await _start_client()
	var me: Character = _session.player
	me.apply_knockback(Vector3(0, 5, -8), _session.by_seat[BEN], &"hammer")
	Net._outbox.clear()
	me.kill_by_world(&"sea")
	var fall: PackedByteArray = _posted(NetCodec.Kind.WORLD_DEATH)[0]
	var said: NetMessages.WorldDeath = NetMessages.WorldDeath.unpack(fall)
	check(me.alive and said.by == BEN and said.weapon == &"hammer" and said.cause == &"sea", "says who did it")
	await _stop()

	await _start_host()
	var ben: Character = _join_host("Ben", 0)
	var ann: Character = _join_host("Ann", 1)
	_take_outbox(BEN)
	_tell(fall, ANN)
	check(not ann.alive and ben.kills == 1 and Game.scores == [1, 0], "Ben's kill")
	var told: PackedByteArray = _of_kind(_take_outbox(BEN), NetCodec.Kind.DEATH)[0]
	var d: NetMessages.Death = NetMessages.Death.unpack(told)
	check(d.killer == BEN and d.cause == &"hammer" and d.fell, "told as such")
	_session.player.end_spawn_protection()
	ben.end_spawn_protection()
	_session._respawn(ann, _session._spawn_transform(ann), 0.0)
	ann.take_damage(500.0, ben, &"smg")
	check(not NetMessages.Death.unpack(_of_kind(_take_outbox(BEN), NetCodec.Kind.DEATH)[0]).fell, "a shot is no fall")
	await _stop()

	# On the machine of the one who did it (Ann throws Ben) the hit marker says so.
	await _start_client()
	var marks: Array[bool] = []
	_session.player.hit_landed.connect(func(_v: Character, _a: float, _h: bool, killed: bool) -> void: marks.append(killed))
	d.victim = BEN
	d.killer = ANN
	d.life = 1
	d.scores = [0, 1]
	_tell(d.pack())
	check(marks == [true] and _session.player.kills == 1, "one hit marker, one kill")
	await _stop()


func test_alone_nothing_is_asked() -> void:
	check(WeaponPickup.net == null and not WeaponPickup.is_shown_only(), "no net match is left over")
	await _start_host()
	check(WeaponPickup.net == _session.items and not WeaponPickup.is_shown_only(), "the host has the real ones")
	await _stop()
	check(WeaponPickup.net == null, "and lets go of them")
