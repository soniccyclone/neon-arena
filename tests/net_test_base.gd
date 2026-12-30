class_name NetTestBase
extends TestBase
## One machine of a net match at a time: a real host session with made-up clients (Hal; `_join_host` for the others), or a real client session (Ann's)
## that is fed what a host would send.

const ANN: int = 8
const BEN: int = 1
const Act = NetMessages.Action.What

var _session: NetSession
var _next_peer: int = 100


func setup() -> void:
	await super()
	level.free()
	level = null


# --- The two machines ---------------------------------------------------------------------------

func _start_session() -> void:
	_session = NetSession.new()
	add_child(_session)
	_session.set_physics_process(false) # Nothing is sent, so the tests find what would have been.
	_freeze(_session.player)
	await get_tree().physics_frame


func _freeze(c: Character) -> void:
	c.set_physics_process(false)


## The host, cyan, with nobody else yet. No bots: they have a file of their own, test_net_bots.gd.
func _start_host(kill_limit: int = 50) -> void:
	Game.config = MatchConfig.new()
	Game.config.kill_limit = kill_limit
	Game.config.bot_count = 0
	Net.me = NetCodec.Hello.new()
	Net.me.name = "Hal"
	Net.me.team = 0
	Net.host(find_free_port())
	Game.config.player_team = 0
	await _start_session()


## Another player, whose machine does what the test says.
func _join_host(player_name: String, team: int) -> Character:
	var client: Net.Client = Net.Client.new()
	client.playing = true
	_next_peer += 1
	Net._clients[_next_peer] = client
	var seat: int = Net.seats.take(_next_peer, team)
	Net.roster[seat] = PlayerInfo.new(seat, player_name)
	Net.own_state_received.emit(seat, _state(seat, 1, 0, Vector3.ZERO))
	_freeze(_session.by_seat[seat])
	return _session.by_seat[seat]


## Ann's machine: a client, amber, with Hal the host in seat 0 and Ben in 1.
func _start_client() -> void:
	Game.config = MatchConfig.new()
	Game.config.player_team = 1
	Net.join("127.0.0.1", 1)
	_seat_client()
	await _start_session()
	for seat: int in [0, BEN]:
		_show(_state(seat, 1, 1, Vector3(seat * 3, 30, 0)))
	_tell(_respawn(ANN, 1, Vector3(0, 30, 8)))


func _seat_client() -> void:
	Net.seat = ANN
	Net.roster = {0: PlayerInfo.new(0, "Hal"), BEN: PlayerInfo.new(BEN, "Ben"), ANN: PlayerInfo.new(ANN, "Ann")}


func _show(state: NetState) -> void:
	_session._show(state)
	_freeze(_session.by_seat[state.seat])


func _stop() -> void:
	if _session != null:
		remove_child(_session)
		_session.free()
		_session = null
	Net.close()
	Game.reset_match()
	check(Game.authority, "alone the machine decides again")
	await get_tree().physics_frame


func _state(seat: int, stamp: int, life: int, at: Vector3, weapon: StringName = &"smg") -> NetState:
	var s: NetState = NetState.new()
	s.seat = seat
	s.stamp = stamp
	s.life = life
	s.position = at
	s.flags = NetState.ALIVE | NetState.ON_GROUND
	s.health = 100.0
	s.weapon = weapon
	return s


## What the host has to say to that player since the last time it was asked.
func _take_outbox(seat: int) -> Array[PackedByteArray]:
	var outbox: Array[PackedByteArray] = Net._clients[Net.seats.get_peer(seat)].outbox
	var taken: Array[PackedByteArray] = outbox.duplicate()
	outbox.clear()
	return taken


func _of_kind(messages: Array[PackedByteArray], kind: NetCodec.Kind) -> Array[PackedByteArray]:
	return messages.filter(func(m: PackedByteArray) -> bool: return NetCodec.get_kind(m) == kind)


## A message from the host, or from the machine of `seat`.
func _tell(bytes: PackedByteArray, seat: int = NetSeats.NONE) -> void:
	Net.match_message_received.emit(seat, bytes)


func _claim(victim: Character, amount: float, life: int = -1, weapon: StringName = &"smg", headshot: bool = false) -> PackedByteArray:
	var c: NetMessages.Claim = NetMessages.Claim.new()
	c.victim = victim.seat
	c.life = victim.life if life < 0 else life
	c.amount = amount
	c.weapon = weapon
	c.headshot = headshot
	return c.pack()


func _damage(victim: int, life: int, attacker: int, amount: float, health_left: float) -> PackedByteArray:
	var d: NetMessages.Damage = NetMessages.Damage.new()
	d.victim = victim
	d.life = life
	d.attacker = attacker
	d.amount = amount
	d.health_left = health_left
	return d.pack()


func _death(victim: int, life: int, killer: int, scores: Array[int], cause: StringName = &"smg") -> PackedByteArray:
	var d: NetMessages.Death = NetMessages.Death.new()
	d.victim = victim
	d.life = life
	d.killer = killer
	d.scores = scores
	d.cause = cause
	return d.pack()


func _respawn(seat: int, life: int, at: Vector3) -> PackedByteArray:
	var r: NetMessages.Respawn = NetMessages.Respawn.new()
	r.seat = seat
	r.life = life
	r.position = at
	r.yaw = 1.25
	return r.pack()


func _action(seat: int, what: NetMessages.Action.What, stamp: int, weapon: StringName = &"smg") -> NetMessages.Action:
	var a: NetMessages.Action = NetMessages.Action.new()
	a.seat = seat
	a.what = what
	a.stamp = stamp
	a.weapon = weapon
	a.magazine = 7
	return a


## Every one of them, cut off anywhere, is refused or at least harmless.
func _check_cut(bytes: PackedByteArray, least: int, unpack: Callable) -> void:
	for length: int in bytes.size():
		var got: Variant = unpack.call(bytes.slice(0, length))
		if length < least and got != null:
			check(false, "kind %d cut off after %d bytes is refused" % [bytes[0], length])
