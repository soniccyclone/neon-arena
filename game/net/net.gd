extends Node
## Autoload `Net`: the connection of a net match and who is in it. It knows nothing of characters: `NetSession` runs the match on top of
## it, and `App` loads and leaves when it says so.
##
## The host runs the match and is a player too; the others are connected to it only. A client says HELLO and gets a WELCOME with its
## seat and the match, loads the map, says LOADED, and is in. The host sends a WELCOME again to start another match.
## Protocol and layout of all messages: `NetCodec`.
##
## User args: --host, --join=ADDRESS, --port=N, --name=NAME, --team=cyan|amber, --net-stats (prints ping and buffer misses). A host is
## listed on the local network (`LanBeacon`) unless --no-announce.

enum Mode { OFF, HOST, CLIENT }

## Client: load this match and play. Comes again for every new match of the host.
signal welcomed(welcome: NetCodec.Welcome)
## The connection is over, and not because we closed it. `reason` is for the player to read.
signal closed(reason: String)
signal player_joined(player: PlayerInfo)
signal player_left(player: PlayerInfo)
## Client: somebody who is here already, with the numbers as the host has them now.
signal player_updated(player: PlayerInfo)
## Host: a player's own character. Read it at once, the object is used again.
signal own_state_received(seat: int, state: NetState)
## Client: bytes of a whole snapshot.
signal snapshot_received(bytes: PackedByteArray)
## A reliable message about the running match (`NetMessages`). `from_seat`: whose machine sent it, on a client always NONE, as only the host talks to it.
signal match_message_received(from_seat: int, bytes: PackedByteArray)

const DEFAULT_PORT: int = 24680
const HOST_PEER: int = 1
const MAX_CLIENTS: int = NetSeats.COUNT - 1
const CONNECT_SEC: float = 10.0
## Milliseconds without an answer until a player counts as gone: [at least, at most]. Loading a map blocks a slow machine for long.
const TIMEOUT_PLAYING: Array[int] = [5000, 10000]
const TIMEOUT_LOADING: Array[int] = [40000, 60000]
## For the host, who loads as well before another match and cannot say so meanwhile.
const TIMEOUT_HOST: Array[int] = [15000, 20000]
## Channels, so that a lost packet of one kind never holds up the others.
const OWN_STATE_CHANNEL: int = 1
const SNAPSHOT_CHANNEL: int = 2


## Host: somebody connected.
class Client:
	var hello: NetCodec.Hello
	## Has loaded the match and is playing.
	var playing: bool = false
	## What `flush` will send.
	var outbox: Array[PackedByteArray] = []


var mode: Mode = Mode.OFF
var port: int = DEFAULT_PORT
## Our own place, once there is one.
var seat: int = NetSeats.NONE
## Everybody in the match by seat, ourselves and the bots of the host included. Somebody who is still loading is not in it yet.
var roster: Dictionary[int, PlayerInfo] = {}
## Host: which machine has which seat.
var seats: NetSeats = NetSeats.new()
## Host: which free seat of a team a newcomer gets, the one with the lowest `rank.call(seat)`. The running match sets it.
var seat_rank: Callable = Callable()
## What we tell the host about ourselves.
var me: NetCodec.Hello = NetCodec.Hello.new()
## Host: answers those who look for a match. Null otherwise.
var beacon: LanBeacon

## Host: by peer id.
var _clients: Dictionary[int, Client] = {}
var _config: MatchConfig
## Client: what `flush` will send to the host.
var _outbox: Array[PackedByteArray] = []
var _connect_left: float = 0.0
var _received: NetState = NetState.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -20 # Before anybody moves.
	_set_active(false)
	(multiplayer as SceneMultiplayer).server_relay = false # The clients talk to the host only.
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _fail("No answer from the host"))
	multiplayer.server_disconnected.connect(func() -> void: _fail("Host left"))


func _exit_tree() -> void:
	close()


func _physics_process(_delta: float) -> void:
	# The engine looks for packets once per frame. Once more right before the characters move, so that nothing waits for the next picture.
	multiplayer.poll()


func _process(delta: float) -> void:
	if _connect_left > 0.0:
		_connect_left -= delta
		if _connect_left <= 0.0:
			_fail("No answer from the host")


