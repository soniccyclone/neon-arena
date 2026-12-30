class_name BotTurns
extends RefCounted
## Whose turn it is to think (`PerfSwitches.bots_take_turns`): so much of the dear work of all bots fits into one tick, and what does not waits for the
## next one, first come, first served. It counts thoughts and not time, so that the same match goes the same way on every machine.

## Decisions (`BotBrain._think`) per tick. Sixteen bots make one per tick on average.
const THOUGHTS: int = 2
## Hull tries per tick on the one jump over cover that is being measured. With 12 bots were too often past the run-up when the answer came, and made a tenth
## fewer jumps on the rooftops.
const TRIES: int = 24

var _tick: int = -1
var _left: int = 0
## Somebody searches for a place or measures a jump in this tick.
var _dear: bool = false
## Bot -> the tick in which it last asked, in the order in which they came.
var _thinkers: Dictionary[int, int] = {}
var _searchers: Dictionary[int, int] = {}


## Whether a bot may decide now. If not, it asks again in the next tick.
func may_think(bot: int) -> bool:
	_begin()
	if not _is_next(_thinkers, bot, _left):
		return false
	_left -= 1
	return true


## A decision that cannot wait, an answer to what an enemy does: it is made whether there is room or not, and takes the room of another.
func think_at_once(bot: int) -> void:
	_begin()
	_thinkers.erase(bot)
	_left -= 1


## The same for one of the dear searches: a place to go to, cover, a jump. One bot per tick. Whoever is refused keeps its place in the queue only
## by asking in every tick from then on.
func may_search(bot: int) -> bool:
	_begin()
	if _dear or not _is_next(_searchers, bot, 1):
		_searchers[bot] = _tick
		return false
	_dear = true
	return true


## The same for what can as well be done some other time: only if nobody else wants to search.
func may_tidy_up() -> bool:
	_begin()
	if _dear or not _searchers.is_empty():
		return false
	_dear = true
	return true


func leave(bot: int) -> void:
	_thinkers.erase(bot)
	_searchers.erase(bot)


func _begin() -> void:
	var tick: int = Engine.get_physics_frames()
	if tick == _tick:
		return
	_tick = tick
	_left = THOUGHTS
	_dear = false
	for queue: Dictionary[int, int] in [_thinkers, _searchers]:
		for bot: int in queue.keys():
			if queue[bot] < tick - 1: # It has thought better of it.
				queue.erase(bot)


## Whether fewer than `free` are before `bot`. Puts it into the queue if not.
func _is_next(queue: Dictionary[int, int], bot: int, free: int) -> bool:
	if free > queue.size():
		queue.erase(bot)
		return true
	var before: int = 0
	for other: int in queue:
		if other == bot:
			break
		before += 1
	if before < free:
		queue.erase(bot)
		return true
	queue[bot] = _tick
	return false
