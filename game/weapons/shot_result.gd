class_name ShotResult
extends RefCounted
## What a bullet or blade hit.

var from: Vector3
var end: Vector3
var normal: Vector3 = Vector3.UP
## Character struck, or null.
var victim: Character = null
var headshot: bool = false
## Struck level geometry.
var hit_world: bool = false
## One for every pellet of a weapon with several, the one in the middle first; empty for all others. The rest of this result is then the first
## pellet that hit somebody, else the one in the middle.
var pellets: Array[ShotResult] = []


## Of several pellets.
static func of_pellets(hits: Array[ShotResult]) -> ShotResult:
	var first: ShotResult = hits[0]
	for hit: ShotResult in hits:
		if hit.victim != null:
			first = hit
			break
	var shot: ShotResult = ShotResult.new()
	shot.from = first.from
	shot.end = first.end
	shot.normal = first.normal
	shot.victim = first.victim
	shot.headshot = first.headshot
	shot.hit_world = first.hit_world
	shot.pellets = hits
	return shot


## The pellets that hit that character, or this shot itself if it is a single one.
func get_hits(who: Character) -> Array[ShotResult]:
	var hits: Array[ShotResult] = []
	if pellets.is_empty():
		if victim == who:
			hits.append(self)
		return hits
	for pellet: ShotResult in pellets:
		if pellet.victim == who:
			hits.append(pellet)
	return hits


## Everybody it hit, each once.
func get_victims() -> Array[Character]:
	var victims: Array[Character] = []
	if pellets.is_empty() and victim != null:
		victims.append(victim)
	for pellet: ShotResult in pellets:
		if pellet.victim != null and not victims.has(pellet.victim):
			victims.append(pellet.victim)
	return victims


## What it does to one character, fired from a `def`: all of its pellets that hit them, or the one bullet.
func get_damage_to(who: Character, def: WeaponDef) -> float:
	var amount: float = 0.0
	for hit: ShotResult in get_hits(who):
		amount += def.get_damage_at(hit.from.distance_to(hit.end)) * (def.headshot_multiplier if hit.headshot else 1.0)
	return amount


## At least half of what hit them went to the head.
func is_headshot_on(who: Character) -> bool:
	var hits: Array[ShotResult] = get_hits(who)
	var heads: int = 0
	for hit: ShotResult in hits:
		heads += int(hit.headshot)
	return heads > 0 and heads * 2 >= hits.size()


func hit_anything() -> bool:
	return victim != null or hit_world
