class_name LanBeacon
extends Node
## Finds net matches on the local network. A host `announce`s: it stays silent and answers whoever asks. The JOIN screen `search`es: it
## broadcasts "who is hosting?" every second and keeps a list of the answers. Plain UDP beside the game's own port, desktop only. A
## node does one of the two, and does nothing at all once it is freed.
##
## A host takes the first free one of PORTS ports from the discovery port on, as only one program can have a port: so two hosts on one
## computer are both found. A query goes to all of them.
##
## The packets, which must stay as they are for good, or builds of different age cannot see each other:
##   query  "NAQ1", zeros up to QUERY_SIZE (longer than any answer, so a host is of no use to somebody who fakes the sender)
##   reply  "NAR1", u16 protocol, u16 game port, u8 humans, u8 seats, u8 phase, u8 length + name, u8 length + map id
##
## User args: --discovery-port=N, and --no-announce for a host that is not to be listed (`Net` sees to it).

## The list is different from a moment ago.
signal changed
## Once, for the first match that can be joined; null if the time of `search` ran out without one.
signal first_found(entry: Entry)

enum Phase { WARMUP, PLAYING, RESULTS }

const DEFAULT_PORT: int = Net.DEFAULT_PORT + 1
const PORTS: int = 8
const QUERY_MAGIC: String = "NAQ1"
const REPLY_MAGIC: String = "NAR1"
const QUERY_SIZE: int = 160
const MIN_REPLY: int = 13
const MAX_REPLY: int = 144
const MAX_NAME_BYTES: int = 4 * NetCodec.NAME_LENGTH
const MAX_MAP_BYTES: int = 32
const MAX_ENTRIES: int = 16
const INTERVAL_SEC: float = 1.0
## A host that has not answered for this long is gone. Longer than a few lost packets.
const EXPIRE_SEC: float = 3.5
const MAX_READ_PER_FRAME: int = 64
const MAX_REPLIES_PER_FRAME: int = 8


## What a host says about itself, and what the list shows of it.
class Entry:
	var protocol: int = NetCodec.PROTOCOL
	var port: int = Net.DEFAULT_PORT
	var humans: int = 0
	var seats: int = NetSeats.COUNT
	var phase: int = Phase.PLAYING
	var name: String = ""
	var map: StringName = &""
	## The rest is not sent: where the reply came from and when.
	var ip: String = ""
	## Milliseconds from our question to this answer, a frame or two of either side included. -1: unknown.
	var ping_ms: int = -1
	var seen_at: float = 0.0

	## Why it cannot be joined, or "".
	func get_problem() -> String:
		if protocol != NetCodec.PROTOCOL:
			return "different version (theirs %d, yours %d)" % [protocol, NetCodec.PROTOCOL]
		if not MapList.SCENES.has(map):
			return "a map this version does not have"
		return "full" if humans >= seats else ""

	## For `Net.join`. `with_port`: even if it is the usual one.
	func get_address(with_port: bool = false) -> String:
		return ip if port == Net.DEFAULT_PORT and not with_port else "%s:%d" % [ip, port]


## By "address:game port", in the order in which they were found.
var entries: Dictionary[String, Entry] = {}
## Host: the protocol number it says it has.
var protocol: int = NetCodec.PROTOCOL

var _socket: PacketPeerUDP
var _announcing: bool = false
var _base_port: int = DEFAULT_PORT
var _until_query: float = 0.0
var _asked_at: float = -1.0
## Seconds left to find a first match, or INF.
var _give_up_in: float = INF
var _found: bool = false
var _local: PackedStringArray = []


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


static func is_available() -> bool:
	return Net.is_available()


static func get_base_port() -> int:
	var port: int = CmdArgs.extra.get("discovery-port", str(DEFAULT_PORT)).to_int()
	return port if port > 0 and port + PORTS <= 65536 else DEFAULT_PORT


# --- Host ---------------------------------------------------------------------------------------

## Answers queries with what `Net` has to say. False if no port is free.
func announce() -> bool:
	if not is_available():
		return false
	_base_port = get_base_port()
	for port: int in range(_base_port, _base_port + PORTS):
		var socket: PacketPeerUDP = PacketPeerUDP.new()
		if socket.bind(port, "0.0.0.0") == OK:
			_socket = socket
			_announcing = true
			set_process(true)
			print("Net: visible on the local network (UDP port %d)" % port)
			return true
	print("Net: cannot be listed on the local network, UDP ports %d to %d are all in use" % [_base_port, _base_port + PORTS - 1])
	return false


