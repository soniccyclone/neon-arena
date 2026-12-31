extends TestBase
## Health that the killed leave: the odds, who leaves it and where, who takes it and how much it is, how long it lies there, and bots that fetch it.

const KATANA: WeaponDef = preload("res://game/weapons/defs/katana.tres")
const SPOT: Vector3 = Vector3(0, 0, 8)
const ROLLS: int = 20000
const Tier = HealthDrop.Tier

var rules: HealthDropTuning = HealthDrop.tuning


func _exit_tree() -> void:
	HealthDrop.mode = HealthDrop.Mode.USUAL
	rules.enabled = true


func _run(characters: Array[Character], ticks: int) -> void:
	for i: int in ticks:
		step(characters, 1)
		for drop: HealthDrop in HealthDrop.all.duplicate():
			drop.tick(DT)


func _lay(tier: Tier, at: Vector3, for_sec: float = 0.0) -> HealthDrop:
	var drop: HealthDrop = HealthDrop.lay(self, tier, at, for_sec)
	drop.set_physics_process(false)
	return drop


## How many of `ROLLS` kills leave each tier, and nothing at [3].
func _roll(kills: int, deaths: int) -> Array[int]:
	var counts: Array[int] = [0, 0, 0, 0]
	for i: int in ROLLS:
		counts[posmod(rules.pick(kills, deaths, HealthDrop.dice.randf()), 4)] += 1
	return counts


# --- The odds -----------------------------------------------------------------------------------

func test_smaller_is_likelier() -> void:
	var even: Array[int] = _roll(5, 5)
	check(even[0] > even[1] and even[1] > even[2] and even[2] > 0, "small, medium, large: %s" % [even])
	check(even[3] > 0, "and only by chance: nothing in %d of %d" % [even[3], ROLLS])
	check_near(even[0] / float(ROLLS), rules.chance_small, 0.015, "small")
	check_near(even[1] / float(ROLLS), rules.chance_medium, 0.015, "medium")
	check_near(even[2] / float(ROLLS), rules.chance_large, 0.01, "large")
	for score: Vector2i in [Vector2i(0, 20), Vector2i(0, 0), Vector2i(9, 3), Vector2i(40, 0)]:
		var chances: PackedFloat64Array = rules.get_chances(score.x, score.y)
		check(chances[0] > chances[1] and chances[1] > chances[2] and chances[2] > 0.0, "whatever the score, %s: %s" % [score, chances])
		check_near(chances[0] + chances[1] + chances[2], rules.chance_small + rules.chance_medium + rules.chance_large, 0.0001, "with the same chance of anything")


func test_who_does_well_leaves_better_health() -> void:
	var bad: Array[int] = _roll(2, 12)
	var even: Array[int] = _roll(7, 7)
	var good: Array[int] = _roll(20, 4)
	check(good[2] > even[2] * 1.5 and even[2] > bad[2] * 1.5, "large ones at 2:12, 7:7 and 20:4: %d, %d, %d" % [bad[2], even[2], good[2]])
	check(good[1] > even[1] and even[1] > bad[1], "medium ones: %d, %d, %d" % [bad[1], even[1], good[1]])


func test_the_first_kills_do_not_count_for_much() -> void:
	check(rules.get_ratio(0, 0) == 1.0, "even at the start")
	check(rules.get_ratio(1, 1) == 1.0, "one kill, and then killed")
	check(rules.get_ratio(1, 0) < 1.5 and rules.get_ratio(1, 0) < rules.get_ratio(10, 0), "one kill without a death is not ten")
	check(rules.get_ratio(500, 0) == rules.ratio_limit and is_equal_approx(rules.get_ratio(0, 500), 1.0 / rules.ratio_limit), "and there is a limit both ways")


# --- Dying --------------------------------------------------------------------------------------

## Real kills: every tier comes up, and the odds are drawn with the victim's score, not the killer's.
func test_a_kill_can_leave_each_tier() -> void:
	var killer: Character = spawn(Vector3(0, 0, 16))
	var victim: Character = spawn(SPOT, 1)
	var seen: Dictionary[int, int] = {}
	for i: int in 300:
		victim.kills = 30
		victim.deaths = 2
		victim.respawn(Transform3D(Basis.IDENTITY, SPOT))
		victim.kill(killer)
		for drop: HealthDrop in HealthDrop.all:
			seen[drop.tier] = seen.get(drop.tier, 0) + 1
			check(drop.get_heal() == rules.get_heal(drop.tier) and drop.time_left == rules.life_sec, "as the numbers say")
		HealthDrop.remove_all()
	check(seen.has(Tier.SMALL) and seen.has(Tier.MEDIUM) and seen.has(Tier.LARGE), "all three: %s" % seen)
	var kills: int = seen.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	check(kills > 100 and kills < 200, "about every second kill: %d of 300" % kills)


