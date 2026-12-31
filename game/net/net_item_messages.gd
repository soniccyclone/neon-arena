class_name NetItemMessages
extends RefCounted
## The reliable messages about the weapons on the map, one class each, as in `NetMessages`. `NetItems` sends them and acts on them.

## Clocks go over the wire in hundredths of a second.
const CLOCK_STEP: float = 0.01
## Nobody carries more.
const MOST_DROPS: int = 16


## The host to everybody: how a weapon on the ground is now. Also makes a dropped one appear.
class Item:
	var id: int = 0
	var weapon: StringName = &""
	var available: bool = true
	var dropped: bool = false
	var magazine: int = 0
	var reserve: int = 0
	## Until a pad is full again, or a dropped weapon is gone.
	var time_left: float = 0.0
	## Who left it in a swap (a seat), and how long they have to wait for it.
	var left_by: int = NetMessages.NOBODY
	var retake_left: float = 0.0
	## Only of a dropped one. The pads are where the map has them.
	var position: Vector3 = Vector3.ZERO

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.ITEM)
		out.put_u16(id)
		out.put_u8(NetCodec.pack_weapon(weapon))
		out.put_u8(int(available) | int(dropped) << 1)
		NetItemMessages.put_rounds(out, magazine, reserve)
		out.put_u16(NetItemMessages.pack_clock(time_left))
		out.put_u8(left_by)
		out.put_u16(NetItemMessages.pack_clock(retake_left))
		if dropped:
			NetMessages.put_vector(out, position)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Item:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 12)
		if from == null:
			return null
		var i: Item = Item.new()
		i.id = from.get_u16()
		i.weapon = NetCodec.unpack_weapon(from.get_u8())
		var flags: int = from.get_u8()
		i.available = flags & 1 != 0
		i.dropped = flags & 2 != 0
		i.magazine = from.get_u8()
		i.reserve = from.get_u16()
		i.time_left = from.get_u16() * CLOCK_STEP
		i.left_by = from.get_u8()
		i.retake_left = from.get_u16() * CLOCK_STEP
		if i.dropped:
			if from.get_available_bytes() < 12:
				return null
			i.position = NetMessages.get_vector(from)
		return i if i.position.is_finite() and not i.weapon.is_empty() else null


## The host to everybody: a dropped weapon is not there any more.
class ItemGone:
	var id: int = 0

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.ITEM_GONE)
		out.put_u16(id)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> ItemGone:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 2)
		if from == null:
			return null
		var g: ItemGone = ItemGone.new()
		g.id = from.get_u16()
		return g


## A client to the host: I want that weapon, or rounds from it. Every one gets an ANSWER.
class Ask:
	var number: int = 0
	var life: int = 0
	var item: int = 0
	## So many rounds. 0 = the weapon itself.
	var rounds: int = 0
	## For the weapon itself: what is left in its place, and where. None if `left.weapon` is empty.
	var left: Dropped = Dropped.new()

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.ASK)
		out.put_u8(number)
		out.put_u8(life)
		out.put_u16(item)
		out.put_u16(rounds)
		if rounds == 0:
			left.put(out)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Ask:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 6)
		if from == null:
			return null
		var a: Ask = Ask.new()
		a.number = from.get_u8()
		a.life = from.get_u8()
		a.item = from.get_u16()
		a.rounds = from.get_u16()
		if a.rounds == 0:
			a.left = Dropped.read(from)
		return a if a.left != null else null


## The host to who asked.
class Answer:
	var number: int = 0
	## Rounds given; for a weapon 1. 0 = no.
	var granted: int = 0
	## What was in the weapon.
	var magazine: int = 0
	var reserve: int = 0

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.ANSWER)
		out.put_u8(number)
		out.put_u16(granted)
		NetItemMessages.put_rounds(out, magazine, reserve)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Answer:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 6)
		if from == null:
			return null
		var a: Answer = Answer.new()
		a.number = from.get_u8()
		a.granted = from.get_u16()
		a.magazine = from.get_u8()
		a.reserve = from.get_u16()
		return a


## A client to the host: my character has died, and this is what it leaves.
class Drops:
	var life: int = 0
	var weapons: Array[Dropped] = []

	func pack() -> PackedByteArray:
		var out: StreamPeerBuffer = NetCodec.start(NetCodec.Kind.DROPS)
		out.put_u8(life)
		out.put_u8(weapons.size())
		for w: Dropped in weapons:
			w.put(out)
		return out.data_array

	static func unpack(bytes: PackedByteArray) -> Drops:
		var from: StreamPeerBuffer = NetCodec.open(bytes, 2)
		if from == null:
			return null
		var d: Drops = Drops.new()
		d.life = from.get_u8()
		var count: int = from.get_u8()
		if count > MOST_DROPS:
			return null
		for i: int in count:
			var w: Dropped = Dropped.read(from)
			if w == null:
				return null
			d.weapons.append(w)
		return d


## A weapon with its rounds that is to lie at a place on the ground.
class Dropped:
	const SIZE: int = 16

	var weapon: StringName = &""
	var magazine: int = 0
	var reserve: int = 0
	var position: Vector3 = Vector3.ZERO

	static func of(w: WeaponInstance, at: Vector3) -> Dropped:
		var d: Dropped = Dropped.new()
		d.weapon = w.def.id
		d.magazine = w.magazine
		d.reserve = w.reserve
		d.position = at
		return d

	func put(out: StreamPeerBuffer) -> void:
		out.put_u8(NetCodec.pack_weapon(weapon))
		NetItemMessages.put_rounds(out, magazine, reserve)
		NetMessages.put_vector(out, position)

	static func read(from: StreamPeerBuffer) -> Dropped:
		if from.get_available_bytes() < SIZE:
			return null
		var d: Dropped = Dropped.new()
		d.weapon = NetCodec.unpack_weapon(from.get_u8())
		d.magazine = from.get_u8()
		d.reserve = from.get_u16()
		d.position = NetMessages.get_vector(from)
		return d if d.position.is_finite() else null


static func put_rounds(out: StreamPeerBuffer, magazine: int, reserve: int) -> void:
	out.put_u8(clampi(magazine, 0, 255))
	out.put_u16(clampi(reserve, 0, 65535))


static func pack_clock(sec: float) -> int:
	return clampi(ceili(sec / CLOCK_STEP), 0, 65535)
