class_name TickCost
extends RefCounted
## What the biggest parts of a tick cost, for the performance report. `PerfRecorder` switches it `on` for one tick in `EVERY`; in all
## others the places that count here ask one question each and go on.

enum Part {
	MOVEMENT, ## Characters: moving the bodies.
	WEAPONS, ## Characters: triggers, shots, sights, recoil.
	SENSES, ## Bots: who can be seen and heard.
	DECISIONS, ## Bots: what to do next.
}

const NAMES: Array[String] = ["movement", "weapons", "bots seeing and hearing", "bots deciding"]
## Not a multiple of how often bots look about, or it would always meet the same ones.
const EVERY: int = 7

static var on: bool = false
static var usec: PackedInt64Array = [0, 0, 0, 0]
static var ticks: int = 0


static func clear() -> void:
	on = false
	usec.fill(0)
	ticks = 0


## Milliseconds per tick, by NAMES.
static func get_parts() -> Dictionary[String, float]:
	var parts: Dictionary[String, float] = {}
	for part: int in NAMES.size():
		parts[NAMES[part]] = usec[part] * 0.001 / maxi(1, ticks)
	return parts