func is_active() -> bool:
	return mode != Mode.OFF


func is_host() -> bool:
	return mode == Mode.HOST


# --- Connecting ---------------------------------------------------------------------------------

## The only place that knows how machines are connected: another MultiplayerPeer (WebSocket) needs a change here, and `_set_timeout` and
## `get_ping_ms` then have nothing to do. `address` empty: be the host. Null if it does not work.
## By name, because a browser build has no ENet.
func _create_peer(address: String, on_port: int) -> MultiplayerPeer:
	if not is_available():
		return null
	var peer: MultiplayerPeer = ClassDB.instantiate(&"ENetMultiplayerPeer") as MultiplayerPeer
	var error: Error = peer.call(&"create_server", on_port, MAX_CLIENTS) if address.is_empty() \
			else peer.call(&"create_client", address, on_port)
	return peer if error == OK else null


## A browser can neither listen nor speak UDP.
static func is_available() -> bool:
	return not OS.has_feature("web") and ClassDB.class_exists(&"ENetMultiplayerPeer")


## Opens the port and takes a seat. Returns what went wrong, or "".
func host(on_port: int = DEFAULT_PORT) -> String:
	close()
	var peer: MultiplayerPeer = _create_peer("", on_port)
	if peer == null:
		return "Cannot host: port %d is in use" % on_port
	port = on_port
	mode = Mode.HOST
	seats = NetSeats.new()
	seat = seats.take(HOST_PEER, me.team)
	roster = {seat: _make_player(seat, me)}
	multiplayer.multiplayer_peer = peer
	_set_active(true)
	if not CmdArgs.extra.has("no-announce"):
		beacon = LanBeacon.new()
		add_child(beacon)
		beacon.announce()
	print("Net: hosting on UDP port %d. Join with: %s" % [port, ", ".join(get_addresses())])
	return ""


## `address` may end in `:port`. Returns what went wrong, or "". `welcomed` or `closed` follows.
func join(address: String, on_port: int = DEFAULT_PORT) -> String:
	close()
	var target: String = address.strip_edges()
	port = on_port
	if target.count(":") == 1:
		port = target.get_slice(":", 1).to_int()
		target = target.get_slice(":", 0)
	var peer: MultiplayerPeer = null
	if not target.is_empty() and port > 0 and port < 65536:
		peer = _create_peer(target, port)
	if peer == null:
		return "Cannot connect to \"%s\"" % address
	mode = Mode.CLIENT
	multiplayer.multiplayer_peer = peer
	_connect_left = CONNECT_SEC
	_set_active(true)
	return ""


## Leaves or ends the match. The others are told.
func close() -> void:
	if mode == Mode.OFF:
		return
	mode = Mode.OFF
	seat = NetSeats.NONE
	roster = {}
	_clients = {}
	_outbox.clear()
	_config = null
	_connect_left = 0.0
	_set_active(false)
	if beacon != null:
		beacon.free() # At once: the next `host` wants its port.
		beacon = null
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if peer != null:
		peer.close()


## Not from inside the poll that brought the news.
func _fail(reason: String) -> void:
	_fail_now.call_deferred(reason, multiplayer.multiplayer_peer)


func _fail_now(reason: String, of: MultiplayerPeer) -> void:
	if mode == Mode.OFF or of != multiplayer.multiplayer_peer:
		return # Closed, or connected again, in the meantime.
	close()
	print("Net: ", reason)
	closed.emit(reason)


func _set_active(active: bool) -> void:
	set_process(active)
	set_physics_process(active)
	UserSettings.run_in_background = active


# --- Host ---------------------------------------------------------------------------------------

## The host's match has begun: everybody who is connected is called into it.
func open_match(config: MatchConfig) -> void:
	_config = config
	for peer: int in _clients:
		_clients[peer].playing = false
		_clients[peer].outbox.clear()
		_welcome(peer)


## Of the match that can be joined, or empty. Host only.
func get_map() -> StringName:
	return _config.map if _config != null else &""


## The host is between two matches. Whoever comes now is called in when the next one begins.
func shut_match() -> void:
	_config = null
	if mode == Mode.HOST: # The others are back in it when they have loaded the next one; bots play in their seats until then.
		roster = {seat: roster[seat]}
	for peer: int in _clients: # Now, as loading may stop us from hearing them.
		_set_timeout(peer, TIMEOUT_LOADING)


