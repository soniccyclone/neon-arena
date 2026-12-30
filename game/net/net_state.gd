class_name NetState
extends RefCounted
## What everybody needs to know of one character at one moment. The same record goes from a player's machine to the host and from
## the host to everybody. `NetCodec` packs it; `SnapshotBuffer` reads between two of them; `CharacterPuppet` shows the result.

const ALIVE: int = 1 << 0
const CROUCHING: int = 1 << 1
const SLIDING: int = 1 << 2
const DODGING: int = 1 << 3
const ON_GROUND: int = 1 << 4
const AIMING: int = 1 << 5
const PROTECTED: int = 1 << 6
const SPRINTING: int = 1 << 7

var seat: int = 0
## Goes up with every respawn (0..255, going round), so that nobody is drawn gliding from a grave to a spawn point.
var life: int = 0
var flags: int = 0
## Physics tick of the machine that moves this character. Only differences count: every machine has its own clock.
var stamp: int = 0
var position: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var pitch: float = 0.0
var velocity: Vector3 = Vector3.ZERO
var health: float = 0.0
## Id of the weapon in hand, or empty.
var weapon: StringName = &""
var dodge_direction: Vector3 = Vector3.BACK
var dodge_progress: float = 1.0


func has(flag: int) -> bool:
	return flags & flag != 0


func set_flag(flag: int, on: bool) -> void:
	flags = flags | flag if on else flags & ~flag


## Whether this is of a life after `than`. The numbers go round, so the nearer way counts.
static func is_newer_life(a: int, than: int) -> bool:
	return a != than and ((a - than) & 0xff) < 128


func copy_from(other: NetState) -> void:
	seat = other.seat
	life = other.life
	flags = other.flags
	stamp = other.stamp
	position = other.position
	yaw = other.yaw
	pitch = other.pitch
	velocity = other.velocity
	health = other.health
	weapon = other.weapon
	dodge_direction = other.dodge_direction
	dodge_progress = other.dodge_progress


## Reads a character that is moved on this machine.
func capture(c: Character, life_now: int, tick: int) -> void:
	seat = c.seat
	life = life_now & 0xff
	stamp = tick
	flags = (ALIVE if c.alive else 0) | (CROUCHING if c.crouching else 0) | (SLIDING if c.sliding else 0) \
			| (DODGING if c.dodging else 0) | (ON_GROUND if c.on_ground else 0) | (AIMING if c.weapons.aim.active else 0) \
			| (PROTECTED if c.is_spawn_protected() else 0) | (SPRINTING if c.sprinting else 0)
	position = c.global_position
	yaw = c.yaw
	pitch = c.pitch
	velocity = c.velocity
	health = c.health
	weapon = c.weapons.current.def.id if c.weapons.current != null else &""
	dodge_direction = c.dodge_direction
	dodge_progress = c.get_dodge_progress()
