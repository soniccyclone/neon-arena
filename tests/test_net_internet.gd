extends NetTestBase
## Net matches over the internet: addresses, a delay that follows the connection, names, news of who comes and goes, and a host that has to put
## up with whatever anybody sends it. `Far` is a second machine in this process, with a real connection over 127.0.0.1. A whole match over a bad
## connection: tools/net_link_test.py.

const KINDS: int = 40


## Another machine: the script of the autoload `Net` once more, below a node with a multiplayer API of its own.
class Far extends Node:
	var net: Node = (load("res://game/net/net.gd") as GDScript).new()
	var ended: String = ""
	var welcome: NetCodec.Welcome

	func _ready() -> void:
		get_tree().set_multiplayer(SceneMultiplayer.new(), get_path())
		net.name = "Net"
		add_child(net)
		net.closed.connect(func(reason: String) -> void: ended = reason)
		net.welcomed.connect(func(w: NetCodec.Welcome) -> void: welcome = w)

	func _exit_tree() -> void:
		net.close()
		get_tree().set_multiplayer(null, get_path())

	func send(bytes: PackedByteArray) -> void:
		net._message.rpc_id(1, bytes)


func _add_far(player_name: String = "", address: String = "") -> Far:
	var far: Far = Far.new()
	add_child(far)
	far.net.me.name = player_name
	check(far.net.join(address if not address.is_empty() else "127.0.0.1:%d" % Net.port).is_empty(), "connecting")
	return far


func _wait(done: Callable, limit_sec: float = 4.0) -> bool:
	var end: int = Time.get_ticks_msec() + int(limit_sec * 1000.0)
	while Time.get_ticks_msec() < end:
		if done.call():
			return true
		await get_tree().process_frame
	return done.call()


# --- Where the host is --------------------------------------------------------------------------

func test_addresses() -> void:
	var good: Dictionary[String, Array] = {
		"192.168.1.20": ["192.168.1.20", 24680], " 10.0.0.5:4000 ": ["10.0.0.5", 4000], "play.example.org": ["play.example.org", 24680],
		"my-pc:1": ["my-pc", 1], "::1": ["::1", 24680], "[2001:db8::5]:65535": ["2001:db8::5", 65535], "[::1]": ["::1", 24680], "2001:db8::5": ["2001:db8::5", 24680]}
	for text: String in good:
		var got: NetAddress = NetAddress.parse(text, 24680)
		check(got != null and got.host == good[text][0] and got.port == good[text][1], "%s is understood" % text)
	for text: String in ["", " ", ":", "a b", "192.168.1", "192.168.1.300", "host:", "host:0", "host:65536", "host:x", "[::1", "[::1]x", "[::1]:", "[abc]:5", "1:2:3",
			"http://x.org/", "..", "-x", "a\nb", "ü.org", "x".repeat(300)]:
		check(NetAddress.parse(text, 24680) == null, "\"%s\" is not" % text.left(20))
	check(NetAddress.parse("[::1]:5", 1).get_text() == "[::1]:5" and NetAddress.parse("a.org", 7).get_text() == "a.org:7", "and written again")
	check(Net.join("not an address").contains("not an address") and not Net.is_active(), "told at once")


func test_join_by_name_and_by_ipv6() -> void:
	await _start_host()
	var by_name: Far = _add_far("Ann", "localhost:%d" % Net.port)
	check(await _wait(func() -> bool: return by_name.welcome != null), "by the name of a computer")
	by_name.free()
	if IP.get_local_addresses().has("::1") or IP.get_local_addresses().has("0:0:0:0:0:0:0:1"):
		var six: Far = _add_far("Ben", "[::1]:%d" % Net.port)
		check(await _wait(func() -> bool: return six.welcome != null), "over IPv6")
		six.free()
	await _stop()


func test_a_silent_host_is_given_up() -> void:
	var nobody: PacketPeerUDP = PacketPeerUDP.new()
	nobody.bind(0, "127.0.0.1")
	var far: Far = _add_far("", "127.0.0.1:%d" % nobody.get_local_port())
	var began: int = Time.get_ticks_msec()
	check(await _wait(func() -> bool: return not far.ended.is_empty(), 10.0), "it ends")
	check((Time.get_ticks_msec() - began) / 1000.0 < Net.CONNECT_SEC + 1.0, "after a few seconds")
	check(far.ended.contains("No answer from 127.0.0.1:%d" % nobody.get_local_port()) and not far.net.is_active(), far.ended)
	nobody.close()
	far.free()


