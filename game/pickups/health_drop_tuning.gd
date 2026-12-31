class_name HealthDropTuning
extends Resource
## Every number of the health that the dead leave behind (`HealthDrop`). Edit `health_drop_tuning.tres`. How near one has to come is not here: that is as
## with rounds on the ground, `PickupTuning.walk_over_reach` and `walk_over_height`.

## false: nobody ever drops health.
@export var enabled: bool = true

@export_group("Heals (of 100)")
@export var heal_small: float = 20.0
@export var heal_medium: float = 40.0
@export var heal_large: float = 75.0

@export_group("Chances per kill")
## For a victim with as many kills as deaths. What is left up to 1 is no drop at all.
@export_range(0.0, 1.0) var chance_small: float = 0.3
@export_range(0.0, 1.0) var chance_medium: float = 0.15
@export_range(0.0, 1.0) var chance_large: float = 0.05

@export_group("Kills and deaths of the victim")
## The ratio is (kills + this) / (deaths + this): 1 at the start of a match, safe with no deaths, and one early kill hardly moves it.
@export var even_start: float = 3.0
## The ratio counts up to this, and down to one divided by this. Below 4 with the pulls and chances above, small stays likelier than medium.
@export var ratio_limit: float = 3.0
## How strongly the ratio shifts the odds: the chance of a tier is multiplied by ratio ^ pull, then all three are scaled so that their sum, the chance
## of any drop, stays what it was. 0 for both = the ratio does not matter.
@export var pull_medium: float = 0.5
@export var pull_large: float = 1.0

@export_group("On the ground")
## As long as a dropped weapon.
@export var life_sec: float = 20.0
## Only so that nothing can pile up without end: more than this, and the oldest goes. A match has two or three at a time.
@export var max_drops: int = 32
## So far in front of the body, if there is room, so that it does not lie inside the dropped weapons.
@export var aside_metres: float = 0.7

@export_group("Look")
## Neither team's colour, nor that of the weapons on the ground.
@export var color_small: Color = Color(0.25, 1.0, 0.3)
@export var color_medium: Color = Color(1.0, 1.0, 1.0)
@export var color_large: Color = Color(1.0, 0.12, 0.6)
## Width and height of the cross, metres.
@export var size_small: float = 0.32
@export var size_medium: float = 0.48
@export var size_large: float = 0.7
## Times the size of the cross.
@export var halo_scale: float = 2.6
@export_range(0.0, 1.0) var halo_strength: float = 0.45


func get_heal(tier: HealthDrop.Tier) -> float:
	return [heal_small, heal_medium, heal_large][tier]


func get_color(tier: HealthDrop.Tier) -> Color:
	return [color_small, color_medium, color_large][tier]


func get_size(tier: HealthDrop.Tier) -> float:
	return [size_small, size_medium, size_large][tier]


## How well somebody is doing: 1 = even.
func get_ratio(kills: int, deaths: int) -> float:
	return clampf((kills + even_start) / maxf(0.001, deaths + even_start), 1.0 / ratio_limit, ratio_limit)


## The chance of each tier when somebody with that score is killed.
func get_chances(kills: int, deaths: int) -> PackedFloat64Array:
	var ratio: float = get_ratio(kills, deaths)
	var chances: PackedFloat64Array = [chance_small, chance_medium * pow(ratio, pull_medium), chance_large * pow(ratio, pull_large)]
	var sum: float = chances[0] + chances[1] + chances[2]
	var wanted: float = minf(1.0, chance_small + chance_medium + chance_large)
	for i: int in chances.size():
		chances[i] = chances[i] * wanted / sum if sum > 0.0 else 0.0
	return chances


## What `draw`, 0 up to 1, comes to: a tier, or -1 for nothing. `always`: something in any case, with the same odds between the tiers.
func pick(kills: int, deaths: int, draw: float, always: bool = false) -> int:
	var chances: PackedFloat64Array = get_chances(kills, deaths)
	if always:
		draw *= chances[0] + chances[1] + chances[2]
	for tier: int in chances.size():
		if draw < chances[tier]:
			return tier
		draw -= chances[tier]
	return HealthDrop.Tier.SMALL if always else -1
