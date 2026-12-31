class_name PerfEvents
extends RefCounted
## What has just happened in a match, for the long frames of `PerfRecorder`: spawns, deaths, shockwaves, somebody joining, and everything that is seen for the
## first time, when the driver may have to compile a shader.

enum Event { SPAWN, DEATH, SHOCKWAVE, JOINED }

const NAMES: Array[String] = ["spawn", "death", "hammer shockwave", "somebody joined"]
## An event counts for a frame this many ticks later.
const TICKS: int = 6
const MOST_MARKS: int = 4000

## What was seen for the first time in this match, "smg shot" for instance, and in which tick.
var firsts: Dictionary[StringName, int] = {}
## For slow frames and traces only: everything with its time, microseconds on the clock of `Perf.core`.
var marks: PackedStringArray = []
var marks_at: PackedFloat64Array = []
var marking: bool = false

var _ticks: PackedInt64Array = []
var _fired: Dictionary[StringName, bool] = {}
var _swung: Dictionary[StringName, bool] = {}
var _held: Dictionary[StringName, bool] = {}


func clear() -> void:
	_ticks.resize(NAMES.size())
	_ticks.fill(-1000)
	firsts.clear()
	marks.clear()
	marks_at.clear()
	_fired.clear()
	_swung.clear()
	_held.clear()


func watch(c: Character) -> void:
	if c.died.is_connected(_on_death):
		return
	c.died.connect(_on_death)
	c.respawned.connect(_on_spawn)
	c.shockwave_released.connect(_on_shockwave)
	c.fired.connect(_on_fired)
	c.melee_swung.connect(_on_swung)
	c.weapon_changed.connect(_on_weapon_changed)


func unwatch(c: Character) -> void:
	if not c.died.is_connected(_on_death):
		return
	c.died.disconnect(_on_death)
	c.respawned.disconnect(_on_spawn)
	c.shockwave_released.disconnect(_on_shockwave)
	c.fired.disconnect(_on_fired)
	c.melee_swung.disconnect(_on_swung)
	c.weapon_changed.disconnect(_on_weapon_changed)


func note(event: Event) -> void:
	_ticks[event] = Engine.get_physics_frames()
	if marking:
		_mark(NAMES[event])


func note_first(what: StringName) -> void:
	if firsts.has(what):
		return
	firsts[what] = Engine.get_physics_frames()
	if marking:
		_mark("first " + what)


func _mark(what: String) -> void:
	if marks.size() < MOST_MARKS:
		marks.append(what)
		marks_at.append(Perf.core.get_now())


## Bits by Event: what happened up to `steps` ticks and a little before now.
func get_bits(steps: int) -> int:
	var bits: int = 0
	for event: int in _ticks.size():
		if Engine.get_physics_frames() - _ticks[event] <= TICKS + steps:
			bits |= 1 << event
	return bits


## What was new just before tick `tick`.
func get_firsts(tick: int, steps: int) -> Array:
	return firsts.keys().filter(func(what: StringName) -> bool: return tick >= firsts[what] and tick - firsts[what] <= TICKS + steps).map(
			func(what: StringName) -> String: return String(what))


## In words, what was new with a star.
static func describe(bits: int, new: Array) -> String:
	var words: PackedStringArray = []
	for i: int in NAMES.size():
		if bits & (1 << i):
			words.append(NAMES[i])
	for what: String in new:
		words.append("*" + what)
	return ", ".join(words) if not words.is_empty() else "-"


func _on_spawn() -> void:
	note(Event.SPAWN)


func _on_death(_killer: Character, _weapon_id: StringName, _headshot: bool) -> void:
	note(Event.DEATH)
	note_first(&"death")


func _on_shockwave(_weapon: WeaponInstance, _centre: Vector3, _victims: Array[Character]) -> void:
	note(Event.SHOCKWAVE)


# Only the first one makes a name: these come often.

func _on_fired(weapon: WeaponInstance, _shot: ShotResult) -> void:
	if not _fired.has(weapon.def.id):
		_fired[weapon.def.id] = true
		note_first(StringName("%s shot" % weapon.def.id))


func _on_swung(weapon: WeaponInstance) -> void:
	if not _swung.has(weapon.def.id):
		_swung[weapon.def.id] = true
		note_first(StringName("%s swing" % weapon.def.id))


func _on_weapon_changed(weapon: WeaponInstance, _previous: WeaponInstance) -> void:
	if not _held.has(weapon.def.id):
		_held[weapon.def.id] = true
		note_first(StringName("%s in hand" % weapon.def.id))
