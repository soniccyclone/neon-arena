class_name BotSquad
extends RefCounted
## The bots of one team: who has which role and which lane. Small and cheap on purpose: it runs shortly after somebody spawned and
## every few seconds (`BotTuning.squad_review_sec`), whichever bot thinks first then, and only compares numbers.
##
## Roles: a share of the team is LONG and CLOSE, the rest MID. A place is filled from the bots that have just spawned, by their
## personality, so that a role lasts for a life. A weapon from the map can change it: whoever holds one that belongs to a role takes
## that role, up to one bot more than its share.
## A role that needs a weapon which is nowhere to be had on this map is not given to anybody: without rifles there is no LONG.
## In a net match the people of the team count as well: each has the role that their weapon is for, and is company in the lane they are in.
## Lanes: MID bots go where the fewest teammates are for the enemies seen there; CLOSE bots take turns on the outer lanes.

## Time for all bots of a fresh match to join before the roles are handed out.
const SETTLE_SEC: float = 0.3
## A review may wait this long for a tick in which nobody searches for anything.
const LATEST_SEC: float = 0.3
## How much a bot of each role counts as company in its lane.
const PRESENCE: Array[float] = [1.0, 0.5, 0.5]
## An enemy seen lately in a lane calls for this much of a teammate more, up to `MAX_CALLED`.
const CALL: float = 0.35
const MAX_CALLED: float = 1.0
## A lane has to be this much emptier than a bot's own before it moves over.
const MOVE_AT: float = 1.5

class Member:
	var brain: BotBrain
	## Spawned since the last review: may still be given any role.
	var fresh: bool = true
	## When it was first found without a weapon of its role, or -1.
	var unarmed_since: float = -1.0


var team: int
var members: Dictionary[int, Member] = {}

## The living people of the team. Only in a net match; a player on their own is not counted.
var _people: Array[Character] = []
var _next_review: float = 0.0
## The outer lane that the last flanker was given.
var _last_flank: int = 0
## Per role: the bot that is out beyond the line, or 0, and when the next one may set out.
var _raider: Array[int] = [0, 0, 0]
var _next_raid: Array[float] = [0.0, 0.0, 0.0]


func _init(of_team: int) -> void:
	team = of_team


## A bot starts a life: MID in the emptiest lane at once, perhaps something else at the review that follows.
func join(brain: BotBrain) -> void:
	var member: Member = Member.new()
	member.brain = brain
	members[brain.id] = member
	_find_people()
	brain.role = BotRole.Kind.MID
	brain.lane = _find_lane(member)
	_next_review = minf(_next_review, Game.time_elapsed + SETTLE_SEC)


func leave(bot: int) -> void:
	members.erase(bot)
	end_raid(bot)


## A new match: the clock starts again.
func reset() -> void:
	_raider = [0, 0, 0]
	_next_raid = [0.0, 0.0, 0.0]
	_last_flank = 0 # Or the second match with the same seed would be another one.
	_next_review = Game.time_elapsed + SETTLE_SEC


## Call it as often as you like.
func review_when_due(tuning: BotTuning, turns: BotTurns) -> void:
	if Game.time_elapsed < _next_review:
		return
	if PerfSwitches.bots_take_turns and Game.time_elapsed < _next_review + LATEST_SEC and not turns.may_tidy_up():
		return # Whoever thinks next sees to it.
	_next_review = Game.time_elapsed + tuning.squad_review_sec
	review(tuning)


func review(tuning: BotTuning) -> void:
	_find_people()
	for kind: BotRole.Kind in [BotRole.Kind.LONG, BotRole.Kind.CLOSE]:
		_fill(kind, tuning)
	for member: Member in members.values():
		member.fresh = false
	_even_out_lanes()


func count(kind: BotRole.Kind) -> int:
	var sum: int = 0
	for member: Member in members.values():
		sum += int(member.brain.role == kind)
	for c: Character in _people:
		sum += int(_get_role_of(c) == kind)
	return sum


## How many of a team this size should have the role. None in a team of one or two.
func get_share(kind: BotRole.Kind, tuning: BotTuning) -> int:
	if kind == BotRole.Kind.LONG and not _has_rifles():
		return 0
	var share: float = tuning.long_share if kind == BotRole.Kind.LONG else tuning.close_share
	return floori((members.size() + _people.size()) * share + 0.25)


## A weapon from the map is better left to a teammate who has the role for it but not the weapon.
func is_spoken_for(def: WeaponDef, by: BotBrain) -> bool:
	var kind: BotRole.Kind = BotRole.of_weapon(def)
	if kind == BotRole.Kind.MID or by.role == kind:
		return false
	for member: Member in members.values():
		if member.brain.role == kind and not BotRole.is_armed_for(kind, member.brain.character.weapons):
			return true
	return false


