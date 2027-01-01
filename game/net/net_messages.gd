class_name NetMessages
extends RefCounted
## The reliable messages about a running match: who did what, who was hit, who died and came back. Each class packs itself; `unpack` gives
## null for bytes that are too short. `NetCodec` has the kinds and everything that is not about the fight.

## In place of a seat.
const NOBODY: int = 255
## No weapon has more pellets to a shot than this (`WeaponDef.pellets`).
const MOST_PELLETS: int = 16
## Of the place of a pellet: 1 / 64 m, up to 512 m from the first.
const PELLET_STEPS: float = 64.0
## No throw is faster than this, m/s. The hammer's are 12.
const FASTEST_THROW: float = 60.0


## Where one pellet of a shot went.
class Pellet:
	var end: Vector3 = Vector3.ZERO
	var victim: int = NOBODY
	var headshot: bool = false
	var hit_world: bool = false


## Something that others see or hear a character do with its weapon.
class Action:
	enum What { FIRED, SWUNG, LANDED, DRY_FIRED, RELOAD_STARTED, RELOAD_FINISHED, ROUND_EJECTED, ROUND_LOADED,
			SHOCKWAVE, TOOK_WEAPON, TOOK_ROUNDS }

	var seat: int = 0
	var what: What = What.FIRED
	## On the clock of the character's owner, like `NetState.stamp`: it is shown when the puppet gets there.
	var stamp: int = 0
	var weapon: StringName = &""
	## After it.
	var magazine: int = 0
	var reserve: int = 0
	## A reload is under way after it.
	var reloading: bool = false
	## FIRED, LANDED: what it hit. `victim` is a seat. SHOCKWAVE: `end` is its centre.
	var end: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.UP
	var victim: int = NOBODY
	var headshot: bool = false
	var hit_world: bool = false
	## FIRED: all of them for a weapon with several, else empty. Eight bytes each.
	var pellets: Array[Pellet] = []
	## ROUND_EJECTED, ROUND_LOADED.
	var slot: int = 0

	func has_shot() -> bool:
		return what == What.FIRED or what == What.LANDED or what == What.SHOCKWAVE

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.ACTION)
		out.put_u8(seat)
		out.put_u8(what)
		out.put_u32(stamp)
		out.put_u8(NetCodec.pack_weapon(weapon))
		out.put_u8(clampi(magazine, 0, 255))
		out.put_u16(clampi(reserve, 0, 65535))
		out.put_u8(int(reloading) | int(headshot) << 1 | int(hit_world) << 2)
		out.put_u8(slot)
		if has_shot():
			NetMessages.put_vector(out, end)
			out.put_8(roundi(normal.x * 127.0))
			out.put_8(roundi(normal.y * 127.0))
			out.put_8(roundi(normal.z * 127.0))
			out.put_u8(victim)
		if what == What.FIRED:
			out.put_u8(pellets.size())
			for pellet: Pellet in pellets:
				var off: Vector3 = (pellet.end - end) * PELLET_STEPS
				for part: float in [off.x, off.y, off.z]:
					out.put_16(clampi(roundi(part), -32768, 32767))
				out.put_u8(pellet.victim)
				out.put_u8(int(pellet.headshot) | int(pellet.hit_world) << 1)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Action:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 12)
		if from == null:
			return null
		var a: Action = Action.new()
		a.seat = from.get_u8()
		var number: int = from.get_u8()
		if number >= What.size():
			return null
		a.what = number as What
		a.stamp = from.get_u32()
		a.weapon = NetCodec.unpack_weapon(from.get_u8())
		a.magazine = from.get_u8()
		a.reserve = from.get_u16()
		var flags: int = from.get_u8()
		a.reloading = flags & 1 != 0
		a.headshot = flags & 2 != 0
		a.hit_world = flags & 4 != 0
		a.slot = from.get_u8()
		if a.has_shot():
			if from.get_available_bytes() < 16:
				return null
			a.end = NetMessages.get_vector(from)
			a.normal = Vector3(from.get_8(), from.get_8(), from.get_8()).normalized()
			a.victim = from.get_u8()
			if not NetCodec.is_place(a.end):
				return null
			if a.normal == Vector3.ZERO:
				a.normal = Vector3.UP
		if a.what == What.FIRED:
			if from.get_available_bytes() < 1:
				return null
			var count: int = from.get_u8()
			if count > MOST_PELLETS or from.get_available_bytes() < count * 8:
				return null
			for i: int in count:
				var pellet: Pellet = Pellet.new()
				pellet.end = a.end + Vector3(from.get_16(), from.get_16(), from.get_16()) / PELLET_STEPS
				pellet.victim = from.get_u8()
				var bits: int = from.get_u8()
				pellet.headshot = bits & 1 != 0
				pellet.hit_world = bits & 2 != 0
				a.pellets.append(pellet)
		return a