func test_only_a_kill_leaves_something() -> void:
	HealthDrop.mode = HealthDrop.Mode.LARGE
	var c: Character = spawn(SPOT)
	var friend: Character = spawn(Vector3(6, 0, 8))
	for killer: Character in [null, c, friend]:
		c.respawn(Transform3D(Basis.IDENTITY, SPOT))
		c.kill(killer)
		check(HealthDrop.all.is_empty(), "nothing without an enemy who did it")
	c.respawn(Transform3D(Basis.IDENTITY, SPOT))
	c.kill(spawn(Vector3(0, 0, 16), 1))
	check(HealthDrop.all.size() == 1 and HealthDrop.all[0].tier == Tier.LARGE, "but an enemy's kill does")


func test_the_switch() -> void:
	var killer: Character = spawn(Vector3(0, 0, 16), 1)
	var c: Character = spawn(SPOT)
	rules.enabled = false
	for i: int in 50:
		c.respawn(Transform3D(Basis.IDENTITY, SPOT))
		c.kill(killer)
	check(HealthDrop.all.is_empty(), "off is off")


func test_it_lies_on_the_ground() -> void:
	HealthDrop.mode = HealthDrop.Mode.SMALL
	var killer: Character = spawn(Vector3(0, 0, 16), 1)
	var c: Character = spawn(SPOT)
	c.global_position = SPOT + Vector3.UP * 6.0
	c.kill(killer)
	check(HealthDrop.all.size() == 1, "killed in a jump")
	check_near(HealthDrop.all[0].global_position.y, 0.0, 0.05, "on the ground below")
	HealthDrop.remove_all()
	c.respawn(Transform3D(Basis.IDENTITY, SPOT))
	c.global_position = Vector3(4000, 5, 0)
	c.kill(killer)
	check(HealthDrop.all.is_empty(), "with no ground there is nothing")
	var old: float = KillZone.drop_level
	KillZone.drop_level = 3.0
	c.respawn(Transform3D(Basis.IDENTITY, SPOT))
	c.kill(killer)
	check(HealthDrop.all.is_empty(), "nor on ground so low that nobody gets there alive")
	KillZone.drop_level = old


# --- Taking -------------------------------------------------------------------------------------

func test_heals_whoever_is_hurt() -> void:
	for tier: Tier in [Tier.SMALL, Tier.MEDIUM, Tier.LARGE]:
		var c: Character = spawn(SPOT, tier % 2)
		c.health = 10.0
		_lay(tier, SPOT)
		_run([c], 1)
		check_near(c.health, 10.0 + rules.get_heal(tier), 0.001, "tier %d" % tier)
		check(HealthDrop.all.is_empty(), "and it is gone")
		c.free()
	check(rules.heal_small < rules.heal_medium and rules.heal_medium < rules.heal_large, "each is more than the last")


func test_full_health_leaves_it() -> void:
	var c: Character = spawn(SPOT)
	var drop: HealthDrop = _lay(Tier.LARGE, SPOT)
	_run([c], 20)
	check(drop.available and c.health == Character.MAX_HEALTH, "not taken for nothing")
	c.health = 95.0
	_run([c], 1)
	check(not drop.available and c.health == Character.MAX_HEALTH, "never above full health")
	c.kill()
	c.health = 0.0
	drop = _lay(Tier.LARGE, SPOT)
	_run([c], 5)
	check(drop.available and not c.alive, "and not by the dead")


func test_reach_is_that_of_rounds() -> void:
	var reach: PickupTuning = WeaponPickup.TUNING
	var c: Character = spawn(SPOT)
	c.health = 50.0
	var drop: HealthDrop = _lay(Tier.SMALL, SPOT + Vector3(reach.walk_over_reach + 0.05, 0, 0))
	drop.tick(DT)
	check(drop.available, "just out of reach")
	drop.global_position = SPOT + Vector3(reach.walk_over_reach - 0.05, 0, 0)
	drop.tick(DT)
	check(not drop.available, "just within")


func test_goes_away() -> void:
	var c: Character = spawn(Vector3(0, 0, 16))
	var drop: HealthDrop = _lay(Tier.SMALL, SPOT, rules.life_sec)
	_run([c], seconds(rules.life_sec) - 2)
	check(drop.available, "still there just before its time")
	_run([c], 3)
	check(HealthDrop.all.is_empty(), "gone after %.0f s" % rules.life_sec)
	var first: HealthDrop = _lay(Tier.SMALL, SPOT)
	for i: int in rules.max_drops:
		_lay(Tier.SMALL, SPOT)
	check(HealthDrop.all.size() == rules.max_drops and not first.available, "too many, and the oldest goes")


