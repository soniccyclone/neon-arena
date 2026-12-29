class_name PadTuning
extends Resource
## Gamepad numbers that are not in the settings menu. Edit `pad.tres`. What the player can change (stick speed, dead zone,
## curve, aim assist, sprint toggle, vibration) lives in `UserSettings`.

@export_group("Sticks")
## A stick counts as fully tilted from here on: worn ones never quite reach 1.
@export_range(0.5, 1.0) var full_tilt: float = 0.95

@export_group("Triggers")
## Pulled this far a trigger is pressed, on that very tick...
@export_range(0.05, 0.95) var trigger_press: float = 0.35
## ...and let go below this. A little lower, so that a finger resting on the edge does not fire twice.
@export_range(0.0, 0.95) var trigger_release: float = 0.25

@export_group("Sprint toggle")
## With "toggle sprint" the sprint ends once the stick has not pointed forward for this long on the ground. Time in the air, in a
## slide or in a roll does not count, so hopping, strafing and dodging sideways keep it.
@export var sprint_release_sec: float = 0.15
## Sprinting needs the stick within this angle of straight ahead. On the keys the widest is 45 degrees (W with A or D).
@export_range(45.0, 85.0) var sprint_cone_deg: float = 60.0

@export_group("Aim assist")
## The view slows down over an enemy (all of the strength in the settings) and up to this far beside one (falling to nothing),
## in degrees at the hip; divided by the zoom while aiming. It never turns the view by itself.
@export var assist_margin_deg: float = 2.0
@export var assist_range: float = 70.0
## Half the width of a body, metres.
@export var assist_radius: float = 0.35

@export_group("Vibration")
## Per degree of a weapon's `recoil_pitch`, for the light (fast) and the heavy (slow) motor.
@export var fire_weak_per_recoil: float = 0.2
@export var fire_strong_per_recoil: float = 0.1
@export var fire_max: float = 0.6
@export var fire_sec: float = 0.06
## A melee hit without a shockwave.
@export var melee_weak: float = 0.3
@export var melee_sec: float = 0.08
## Damage that gives the strongest of the kicks for being hit.
@export var hurt_full_damage: float = 60.0
@export var hurt_weak: float = 0.5
@export var hurt_strong: float = 0.5
@export var hurt_sec: float = 0.14
@export var shockwave_weak: float = 0.7
@export var shockwave_strong: float = 0.9
@export var shockwave_sec: float = 0.28
