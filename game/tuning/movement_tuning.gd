class_name MovementTuning
extends Resource
## Every number that shapes how a Character moves. Edit `movement.tres`, not the defaults here.
## Metres / seconds. Rule of thumb: 1 m ~ 39 classic "engine units".

@export_group("Ground speed")
@export var run_speed: float = 5.6
@export var sprint_speed: float = 8.1
@export var crouch_speed: float = 2.4
## Ground acceleration factor (per second, multiplied by the wished speed).
@export var ground_accelerate: float = 10.0
@export var friction: float = 4.5
## Below this speed friction acts as if moving at this speed, so stops are crisp.
@export var stop_speed: float = 2.54

@export_group("Stamina")
@export var stamina_max: float = 100.0
## Per second of sprinting. Full to empty takes `stamina_max / stamina_sprint_drain` seconds.
@export var stamina_sprint_drain: float = 20.0
## Seconds after the last sprinting or spending before stamina starts to come back.
@export var stamina_refill_delay: float = 0.8
## Per second, once the delay is over.
@export var stamina_refill: float = 25.0
## After running dry, sprinting and spending stay locked until this much is back.
@export var stamina_recover_min: float = 25.0

@export_group("Air")
@export var air_accelerate: float = 10.0
## Cap on the speed air acceleration may add along the wish direction. Small = air-strafing.
@export var air_wish_speed_cap: float = 0.76
@export var gravity: float = 20.3
## Apex of a standing jump, metres.
@export var jump_height: float = 1.15
## A jump pressed this long before landing still counts.
@export var jump_buffer_sec: float = 0.06
@export var max_horizontal_speed: float = 14.0
@export var max_fall_speed: float = 45.0

@export_group("Hull")
@export var hull_radius: float = 0.38
## Hull heights also place the head hitbox (0.16 m below the top), so keep them in step with the
## avatar poses: the crouched avatar's helmet tops out at about 1.21 m.
## The crouched hull must stay below the map's standard low cover (`LOW_COVER_HEIGHT`), and the
## standing eye above it, so crouching hides you and standing lets you shoot over.
const LOW_COVER_HEIGHT: float = 1.35
@export var stand_height: float = 1.8
@export var crouch_height: float = 1.25
@export var stand_eye_height: float = 1.62
@export var crouch_eye_height: float = 1.06
@export var dead_eye_height: float = 0.35
## Seconds for the eye to travel between standing and crouched.
@export var crouch_time: float = 0.14
@export var step_height: float = 0.45
@export var max_slope_deg: float = 46.0
## How fast the view catches up after an instant step up/down (1/s).
@export var step_smooth_rate: float = 14.0

@export_group("Footsteps")
@export var footstep_distance: float = 2.3


func get_jump_velocity() -> float:
	return sqrt(2.0 * gravity * jump_height)