# --- What the others look like ------------------------------------------------------------------

## A run at 10 m/s, seen with news every `every` ticks that take 50 ms and up to 4 ms more, some lost. Once a second nothing gets through for
## `spike_sec`, and then all of it. Returns [ticks missed in the second half, delay].
func _watch(buffer: SnapshotBuffer, every: int, spike_sec: float, loss: float, sec: float, from_tick: int = 0) -> Array:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = 9
	var under_way: Array = []
	var out: NetState = NetState.new()
	var missed: int = 0
	var last: float = -INF
	for tick: int in range(from_tick, from_tick + seconds(sec)):
		if tick % every == 0 and dice.randf() >= loss:
			var s: NetState = _state(BEN, tick, 1, Vector3(tick * DT * 10.0, 0, 0))
			s.velocity = Vector3(10, 0, 0)
			var arrives: float = tick * DT + 0.05 + dice.randf() * 0.004
			var into: float = fposmod(arrives, 1.0)
			under_way.append([arrives - into + spike_sec if into < spike_sec else arrives, s])
		for packet: Array in under_way.filter(func(p: Array) -> bool: return p[0] <= tick * DT):
			buffer.push(packet[1], tick * DT)
			under_way.erase(packet)
		if buffer.sample(tick * DT, out):
			check(out.position.x >= last - 0.001, "never backwards")
			last = out.position.x
		if tick == from_tick + seconds(sec * 0.5):
			missed = buffer.missed
	return [buffer.missed - missed, buffer.delay]


func test_the_delay_follows_the_connection() -> void:
	for host: bool in [false, true]:
		var who: String = "on the host" if host else "on a client"
		var base: float = NetSession.HOST_DELAY if host else NetSession.CLIENT_DELAY
		var every: int = 1 if host else NetSession.SNAPSHOT_TICKS
		var buffer: SnapshotBuffer = SnapshotBuffer.new(base)
		var lan: Array = _watch(buffer, every, 0.0, 0.0, 10.0)
		check(lan[0] == 0 and is_equal_approx(lan[1], base), "%s, on a LAN: exactly as before, %s" % [who, lan])
		var usual: Array = _watch(buffer, every, 0.0, 0.02, 20.0, seconds(10.0))
		check(is_equal_approx(usual[1], base), "%s, 2 %% lost: no farther back, %.0f ms" % [who, usual[1] * 1000.0])
		var bad: Array = _watch(buffer, every, 0.2, 0.02, 40.0, seconds(30.0))
		var ticks: int = seconds(20.0)
		check(bad[1] > base + 0.03 and bad[1] <= base + SnapshotBuffer.MOST_EXTRA + 0.001, "%s, bad: farther back, %.0f ms" % [who, bad[1] * 1000.0])
		check(bad[0] < ticks * 0.08, "%s, bad: missed %d of %d ticks" % [who, bad[0], ticks])
		var good: Array = _watch(buffer, every, 0.0, 0.0, 90.0, seconds(70.0))
		check(is_equal_approx(good[1], base), "%s, good again: back to %.0f ms" % [who, good[1] * 1000.0])


## The news of a death was lost and is sent again, while the states already say it.
func test_a_death_waits_for_the_word_of_the_host() -> void:
	await _start_client()
	var ben: Character = _session.by_seat[BEN]
	var killers: Array = []
	ben.died.connect(func(killer: Character, _w: StringName, _h: bool) -> void: killers.append(killer))
	for i: int in 30:
		var dead: NetState = _state(BEN, 10 + i, 1, Vector3(3, 30, 0))
		dead.flags = 0
		_show(dead)
		step([ben], 1)
	check(ben.alive and killers.is_empty(), "stands there")
	_tell(_damage(BEN, 1, ANN, 40.0, 0.0))
	_tell(_death(BEN, 1, ANN, [0, 1]))
	check(not ben.alive and killers == [_session.player], "and dies by whom it was, once")
	await _stop()


# --- People -------------------------------------------------------------------------------------

func test_names_are_cleaned() -> void:
	check(NetCodec.clean_name("  A\tn\nn" + String.chr(0x1b) + String.chr(0x202e) + String.chr(0x85) + String.chr(0xfeff) + " ") == "Ann", "no control characters")
	check(NetCodec.clean_name("x".repeat(5000)).length() == NetCodec.NAME_LENGTH, "not too long")
	check(NetCodec.clean_name("Zoë 😀") == "Zoë 😀", "others stay")


