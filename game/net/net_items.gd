class_name NetItems
extends RefCounted
## The weapons on the map in a net match. The host's are the real ones: pads, their clocks, and what lies on the ground. It tells the others
## about every change, and they show it (`WeaponPickup.net` is how the pickups get here).
##
## Who gets a weapon is for the host to say, or two could have the same one. For the host's own player and its bots that is at once. A client asks (ASK) and
## hears yes or no (ANSWER). A press of `use` is played on its tick all the same, and taken back if the answer is no: that
## is long before the weapon would have been ready to fire. Rounds that somebody walks over come with the answer.
## What somebody carries, and with how many rounds, is for their own machine to say, so it also tells what falls when they die (DROPS).

## Ids below are pads, in the order of their names; from here on dropped weapons.
const FIRST_DROP: int = 256
const LAST_DROP: int = 65535


## A client's weapon that the host has not answered for yet.
class Wish:
	var number: int = 0
	var life: int = 0
	var item: int = 0
	var trial: WeaponHandler.Trial


var by_id: Dictionary[int, WeaponPickup] = {}

var _session: NetSession
var _next_id: int = FIRST_DROP
## Host: the last life of each seat whose weapons are on the ground. One death leaves them once.
var _laid_down: Dictionary[int, int] = {}
## Client.
var _number: int = 0
var _wish: Wish = null
## Client: the rounds asked for, or null.
var _rounds_wish: NetItemMessages.Ask = null
var _rounds_def: WeaponDef
## Client: died before the answer to `_wish`, here, with this to the right. Only then it is known what falls.
var _died_waiting: bool = false
var _died_at: Vector3 = Vector3.ZERO
var _died_right: Vector3 = Vector3.RIGHT


func _init(session: NetSession) -> void:
	_session = session
	Net.match_message_received.connect(_on_message)


func _on_message(from_seat: int, bytes: PackedByteArray) -> void:
	var kind: int = NetCodec.get_kind(bytes)
	if Net.is_host():
		match kind:
			NetCodec.Kind.ASK: _on_ask(from_seat, NetItemMessages.Ask.unpack(bytes))
			NetCodec.Kind.DROPS: _on_drops(from_seat, NetItemMessages.Drops.unpack(bytes))
	else:
		match kind:
			NetCodec.Kind.ITEM: _on_item(NetItemMessages.Item.unpack(bytes))
			NetCodec.Kind.ITEM_GONE: _on_gone(NetItemMessages.ItemGone.unpack(bytes))
			NetCodec.Kind.ANSWER: _on_answer(NetItemMessages.Answer.unpack(bytes))


## The pads of the map, which every machine has loaded: the same numbers everywhere.
func adopt_pads() -> void:
	var pads: Array[WeaponPickup] = WeaponPickup.all.duplicate()
	pads.sort_custom(func(a: WeaponPickup, b: WeaponPickup) -> bool: return String(a.get_parent().name) < String(b.get_parent().name))
	for i: int in pads.size():
		pads[i].net_id = i
		by_id[i] = pads[i]


# --- Host ---------------------------------------------------------------------------------------

## A pickup is not as it was: taken, back, with fewer rounds, or new on the ground.
func tell(pickup: WeaponPickup) -> void:
	if not Net.is_host():
		return
	if pickup.net_id < 0:
		while by_id.has(_next_id):
			_step_id()
		pickup.net_id = _next_id
		by_id[_next_id] = pickup
		_step_id()
	Net.post(_describe(pickup))


func _step_id() -> void:
	_next_id = _next_id + 1 if _next_id < LAST_DROP else FIRST_DROP


func tell_gone(pickup: WeaponPickup) -> void:
	if not Net.is_host() or not by_id.erase(pickup.net_id):
		return
	Net.post(_pack_gone(pickup.net_id))


## Somebody has just joined.
func tell_all(to_seat: int) -> void:
	for pickup: WeaponPickup in by_id.values():
		Net.post_to(to_seat, _describe(pickup))