## Null while there is no match to join, such as between two of them.
func _describe() -> Entry:
	var own: PlayerInfo = Net.roster.get(Net.seat)
	if not Net.is_host() or own == null or Net.get_map().is_empty():
		return null
	var entry: Entry = Entry.new()
	entry.protocol = protocol
	entry.port = Net.port
	entry.name = own.name
	entry.map = Net.get_map()
	entry.humans = Net.roster.values().filter(func(p: PlayerInfo) -> bool: return not p.bot).size()
	entry.phase = [Phase.WARMUP, Phase.PLAYING, Phase.RESULTS][Game.state]
	return entry


func _answer() -> void:
	var replies: int = 0
	var reply: PackedByteArray = []
	for i: int in mini(_socket.get_available_packet_count(), MAX_READ_PER_FRAME):
		var query: PackedByteArray = _socket.get_packet()
		var from: String = _socket.get_packet_ip()
		var from_port: int = _socket.get_packet_port()
		if replies >= MAX_REPLIES_PER_FRAME or not is_query(query) or not is_local_network(from) or from_port <= 0:
			continue
		if reply.is_empty():
			var entry: Entry = _describe()
			if entry == null:
				continue
			reply = pack_reply(entry)
		if _socket.set_dest_address(from, from_port) == OK:
			_socket.put_packet(reply)
			replies += 1


# --- Search -------------------------------------------------------------------------------------

## Asks now and then every second. With `give_up_sec`, `first_found(null)` comes if nothing joinable answers in that time.
func search(give_up_sec: float = INF) -> bool:
	if not is_available():
		return false
	var socket: PacketPeerUDP = PacketPeerUDP.new()
	if socket.bind(0, "0.0.0.0") != OK:
		return false
	socket.set_broadcast_enabled(true)
	_socket = socket
	_base_port = get_base_port()
	_local = IP.get_local_addresses()
	_give_up_in = give_up_sec
	set_process(true)
	_query()
	return true


## Forgets the list and asks again at once.
func refresh() -> void:
	entries.clear()
	changed.emit()
	if _socket != null:
		_query()


## This computer, the whole network, and the last address of each network we are in. Godot does not tell the netmask, so /24 is assumed;
## 255.255.255.255 covers the usual network whatever its mask.
static func get_query_targets() -> PackedStringArray:
	var targets: PackedStringArray = ["127.0.0.1", "255.255.255.255"]
	for device: Dictionary in IP.get_local_interfaces():
		for address: String in device.addresses:
			if address.count(".") != 3 or address.begins_with("127.") or not is_local_network(address):
				continue
			var last: String = address.substr(0, address.rfind(".")) + ".255"
			if not targets.has(last):
				targets.append(last)
	return targets


func _query() -> void:
	_until_query = INTERVAL_SEC
	_asked_at = _now()
	var query: PackedByteArray = pack_query()
	for target: String in get_query_targets():
		for port: int in range(_base_port, _base_port + PORTS):
			# A network that cannot be reached is no reason to stop.
			if _socket.set_dest_address(target, port) == OK:
				_socket.put_packet(query)


func _listen() -> void:
	for i: int in mini(_socket.get_available_packet_count(), MAX_READ_PER_FRAME):
		var bytes: PackedByteArray = _socket.get_packet()
		var from: String = _socket.get_packet_ip()
		# A host on this computer answers from several of its addresses: one entry.
		take(bytes, "127.0.0.1" if from.begins_with("127.") or _local.has(from) else from, _now())


## A packet that came from `ip` at `now` (seconds).
func take(bytes: PackedByteArray, ip: String, now: float) -> void:
	var entry: Entry = unpack_reply(bytes)
	if entry == null or not is_local_network(ip):
		return
	entry.ip = ip
	entry.seen_at = now
	entry.ping_ms = roundi((now - _asked_at) * 1000.0) if _asked_at >= 0.0 and now - _asked_at < INTERVAL_SEC else -1
	var key: String = "%s:%d" % [ip, entry.port]
	if not entries.has(key) and entries.size() >= MAX_ENTRIES:
		return
	var before: Entry = entries.get(key)
	if before != null and before.seen_at >= _asked_at and _asked_at >= 0.0:
		entry.ping_ms = before.ping_ms # A second answer to the same question says nothing about the time.
	entries[key] = entry
	changed.emit()
	if not _found and entry.get_problem().is_empty():
		_found = true
		first_found.emit(entry)


func expire(now: float) -> void:
	var gone: Array = entries.keys().filter(func(key: String) -> bool: return now - entries[key].seen_at > EXPIRE_SEC)
	for key: String in gone:
		entries.erase(key)
	if not gone.is_empty():
		changed.emit()


func _process(delta: float) -> void:
	if _announcing:
		_answer()
		return
	_listen()
	expire(_now())
	_until_query -= delta
	if _until_query <= 0.0:
		_query()
	_give_up_in -= delta
	if _give_up_in <= 0.0 and not _found:
		_found = true
		first_found.emit(null)