## The other outer lane than the last flanker's, unless many more enemies have been seen there.
func pick_flank(bot: BotBrain) -> int:
	var other: int = 0 if _last_flank != 0 else BotWorld.LANES - 1
	var called: float = bot.world.count_sightings(team, other) - bot.world.count_sightings(team, _last_flank)
	if called < 2:
		_last_flank = other
	return _last_flank


## One bot of a role at a time goes round the flank, or out to the middle for the weapon of its role, and they do not follow each other
## at once: this sets the pace of a match. The other flankers guard their own end of the outer lanes. True for the one that may go.
func may_raid(bot: BotBrain) -> bool:
	if _raider[bot.role] == 0 and Game.time_elapsed >= _next_raid[bot.role]:
		_raider[bot.role] = bot.id
		_next_raid[bot.role] = Game.time_elapsed + bot.tuning.raid_interval_sec * bot.rng.randf_range(0.7, 1.3)
	return _raider[bot.role] == bot.id


func end_raid(bot: int) -> void:
	var role: int = _raider.find(bot)
	if role >= 0:
		_raider[role] = 0


# --- Internals ----------------------------------------------------------------------------------

func _find_people() -> void:
	_people.clear()
	if not Net.is_active():
		return
	for c: Character in Game.characters:
		var info: PlayerInfo = Net.roster.get(c.seat)
		if c.team == team and c.alive and info != null and not info.bot and not members.has(c.get_instance_id()):
			_people.append(c)


static func _get_role_of(c: Character) -> BotRole.Kind:
	for kind: BotRole.Kind in [BotRole.Kind.LONG, BotRole.Kind.CLOSE]:
		if BotRole.is_armed_for(kind, c.weapons):
			return kind
	return BotRole.Kind.MID


## Somewhere on the map, or in the hands of a bot of the team, is a weapon for shooting far.
func _has_rifles() -> bool:
	for pickup: WeaponPickup in WeaponPickup.all:
		if BotRole.is_long_range(pickup.def):
			return true
	return members.values().any(func(m: Member) -> bool: return BotRole.is_armed_for(BotRole.Kind.LONG, m.brain.character.weapons))


func _fill(kind: BotRole.Kind, tuning: BotTuning) -> void:
	var share: int = get_share(kind, tuning)
	var have: int = count(kind)
	for member: Member in members.values():
		var armed: bool = BotRole.is_armed_for(kind, member.brain.character.weapons)
		if member.brain.role != kind:
			# Whoever has the weapon has the role.
			if armed and have < share + 1 and member.brain.role == BotRole.Kind.MID and members.size() > 2:
				_give(member, kind)
				have += 1
			continue
		if armed:
			member.unarmed_since = -1.0
		elif member.unarmed_since < 0.0:
			member.unarmed_since = Game.time_elapsed
		elif have > share:
			_give(member, BotRole.Kind.MID)
			have -= 1
	while have < share:
		var best: Member = null
		var best_fit: float = 0.0
		for member: Member in members.values():
			if not member.fresh or member.brain.role != BotRole.Kind.MID:
				continue
			var fit: float = member.brain.personality.get_fit(kind)
			if fit > best_fit:
				best_fit = fit
				best = member
		if best == null:
			return # Until the next one spawns.
		_give(best, kind)
		have += 1


func _give(member: Member, kind: BotRole.Kind) -> void:
	member.unarmed_since = -1.0
	end_raid(member.brain.id)
	member.brain.set_role(kind)
	member.brain.lane = pick_flank(member.brain) if kind == BotRole.Kind.CLOSE else _find_lane(member)


func _find_lane(member: Member) -> int:
	var best: int = 0
	var best_load: float = INF
	for lane: int in BotWorld.LANES:
		var load_there: float = _get_load(lane, member) + member.brain.rng.randf() * 0.5
		if load_there < best_load:
			best_load = load_there
			best = lane
	return best


## At most one bot moves over per review.
func _even_out_lanes() -> void:
	for member: Member in members.values():
		if member.brain.role != BotRole.Kind.MID or member.brain.target != null:
			continue
		var here: float = _get_load(member.brain.lane, member)
		for lane: int in BotWorld.LANES:
			if here - _get_load(lane, member) >= MOVE_AT:
				member.brain.lane = lane
				return


## Teammates in a lane besides `but`, less what the enemies seen there call for.
func _get_load(lane: int, but: Member) -> float:
	var sum: float = 0.0
	for member: Member in members.values():
		if member != but and member.brain.lane == lane:
			sum += PRESENCE[member.brain.role]
	for c: Character in _people:
		if but.brain.world.get_lane_at(c.get_global_position()) == lane:
			sum += PRESENCE[_get_role_of(c)]
	return sum - minf(MAX_CALLED, CALL * but.brain.world.count_sightings(team, lane))