func _pack_gone(id: int) -> PackedByteArray:
	var gone: NetItemMessages.ItemGone = NetItemMessages.ItemGone.new()
	gone.id = id
	return gone.pack()


func _describe(pickup: WeaponPickup) -> PackedByteArray:
	var item: NetItemMessages.Item = NetItemMessages.Item.new()
	item.id = pickup.net_id
	item.weapon = pickup.def.id
	item.available = pickup.available
	item.dropped = pickup.dropped
	item.magazine = pickup.magazine
	item.reserve = pickup.reserve
	item.time_left = pickup.time_left
	var left_by: Character = pickup.get_left_by()
	if left_by != null:
		item.left_by = left_by.seat
		item.retake_left = pickup.get_retake_left()
	if pickup.dropped:
		item.position = pickup.global_position
	return item.pack()


## First come, first served. Whether they stand near enough is not asked: they know best where they are.
func _on_ask(from_seat: int, ask: NetItemMessages.Ask) -> void:
	var c: Character = _session.by_seat.get(from_seat)
	if ask == null or c == null or c.puppet == null:
		return
	var answer: NetItemMessages.Answer = NetItemMessages.Answer.new()
	answer.number = ask.number
	var pickup: WeaponPickup = by_id.get(ask.item)
	if pickup != null and pickup.available and c.alive and ask.life == c.life:
		if ask.rounds > 0:
			answer.granted = pickup.give_rounds(c, ask.rounds)
		elif not pickup.is_held_back(c):
			answer.granted = 1
			answer.magazine = pickup.magazine
			answer.reserve = pickup.reserve
			pickup.give(c)
			_lay(ask.left, c)
	Net.post_to(from_seat, answer.pack())
	if answer.granted == 0: # They have hidden it already.
		Net.post_to(from_seat, _describe(pickup) if pickup != null else _pack_gone(ask.item))


func _on_drops(from_seat: int, drops: NetItemMessages.Drops) -> void:
	var c: Character = _session.by_seat.get(from_seat)
	if drops == null or c == null or c.puppet == null or c.alive or drops.life != c.life or _laid_down.get(from_seat, -1) == c.life:
		return
	_laid_down[from_seat] = c.life
	for dropped: NetItemMessages.Dropped in drops.weapons:
		if dropped.magazine + dropped.reserve > 0 or not _uses_ammo(dropped.weapon): # As in `WeaponHandler.roll_death_drops`.
			_lay(dropped)


func _lay(what: NetItemMessages.Dropped, left_by: Character = null) -> void:
	var def: WeaponDef = WeaponDef.find(what.weapon) if not what.weapon.is_empty() else null
	if def != null:
		WeaponPickup.lay(_session, def, what.magazine, what.reserve, what.position, left_by)


func _uses_ammo(id: StringName) -> bool:
	var def: WeaponDef = WeaponDef.find(id) if not id.is_empty() else null
	return def != null and def.uses_ammo()


## Somebody leaves the match: what they hold stays, unless it is spent or everybody starts with one.
func drop_held(c: Character) -> void:
	var held: WeaponInstance = c.weapons.current
	if c.alive and held != null and not held.is_depleted() and not c.weapons.loadout.weapons.has(held.def):
		WeaponPickup.drop(c, held)


# --- Client: asking -----------------------------------------------------------------------------

## A press of `use` that is not answered yet. Until then there is nothing else to take.
func is_waiting() -> bool:
	return _wish != null


## Takes it now, as if the host had said yes, and asks.
func ask_for(c: Character, pickup: WeaponPickup) -> void:
	_wish = Wish.new()
	_wish.number = _next_number()
	_wish.life = c.life
	_wish.item = pickup.net_id
	_wish.trial = c.weapons.take_on_trial(pickup.def, pickup.magazine, pickup.reserve)
	pickup.set_hidden(true)
	var ask: NetItemMessages.Ask = NetItemMessages.Ask.new()
	ask.number = _wish.number
	ask.life = c.life
	ask.item = pickup.net_id
	var old: WeaponInstance = _wish.trial.replaced
	var at: Vector3 = WeaponPickup.find_ground(c, c.global_position)
	if old != null and at.is_finite():
		ask.left = NetItemMessages.Dropped.of(old, at)
	Net.post(ask.pack())