## A client to the host: my shot or swing hit somebody, as I see it.
class Claim:
	var victim: int = 0
	var life: int = 0
	var amount: float = 0.0
	var weapon: StringName = &""
	var headshot: bool = false
	## How many pellets of the shot hit them, and how many of those the head: one claim for all of them.
	var pellets: int = 1
	var heads: int = 0
	## Where on the body. Nothing needs it yet.
	var at: Vector3 = Vector3.ZERO

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.CLAIM)
		out.put_u8(victim)
		out.put_u8(life)
		out.put_float(amount)
		out.put_u8(NetCodec.pack_weapon(weapon))
		out.put_u8(int(headshot))
		out.put_u8(pellets)
		out.put_u8(heads)
		NetMessages.put_vector(out, at)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Claim:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 22)
		if from == null:
			return null
		var c: Claim = Claim.new()
		c.victim = from.get_u8()
		c.life = from.get_u8()
		c.amount = from.get_float()
		c.weapon = NetCodec.unpack_weapon(from.get_u8())
		c.headshot = from.get_u8() != 0
		c.pellets = from.get_u8()
		c.heads = from.get_u8()
		c.at = NetMessages.get_vector(from)
		return c if is_finite(c.amount) else null


## Somebody has been thrown by a shockwave: a client to the host, and the host to the machine that moves the victim, which alone can do it.
class Knock:
	var victim: int = 0
	var life: int = 0
	var by: int = NOBODY
	var weapon: StringName = &""
	var impulse: Vector3 = Vector3.ZERO

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.KNOCK)
		out.put_u8(victim)
		out.put_u8(life)
		out.put_u8(by)
		out.put_u8(NetCodec.pack_weapon(weapon))
		NetMessages.put_vector(out, impulse)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Knock:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 16)
		if from == null:
			return null
		var k: Knock = Knock.new()
		k.victim = from.get_u8()
		k.life = from.get_u8()
		k.by = from.get_u8()
		k.weapon = NetCodec.unpack_weapon(from.get_u8())
		k.impulse = NetMessages.get_vector(from)
		if not k.impulse.is_finite():
			return null
		k.impulse = k.impulse.limit_length(FASTEST_THROW)
		return k


## A client to the host: my character fell into the sea or a pit. `by`: who had thrown it there, by the clock of the machine that moved it.
class WorldDeath:
	var life: int = 0
	var by: int = NOBODY
	var weapon: StringName = &""
	var cause: StringName = &"world"

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.WORLD_DEATH)
		out.put_u8(life)
		out.put_u8(by)
		out.put_u8(NetCodec.pack_weapon(weapon))
		out.put_utf8_string(String(cause))
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> WorldDeath:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 3)
		if from == null:
			return null
		var d: WorldDeath = WorldDeath.new()
		d.life = from.get_u8()
		d.by = from.get_u8()
		d.weapon = NetCodec.unpack_weapon(from.get_u8())
		d.cause = NetCodec.get_id(from, &"world")
		return d