func _get_notes() -> Array:
	return _session.controller.hud.kill_feed._rows.filter(func(r: Dictionary) -> bool: return r.has("note")).map(func(r: Dictionary) -> String: return r.note)


func test_who_comes_and_goes_is_told() -> void:
	await _start_host()
	var ann: Far = _add_far("Ann")
	check(await _wait(func() -> bool: return ann.welcome != null), "called in")
	ann.net.report_loaded()
	check(await _wait(func() -> bool: return _get_notes() == ["Ann has joined"]), "told: %s" % [_get_notes()])
	check(_session.get_rows(0).size() + _session.get_rows(1).size() == 2 and Net.roster.values().any(func(p: PlayerInfo) -> bool: return p.name == "Ann"), "on the scoreboard")
	ann.net.close()
	check(await _wait(func() -> bool: return _get_notes() == ["Ann has joined", "Ann has left"]), "and gone: %s" % [_get_notes()])
	ann.free()
	await _stop()


func test_why_it_ended() -> void:
	await _start_host()
	var ann: Far = _add_far("Ann")
	check(await _wait(func() -> bool: return ann.welcome != null), "called in")
	ann.net._heard_at -= 5.0
	check(ann.net._get_end_reason().contains("lost"), "silent for long: the line was cut")
	ann.net._heard_at += 5.0
	Net.close()
	check(await _wait(func() -> bool: return ann.ended.contains("The host has left")), "or the host has left: %s" % ann.ended)
	ann.free()
	await _stop()


func test_other_builds_and_a_full_match_are_refused_in_plain_words() -> void:
	await _start_host()
	for older: bool in [true, false]:
		var far: Far = _add_far()
		far.net.me.protocol = NetCodec.PROTOCOL + (-1 if older else 1)
		check(await _wait(func() -> bool: return far.ended.contains("Your game is %s" % ("older" if older else "newer"))), far.ended)
		far.free()
	for i: int in 40:
		Net.seats.take(1000 + i)
	var late: Far = _add_far()
	check(await _wait(func() -> bool: return late.ended == "The match is full"), late.ended)
	late.free()
	await _stop()


func test_the_name_is_asked_for_and_remembered() -> void:
	var before: Array = [UserSettings.player_name, UserSettings.join_address]
	CmdArgs.extra["discovery-port"] = str(find_free_port())
	var app: App = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(app)
	await get_tree().process_frame
	for where: StringName in [&"host", &"join"]:
		app.do_action(where)
		var menu: SetupMenu = app._menu as SetupMenu
		menu.player_name.text = "Zoë\t"
		menu.player_name.text_changed.emit(menu.player_name.text)
		check(UserSettings.player_name == "Zoë", "taken in %s" % where)
		await get_tree().process_frame
		check(menu.body.get_combined_minimum_size().y <= 700.0, "%s fits 720 rows: %.0f" % [where, menu.body.get_combined_minimum_size().y])
	app._introduce_ourselves()
	check(Net.me.name == "Zoë", "and sent")
	CmdArgs.extra["name"] = "Ann"
	app._introduce_ourselves()
	check(Net.me.name == "Ann" and UserSettings.player_name == "Zoë", "--name is for one run")
	CmdArgs.extra.erase("name")
	Net.join("127.0.0.1:1")
	app._show(&"match", null)
	Net.close()
	app._on_net_closed("The host has left")
	check(app.screen == &"disconnected" and app._menu is DisconnectedScreen, "the end of the connection has a screen")
	app.do_action(&"back")
	check(app.screen == &"main", "from which it goes on")
	app.free()
	CmdArgs.extra.erase("discovery-port")
	UserSettings.player_name = before[0]
	UserSettings.join_address = before[1]


# --- Whatever anybody sends ---------------------------------------------------------------------

