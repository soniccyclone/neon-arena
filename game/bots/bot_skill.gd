class_name BotSkill
extends Resource
## One difficulty level. The three levels live in `bot_tuning.tres`.

@export_group("Awareness")
## Delay between an enemy coming into view and the bot acting on it.
@export var reaction_sec: float = 0.45
## Full view cone.
@export var fov_deg: float = 130.0
@export var sight_range: float = 70.0
@export var hear_guns_range: float = 45.0
## Running enemies only; crouched ones are silent.
@export var hear_steps_range: float = 9.0
## How long a last-known position stays interesting.
@export var memory_sec: float = 8.0

@export_group("Aim")
@export var turn_rate_deg: float = 300.0
## How eagerly the crosshair closes the remaining angle (1/s). Lower = trails moving targets more.
@export var turn_gain: float = 8.0
## Wandering aim error (1 sigma, degrees) once settled on a target.
@export var aim_error_deg: float = 1.7
## Multiplies the error at the moment a target is acquired; decays over `settle_sec`.
@export var first_error_scale: float = 2.6
@export var settle_sec: float = 0.9
## Extra error in degrees per deg/s the target moves across the view.
@export var error_per_angular_speed: float = 0.03
## Fraction of error added per metre.
@export var error_per_metre: float = 0.012
## 0..1: how much of the target's angular speed is anticipated.
@export_range(0.0, 1.0) var tracking: float = 0.6
@export_range(0.0, 1.0) var recoil_control: float = 0.5
@export_range(0.0, 1.0) var head_aim_chance: float = 0.1

@export_group("Trigger")
## Seconds of continuous fire up close.
@export var burst_near_sec: float = 1.0
## Seconds of fire per burst at long range.
@export var burst_far_sec: float = 0.3
@export var burst_pause_sec: float = 0.4
@export var pistol_interval: float = 0.32
## Chance to draw the pistol instead of reloading when the magazine runs dry in a close fight.
@export_range(0.0, 1.0) var pistol_swap_chance: float = 0.5

@export_group("Sniper rifle and pickups")
## Times the aim error, through a telescopic sight.
@export var scope_error_scale: float = 0.55
## Seconds of aiming at a target in view before the first shot.
@export var scope_settle_sec: float = 0.8
## Added to the time between shots.
@export var scope_pause_sec: float = 0.6
## Goes for a weapon on the map from this far, when there is nobody to fight.
@export var pickup_range: float = 22.0
## Chance of caring for it, drawn once each time it appears.
@export_range(0.0, 1.0) var pickup_interest: float = 0.6

@export_group("Volt rifle")
## The same three for aimed single shots through iron sights (`WeaponDef.bots_aim`).
@export var rifle_error_scale: float = 0.6
@export var rifle_settle_sec: float = 0.4
@export var rifle_pause_sec: float = 0.25

@export_group("Hammer")
## Chance of drawing it for an enemy who is close, drawn again every `BotTuning.hammer_rethink_sec`.
@export_range(0.0, 1.0) var hammer_use: float = 0.35
## Share of the hammer's reach plus `BotTuning.hammer_fear_margin` at which the bot starts to back away from an enemy with one.
@export_range(0.0, 1.0) var hammer_caution: float = 0.8

@export_group("Tactics")
## Seconds until a bot on a vantage point leaves it once it has been shot at from somewhere it does not see; half of that once an
## enemy has come close.
@export var relocate_sec: float = 2.0
## Chance that a flanker holds its fire and comes closer to an enemy who looks elsewhere, drawn once per enemy.
@export_range(0.0, 1.0) var stalk_chance: float = 0.6
## 0 = holds back, 1 = always pushes.
@export_range(0.0, 1.0) var aggression: float = 0.5
## Chance that a trip is a push into contested ground; otherwise the bot holds its own half. Bold
## bots push more, cautious ones less. The main control of how often the teams meet.
@export_range(0.0, 1.0) var push_chance: float = 0.12
## 0 = stands still to shoot, 1 = never stops strafing.
@export_range(0.0, 1.0) var dodge: float = 0.6
@export var dodge_jumps_per_sec: float = 0.08
## Chance per second of a sideways dodge roll while being hit. Needs the stamina and a clear way.
@export var dodge_rolls_per_sec: float = 0.4
## Chance of taking a jump over low cover that is shorter than the way round, drawn once per occasion.
@export_range(0.0, 1.0) var vault_use: float = 0.6
## Looks for cover below this health.
@export var retreat_health: float = 40.0
