class_name NetSeats
extends RefCounted
## The 16 places of a net match and which machine plays in them: 0..7 cyan, 8..15 amber. Kept by the host.
## In a free seat a bot plays until somebody takes it.

const PER_TEAM: int = 8
const TEAMS: int = 2
const COUNT: int = PER_TEAM * TEAMS
const NONE: int = -1

## Peer id by seat, 0 = free. The host itself is peer 1.
var _peers: PackedInt32Array = []


func _init() -> void:
	_peers.resize(COUNT)


static func team_of(seat: int) -> int:
	@warning_ignore("integer_division")
	return seat / PER_TEAM


## Gives `peer` a seat on the team it wishes for, else (or if that is full) on the one with fewer people. NONE if all are taken.
## Which one of the free seats there: the first with the lowest `rank.call(seat)`, or just the first.
func take(peer: int, wish: int = -1, rank: Callable = Callable()) -> int:
	var team: int = wish
	if wish < 0 or wish >= TEAMS:
		team = 0 if get_people(0) <= get_people(1) else 1
	for of_team: int in [team, 1 - team]:
		var best: int = NONE
		var best_rank: float = INF
		for seat: int in range(of_team * PER_TEAM, (of_team + 1) * PER_TEAM):
			if _peers[seat] != 0:
				continue
			var value: float = rank.call(seat) if rank.is_valid() else 0.0
			if value < best_rank:
				best = seat
				best_rank = value
		if best != NONE:
			_peers[best] = peer
			return best
	return NONE


## Returns the seat that is free now, or NONE.
func release(peer: int) -> int:
	var seat: int = find(peer)
	if seat != NONE:
		_peers[seat] = 0
	return seat


func find(peer: int) -> int:
	return _peers.find(peer)


## Who plays there: a peer id, 0 for nobody.
func get_peer(seat: int) -> int:
	return _peers[seat] if seat >= 0 and seat < COUNT else 0


func get_people(team: int) -> int:
	var count: int = 0
	for i: int in PER_TEAM:
		count += int(_peers[team * PER_TEAM + i] != 0)
	return count