func _get_samples() -> Array[PackedByteArray]:
	var hello: NetCodec.Hello = NetCodec.Hello.new()
	hello.name = "Ann"
	var welcome: NetCodec.Welcome = NetCodec.Welcome.new()
	welcome.config.map = &"arena"
	welcome.players = [PlayerInfo.new(3, "Ben")]
	var fired: NetMessages.Action = _action(BEN, Act.FIRED, 40)
	var pellets: NetMessages.Action = _action(BEN, Act.FIRED, 40, &"shotgun")
	for i: int in 8:
		pellets.pellets.append(NetMessages.Pellet.new())
	var ask: NetItemMessages.Ask = NetItemMessages.Ask.new()
	ask.left.weapon = &"smg"
	var drops: NetItemMessages.Drops = NetItemMessages.Drops.new()
	drops.weapons = [ask.left, ask.left]
	var item: NetItemMessages.Item = NetItemMessages.Item.new()
	item.weapon = &"sniper"
	item.dropped = true
	var knock: NetMessages.Knock = NetMessages.Knock.new()
	return [NetCodec.pack_hello(hello), NetCodec.pack_welcome(welcome), NetCodec.pack_player(PlayerInfo.new(3, "Ben")), NetCodec.pack_refused("no"), NetCodec.pack_left(3),
			fired.pack(), _action(BEN, Act.ROUND_EJECTED, 40, &"volt_rifle").pack(), _claim(_session.player, 10.0), knock.pack(), NetMessages.WorldDeath.new().pack(),
			_damage(BEN, 1, ANN, 5.0, 5.0), _death(BEN, 1, ANN, [1, 2]), _respawn(BEN, 2, Vector3.ZERO), NetMessages.MatchNews.new().pack(),
			pellets.pack(), _claim(_session.player, 60.0, -1, &"shotgun"), ask.pack(), drops.pack(), item.pack(), NetItemMessages.ItemGone.new().pack(), NetItemMessages.Answer.new().pack(),
			NetCodec.pack_batch([_claim(_session.player, 1.0), fired.pack()])]


## Cut off, with bytes changed, with more behind it, and pure noise.
func _spoil(samples: Array[PackedByteArray], count: int, value: int) -> Array[PackedByteArray]:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = value
	var bad: Array[PackedByteArray] = []
	for sample: PackedByteArray in samples:
		for length: int in sample.size():
			bad.append(sample.slice(0, length))
	for i: int in count:
		var bytes: PackedByteArray = samples[dice.randi() % samples.size()].duplicate()
		if i % 4 == 0:
			bytes = [dice.randi() % KINDS]
		for k: int in dice.randi_range(1, 6):
			bytes[dice.randi() % bytes.size()] = [0, 255, 127, dice.randi() % 256][dice.randi() % 4]
		for k: int in dice.randi_range(0, 60) if i % 4 < 2 else 0:
			bytes.append(dice.randi() % 256)
		bad.append(bytes)
	return bad


func _is_sane(c: Character) -> bool:
	return c.global_position.is_finite() and c.velocity.is_finite() and c.velocity.length() < 600.0 and is_finite(c.health) and c.health >= 0.0 and c.health <= 100.0


## The runner fails a test for every script error, so it is enough to get through.
func test_a_host_survives_any_message() -> void:
	await _start_host()
	var ben: Character = _join_host("Ben", 1)
	var peer: int = Net.seats.get_peer(ben.seat)
	var state: PackedByteArray = []
	for bytes: PackedByteArray in _spoil(_get_samples(), 4000, 1):
		Net._read(peer, bytes)
		if bytes.size() % 7 == 0:
			step([ben, _session.player], 1)
	var got: NetState = NetState.new()
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	for i: int in 500:
		state.clear()
		for k: int in NetCodec.STATE_SIZE:
			state.append(dice.randi() % 256)
		if NetCodec.read_state(state, 0, got):
			check(got.position.length() < 20000.0 and got.yaw >= -PI and got.yaw <= PI, "a state that is read makes sense")
			got.seat = ben.seat
			got.life = ben.life
			Net.own_state_received.emit(ben.seat, got)
			step([ben], 1)
	for c: Character in [_session.player, ben]:
		check(_is_sane(c), "%s is nowhere impossible: at %s, %s, health %s" % [c.display_name, c.global_position, c.velocity, c.health])
	check(ben.puppet._actions.size() <= CharacterPuppet.MOST_ACTIONS and WeaponPickup.get_drops().size() <= WeaponPickup.TUNING.max_drops, "and nothing has piled up")
	check(Net.is_host() and Net.seats.find(peer) == ben.seat, "the match goes on")
	await _stop()


func test_a_client_survives_any_message() -> void:
	await _start_client()
	for bytes: PackedByteArray in _spoil(_get_samples(), 3000, 2):
		if NetCodec.get_kind(bytes) not in [NetCodec.Kind.WELCOME, NetCodec.Kind.REFUSED, NetCodec.Kind.MATCH, NetCodec.Kind.BATCH]:
			Net._read(Net.HOST_PEER, bytes)
		NetCodec.unpack_welcome(bytes)
		NetCodec.unpack_refused(bytes)
		_session._on_snapshot(bytes)
	step([_session.player], 5)
	check(_is_sane(_session.player), "still in one piece")
	check(_session.by_seat.size() <= NetSeats.COUNT, "no more people than seats")
	await _stop()


