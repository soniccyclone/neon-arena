class_name NetCodec
extends RefCounted
## Every message of a net match as bytes. The two that are sent all the time (own state, snapshot) are written into buffers that are
## used again and read into objects that exist already. Everything else is a reliable message: its first byte says which.
##
## A change to any layout needs a new PROTOCOL. The start of HELLO (kind, protocol) must stay as it is for good, and so must REFUSED:
## they are how a host tells an older or newer build why it cannot play.

const PROTOCOL: int = 6

## BATCH holds several of the others. From ACTION on they are about the running match: `NetMessages` packs them, `NetCombat` acts on them. From ITEM on
## they are about the weapons on the map: `NetItemMessages`, `NetItems`. From HEALTH_DROP on about the health that the dead leave: `NetHealth`.
enum Kind { HELLO = 1, WELCOME, LOADED, REFUSED, PLAYER, LEFT, BATCH, ACTION, CLAIM, WORLD_DEATH, DAMAGE, DEATH, RESPAWN, MATCH, KNOCK,
		ITEM, ITEM_GONE, ASK, ANSWER, DROPS, HEALTH_DROP, HEALTH_GONE, HEALTH_ASK, HEAL }

## Index = the number sent. Only ever add at the end.
const WEAPONS: Array[StringName] = [&"katana", &"pistol", &"smg", &"sniper", &"heavy_pistol", &"hammer", &"volt_rifle", &"shotgun"]
const NO_WEAPON: int = 255
const AVATARS: Array[StringName] = [&"male", &"female"]

const STATE_SIZE: int = 36
const HEADER_SIZE: int = 14
const VELOCITY_STEP: float = 0.01
const NAME_LENGTH: int = 24
const LONGEST_TEXT: int = 512
## Metres from the middle of the map. Nothing is farther away, and numbers beyond it are not worth reading.
const FARTHEST: float = 10000.0


# --- Characters ---------------------------------------------------------------------------------

static func write_state(bytes: PackedByteArray, at: int, s: NetState) -> void:
	bytes.encode_u8(at, s.seat)
	bytes.encode_u8(at + 1, s.life)
	bytes.encode_u16(at + 2, s.flags)
	bytes.encode_u32(at + 4, s.stamp)
	bytes.encode_float(at + 8, s.position.x)
	bytes.encode_float(at + 12, s.position.y)
	bytes.encode_float(at + 16, s.position.z)
	bytes.encode_u16(at + 20, _pack_angle(s.yaw))
	bytes.encode_s16(at + 22, roundi(clampf(s.pitch / PI, -1.0, 1.0) * 32767.0))
	bytes.encode_s16(at + 24, _pack_speed(s.velocity.x))
	bytes.encode_s16(at + 26, _pack_speed(s.velocity.y))
	bytes.encode_s16(at + 28, _pack_speed(s.velocity.z))
	# Rounded up: whoever is alive shows at least 1.
	bytes.encode_u8(at + 30, clampi(ceili(s.health), 0, 255))
	bytes.encode_u8(at + 31, pack_weapon(s.weapon))
	bytes.encode_u16(at + 32, _pack_angle(atan2(s.dodge_direction.x, s.dodge_direction.z)))
	bytes.encode_u16(at + 34, roundi(clampf(s.dodge_progress, 0.0, 1.0) * 65535.0))