## The host to everybody: this hit counted.
class Damage:
	var victim: int = 0
	var life: int = 0
	var attacker: int = NOBODY
	var amount: float = 0.0
	var health_left: float = 0.0
	var headshot: bool = false

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.DAMAGE)
		out.put_u8(victim)
		out.put_u8(life)
		out.put_u8(attacker)
		out.put_float(amount)
		out.put_float(health_left)
		out.put_u8(int(headshot))
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Damage:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 12)
		if from == null:
			return null
		var d: Damage = Damage.new()
		d.victim = from.get_u8()
		d.life = from.get_u8()
		d.attacker = from.get_u8()
		d.amount = from.get_float()
		d.health_left = from.get_float()
		d.headshot = from.get_u8() != 0
		return d if is_finite(d.amount) and is_finite(d.health_left) else null


## The host to everybody. `killer` is NOBODY for a death by the world; `scores` are those after it.
class Death:
	var victim: int = 0
	var life: int = 0
	var killer: int = NOBODY
	var headshot: bool = false
	## The world finished what `killer` began: no DAMAGE has told of it.
	var fell: bool = false
	var scores: Array[int] = [0, 0]
	## A weapon, or what else it was: &"sea", &"world".
	var cause: StringName = &"world"

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.DEATH)
		out.put_u8(victim)
		out.put_u8(life)
		out.put_u8(killer)
		out.put_u8(int(headshot) | int(fell) << 1)
		out.put_u16(scores[0])
		out.put_u16(scores[1])
		out.put_utf8_string(String(cause))
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Death:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 8)
		if from == null:
			return null
		var d: Death = Death.new()
		d.victim = from.get_u8()
		d.life = from.get_u8()
		d.killer = from.get_u8()
		var flags: int = from.get_u8()
		d.headshot = flags & 1 != 0
		d.fell = flags & 2 != 0
		d.scores = [from.get_u16(), from.get_u16()]
		d.cause = NetCodec.get_id(from, &"world")
		return d


## The host to everybody: a new life begins, now and here. Also the first one of somebody who has just joined.
class Respawn:
	var seat: int = 0
	var life: int = 0
	var position: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var protection_sec: float = 0.0

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.RESPAWN)
		out.put_u8(seat)
		out.put_u8(life)
		NetMessages.put_vector(out, position)
		out.put_float(yaw)
		out.put_float(protection_sec)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Respawn:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 22)
		if from == null:
			return null
		var r: Respawn = Respawn.new()
		r.seat = from.get_u8()
		r.life = from.get_u8()
		r.position = NetMessages.get_vector(from)
		r.yaw = from.get_float()
		r.protection_sec = from.get_float()
		return r if NetCodec.is_place(r.position) and is_finite(r.yaw) and is_finite(r.protection_sec) else null


## The host: how the match stands. To somebody who has just joined, and to everybody when it is over.
class MatchNews:
	var phase: int = 0
	var time_left: float = 0.0
	var time_elapsed: float = 0.0
	var scores: Array[int] = [0, 0]

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.MATCH)
		out.put_u8(phase)
		out.put_float(time_left)
		out.put_float(time_elapsed)
		out.put_u16(scores[0])
		out.put_u16(scores[1])
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> MatchNews:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 13)
		if from == null:
			return null
		var m: MatchNews = MatchNews.new()
		m.phase = from.get_u8()
		m.time_left = from.get_float()
		m.time_elapsed = from.get_float()
		m.scores = [from.get_u16(), from.get_u16()]
		return m if m.phase < Game.MatchState.size() and is_finite(m.time_left) and is_finite(m.time_elapsed) else null


static func put_vector(out: StreamPeerBuffer, v: Vector3) -> void:
	out.put_float(v.x)
	out.put_float(v.y)
	out.put_float(v.z)


static func get_vector(from: StreamPeerBuffer) -> Vector3:
	return Vector3(from.get_float(), from.get_float(), from.get_float())