static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


# --- Packets ------------------------------------------------------------------------------------

static func pack_query() -> PackedByteArray:
	var bytes: PackedByteArray = QUERY_MAGIC.to_ascii_buffer()
	bytes.resize(QUERY_SIZE)
	return bytes


static func is_query(bytes: PackedByteArray) -> bool:
	return bytes.size() == QUERY_SIZE and bytes.slice(0, 4) == QUERY_MAGIC.to_ascii_buffer()


static func pack_reply(entry: Entry) -> PackedByteArray:
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	out.put_data(REPLY_MAGIC.to_ascii_buffer())
	out.put_u16(entry.protocol)
	out.put_u16(entry.port)
	out.put_u8(entry.humans)
	out.put_u8(entry.seats)
	out.put_u8(entry.phase)
	for text: PackedByteArray in [clean(entry.name).to_utf8_buffer(), String(entry.map).to_utf8_buffer().slice(0, MAX_MAP_BYTES)]:
		out.put_u8(text.size())
		if not text.is_empty():
			out.put_data(text)
	return out.data_array


## Null for everything that is not exactly a reply. Anybody on the network can send anything.
static func unpack_reply(bytes: PackedByteArray) -> Entry:
	if bytes.size() < MIN_REPLY or bytes.size() > MAX_REPLY or bytes.slice(0, 4) != REPLY_MAGIC.to_ascii_buffer():
		return null
	var entry: Entry = Entry.new()
	entry.protocol = bytes.decode_u16(4)
	entry.port = bytes.decode_u16(6)
	entry.humans = bytes.decode_u8(8)
	entry.seats = bytes.decode_u8(9)
	entry.phase = bytes.decode_u8(10)
	var name_size: int = bytes.decode_u8(11)
	var map_at: int = 12 + name_size
	if name_size > MAX_NAME_BYTES or map_at >= bytes.size() or entry.port == 0 or entry.seats == 0 or entry.humans > entry.seats \
			or entry.phase >= Phase.size():
		return null
	var map_size: int = bytes.decode_u8(map_at)
	if map_size > MAX_MAP_BYTES or map_at + 1 + map_size != bytes.size():
		return null
	var name_bytes: PackedByteArray = bytes.slice(12, map_at)
	var map_bytes: PackedByteArray = bytes.slice(map_at + 1)
	if not _is_utf8(name_bytes) or not Array(map_bytes).all(func(c: int) -> bool: return c == 95 or (c >= 48 and c <= 57) or (c >= 97 and c <= 122)):
		return null
	entry.name = clean(name_bytes.get_string_from_utf8())
	entry.map = StringName(map_bytes.get_string_from_ascii())
	return entry


## A name as it may be shown: `NetCodec.clean_name`, and nothing that turns the text around or breaks the line.
static func clean(text: String) -> String:
	var kept: String = ""
	for i: int in text.length():
		var c: int = text.unicode_at(i)
		if not (c < 32 or (c >= 127 and c < 160) or (c >= 0x200b and c <= 0x200f) or (c >= 0x2028 and c <= 0x202e) or (c >= 0x2060 and c <= 0x206f)):
			kept += text[i]
	return NetCodec.clean_name(kept)


## Checked by hand, because the engine prints an error for every broken character it is given. No zero byte either.
static func _is_utf8(bytes: PackedByteArray) -> bool:
	var i: int = 0
	while i < bytes.size():
		var first: int = bytes[i]
		var more: int = 0 if first < 0x80 else 1 if first >= 0xc2 and first < 0xe0 else 2 if first >= 0xe0 and first < 0xf0 \
				else 3 if first >= 0xf0 and first < 0xf5 else -1
		if first == 0 or more < 0 or i + more >= bytes.size():
			return false
		var code: int = first & (0x7f if more == 0 else 0x3f >> more)
		for k: int in range(1, more + 1):
			if bytes[i + k] & 0xc0 != 0x80:
				return false
			code = code << 6 | (bytes[i + k] & 0x3f)
		if code < [0, 0x80, 0x800, 0x10000][more] or code > 0x10ffff or (code >= 0xd800 and code < 0xe000):
			return false
		i += more + 1
	return true


## IPv4 of this computer, of a home or office network, or of a VPN of the usual kinds. A host answers nobody else.
static func is_local_network(address: String) -> bool:
	if address.count(".") != 3:
		return false
	var first: int = address.get_slice(".", 0).to_int()
	var second: int = address.get_slice(".", 1).to_int()
	return first == 127 or first == 10 or (first == 192 and second == 168) or (first == 172 and second >= 16 and second < 32) \
			or (first == 169 and second == 254) or (first == 100 and second >= 64 and second < 128)