## Standing on rounds that fit. One question at a time.
func ask_for_rounds(c: Character, pickup: WeaponPickup) -> void:
	if _rounds_wish != null or not _session.called_in:
		return
	var held: WeaponInstance = c.weapons.get_weapon(pickup.def.id)
	var wanted: int = mini(held.get_room(), pickup.get_rounds()) if held != null else 0
	if wanted <= 0:
		return
	_rounds_wish = NetItemMessages.Ask.new()
	_rounds_wish.number = _next_number()
	_rounds_wish.life = c.life
	_rounds_wish.item = pickup.net_id
	_rounds_wish.rounds = wanted
	_rounds_def = pickup.def
	Net.post(_rounds_wish.pack())


func _next_number() -> int:
	_number = (_number + 1) & 0xff
	return _number


func _on_answer(answer: NetItemMessages.Answer) -> void:
	if answer == null:
		return
	var me: Character = _session.player
	if _rounds_wish != null and answer.number == _rounds_wish.number:
		var life: int = _rounds_wish.life
		_rounds_wish = null
		if answer.granted > 0 and me.alive and me.life == life:
			me.weapons.take_ammo(_rounds_def, answer.granted)
	elif _wish != null and answer.number == _wish.number:
		var wish: Wish = _wish
		_wish = null
		if by_id.has(wish.item):
			by_id[wish.item].set_hidden(false) # From now on as the host says.
		if me.life != wish.life:
			return # All of that is gone.
		if answer.granted == 0:
			me.weapons.undo(wish.trial)
		else:
			wish.trial.correct(answer.magazine, answer.reserve)
		if _died_waiting:
			_tell_drops(me)


## The own character has died.
func drop_all(c: Character) -> void:
	_died_at = c.global_position
	_died_right = c.global_basis.x
	_died_waiting = _wish != null
	if not _died_waiting:
		_tell_drops(c)


func _tell_drops(c: Character) -> void:
	_died_waiting = false
	var drops: NetItemMessages.Drops = NetItemMessages.Drops.new()
	drops.life = c.life
	var weapons: Array[WeaponInstance] = c.weapons.death_drops
	for i: int in weapons.size():
		var at: Vector3 = WeaponPickup.find_ground(c, _died_at, WeaponPickup.get_aside(_died_right, i, weapons.size()))
		if at.is_finite():
			drops.weapons.append(NetItemMessages.Dropped.of(weapons[i], at))
	if not drops.weapons.is_empty():
		Net.post(drops.pack())


## The own character starts another life: nothing of the last one is waited for.
func forget_wishes() -> void:
	if _wish != null and by_id.has(_wish.item):
		by_id[_wish.item].set_hidden(false)
	_wish = null
	_rounds_wish = null
	_died_waiting = false


# --- Client: what the host says -----------------------------------------------------------------

func _on_item(item: NetItemMessages.Item) -> void:
	var def: WeaponDef = WeaponDef.find(item.weapon) if item != null else null
	if def == null:
		return
	var pickup: WeaponPickup = by_id.get(item.id)
	if pickup == null:
		if not item.dropped:
			return # A pad that this map does not have.
		pickup = WeaponPickup.make_drop(_session, def, item.magazine, item.reserve, item.position)
		pickup.net_id = item.id
		by_id[item.id] = pickup
	pickup.show_state(item, _session.by_seat.get(item.left_by))


func _on_gone(gone: NetItemMessages.ItemGone) -> void:
	var pickup: WeaponPickup = by_id.get(gone.id) if gone != null else null
	if pickup != null and pickup.dropped:
		by_id.erase(gone.id)
		pickup._remove()
