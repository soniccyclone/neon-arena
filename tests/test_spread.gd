extends TestBase
## The cone of every gun, and the machine gun at a distance (ticket #99): its falloff, and aiming, which tightens the resting cone more than what
## spraying adds to it.

const SMG: WeaponDef = preload("res://game/weapons/defs/smg.tres")
## All that spray as before ticket #99. A weapon with an `aim_bloom_scale` of its own does not belong here.
const OTHERS: Array[StringName] = [&"pistol", &"heavy_pistol", &"sniper", &"volt_rifle", &"katana", &"hammer"]
## Pose, shots, degrees at the hip, degrees in the sights.
const MASTER: Dictionary[StringName, Array] = {
	&"pistol": [["standing", 0, 0.25, 0.1], ["standing", 3, 1.9, 0.76], ["standing", 20, 2.75, 1.1],
		["airborne", 0, 1.75, 0.7], ["airborne", 3, 3.4, 1.36], ["airborne", 20, 4.25, 1.7],
		["crouched", 0, 0.15, 0.06], ["crouched", 3, 1.14, 0.456], ["crouched", 20, 1.65, 0.66]],
	&"heavy_pistol": [["standing", 0, 0.25, 0.1], ["standing", 3, 1.9, 0.76], ["standing", 20, 2.75, 1.1],
		["airborne", 0, 1.75, 0.7], ["airborne", 3, 3.4, 1.36], ["airborne", 20, 4.25, 1.7],
		["crouched", 0, 0.15, 0.06], ["crouched", 3, 1.14, 0.456], ["crouched", 20, 1.65, 0.66]],
	&"sniper": [["standing", 0, 4.0, 0.0], ["standing", 20, 4.0, 0.0], ["airborne", 0, 6.5, 0.6],
		["airborne", 20, 6.5, 0.6], ["crouched", 0, 2.6, 0.0], ["crouched", 20, 2.6, 0.0]],
	&"volt_rifle": [["standing", 0, 0.6, 0.0], ["standing", 20, 0.6, 0.0], ["airborne", 0, 1.1, 0.3],
		["airborne", 20, 1.1, 0.3], ["crouched", 0, 0.39, 0.0], ["crouched", 20, 0.39, 0.0]],
}
const POSES: Array[String] = ["standing", "moving", "airborne", "crouched"]


## The cone as computed before ticket #99, step by step in the same order, so that the results can be the same to the last bit.
func _old_cone(c: Character, bloom: float, progress: float) -> float:
	var def: WeaponDef = c.weapons.current.def
	if def.kind == WeaponDef.Kind.MELEE:
		return 0.0
	var pace: float = clampf(c.get_horizontal_speed() / c.tuning.run_speed, 0.0, 1.5)
	var spread: float = def.spread_base + bloom + def.spread_moving * pace
	var aimed: float = def.aim_spread_moving * pace
	if not c.is_on_floor():
		spread += def.spread_airborne
		aimed += def.aim_spread_airborne
	elif c.crouching and not c.sliding and not c.dodging:
		spread *= def.spread_crouch_scale
		aimed *= def.spread_crouch_scale
	return lerpf(spread, spread * def.aim_spread_scale + aimed, progress)


func _pose(c: Character, pose: String) -> void:
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 12)))
	c.intent.crouch = false
	c.intent.move = Vector2.ZERO
	c.intent.jump = false
	step([c], 4)
	c.intent.crouch = pose == "crouched"
	c.intent.move = Vector2(0, 1) if pose == "moving" else Vector2.ZERO
	c.intent.jump = pose == "airborne"
	step([c], 12)
	check(c.is_on_floor() == (pose != "airborne") and c.crouching == (pose == "crouched") and (c.get_horizontal_speed() > 2.0) == (pose == "moving"), pose)


## So many shots with no time between them.
func _shoot(c: Character, shots: int) -> void:
	c.weapons._shot_spread = 0.0
	for i: int in shots:
		c.weapons.current.magazine = 10
		c.weapons._shoot()


## Calls `look` with the shots, the pose and the progress of the sights, for all of them.
func _go_through(c: Character, id: StringName, look: Callable) -> void:
	for pose: String in POSES:
		_pose(c, pose)
		c.weapons.equip(id)
		for shots: int in ([0, 5, 20] if c.weapons.current.def.kind == WeaponDef.Kind.HITSCAN else [0]):
			_shoot(c, shots)
			for progress: float in [0.0, 0.4, 1.0]:
				c.weapons.aim.weapon = c.weapons.current.def
				c.weapons.aim.progress = progress
				look.call(shots, pose, progress)


func _give(c: Character, id: StringName) -> void:
	var def: WeaponDef = WeaponDef.find(id)
	var loadout: LoadoutDef = LoadoutDef.new()
	loadout.weapons = [def]
	loadout.starting_weapon = id
	c.weapons.loadout = loadout


