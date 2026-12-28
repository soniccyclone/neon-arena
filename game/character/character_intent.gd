class_name CharacterIntent
extends RefCounted
## What a controller wants its Character to do this physics tick. Player and bots write the same
## fields. Held fields keep their value until changed; one-shot fields are cleared by the
## Character after each tick.

# --- Held ---
## x = strafe right, y = forward, relative to `yaw`. Length above 1 is clamped.
## Below about 0.25 friction wins and the character barely creeps; use 0 or something larger.
var move: Vector2 = Vector2.ZERO
## Radians. 0 looks along -Z; positive turns left (counter-clockwise from above).
var yaw: float = 0.0
## Radians. Positive looks up.
var pitch: float = 0.0
var jump: bool = false
var crouch: bool = false
var sprint: bool = false
## Trigger held. Semi-auto weapons fire on the false -> true edge, so bots must release it.
var fire: bool = false
## Iron sights, for weapons that have them.
var aim: bool = false

# --- One-shot ---
## Optional explicit trigger press, for clicks shorter than one tick.
var fire_pressed: bool = false
var reload: bool = false
## Dodge roll along `move`, or backwards without one.
var dodge: bool = false
## Weapon id to switch to, or empty.
var select_weapon: StringName = &""
var select_last: bool = false
## Take the weapon on the ground that is in reach, in exchange for the one in its slot.
var use: bool = false


## Points yaw and pitch from `from` (normally the eye) towards `to`.
func look_at_point(from: Vector3, to: Vector3) -> void:
	var d: Vector3 = to - from
	if d.length_squared() < 0.000001:
		return
	yaw = atan2(-d.x, -d.z)
	pitch = atan2(d.y, Vector2(d.x, d.z).length())


## Sets `move` so the character travels along a world direction whatever its yaw.
func move_towards(world_direction: Vector3, amount: float = 1.0) -> void:
	var local: Vector3 = Basis(Vector3.UP, -yaw) * Vector3(world_direction.x, 0.0, world_direction.z)
	move = Vector2(local.x, -local.z).normalized() * amount


## Releases everything but keeps the look direction.
func clear() -> void:
	move = Vector2.ZERO
	jump = false
	crouch = false
	sprint = false
	fire = false
	aim = false
	clear_one_shots()


func clear_one_shots() -> void:
	fire_pressed = false
	reload = false
	dodge = false
	select_weapon = &""
	select_last = false
	use = false