func test_limits_of_one_message() -> void:
	var cause: PackedByteArray = NetCodec.start(NetCodec.Kind.WORLD_DEATH).data_array + PackedByteArray([1, 2, 3])
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	out.put_utf8_string("../../maps/arena")
	check(NetMessages.WorldDeath.unpack(cause + out.data_array).cause == &"world", "a cause is no path")
	var broken: StreamPeerBuffer = StreamPeerBuffer.new()
	broken.put_u32(3)
	broken.put_data([0xff, 0xfe, 0x41])
	broken.seek(0)
	check(NetCodec.get_text(broken) == "", "nor broken text a text")
	var drops: PackedByteArray = NetCodec.start(NetCodec.Kind.DROPS).data_array + PackedByteArray([1, 255])
	drops.resize(8000)
	check(NetItemMessages.Drops.unpack(drops) == null, "nobody drops 255 weapons")
	var knock: NetMessages.Knock = NetMessages.Knock.new()
	knock.impulse = Vector3(1e30, 0, 0)
	check(NetMessages.Knock.unpack(knock.pack()).impulse.length() < 61.0, "nor throws anybody to the moon")


func test_gate() -> void:
	var gate: NetGate = NetGate.new()
	gate.let_in(5)
	check(gate.may_send(5, 100) and not gate.may_send(5, NetGate.LONGEST_MESSAGE + 1), "not too long")
	for i: int in 3000: # Ten seconds as a player sends, and more after a pause of the host.
		check(gate.may_send(5, 40), "message %d of an ordinary player" % i) if i % 100 == 0 else gate.may_send(5, 40)
		if i % 3 == 0:
			gate.tick(DT)
	gate.expect(5, NetGate.HELLO_SEC)
	var sent: int = 0
	while gate.may_send(5, 40) and sent < 100000:
		sent += 1
	check(sent < NetGate.MOST_MESSAGES, "but not without end: %d" % sent)
	check(gate.tick(100.0).is_empty(), "a pause of ours is not theirs")
	for i: int in 50:
		gate.tick(0.25)
	check(gate.tick(0.0) == [5], "whoever says nothing has to go")
	gate.expect(5, INF)
	check(gate.tick(0.25).is_empty(), "whoever plays may stay")


## Over a real connection: noise instead of messages, no greeting, a broken greeting, and far too much. Ann plays on meanwhile.
func test_bad_guests_are_let_go() -> void:
	await _start_host()
	var ann: Far = _add_far("Ann")
	check(await _wait(func() -> bool: return ann.welcome != null), "Ann is here")
	ann.net.report_loaded()

	var noise: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	noise.create_client("127.0.0.1", Net.port)
	check(await _wait(func() -> bool:
		noise.poll()
		return noise.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED), "somebody connects")
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	for i: int in 300:
		var bytes: PackedByteArray = []
		for k: int in dice.randi_range(1, 80):
			bytes.append(dice.randi() % 256)
		bytes[0] = [2, 3, 5, 6, 7][i % 5] # Not a call by path (0) or its answer: the engine reports each of those as an error of its own.
		noise.set_target_peer(1)
		noise.put_packet(bytes)
		noise.poll()
	await _wait(func() -> bool: return false, 0.3)
	check(Net.is_host() and Net.count_people() == 2, "noise does nothing")
	for peer: int in Net._gate._guests:
		if Net._gate._guests[peer].patience < INF:
			Net._gate.expect(peer, 0.01)
	check(await _wait(func() -> bool:
		noise.poll()
		return noise.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED), "and without a greeting it is over")

	var rude: Far = _add_far("Rude")
	check(await _wait(func() -> bool: return rude.welcome != null), "another one")
	for i: int in 3000:
		rude.send([NetCodec.Kind.LOADED])
	check(await _wait(func() -> bool: return not rude.ended.is_empty()), "who sends without end is let go: %s" % rude.ended)
	rude.free()
	var huge: Far = _add_far("Huge")
	check(await _wait(func() -> bool: return huge.welcome != null), "another one")
	var big: PackedByteArray = [NetCodec.Kind.ACTION]
	big.resize(200000)
	huge.send(big)
	check(await _wait(func() -> bool: return not huge.ended.is_empty()), "who sends too much at once too")
	huge.free()
	check(ann.ended.is_empty() and Net.count_people() == 2 and Net.roster.values().any(func(p: PlayerInfo) -> bool: return p.name == "Ann"), "Ann is still here")
	ann.free()
	await _stop()