func test_every_other_weapon_spreads_as_before_to_the_last_bit() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	for id: StringName in OTHERS:
		_give(c, id)
		check(WeaponDef.find(id).aim_bloom_scale < 0.0, "%s: aiming scales its whole cone" % id)
		_go_through(c, id, func(shots: int, pose: String, progress: float) -> void:
			check(c.weapons.current.def.id == id, "%s in hand" % id)
			var now: float = c.weapons.get_spread_deg()
			var before: float = _old_cone(c, c.weapons._shot_spread, progress)
			check(now == before, "%s, %s, %d shots, sights %.1f: %.17f, before %.17f" % [id, pose, shots, progress, now, before]))
	check(WeaponDef.new().aim_bloom_scale < 0.0, "and so does a new weapon by default")


## Written down from the game before ticket #99, so that the formula above is not all there is to go by.
func test_cones_in_numbers() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	for id: StringName in MASTER:
		_give(c, id)
		for row: Array in MASTER[id]:
			_pose(c, row[0])
			_shoot(c, row[1])
			var degrees: Array[float] = []
			for progress: float in [0.0, 1.0]:
				c.weapons.aim.weapon = c.weapons.current.def
				c.weapons.aim.progress = progress
				degrees.append(c.weapons.get_spread_deg())
			check_near(degrees[0], row[2], 0.000001, "%s, %s, %d shots, at the hip" % [id, row[0], row[1]])
			check_near(degrees[1], row[3], 0.000001, "%s, %s, %d shots, in the sights" % [id, row[0], row[1]])


func test_machine_gun_from_the_hip_is_unchanged() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	_give(c, &"smg")
	_go_through(c, &"smg", func(shots: int, pose: String, progress: float) -> void:
		if progress == 0.0:
			check(c.weapons.get_spread_deg() == _old_cone(c, c.weapons._shot_spread, 0.0), "%s, %d shots" % [pose, shots])
		elif shots == 0:
			check(c.weapons.get_spread_deg() == _old_cone(c, 0.0, progress), "%s, the first shot in the sights" % pose))
	check(SMG.damage == 12.0 and SMG.fire_interval == 0.08 and SMG.magazine_size == 40, "nor its damage, rate and magazine")


func test_machine_gun_opens_up_when_spraying_in_the_sights() -> void:
	check(SMG.aim_spread_scale == 0.45 and SMG.aim_bloom_scale == 0.75, "the two scales")
	var c: Character = spawn(Vector3(0, 0, 12))
	_give(c, &"smg")
	_go_through(c, &"smg", func(shots: int, pose: String, progress: float) -> void:
		var bloom: float = c.weapons._shot_spread
		check_near(bloom, minf(SMG.spread_max, shots * SMG.spread_per_shot), 0.0001, "built up by %d shots" % shots)
		var more: float = bloom * 0.3 * (SMG.spread_crouch_scale if pose == "crouched" else 1.0) * progress
		check_near(c.weapons.get_spread_deg(), _old_cone(c, bloom, progress) + more, 0.0001, "%s, %d shots, sights %.1f" % [pose, shots, progress]))
	_pose(c, "standing")
	c.weapons.aim.weapon = SMG
	c.weapons.aim.progress = 1.0
	_shoot(c, 20)
	check_near(c.weapons.get_spread_deg(), 0.55 * 0.45 + 3.2 * 0.75, 0.0001, "0.45 of the resting cone, 0.75 of the rest")


## Held down through a magazine, as a player does it: the cone recovers a little between two shots.
func test_a_magazine_in_the_sights() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	_give(c, &"smg")
	c.respawn(c.global_transform)
	c.intent.aim = true
	step([c], seconds(SMG.draw_time) + 2)
	var cones: Array[float] = []
	c.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: cones.append(c.weapons.get_spread_deg() - SMG.spread_per_shot * SMG.aim_bloom_scale))
	c.intent.fire = true
	step([c], seconds(SMG.fire_interval * 40.0))
	check(cones.size() == 40, "%d shots" % cones.size())
	check_near(cones[0], 0.2475, 0.001, "the first shot is as good as before")
	check(cones[4] < 0.5, "five are still tight: %.2f" % cones[4])
	check_near(cones[39], 2.35, 0.06, "the last of the magazine")


func test_machine_gun_falloff() -> void:
	for row: Array in [[0.0, 12.0], [10.0, 12.0], [15.0, 12.0], [20.0, 10.56], [25.0, 9.12], [27.5, 8.4], [35.0, 6.24], [40.0, 4.8], [45.0, 4.8], [60.0, 4.8], [150.0, 4.8]]:
		check_near(SMG.get_damage_at(row[0]), row[1], 0.001, "body at %.1f m" % row[0])
	for row: Array in [[10.0, 9], [25.0, 11], [45.0, 21], [60.0, 21]]:
		check(ceili(Character.MAX_HEALTH / SMG.get_damage_at(row[0])) == row[1], "%d body hits at %.0f m" % [row[1], row[0]])