func broadcast_snapshot(bytes: PackedByteArray) -> void:
	for peer: int in _clients:
		if _clients[peer].playing:
			_snapshot.rpc_id(peer, bytes)


func _on_hello(peer: int, hello: NetCodec.Hello) -> void:
	if hello == null or _clients.has(peer):
		return
	if hello.protocol != NetCodec.PROTOCOL:
		_refuse(peer, "Different game versions (yours %d, host %d). Both need the same build" % [hello.protocol, NetCodec.PROTOCOL])
		return
	if seats.take(peer, hello.team, seat_rank) == NetSeats.NONE:
		_refuse(peer, "The match is full")
		return
	var client: Client = Client.new()
	client.hello = hello
	_clients[peer] = client
	if _config != null:
		_welcome(peer)


func _refuse(peer: int, reason: String) -> void:
	print("Net: refused a player: ", reason)
	_send(peer, NetCodec.pack_refused(reason))


func _welcome(peer: int) -> void:
	_set_timeout(peer, TIMEOUT_LOADING)
	var welcome: NetCodec.Welcome = NetCodec.Welcome.new()
	welcome.seat = seats.find(peer)
	welcome.config = _config
	welcome.players.assign(roster.values().filter(func(p: PlayerInfo) -> bool: return p.seat != welcome.seat)) # Not the bot that is there still.
	_send(peer, NetCodec.pack_welcome(welcome))


func _on_loaded(peer: int) -> void:
	var client: Client = _clients.get(peer)
	if client == null or client.playing or _config == null:
		return
	client.playing = true
	_set_timeout(peer, TIMEOUT_PLAYING)
	var own_seat: int = seats.find(peer)
	if not roster.has(own_seat) or roster[own_seat].bot: # A bot has kept the seat warm.
		roster[own_seat] = _make_player(own_seat, client.hello)
		client.hello.name = roster[own_seat].name # The same one in the next match.
		print("Net: %s joined, seat %d" % [roster[own_seat].name, own_seat])
		player_joined.emit(roster[own_seat])
	# Also to the newcomer, about everybody: some may have come while it was loading.
	for other: int in _clients:
		_send(other, NetCodec.pack_player(roster[own_seat]))
	for player: PlayerInfo in roster.values():
		_send(peer, NetCodec.pack_player(player))


## The match has put a bot into a free seat. Before `open_match` nobody is told: the WELCOME has all of them.
func add_bot(bot: PlayerInfo) -> void:
	roster[bot.seat] = bot
	if _config == null:
		return
	for peer: int in _clients:
		_send(peer, NetCodec.pack_player(bot))


## People in the match, without the bots.
func count_people() -> int:
	var count: int = 0
	for player: PlayerInfo in roster.values():
		count += int(not player.bot)
	return count


## Without a name they are PLAYER 1, 2 and so on, in the order in which they came.
func _make_player(in_seat: int, hello: NetCodec.Hello) -> PlayerInfo:
	var taken: Array = roster.values().map(func(p: PlayerInfo) -> String: return p.name)
	var chosen: String = hello.name
	var number: int = 1
	while chosen.is_empty() or taken.has(chosen):
		chosen = "Player %d" % number if hello.name.is_empty() else "%s %d" % [hello.name, number + 1]
		number += 1
	return PlayerInfo.new(in_seat, chosen, hello.avatar)


func _on_peer_disconnected(peer: int) -> void:
	if mode != Mode.HOST:
		return
	_clients.erase(peer)
	var free_seat: int = seats.release(peer)
	if free_seat == NetSeats.NONE:
		return
	if _config != null and roster.has(free_seat) and roster[free_seat].bot:
		return # Gone before it had loaded the match: the bot plays on.
	for other: int in _clients: # Before the news of the bot that takes over.
		_send(other, NetCodec.pack_left(free_seat))
	_forget(free_seat)


func _forget(of_seat: int) -> void:
	var player: PlayerInfo = roster.get(of_seat)
	if player != null:
		roster.erase(of_seat)
		if not player.bot:
			print("Net: %s left, seat %d is free" % [player.name, of_seat])
		player_left.emit(player)


