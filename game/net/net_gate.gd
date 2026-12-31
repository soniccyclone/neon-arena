class_name NetGate
extends RefCounted
## Host: what one connection may ask of us. Anybody on the internet who finds the port can connect and send anything, so whoever says nothing
## sensible, too much or nothing at all is let go. It is about keeping the match running, not about fairness: nobody checks whether somebody cheats.

## Messages that a connection may have open at once, and how many more each second. A player sends 64 states and at most as many batches a
## second; after a pause of the host, such as loading a map, all that has waited meanwhile comes at once.
const MOST_MESSAGES: float = 2000.0
const MESSAGES_PER_SEC: float = 400.0
## Bytes of one message from a player. The usual ones have 10 to 300.
const LONGEST_MESSAGE: int = 4096
## Seconds to say HELLO, to load the match, and to read why it was refused.
const HELLO_SEC: float = 10.0
const LOADING_SEC: float = 120.0
const REFUSED_SEC: float = 3.0


class Guest:
	var messages: float = MOST_MESSAGES
	## Seconds until it has to have done what is next, INF while it plays.
	var patience: float = HELLO_SEC
	## Let go already: whatever still comes from it is thrown away.
	var out: bool = false
	## Has been told no. Asking again does not give it more time.
	var refused: bool = false


var _guests: Dictionary[int, Guest] = {}


func let_in(peer: int) -> void:
	_guests[peer] = Guest.new()


func forget(peer: int) -> void:
	_guests.erase(peer)


## It has so long for its next step.
func expect(peer: int, within_sec: float) -> void:
	if _guests.has(peer):
		_guests[peer].patience = within_sec


## False if it has been told already.
func refuse(peer: int) -> bool:
	if not _guests.has(peer) or _guests[peer].refused:
		return false
	_guests[peer].refused = true
	_guests[peer].patience = REFUSED_SEC
	return true


func shut_out(peer: int) -> void:
	if _guests.has(peer):
		_guests[peer].out = true


## False for a message that is not to be read. The connection is over then: `is_out`.
func may_send(peer: int, size: int) -> bool:
	var guest: Guest = _guests.get(peer)
	if guest == null: # It was here before us, as in some tests.
		return true
	guest.messages -= 1.0
	return not guest.out and guest.messages >= 0.0 and size <= LONGEST_MESSAGE


func is_out(peer: int) -> bool:
	return _guests.has(peer) and _guests[peer].out


## Time passes. Returns those whose patience is over. A pause of our own does not count against anybody.
func tick(delta: float) -> Array[int]:
	var late: Array[int] = []
	for peer: int in _guests:
		var guest: Guest = _guests[peer]
		guest.messages = minf(MOST_MESSAGES, guest.messages + MESSAGES_PER_SEC * delta)
		guest.patience -= minf(delta, 0.25)
		if guest.patience <= 0.0 and not guest.out:
			late.append(peer)
	return late