## False if this is no sensible state.
static func read_state(bytes: PackedByteArray, at: int, s: NetState) -> bool:
	if at < 0 or bytes.size() < at + STATE_SIZE:
		return false
	s.seat = bytes.decode_u8(at)
	s.life = bytes.decode_u8(at + 1)
	s.flags = bytes.decode_u16(at + 2)
	s.stamp = bytes.decode_u32(at + 4)
	s.position = Vector3(bytes.decode_float(at + 8), bytes.decode_float(at + 12), bytes.decode_float(at + 16))
	s.yaw = _unpack_angle(bytes.decode_u16(at + 20))
	s.pitch = bytes.decode_s16(at + 22) / 32767.0 * PI
	s.velocity = Vector3(bytes.decode_s16(at + 24), bytes.decode_s16(at + 26), bytes.decode_s16(at + 28)) * VELOCITY_STEP
	s.health = bytes.decode_u8(at + 30)
	s.weapon = unpack_weapon(bytes.decode_u8(at + 31))
	var direction: float = _unpack_angle(bytes.decode_u16(at + 32))
	s.dodge_direction = Vector3(sin(direction), 0.0, cos(direction))
	s.dodge_progress = bytes.decode_u16(at + 34) / 65535.0
	return s.seat < NetSeats.COUNT and is_place(s.position)


static func is_place(at: Vector3) -> bool:
	return at.is_finite() and maxf(absf(at.x), maxf(absf(at.y), absf(at.z))) < FARTHEST


static func pack_weapon(id: StringName) -> int:
	var number: int = WEAPONS.find(id)
	return number if number >= 0 else NO_WEAPON


static func unpack_weapon(number: int) -> StringName:
	return WEAPONS[number] if number < WEAPONS.size() else &""


static func _pack_angle(angle: float) -> int:
	return roundi(fposmod(angle, TAU) / TAU * 65536.0) & 0xffff


static func _unpack_angle(value: int) -> float:
	return wrapf(value / 65536.0 * TAU, -PI, PI)


static func _pack_speed(value: float) -> int:
	return clampi(roundi(value / VELOCITY_STEP), -32767, 32767)


# --- Snapshots ----------------------------------------------------------------------------------

## The clock of the match in front of the characters. The score comes with the kills, in messages that cannot get lost.
class Header:
	## Physics tick of the host.
	var tick: int = 0
	## `Game.MatchState`.
	var phase: int = 0
	var time_left: float = 0.0
	var time_elapsed: float = 0.0
	var count: int = 0


## Returns the size of the whole snapshot.
static func get_snapshot_size(count: int) -> int:
	return HEADER_SIZE + count * STATE_SIZE


static func write_header(bytes: PackedByteArray, h: Header) -> void:
	bytes.encode_u32(0, h.tick)
	bytes.encode_u8(4, h.phase)
	bytes.encode_float(5, h.time_left)
	bytes.encode_float(9, h.time_elapsed)
	bytes.encode_u8(13, h.count)


## False if the bytes are not a whole snapshot. The characters are at `get_snapshot_size(i)`.
static func read_header(bytes: PackedByteArray, h: Header) -> bool:
	if bytes.size() < HEADER_SIZE:
		return false
	h.tick = bytes.decode_u32(0)
	h.phase = bytes.decode_u8(4)
	h.time_left = bytes.decode_float(5)
	h.time_elapsed = bytes.decode_float(9)
	h.count = bytes.decode_u8(13)
	return h.phase < Game.MatchState.size() and h.count <= NetSeats.COUNT and is_finite(h.time_left) and is_finite(h.time_elapsed) and bytes.size() == get_snapshot_size(h.count)


# --- Reliable messages --------------------------------------------------------------------------

## Who wants to play. `team` is a wish: 0, 1 or -1.
class Hello:
	var protocol: int = PROTOCOL
	var name: String = ""
	var team: int = -1
	var avatar: StringName = &"male"


## Everything a machine needs to load the match and play in it.
class Welcome:
	var seat: int = 0
	var config: MatchConfig = MatchConfig.new()
	var players: Array[PlayerInfo] = []


static func get_kind(bytes: PackedByteArray) -> int:
	return bytes[0] if not bytes.is_empty() else 0


static func pack_hello(hello: Hello) -> PackedByteArray:
	var out: StreamPeerBuffer = start(Kind.HELLO)
	out.put_u16(hello.protocol)
	out.put_utf8_string(hello.name)
	out.put_8(hello.team)
	out.put_u8(maxi(0, AVATARS.find(hello.avatar)))
	return out.data_array