# --- Client -------------------------------------------------------------------------------------

## The map is loaded and the character stands on it.
func report_loaded() -> void:
	_set_timeout(HOST_PEER, TIMEOUT_HOST)
	_send(HOST_PEER, NetCodec.pack_loaded())


func send_own_state(bytes: PackedByteArray) -> void:
	if _is_connected(): # The end of a connection is only dealt with after the tick that brought it.
		_own_state.rpc_id(HOST_PEER, bytes)


func _is_connected() -> bool:
	return multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _on_connected() -> void:
	_set_timeout(HOST_PEER, TIMEOUT_LOADING)
	_connect_left = CONNECT_SEC * 3.0 # The host may be loading, but somebody has to answer some time.
	_send(HOST_PEER, NetCodec.pack_hello(me))


func _on_welcome(welcome: NetCodec.Welcome) -> void:
	_outbox.clear() # About a match that is over.
	if welcome == null:
		_fail("The host's match cannot be read. Both need the same build")
		return
	_connect_left = 0.0
	_set_timeout(HOST_PEER, TIMEOUT_LOADING)
	seat = welcome.seat
	roster = {}
	for player: PlayerInfo in welcome.players:
		roster[player.seat] = player
	welcomed.emit(welcome)


func _on_player(player: PlayerInfo) -> void:
	if player == null:
		return
	var known: PlayerInfo = roster.get(player.seat)
	if known != null and known.name == player.name and known.bot == player.bot: # From the WELCOME. There may have been kills while we were loading.
		known.kills = player.kills
		known.deaths = player.deaths
		known.headshots = player.headshots
		player_updated.emit(known)
		return
	if known != null: # Somebody takes over the seat of a bot.
		_forget(player.seat)
	roster[player.seat] = player
	player_joined.emit(player)


# --- Messages -----------------------------------------------------------------------------------

## A message about the running match, reliable and in order: from a client to the host, from the host to everybody who plays, but for
## `except_seat`. It goes out with the next `flush`.
func post(bytes: PackedByteArray, except_seat: int = NetSeats.NONE) -> void:
	if mode == Mode.CLIENT:
		_outbox.append(bytes)
		return
	for peer: int in _clients:
		if _clients[peer].playing and (except_seat == NetSeats.NONE or seats.find(peer) != except_seat):
			_clients[peer].outbox.append(bytes)


## False on a host whose friends have not come yet.
func has_listeners() -> bool:
	return mode == Mode.CLIENT or not _clients.is_empty()


## Host: the same to one player only.
func post_to(to_seat: int, bytes: PackedByteArray) -> void:
	var client: Client = _clients.get(seats.get_peer(to_seat))
	if client != null and client.playing:
		client.outbox.append(bytes)


## Once per tick: everything posted since, in one packet for each machine.
func flush() -> void:
	if not _outbox.is_empty():
		_send(HOST_PEER, NetCodec.pack_batch(_outbox))
		_outbox.clear()
	for peer: int in _clients:
		var outbox: Array[PackedByteArray] = _clients[peer].outbox
		if not outbox.is_empty():
			_send(peer, NetCodec.pack_batch(outbox))
			outbox.clear()


# Godot numbers the RPCs of a node by name and checks that both sides have the same ones. So these three are all there will ever be: a new
# reliable message is a new `NetCodec.Kind`, or builds of different age could not even tell each other that they do not match.

func _send(peer: int, bytes: PackedByteArray) -> void:
	if _is_connected() and _is_there(peer):
		_message.rpc_id(peer, bytes)


@rpc("any_peer", "call_remote", "reliable")
func _message(bytes: PackedByteArray) -> void:
	_read(multiplayer.get_remote_sender_id(), bytes)


