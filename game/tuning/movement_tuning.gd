class_name MovementTuning
extends Resource
## Every number that shapes how a Character moves. Edit `movement.tres`, not the defaults here.
## Metres / seconds. Rule of thumb: 1 m ~ 39 classic "engine units".

@export_group("Ground speed")
@export var run_speed: float = 5.6
@export var sprint_speed: float = 9.5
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

@export_group("Slide")
## Crouching at this speed or faster, out of a sprint, starts a slide. Between run and sprint speed.
@export var slide_start_speed: float = 6.5
## The slide is over below this. A little above crouch speed, so it flows into a crouch walk.
@export var slide_end_speed: float = 3.0
## Speed lost per second on level ground, m/s². The length of a slide from speed v is
## (v² - slide_end_speed²) / (2 x slide_friction): 4.8 m in 0.76 s from a sprint.
@export var slide_friction: float = 8.5
## Speed gained per second down a slope (lost going up), times the sine of its angle. Slopes
## steeper than asin(slide_friction / slide_slope_accel), 13 degrees, speed a slide up.
@export var slide_slope_accel: float = 37.0
## A slope cannot push a slide past this. Faster speed brought into the slide is kept.
@export var slide_max_speed: float = 12.0
## The strafe keys bend the path by at most this many degrees per second.
@export var slide_steer_deg: float = 40.0
## Seconds from the end of one slide to the earliest start of the next.
@export var slide_cooldown: float = 0.6
## Letting go of crouch ends a slide, but not before this. Makes a tapped key a short slide.
@export var slide_min_time: float = 0.3
## Lower than a crouch: this is the camera dip, and also where shots start.
@export var slide_eye_height: float = 0.95
## Camera tilt while sliding. Constant, and always to the same side, so it does not rock.
@export var slide_camera_roll_deg: float = 2.5
## Tilt of the first-person weapon and arms on top of that.
@export var slide_weapon_roll_deg: float = 9.0

@export_group("Dodge")
## Metres a dodge roll covers with nothing in the way, and seconds it takes. Their ratio, the average
## speed, must stay well above `sprint_speed`, or there is no point in dodging.
@export var dodge_distance: float = 5.5
@export var dodge_time: float = 0.4
## How uneven the speed is: it falls from (1 + this) to (1 - this) times the average. 0 = constant.
@export_range(0.0, 1.0) var dodge_ease: float = 0.5
## Stamina is the only limit on rolls: they can be chained, and cancelled into one another.
@export var dodge_stamina_cost: float = 30.0
## The camera dip.
@export var dodge_eye_height: float = 0.9
## The camera leans this far towards the roll and is level again when it ends.
@export var dodge_camera_tilt_deg: float = 5.0
## Tilt of the first-person weapon and arms while they are lowered for the roll.
@export var dodge_weapon_roll_deg: float = 24.0

@export_group("Air")
@export var air_accelerate: float = 10.0
## Cap on the speed air acceleration may add along the wish direction. Small = air-strafing.
@export var air_wish_speed_cap: float = 0.76
@export var gravity: float = 20.3
## Apex of a standing jump, metres.
@export var jump_height: float = 1.15
## A jump pressed this long before landing still counts.
@export var jump_buffer_sec: float = 0.06
## Everything but a dodge roll and the flight of someone thrown stays below this, also a jump out of a roll.
@export var max_horizontal_speed: float = 14.0
@export var max_fall_speed: float = 45.0

@export_group("Knockback")
## A throw never leaves the body faster than this, horizontally, m/s. It may exceed `max_horizontal_speed`; see `CharacterMotor`.
@export var knockback_max_speed: float = 20.0
## For this long after a throw the body's own movement cannot take away the speed the throw gave it, only bend it or add to it.
## Friction and walls still do. Over once the throw has been stopped. 0 = off: movement can cancel a throw at once.
@export var knockback_hold_sec: float = 0.6
## After that, control against the throw comes back evenly over this long.
@export var knockback_fade_sec: float = 0.3
## True: a dodge roll during that time goes exactly where it is aimed, also back against the throw. False: it is bent by the throw too.
@export var knockback_dodge_escapes: bool = false
## If the world kills a thrown character within this time, whoever threw them gets the kill ...
@export var knockback_credit_sec: float = 6.0
## ... unless they have stood on the ground again for this long.
@export var knockback_recover_sec: float = 1.5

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
