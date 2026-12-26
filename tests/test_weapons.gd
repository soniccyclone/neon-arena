extends TestBase


func test_body_damage_and_headshot() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var b: Character = spawn(Vector3(0, 0, 4), 1)
	equip(a, &"pistol")
	make_precise(a)
	var def: WeaponDef = a.weapons.current.def
	aim(a, b.get_aim_point())
	a.intent.fire_pressed = true
	step([a], 1)
	check_near(b.health, 100.0 - def.damage, 0.01, "body shot")
	step([a], 30)
	var landed: Array[bool] = []
	a.hit_landed.connect(func(_v: Character, _amount: float, head: bool, _k: bool) -> void: landed.append(head))
	aim(a, b.get_head_position())
	a.intent.fire_pressed = true
	step([a], 1)
	check_near(b.health, 100.0 - def.damage * (1.0 + def.headshot_multiplier), 0.01, "headshot")
	check(landed == [true], "hit_landed reports the headshot")


func test_head_hitbox_follows_crouch() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var b: Character = spawn(Vector3(0, 0, 4), 1)
	equip(a, &"pistol")
	make_precise(a)
	aim(a, b.get_head_position())
	b.intent.crouch = true
	step([a, b], 10)
	a.intent.fire_pressed = true
	step([a], 1)
	check(b.health == 100.0, "a shot at standing head height misses a crouched target")


func test_distance_falloff() -> void:
	var def: WeaponDef = load("res://game/weapons/defs/smg.tres") as WeaponDef
	check_near(def.get_damage_at(5.0), def.damage, 0.001, "close")
	check_near(def.get_damage_at(500.0), def.damage * def.falloff_min, 0.001, "far")


func test_no_friendly_fire_and_shots_pass_teammates() -> void:
	var a: Character = spawn(Vector3(0, 0, 14), 0)
	var mate: Character = spawn(Vector3(0, 0, 11), 0)
	var enemy: Character = spawn(Vector3(0, 0, 6), 1)
	equip(a, &"pistol")
	make_precise(a)
	aim(a, enemy.get_aim_point())
	a.intent.fire_pressed = true
	step([a], 1)
	check(mate.health == 100.0, "teammate unhurt")
	check(enemy.health < 100.0, "enemy behind the teammate is hit")
	check(mate.take_damage(50.0, a, &"smg") == 0.0, "take_damage rejects teammates")


func test_walls_stop_bullets() -> void:
	var a: Character = spawn(Vector3(-3, 0, -4), 0)
	var b: Character = spawn(Vector3(-3, 0, -10), 1)
	equip(a, &"pistol")
	make_precise(a)
	aim(a, b.get_aim_point())
	a.intent.fire_pressed = true
	step([a], 1)
	check(b.health == 100.0, "cover works")
	check(not a.has_line_of_sight(b.get_aim_point()), "line of sight agrees")


func test_automatic_fire_rate_and_spread_growth() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var shots: Array[int] = [0]
	a.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: shots[0] += 1)
	equip(a, &"smg")
	var calm: float = a.weapons.get_spread_deg()
	a.intent.fire = true
	step([a], seconds(2.0))
	check_near(shots[0], 2.0 / a.weapons.current.def.fire_interval, 1.0, "shots in two seconds")
	check(a.weapons.get_spread_deg() > calm * 2.0, "spread grows")
	check(a.weapons.recoil.y > 0.0, "recoil climbs")
	a.intent.fire = false
	step([a], seconds(1.5))
	check_near(a.weapons.get_spread_deg(), calm, 0.01, "spread recovers")
	check_near(a.weapons.recoil.length(), 0.0, 0.001, "recoil recovers")


func test_semi_auto_needs_release() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var shots: Array[int] = [0]
	a.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: shots[0] += 1)
	equip(a, &"pistol")
	a.intent.fire = true
	step([a], seconds(1.0))
	check(shots[0] == 1, "holding the pistol trigger fires once, got %d" % shots[0])
	a.intent.fire = false
	step([a], 1)
	for i: int in seconds(0.6):
		a.intent.fire_pressed = true
		step([a], 1)
	check(shots[0] <= 1 + 5, "click spam is limited by the fire interval, got %d" % shots[0])
	check(shots[0] >= 1 + 4, "click spam reaches the fire interval, got %d" % shots[0])


