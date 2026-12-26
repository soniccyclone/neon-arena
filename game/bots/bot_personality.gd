class_name BotPersonality
extends RefCounted
## Small per-bot differences on top of the difficulty. Same seed, same character.

var aggression: float
## Multiplies the preferred fighting distance.
var range_scale: float
var reaction_scale: float
var error_scale: float
## 0..1: fondness for the katana.
var blade: float
## 0..1: lingers at good spots.
var patience: float


func _init(seed_value: int, skill: BotSkill) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	aggression = clampf(skill.aggression + rng.randf_range(-0.25, 0.25), 0.0, 1.0)
	range_scale = rng.randf_range(0.65, 1.4)
	reaction_scale = rng.randf_range(0.88, 1.15)
	error_scale = rng.randf_range(0.88, 1.15)
	blade = rng.randf()
	patience = rng.randf()
