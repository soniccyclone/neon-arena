class_name NetHealth
extends RefCounted
## Health that the dead leave, in a net match. The host draws what falls and where, says when it is gone, and who gets it (`HealthDrop.net` is how the
## drops get here). A client whose own character walks over one shows it as taken and healed at once and asks; the host's HEAL, which goes to everybody,
## says how much health it is, or to the one who asked that it was none.


## The host to everybody: lies there now.
class Drop:
	var id: int = 0
	var tier: HealthDrop.Tier = HealthDrop.Tier.SMALL
	var time_left: float = 0.0
	var position: Vector3 = Vector3.ZERO

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.HEALTH_DROP)
		out.put_u16(id)
		out.put_u8(tier)
		out.put_u16(NetItemMessages.pack_clock(time_left))
		NetMessages.put_vector(out, position)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Drop:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 17)
		if from == null:
			return null
		var d: Drop = Drop.new()
		d.id = from.get_u16()
		var number: int = from.get_u8()
		d.tier = mini(number, HealthDrop.Tier.LARGE) as HealthDrop.Tier
		d.time_left = from.get_u16() * NetItemMessages.CLOCK_STEP
		d.position = NetMessages.get_vector(from)
		return d if number <= HealthDrop.Tier.LARGE and d.position.is_finite() else null


## The host to everybody: not there any more.
class Gone:
	var id: int = 0

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.HEALTH_GONE)
		out.put_u16(id)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Gone:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 2)
		if from == null:
			return null
		var g: Gone = Gone.new()
		g.id = from.get_u16()
		return g


## A client to the host: my character stands on it and is hurt. Every one gets a HEAL.
class Ask:
	var id: int = 0
	var life: int = 0

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.HEALTH_ASK)
		out.put_u16(id)
		out.put_u8(life)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Ask:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 3)
		if from == null:
			return null
		var a: Ask = Ask.new()
		a.id = from.get_u16()
		a.life = from.get_u8()
		return a


## The host to everybody: somebody has taken it. With `amount` 0 only to who asked: no, and this is your health.
class Heal:
	var id: int = 0
	var seat: int = 0
	var life: int = 0
	var amount: float = 0.0
	var health_now: float = 0.0

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.HEAL)
		out.put_u16(id)
		out.put_u8(seat)
		out.put_u8(life)
		out.put_float(amount)
		out.put_float(health_now)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Heal:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 12)
		if from == null:
			return null
		var h: Heal = Heal.new()
		h.id = from.get_u16()
		h.seat = from.get_u8()
		h.life = from.get_u8()
		h.amount = from.get_float()
		h.health_now = from.get_float()
		return h if is_finite(h.amount) and is_finite(h.health_now) else null


const LAST_ID: int = 65535

var by_id: Dictionary[int, HealthDrop] = {}

var _session: NetSession
var _next_id: int = 0
## Client: shown as taken already, not answered yet.
var _asked: Dictionary[int, bool] = {}


func _init(session: NetSession) -> void:
	_session = session
	Net.match_message_received.connect(_on_message)


func _on_message(from_seat: int, bytes: PackedByteArray) -> void:
	var kind: int = NetCodec.get_kind(bytes)
	if Net.is_host():
		if kind == NetCodec.Kind.HEALTH_ASK:
			_on_ask(from_seat, Ask.unpack(bytes))
		return
	match kind:
		NetCodec.Kind.HEALTH_DROP: _on_drop(Drop.unpack(bytes))
		NetCodec.Kind.HEALTH_GONE: _on_gone(Gone.unpack(bytes))
		NetCodec.Kind.HEAL: _on_heal(Heal.unpack(bytes))


# --- Host ---------------------------------------------------------------------------------------

func tell(drop: HealthDrop) -> void:
	if not Net.is_host():
		return
	while by_id.has(_next_id):
		_next_id = (_next_id + 1) & LAST_ID
	drop.net_id = _next_id
	by_id[_next_id] = drop
	_next_id = (_next_id + 1) & LAST_ID
	Net.post(_describe(drop))


func tell_gone(drop: HealthDrop) -> void:
	if not Net.is_host() or not by_id.erase(drop.net_id):
		return
	var gone: Gone = Gone.new()
	gone.id = drop.net_id
	Net.post(gone.pack())


func tell_heal(c: Character, amount: float, drop: HealthDrop) -> void:
	if Net.is_host():
		Net.post(_pack_heal(c, amount, drop.net_id))


## Somebody has just joined.
func tell_all(to_seat: int) -> void:
	for drop: HealthDrop in by_id.values():
		Net.post_to(to_seat, _describe(drop))


func _describe(drop: HealthDrop) -> PackedByteArray:
	var d: Drop = Drop.new()
	d.id = drop.net_id
	d.tier = drop.tier
	d.time_left = drop.time_left
	d.position = drop.global_position
	return d.pack()


func _pack_heal(c: Character, amount: float, id: int) -> PackedByteArray:
	var h: Heal = Heal.new()
	h.id = id
	h.seat = c.seat
	h.life = c.life
	h.amount = amount
	h.health_now = c.health
	return h.pack()


## First come, first served. As with weapons, whether they stand near enough is not asked.
func _on_ask(from_seat: int, ask: Ask) -> void:
	var c: Character = _session.by_seat.get(from_seat)
	if ask == null or c == null or c.puppet == null:
		return
	var drop: HealthDrop = by_id.get(ask.id)
	if drop != null and c.alive and ask.life == c.life and c.health < Character.MAX_HEALTH:
		drop.give(c)
	else:
		Net.post_to(from_seat, _pack_heal(c, 0.0, ask.id))


# --- Client -------------------------------------------------------------------------------------

## Takes it now, as if the host had said yes, and asks.
func ask_for(c: Character, drop: HealthDrop) -> void:
	if not _session.called_in or _asked.has(drop.net_id):
		return
	_asked[drop.net_id] = true
	drop.set_hidden(true)
	c.heal(drop.get_heal())
	var ask: Ask = Ask.new()
	ask.id = drop.net_id
	ask.life = c.life
	Net.post(ask.pack())


func _on_drop(d: Drop) -> void:
	if d == null or by_id.has(d.id):
		return
	var drop: HealthDrop = HealthDrop.make(_session, d.tier, d.position, d.time_left)
	drop.net_id = d.id
	by_id[d.id] = drop


func _on_gone(gone: Gone) -> void:
	var drop: HealthDrop = by_id.get(gone.id) if gone != null else null
	if drop != null:
		by_id.erase(gone.id)
		drop.remove()


func _on_heal(h: Heal) -> void:
	var c: Character = _session.by_seat.get(h.seat) if h != null else null
	if c == null:
		return
	var shown: bool = c == _session.player and _asked.erase(h.id)
	if h.amount <= 0.0 and by_id.has(h.id): # It is still there.
		by_id[h.id].set_hidden(false)
	if not c.alive or c.life != h.life:
		return
	c.show_heal(0.0 if shown else h.amount, h.health_now)
	if h.amount <= 0.0:
		c.heal_refused.emit()