func _read(from: int, bytes: PackedByteArray) -> void:
	var kind: int = NetCodec.get_kind(bytes)
	if kind == NetCodec.Kind.BATCH:
		for message: PackedByteArray in NetCodec.unpack_batch(bytes):
			if NetCodec.get_kind(message) != NetCodec.Kind.BATCH:
				_read(from, message)
	elif kind > NetCodec.Kind.BATCH:
		if mode == Mode.CLIENT and from == HOST_PEER:
			match_message_received.emit(NetSeats.NONE, bytes)
		elif mode == Mode.HOST and _clients.has(from) and _clients[from].playing:
			match_message_received.emit(seats.find(from), bytes)
	elif mode == Mode.HOST:
		match kind:
			NetCodec.Kind.HELLO: _on_hello(from, NetCodec.unpack_hello(bytes))
			NetCodec.Kind.LOADED: _on_loaded(from)
	elif mode == Mode.CLIENT and from == HOST_PEER:
		match kind:
			NetCodec.Kind.WELCOME: _on_welcome(NetCodec.unpack_welcome(bytes))
			NetCodec.Kind.REFUSED: _fail(NetCodec.unpack_refused(bytes))
			NetCodec.Kind.PLAYER: _on_player(NetCodec.unpack_player(bytes))
			NetCodec.Kind.LEFT: _forget(NetCodec.unpack_left(bytes))


@rpc("any_peer", "call_remote", "unreliable_ordered", OWN_STATE_CHANNEL)
func _own_state(bytes: PackedByteArray) -> void:
	var client: Client = _clients.get(multiplayer.get_remote_sender_id())
	if mode != Mode.HOST or client == null or not client.playing or not NetCodec.read_state(bytes, 0, _received):
		return
	_received.seat = seats.find(multiplayer.get_remote_sender_id())
	own_state_received.emit(_received.seat, _received)


@rpc("authority", "call_remote", "unreliable_ordered", SNAPSHOT_CHANNEL)
func _snapshot(bytes: PackedByteArray) -> void:
	if mode == Mode.CLIENT:
		snapshot_received.emit(bytes)


# --- Numbers ------------------------------------------------------------------------------------

func _get_link(peer: int) -> PacketPeer:
	var all: MultiplayerPeer = multiplayer.multiplayer_peer
	if all == null or not all.has_method(&"get_peer") or not peer in multiplayer.get_peers():
		return null
	return all.call(&"get_peer", peer) as PacketPeer


## False for somebody who has gone in this very moment, before `peer_disconnected` told of it: two may leave at once.
func _is_there(peer: int) -> bool:
	if not multiplayer.multiplayer_peer.has_method(&"get_peer"):
		return true
	var link: PacketPeer = _get_link(peer)
	return link != null and int(link.call(&"get_state")) == 5 # ENetPacketPeer.STATE_CONNECTED


func _set_timeout(peer: int, limits: Array[int]) -> void:
	var link: PacketPeer = _get_link(peer)
	if link != null:
		link.call(&"set_timeout", 32, limits[0], limits[1])
		# ENet holds back unreliable packets, up to all of them for seconds, when answers get slower, as they do while somebody loads the map. Never
		# here: 20 kB a second for each friend are nothing to a LAN, and a missing state shows. (Interval in ms, steps up, steps down.)
		link.call(&"throttle_configure", 5000, 32, 0)


## Round trip to the machine of that seat (a client: to the host), or -1.
func get_ping_ms(of_seat: int = NetSeats.NONE) -> int:
	var link: PacketPeer = _get_link(seats.get_peer(of_seat) if mode == Mode.HOST else HOST_PEER)
	return int(link.call(&"get_statistic", 3)) if link != null else -1 # ENetPacketPeer.PEER_ROUND_TRIP_TIME


## Where friends can reach this machine: its IPv4 addresses, home networks first, with the port if it is not the usual one.
func get_addresses() -> PackedStringArray:
	var found: Array[String] = []
	for device: Dictionary in IP.get_local_interfaces():
		var device_name: String = String(device.friendly).to_lower()
		if ["docker", "br-", "veth", "virbr", "vbox", "vmnet"].any(func(p: String) -> bool: return device_name.begins_with(p)):
			continue
		for address: String in device.addresses:
			if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254.") and not found.has(address):
				found.append(address)
	found.sort_custom(func(a: String, b: String) -> bool: return _rank(a) < _rank(b))
	var shown: PackedStringArray = []
	for address: String in found:
		shown.append(address if port == DEFAULT_PORT else "%s:%d" % [address, port])
	return shown


static func _rank(address: String) -> int:
	if address.begins_with("192.168."):
		return 0
	if address.begins_with("10."):
		return 1
	return 2 if address.begins_with("172.") else 3 # Last what is no home network, such as a VPN.