## Null if it is broken. With another `protocol` than ours only that number has been read.
static func unpack_hello(bytes: PackedByteArray) -> Hello:
	var from: StreamPeerBuffer = open(bytes, 2)
	if from == null:
		return null
	var hello: Hello = Hello.new()
	hello.protocol = from.get_u16()
	if hello.protocol != PROTOCOL:
		return hello
	hello.name = clean_name(get_text(from))
	if from.get_available_bytes() < 2:
		return null
	hello.team = from.get_8()
	hello.avatar = _get_avatar(from)
	return hello


static func pack_welcome(welcome: Welcome) -> PackedByteArray:
	var out: StreamPeerBuffer = start(Kind.WELCOME)
	var config: MatchConfig = welcome.config
	out.put_u8(welcome.seat)
	out.put_utf8_string(String(config.map))
	out.put_u16(config.kill_limit)
	out.put_float(config.time_limit_sec)
	out.put_float(config.respawn_delay_sec)
	out.put_float(config.spawn_protection_sec)
	out.put_u8(config.difficulty)
	out.put_u8(welcome.players.size())
	for player: PlayerInfo in welcome.players:
		_put_player(out, player)
	return out.data_array


## Null if it is broken, or names a map that this build does not have.
static func unpack_welcome(bytes: PackedByteArray) -> Welcome:
	var from: StreamPeerBuffer = open(bytes, 1)
	if from == null:
		return null
	var welcome: Welcome = Welcome.new()
	welcome.seat = from.get_u8()
	welcome.config.map = StringName(get_text(from))
	if from.get_available_bytes() < 16 or welcome.seat >= NetSeats.COUNT or not MapList.SCENES.has(welcome.config.map):
		return null
	welcome.config.kill_limit = from.get_u16()
	welcome.config.time_limit_sec = from.get_float()
	welcome.config.respawn_delay_sec = from.get_float()
	welcome.config.spawn_protection_sec = from.get_float()
	welcome.config.difficulty = mini(from.get_u8(), MatchConfig.Difficulty.size() - 1) as MatchConfig.Difficulty
	welcome.config.bot_count = 0 # They run on the host.
	for sec: float in [welcome.config.time_limit_sec, welcome.config.respawn_delay_sec, welcome.config.spawn_protection_sec]:
		if not is_finite(sec) or sec < 0.0:
			return null
	var count: int = from.get_u8()
	if count > NetSeats.COUNT:
		return null
	for i: int in count:
		var player: PlayerInfo = _get_player(from)
		if player == null:
			return null
		welcome.players.append(player)
	return welcome


static func pack_loaded() -> PackedByteArray:
	return start(Kind.LOADED).data_array


static func pack_refused(reason: String) -> PackedByteArray:
	var out: StreamPeerBuffer = start(Kind.REFUSED)
	out.put_utf8_string(reason)
	return out.data_array


static func unpack_refused(bytes: PackedByteArray) -> String:
	var from: StreamPeerBuffer = open(bytes, 4)
	return get_text(from) if from != null else ""


static func pack_player(player: PlayerInfo) -> PackedByteArray:
	var out: StreamPeerBuffer = start(Kind.PLAYER)
	_put_player(out, player)
	return out.data_array


static func unpack_player(bytes: PackedByteArray) -> PlayerInfo:
	var from: StreamPeerBuffer = open(bytes, 1)
	return _get_player(from) if from != null else null


static func pack_left(seat: int) -> PackedByteArray:
	var out: StreamPeerBuffer = start(Kind.LEFT)
	out.put_u8(seat)
	return out.data_array


## The seat, or `NetSeats.NONE`.
static func unpack_left(bytes: PackedByteArray) -> int:
	var from: StreamPeerBuffer = open(bytes, 1)
	return from.get_u8() if from != null else NetSeats.NONE


