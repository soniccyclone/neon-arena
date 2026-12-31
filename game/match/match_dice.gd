class_name MatchDice
extends RefCounted
## Everything in a match that is left to chance, from one number, so that the bots play the same match again: the benchmark (`--perf-run`), the tour, `BotSim`.
## Which rounds go where, who comes back where, what bots like and when they look round. Effects and sounds roll the engine's own dice while the match runs;
## nobody plays by those.


## Before anybody is placed.
static func throw(value: int) -> void:
	seed(value)
	SpawnSelector.rng.seed = value
	HealthDrop.dice.seed = value


## The bot number `index` of the match. Before its brain enters the tree.
static func give(value: int, index: int, c: Character, brain: Node) -> void:
	brain.set(&"seed_value", value * 1000 + index + 1)
	c.weapons.seed_spread(value * 1000 + index + 1)


## Chance again, for the matches after it.
static func forget() -> void:
	randomize()
	SpawnSelector.rng.randomize()
	HealthDrop.dice.randomize()