func test_ammo_and_reload() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	equip(a, &"smg")
	var w: WeaponInstance = a.weapons.current
	var reserve: int = w.reserve
	a.intent.fire = true
	step([a], seconds(0.5))
	a.intent.fire = false
	step([a], 2)
	var used: int = w.def.magazine_size - w.magazine
	check(used > 0, "firing uses ammo")
	a.intent.reload = true
	step([a], 1)
	check(a.weapons.is_reloading(), "reload starts")
	a.intent.fire = true
	step([a], 10)
	check(w.magazine == w.def.magazine_size - used, "no firing while reloading")
	a.intent.fire = false
	step([a], seconds(w.def.reload_time))
	check(w.magazine == w.def.magazine_size, "magazine refilled")
	check(w.reserve == reserve - used, "reserve pays for it")


func test_empty_magazine_reloads_itself_and_can_run_dry() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	equip(a, &"smg")
	var w: WeaponInstance = a.weapons.current
	w.magazine = 1
	w.reserve = 3
	a.intent.fire = true
	step([a], seconds(0.3))
	check(a.weapons.is_reloading(), "auto reload on empty")
	step([a], seconds(w.def.reload_time + 1.0))
	check(w.is_depleted(), "partial reserve is used up, then the weapon is dry")
	check(w.magazine == 0 and w.reserve == 0, "never negative")


func test_switching_cancels_reload_and_draw_delays_fire() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	equip(a, &"smg")
	a.weapons.current.magazine = 5
	a.intent.reload = true
	step([a], 10)
	a.intent.select_last = true
	step([a], 1)
	check(a.weapons.current.def.id == &"smg" or a.weapons.last != null, "last weapon known")
	equip(a, &"pistol")
	check(not a.weapons.is_reloading(), "switch cancels reload")
	check(a.weapons.get_weapon(&"smg").magazine == 5, "cancelled reload adds nothing")
	a.intent.select_last = true
	a.intent.fire = true
	step([a], 5)
	check(a.weapons.current.def.id == &"smg", "Q returns to the previous weapon")
	check(a.weapons.current.magazine == 5, "cannot fire while drawing")
	step([a], seconds(0.5))
	check(a.weapons.current.magazine < 5, "fires after drawing")


func test_katana_range_and_arc() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var front: Character = spawn(Vector3(0, 0, 10.2), 1)
	var far: Character = spawn(Vector3(0, 0, 8.0), 1)
	var behind: Character = spawn(Vector3(0, 0, 13.5), 1)
	var mate: Character = spawn(Vector3(0.5, 0, 11), 0)
	equip(a, &"katana")
	a.intent.fire_pressed = true
	step([a], 1)
	check(front.health == 100.0, "the blade needs a moment to connect")
	step([a], seconds(0.2))
	check_near(front.health, 100.0 - a.weapons.current.def.damage, 0.01, "front target cut once")
	check(far.health == 100.0, "out of range")
	check(behind.health == 100.0, "outside the arc")
	check(mate.health == 100.0, "teammate unhurt")


func test_katana_does_not_cut_through_walls() -> void:
	var a: Character = spawn(Vector3(-3, 0, -5.9), 0)
	var b: Character = spawn(Vector3(-3, 0, -8.1), 1)
	equip(a, &"katana")
	var long: WeaponDef = a.weapons.current.def.duplicate() as WeaponDef
	long.melee_range = 4.0
	a.weapons.current.def = long
	a.intent.fire_pressed = true
	step([a], seconds(0.3))
	check(b.health == 100.0, "wall blocks the blade")


func test_player_and_bot_shots_come_from_the_eye() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var shots: Array[ShotResult] = []
	a.fired.connect(func(_w: WeaponInstance, s: ShotResult) -> void: shots.append(s))
	equip(a, &"pistol")
	a.intent.fire_pressed = true
	step([a], 1)
	check(shots.size() == 1 and shots[0].from.distance_to(a.global_position + Vector3.UP * a.eye_height) < 0.01, "origin is the eye")