## Everything that one tick has to say to one machine. `messages` must not be empty.
static func pack_batch(messages: Array[PackedByteArray]) -> PackedByteArray:
	if messages.size() == 1:
		return messages[0]
	var out: StreamPeerBuffer = start(Kind.BATCH)
	for message: PackedByteArray in messages:
		out.put_u16(message.size())
		out.put_data(message)
	return out.data_array


## The messages in it, in order. What is broken, and all behind it, is left out.
static func unpack_batch(bytes: PackedByteArray) -> Array[PackedByteArray]:
	var messages: Array[PackedByteArray] = []
	var at: int = 1
	while at + 2 <= bytes.size():
		var size: int = bytes.decode_u16(at)
		if size == 0 or at + 2 + size > bytes.size():
			break
		messages.append(bytes.slice(at + 2, at + 2 + size))
		at += 2 + size
	return messages


## One line, not too long, without control characters and those that turn the text around or cannot be seen.
static func clean_name(text: String) -> String:
	var kept: String = ""
	for i: int in mini(text.length(), LONGEST_TEXT):
		var c: int = text.unicode_at(i)
		if not (c < 32 or (c >= 127 and c < 160) or (c >= 0x200b and c <= 0x200f) or (c >= 0x2028 and c <= 0x202e) or (c >= 0x2060 and c <= 0x206f) or c == 0xfeff):
			kept += text[i]
	return kept.strip_edges().left(NAME_LENGTH)


static func start(kind: Kind) -> StreamPeerBuffer:
	var out: StreamPeerBuffer = StreamPeerBuffer.new()
	out.put_u8(kind)
	return out


## Behind the kind, or null if fewer than `least` bytes follow it.
static func open(bytes: PackedByteArray, least: int) -> StreamPeerBuffer:
	if bytes.size() < 1 + least:
		return null
	var from: StreamPeerBuffer = StreamPeerBuffer.new()
	from.data_array = bytes
	from.seek(1)
	return from


## Empty if it is too long or no text.
static func get_text(from: StreamPeerBuffer) -> String:
	if from.get_available_bytes() < 4:
		return ""
	var length: int = from.get_u32()
	if length <= 0 or length > mini(LONGEST_TEXT, from.get_available_bytes()):
		return ""
	var bytes: PackedByteArray = from.get_data(length)[1]
	return bytes.get_string_from_utf8() if is_utf8(bytes) else ""


## The id of a weapon or of another way to die. It ends up in the name of a file, so nothing but letters, digits and `_`.
static func get_id(from: StreamPeerBuffer, otherwise: StringName) -> StringName:
	var text: String = get_text(from)
	return StringName(text) if text.length() <= 32 and text.is_valid_ascii_identifier() else otherwise




## Checked by hand, because the engine prints an error for every broken character it is given. No zero byte either.
static func is_utf8(bytes: PackedByteArray) -> bool:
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


static func _get_avatar(from: StreamPeerBuffer) -> StringName:
	return AVATARS[mini(from.get_u8(), AVATARS.size() - 1)]


static func _put_player(out: StreamPeerBuffer, player: PlayerInfo) -> void:
	out.put_u8(player.seat)
	out.put_utf8_string(player.name)
	out.put_u8(maxi(0, AVATARS.find(player.avatar)))
	out.put_u8(int(player.bot))
	out.put_u16(player.kills)
	out.put_u16(player.deaths)
	out.put_u16(player.headshots)


static func _get_player(from: StreamPeerBuffer) -> PlayerInfo:
	if from.get_available_bytes() < 5:
		return null
	var player: PlayerInfo = PlayerInfo.new(from.get_u8(), clean_name(get_text(from)))
	if from.get_available_bytes() < 8 or player.seat >= NetSeats.COUNT:
		return null
	player.avatar = _get_avatar(from)
	player.bot = from.get_u8() != 0
	player.kills = from.get_u16()
	player.deaths = from.get_u16()
	player.headshots = from.get_u16()
	return player
