class_name BotTuning
extends Resource
## All bot numbers. Edit `bot_tuning.tres`; the per-difficulty values are its three BotSkill parts.

@export var easy: BotSkill
@export var normal: BotSkill
@export var hard: BotSkill

@export_group("Timing (seconds)")
@export var sense_interval: float = 0.11
@export var think_interval: float = 0.2

@export_group("Movement")
@export var sprint_min_distance: float = 7.0
## Roaming and hunting bots stop sprinting at this share of their stamina, which leaves the rest for
## running to cover or charging, and start again at the second.
@export var stamina_reserve: float = 0.4
@export var stamina_resume: float = 0.9
@export var separation_radius: float = 1.6
## Wants to move but travelled less than `stuck_distance` in this time = stuck.
@export var stuck_sec: float = 0.6
@export var stuck_distance: float = 0.45
@export var look_turn_rate_deg: float = 260.0

@export_group("Jumping over cover")
## Bots jump at anything up to `MovementTuning.jump_height` minus this: 1.45 m with a jump of 1.5 m.
@export var vault_margin: float = 0.05
## Only if the way round is this much longer, metres.
@export var vault_min_saving: float = 0.6
## Looks this far ahead, to the point behind the obstacle where the path is met again.
@export var vault_range: float = 12.0

@export_group("Fighting")
@export var near_range: float = 9.0
@export var far_range: float = 24.0
@export var preferred_range: float = 12.0
## Farther than this only bold bots close in; the others shoot from where they are.
@export var advance_range: float = 100.0
## The katana may come out below this; up to 1.7 x for blade-loving bots behind a distracted enemy.
@export var katana_range: float = 5.0
@export var katana_give_up_range: float = 9.0
@export var cover_search_radius: float = 20.0
@export var cover_cooldown_sec: float = 8.0

@export_group("Sniper rifle and pickups")
## Draws the rifle for enemies beyond the first distance and puts it away for those within the second.
@export var scope_min_range: float = 14.0
@export var scope_give_up_range: float = 8.0
## Backs off from enemies nearer than this while holding it.
@export var scope_preferred_range: float = 20.0
## Times `sight_range` while holding it.
@export var scope_sight_scale: float = 1.1
## Dropped weapons are only fetched from this near.
@export var dropped_pickup_range: float = 5.0
## Goes for rounds once a gun has less than this share of what it can hold.
@export_range(0.0, 1.0) var restock_below: float = 0.4

@export_group("Volt rifle")
## Draws it for enemies beyond the first distance and puts it away for those within the second.
@export var rifle_min_range: float = 8.0
@export var rifle_give_up_range: float = 5.0
## Used in place of `preferred_range` while holding it.
@export var rifle_preferred_range: float = 16.0
## Breaks off loading single rounds to shoot with this many in the magazine, or with any at an enemy nearer than `near_range`.
@export var rifle_enough_rounds: int = 4

@export_group("Pistol from the map")
## Draws it before the machine gun for enemies between the first and the last distance; once it is out, it stays down to the second.
@export var sidearm_min_range: float = 9.0
@export var sidearm_give_up_range: float = 6.0
@export var sidearm_max_range: float = 45.0

@export_group("Hammer")
## May draw it for an enemy this near, and puts it away for one beyond the second distance.
@export var hammer_range: float = 7.0
@export var hammer_give_up_range: float = 9.0
## The same for one who looks elsewhere.
@export var hammer_ambush_range: float = 12.0
@export var hammer_rethink_sec: float = 2.0
## Charging for this long without getting within reach: smash as soon as the shockwave will do, then back to a gun.
@export var hammer_patience_sec: float = 1.6
## Counts on the shockwave up to this share of its radius.
@export_range(0.0, 1.0) var hammer_wave_share: float = 0.7
## Keeps this much further than the shockwave reaches from enemies with one in their hands, all of it times `BotSkill.hammer_caution`.
@export var hammer_fear_margin: float = 1.15

@export_group("Roaming")
@export var roam_min_distance: float = 10.0
@export var roam_max_distance: float = 45.0
## Longest watch kept at a point it has reached, for the most patient bot.
@export var roam_linger_sec: float = 1.8
## Where holding bots stand: 0 = own spawn, 0.5 = midfield.
@export var hold_depth_min: float = 0.14
@export var hold_depth_max: float = 0.4
## How strongly teammates' sightings in the same lane attract roaming bots.
@export var sighting_pull: float = 1.6
## Lost enemies are followed up to this far. Beyond it bots let them go, unless they were just hit.
@export var chase_range: float = 60.0
## Enemies that were only heard are chased up to this far; beyond it bots keep to their lane.
@export var chase_sound_range: float = 20.0
## How strongly bots stick to their lane when choosing where to go.
@export var lane_discipline: float = 2.2
## Seconds a teammate's sighting attracts others.
@export var sighting_sec: float = 12.0


func get_skill(difficulty: MatchConfig.Difficulty) -> BotSkill:
	match difficulty:
		MatchConfig.Difficulty.EASY: return easy
		MatchConfig.Difficulty.HARD: return hard
	return normal