## On real ticks: whoever walks up gets it at the same place, watched by the script or in C++.
func test_script_and_cpp_give_it_at_the_same_place() -> void:
	var usual: bool = PerfSwitches.native_pickups
	var places: Array[Vector3] = []
	var lasted: Array[int] = []
	for on: bool in [true, false]:
		PerfSwitches.turn("native_pickups", on)
		var c: Character = spawn(Vector3(0, 0, 14))
		c.health = 30.0
		var drop: HealthDrop = HealthDrop.lay(self, Tier.MEDIUM, SPOT, 60.0)
		check((drop._watch != null) == (on and Native.is_available() and PerfSwitches.native_motor), "watched as switched")
		c.set_physics_process(true)
		for i: int in seconds(3.0):
			c.intent.move = Vector2(0, 1)
			await get_tree().physics_frame
			if not is_instance_valid(drop) or not drop.available:
				break
		check_near(c.health, 30.0 + rules.heal_medium, 0.001, "healed")
		places.append(c.global_position)
		c.free()
		drop = HealthDrop.lay(self, Tier.SMALL, SPOT, 0.5)
		var ticks: int = 0
		while is_instance_valid(drop) and drop.available and ticks < 100:
			await get_tree().physics_frame
			ticks += 1
		lasted.append(ticks)
	check(places[0] == places[1], "the same: %s" % [places])
	check(lasted[0] == lasted[1] and absi(lasted[0] - 32) <= 1, "and the same time: %s" % [lasted])
	PerfSwitches.turn("native_pickups", usual)


func test_looks() -> void:
	var widths: Array[float] = []
	var colors: Dictionary = {}
	for tier: Tier in [Tier.SMALL, Tier.MEDIUM, Tier.LARGE]:
		var drop: HealthDrop = _lay(tier, SPOT)
		var cross: MeshInstance3D = drop._look.get_child(0) as MeshInstance3D
		widths.append(cross.mesh.get_aabb().size.x)
		check(cross.mesh.get_surface_count() == 2, "a neon cross in a dark one")
		colors[(cross.get_surface_override_material(1) as StandardMaterial3D).albedo_color] = true
	check(widths[1] > widths[0] * 1.3 and widths[2] > widths[1] * 1.3, "each clearly larger: %s" % [widths])
	check(colors.size() == 3, "and in a colour of its own")


# --- Bots ---------------------------------------------------------------------------------------

func _bot(at: Vector3, team: int = 0) -> BotBrain:
	var bot: Character = spawn(at, team)
	var brain: BotBrain = BotBrain.new()
	bot.add_child(brain)
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain.set_physics_process(false)
	return brain


func test_a_hurt_bot_fetches_it() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.start_match()
	var brain: BotBrain = await _bot(Vector3(-16, 0, 6))
	var other: BotBrain = await _bot(Vector3(-14, 0, 6))
	var bot: Character = brain.character
	check(brain._heal.score() == 0.0, "nothing there")
	var drop: HealthDrop = HealthDrop.lay(self, Tier.MEDIUM, Vector3(-16, 0, 13), 0.0)
	check(brain._heal.score() == 0.0, "not while it is well")
	bot.health = 30.0
	other.character.health = 30.0
	check(brain._heal.score() > 0.0, "hurt: goes there")
	brain._last_hurt = brain.now
	check(brain._heal.score() == 0.0, "but not right after a hit")
	brain._last_hurt = -100.0
	drop.global_position.z = 6.0 + brain.tuning.heal_range + 1.0
	check(brain._heal.score() == 0.0, "nor if it is far away")
	drop.global_position.z = 13.0
	brain._heal.score()
	brain._heal.think()
	check(other._heal.score() == 0.0, "a teammate leaves it to them")
	brain.set_physics_process(true)
	bot.set_physics_process(true)
	for i: int in seconds(6.0):
		await get_tree().physics_frame
		if bot.health > 30.0:
			break
	check_near(bot.health, 30.0 + rules.heal_medium, 0.001, "and has it")
	check(HealthDrop.all.is_empty(), "so it is gone")


# --- Console ------------------------------------------------------------------------------------

func test_notice() -> void:
	var c: Character = spawn(SPOT)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	await get_tree().process_frame
	c.health = 50.0
	_lay(Tier.SMALL, SPOT)
	_run([c], 1)
	var notice: PickupNotice = rig.hud.pickup_notice
	check(notice.is_showing() and notice.text == "+20" and notice.detail == "HEALTH", "the HUD says so: %s %s" % [notice.text, notice.detail])
	await get_tree().process_frame
