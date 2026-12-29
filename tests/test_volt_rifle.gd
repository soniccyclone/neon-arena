extends TestBase
## The volt rifle: damage by distance, where shots go, the bolt, loading cell by cell, the cells in the model, the lightning,
## its two pads, and bots with it.

const VOLT: WeaponDef = preload("res://game/weapons/defs/volt_rifle.tres")
const SMG: WeaponDef = preload("res://game/weapons/defs/smg.tres")
const LIVE: int = CellRack.Look.LIVE
const DIM: int = CellRack.Look.DIM
const GONE: int = CellRack.Look.GONE
const HIGH: Vector3 = Vector3(100, 50, 0)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 64
	Engine.max_physics_steps_per_frame = 8


func _armed(at: Vector3 = Vector3(0, 0, 12), magazine: int = 10, reserve: int = 30) -> Character:
	var c: Character = spawn(at)
	c.weapons.take(VOLT, magazine, reserve)
	step([c], seconds(VOLT.draw_time) + 2)
	return c


func _rig(c: Character) -> PlayerController:
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	return rig


func _press(c: Character, ticks: int = 1) -> void:
	c.intent.fire_pressed = true
	step([c], ticks)


func _raise(c: Character) -> void:
	c.intent.aim = true
	step([c], seconds(VOLT.aim_in_time) + 1)


## Collects the shots of `c`.
func _record(c: Character) -> Array[ShotResult]:
	var shots: Array[ShotResult] = []
	c.fired.connect(func(_w: WeaponInstance, shot: ShotResult) -> void: shots.append(shot))
	return shots


## Degrees between a shot and the view of `c` before its kick.
func _off(shot: ShotResult, view: Vector3) -> float:
	return rad_to_deg((shot.end - shot.from).angle_to(view))


# --- Numbers ------------------------------------------------------------------------------------

func test_damage_by_distance() -> void:
	check_near(VOLT.get_damage_at(0.0), 32.0, 0.001, "body up close")
	check_near(VOLT.get_damage_at(40.0), 32.0, 0.001, "still full at 40 m")
	check_near(VOLT.get_damage_at(55.0), 28.8, 0.001, "falling in a straight line")
	check_near(VOLT.get_damage_at(70.0), 25.6, 0.001, "80 %% at 70 m")
	check_near(VOLT.get_damage_at(VOLT.max_range), 25.6, 0.001, "and no less beyond")
	check_near(VOLT.headshot_multiplier, 3.5, 0.001, "3.5 times as much to the head")
	check(VOLT.get_damage_at(56.0) * 3.5 >= Character.MAX_HEALTH, "one shot to the head kills at 56.0 m")
	check(VOLT.get_damage_at(56.1) * 3.5 < Character.MAX_HEALTH, "and no longer at 56.1 m")
	check(VOLT.get_damage_at(0.0) * 3.0 < Character.MAX_HEALTH, "three to the body never do")
	check(VOLT.get_damage_at(VOLT.max_range) * 4.0 >= Character.MAX_HEALTH, "four always do")


## Real shots across a gap, on both sides of that distance and almost as far as it shoots.
func test_shots_to_kill_by_distance() -> void:
	# Metres, part, shots to kill.
	for case: Array in [[15.0, "head", 1], [55.0, "head", 1], [57.5, "head", 2], [15.0, "body", 4], [72.0, "body", 4], [195.0, "body", 4]]:
		var metres: float = case[0]
		var c: Character = _armed(HIGH)
		var enemy: Character = spawn(HIGH + Vector3(0, 0, -metres), 1)
		var shots: int = 0
		while enemy.alive and shots < 5:
			# Nothing to stand on up there: both are held in place and count as standing.
			c.global_position = HIGH
			enemy.global_position = HIGH + Vector3(0, 0, -metres)
			await get_tree().physics_frame
			aim(c, enemy.get_head_position() if case[1] == "head" else enemy.get_aim_point())
			c.intent.pitch -= c.weapons.recoil.y
			_shoot_exactly(c)
			shots += 1
		check(not enemy.alive and shots == case[2], "%s at %.0f m: %d shots, not %d" % [case[1], metres, shots, case[2]])
		c.free()
		enemy.free()


## One shot now without spread, whatever the character is doing.
func _shoot_exactly(c: Character) -> void:
	var def: WeaponDef = VOLT.duplicate() as WeaponDef
	def.spread_base = 0.0
	def.spread_moving = 0.0
	def.spread_airborne = 0.0
	def.recoil_pitch = 0.0
	c.weapons.current.def = def
	c.rotation.y = c.intent.yaw
	c.pitch = c.intent.pitch
	c.weapons.recoil = Vector2.ZERO
	c.weapons._shoot()


func test_spread_values() -> void:
	var c: Character = _armed()
	check_near(c.weapons.get_spread_deg(), 0.6, 0.001, "hip, standing")
	_press(c)
	check_near(c.weapons.get_spread_deg(), 0.6, 0.001, "no bloom after a shot")
	c.intent.move = Vector2(0, 1)
	step([c], 40)
	check_near(c.weapons.get_spread_deg(), 1.0, 0.02, "hip, running")
	c.intent.jump = true
	step([c], 6)
	check(not c.is_on_floor(), "in the air")
	check_near(c.weapons.get_spread_deg(), 1.5, 0.02, "hip, a running jump")
	c.intent.aim = true
	step([c], seconds(VOLT.aim_in_time) + 1)
	check(not c.is_on_floor() and c.weapons.aim.progress == 1.0, "the sights come up in the air")
	check_near(c.weapons.get_spread_deg(), 0.3, 0.001, "aimed, in the air")


## Standing, crouching, walking, sliding: every aimed shot goes to the middle of the screen, the bolt and the kick notwithstanding.
func test_aimed_shots_land_exactly_on_the_sights() -> void:
	for what: String in ["standing", "crouching", "walking", "sliding"]:
		var c: Character = _armed(Vector3(0, 0, 18))
		var shots: Array[ShotResult] = _record(c)
		if what == "crouching":
			c.intent.crouch = true
		elif what == "walking":
			c.intent.move = Vector2(1, 0)
		elif what == "sliding":
			c.intent.move = Vector2(0, 1)
			c.intent.sprint = true
			step([c], 40)
			c.intent.sprint = false
			c.intent.crouch = true
			step([c], 2)
			check(c.sliding, "sliding")
		_raise(c)
		for i: int in 1 if what == "sliding" else 3:
			check(c.is_on_floor() and c.weapons.aim.progress == 1.0, "%s, shot %d: on the ground with the sights up" % [what, i])
			check(c.weapons.get_spread_deg() == 0.0, "%s, shot %d: no spread" % [what, i])
			var seen: Array[Vector3] = []
			var look: Callable = func(_w: WeaponInstance, _s: ShotResult) -> void: seen.append(c.get_aim_direction())
			c.fired.connect(look, CONNECT_ONE_SHOT)
			var kicked: float = c.weapons.recoil.y
			_press(c)
			check(shots.size() == i + 1, "%s, shot %d fires on the tick of the press" % [what, i])
			# `fired` comes after the kick has been added to the view.
			var before: Vector3 = seen[0].rotated(c.global_basis.x, -deg_to_rad(VOLT.recoil_pitch))
			check(_off(shots[-1], before) < 0.02, "%s, shot %d: %.3f degrees off, kick before it %.4f" % [what, i, _off(shots[-1], before), rad_to_deg(kicked)])
			step([c], seconds(VOLT.fire_interval))
		c.free()


func test_the_kick_is_the_same_every_time_and_gone_before_the_bolt() -> void:
	var c: Character = _armed()
	_raise(c)
	for i: int in 3:
		_press(c)
		check_near(rad_to_deg(c.weapons.recoil.y), VOLT.recoil_pitch, 0.02, "straight up")
		check(c.weapons.recoil.x == 0.0, "never to a side")
		step([c], seconds(VOLT.fire_interval) - 1)
		check(rad_to_deg(c.weapons.recoil.y) < 0.02, "back before the next shot: %.4f degrees" % rad_to_deg(c.weapons.recoil.y))
		check(c.weapons.aim.progress == 1.0, "the sights stay up while the bolt is worked")
		step([c], 1)


func test_the_bolt_takes_its_time() -> void:
	check(VOLT.fire_interval == 0.45 and VOLT.fire_interval < WeaponDef.find(&"sniper").fire_interval, "faster than the sniper rifle")
	var c: Character = _armed()
	var shots: Array[ShotResult] = _record(c)
	_press(c)
	check(shots.size() == 1, "at once")
	# A click that comes much too early is lost, holding the button fires no more.
	step([c], seconds(VOLT.fire_interval * 0.4))
	_press(c)
	c.intent.fire = true
	step([c], seconds(VOLT.fire_interval) + 5 - seconds(VOLT.fire_interval * 0.4))
	check(shots.size() == 1, "one shot per press")
	c.intent.fire = false
	step([c], 1)
	_press(c)
	check(shots.size() == 2, "then the next")
	step([c], seconds(VOLT.fire_interval) - 10)
	_press(c)
	check(shots.size() == 2, "not before the bolt is closed")
	step([c], 10)
	_press(c)
	check(shots.size() == 3, "0.45 s after the last")


func test_sights_move_on_the_press_tick() -> void:
	var c: Character = _armed()
	c.intent.aim = true
	step([c], 1)
	check(c.weapons.aim.active and c.weapons.aim.progress > 0.0, "up from the first tick")
	step([c], seconds(0.14))
	check(c.weapons.aim.progress == 1.0, "up after 0.14 s")
	c.intent.aim = false
	step([c], 1)
	check(c.weapons.aim.progress < 1.0, "down from the first tick")
	step([c], seconds(0.09))
	check(c.weapons.aim.progress == 0.0, "down after 0.09 s")
	c.intent.aim = true
	c.intent.move = Vector2(1, 0)
	step([c], 40)
	check_near(c.get_horizontal_speed(), c.tuning.run_speed * 0.8, 0.05, "aimed walk")


# --- While moving -------------------------------------------------------------------------------

func test_shoots_in_a_slide_a_jump_and_right_after_a_roll() -> void:
	var c: Character = _armed(Vector3(0, 0, 18))
	var shots: Array[ShotResult] = _record(c)
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], 40)
	c.intent.crouch = true
	step([c], 3)
	_press(c)
	check(c.sliding and shots.size() == 1, "in a slide")
	c.intent.crouch = false
	c.intent.sprint = false
	step([c], seconds(VOLT.fire_interval))
	c.global_position = Vector3(0, 0, 18)
	c.intent.jump = true
	step([c], 5)
	_press(c)
	check(not c.is_on_floor() and shots.size() == 2, "in a jump")
	step([c], seconds(VOLT.fire_interval))
	c.intent.move = Vector2(1, 0)
	c.intent.dodge = true
	step([c], 2)
	check(c.dodging, "rolling")
	_press(c)
	check(shots.size() == 2, "not in the roll, like any gun")
	while c.dodging:
		step([c], 1)
	step([c], 10) # Past a press kept from the roll.
	var after: int = shots.size()
	if after == 2:
		_press(c)
	check(shots.size() == 3, "right after it")


func test_does_not_slow_the_air() -> void:
	var speeds: Array[float] = []
	for id: StringName in [&"smg", &"volt_rifle"]:
		var c: Character = spawn(Vector3(0, 0, 18))
		if id == &"volt_rifle":
			c.weapons.take(VOLT, 10, 30)
		c.intent.move = Vector2(0, 1)
		c.intent.sprint = true
		step([c], 50)
		c.intent.jump = true
		step([c], 2)
		c.intent.aim = true
		c.intent.sprint = false
		step([c], 8)
		_press(c)
		step([c], 8)
		check(not c.is_on_floor(), "%s: still in the air" % id)
		speeds.append(c.get_horizontal_speed())
		c.free()
	check_near(speeds[1], speeds[0], 0.001, "as fast as with the machine gun")


# --- Loading ------------------------------------------------------------------------------------

func test_loads_cell_by_cell() -> void:
	check(VOLT.magazine_size == 10 and VOLT.rounds_per_cell == 2 and VOLT.reserve_ammo == 30, "five cells of two, three magazines to spare")
	var c: Character = _armed(Vector3(0, 0, 12), 4, 30)
	var log: Array[String] = _log_cells(c)
	c.reload_started.connect(func(_w: WeaponInstance) -> void: log.append("start"))
	c.reload_finished.connect(func(_w: WeaponInstance) -> void: log.append("done"))
	c.intent.reload = true
	step([c], 1)
	check(c.weapons.is_reloading() and c.weapons.current.magazine == 4, "starts on the tick of the press")
	for i: int in 3:
		step([c], seconds(VOLT.reload_time) - 1)
		check(c.weapons.current.magazine == 4 + 2 * i, "step %d: not yet" % i)
		step([c], 1 if i < 2 else 2)
		check(c.weapons.current.magazine == 6 + 2 * i and c.weapons.current.reserve == 28 - 2 * i, "step %d: two more from the reserve" % i)
	check(not c.weapons.is_reloading(), "done when full")
	check(log == ["start", "volt_rifle in 2", "volt_rifle in 3", "volt_rifle in 4", "done"], "fresh ones into empty places, nothing thrown out: %s" % [log])


## A full reload takes as long as it did with one round to a cell.
func test_five_steps_fill_an_empty_rifle() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 0, 30)
	c.intent.reload = true
	step([c], 1)
	step([c], seconds(VOLT.reload_time * 5.0) - 5) # It starts by itself when it is drawn empty.
	check(c.weapons.is_reloading() and c.weapons.current.magazine == 8, "four in just before")
	step([c], 7)
	check(not c.weapons.is_reloading() and c.weapons.current.magazine == 10 and c.weapons.current.reserve == 20, "ten after 2.25 s")


## Magazine and reserve before, both after every step, places that a half-used cell is thrown from.
func test_no_round_is_made_or_lost() -> void:
	for case: Array in [
			[7, 30, [[8, 29], [10, 27]], ["out 3", "in 3", "in 4"]],
			[9, 30, [[10, 29]], ["out 4", "in 4"]],
			[1, 2, [[2, 1], [3, 0]], ["out 0", "in 0", "in 1"]],
			[3, 1, [[4, 0]], ["out 1", "in 1"]],
			[4, 1, [[5, 0]], ["in 2"]],
			[0, 3, [[2, 1], [3, 0]], ["in 0", "in 1"]],
			[7, 0, [], []]]:
		var c: Character = _armed(Vector3(0, 0, 12), case[0], case[1])
		var weapon: WeaponInstance = c.weapons.current
		var log: Array[String] = _log_cells(c)
		var steps: Array = []
		c.round_loaded.connect(func(w: WeaponInstance, _s: int) -> void: steps.append([w.magazine, w.reserve]))
		if case[0] > 0: # An empty one loads by itself.
			c.intent.reload = true
		step([c], 1)
		step([c], seconds(VOLT.reload_time) - 5)
		check(weapon.magazine == case[0] and weapon.reserve == case[1] and log.is_empty(), "%s: nothing changes before the first one is in" % [case])
		step([c], seconds(VOLT.reload_time * 4.0) + 9)
		check(steps == case[2] and not c.weapons.is_reloading(), "%s: %s" % [case, steps])
		check(log == case[3].map(func(what: String) -> String: return "volt_rifle " + what), "%s: %s" % [case, log])
		c.free()


func test_loads_from_empty_and_stops_with_the_reserve() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 1, 5)
	_press(c)
	check(c.weapons.current.is_empty(), "the last round")
	step([c], seconds(VOLT.fire_interval) + 2)
	check(c.weapons.is_reloading(), "loads by itself once empty")
	step([c], seconds(VOLT.reload_time * 3.0) + 2)
	check(c.weapons.current.magazine == 5 and c.weapons.current.reserve == 0 and not c.weapons.is_reloading(), "all that was left")


func test_firing_breaks_off_a_reload() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 0, 30)
	var shots: Array[ShotResult] = _record(c)
	c.intent.reload = true
	step([c], 1)
	step([c], seconds(VOLT.reload_time) + 8)
	check(c.weapons.is_reloading() and c.weapons.current.magazine == 2, "one in, the next on its way")
	_press(c)
	check(shots.size() == 1, "fires on the tick of the press")
	check(not c.weapons.is_reloading() and c.weapons.current.magazine == 1 and c.weapons.current.reserve == 28, "with what was loaded, and the reload is over")
	c.weapons.current.magazine = 6
	c.weapons.current.reserve = 10
	step([c], seconds(VOLT.fire_interval))
	c.intent.reload = true
	step([c], 10)
	c.intent.dodge = true
	c.intent.move = Vector2(1, 0)
	step([c], 2)
	check(c.dodging and c.weapons.is_reloading(), "a roll does not break it off")
	c.intent.move = Vector2.ZERO
	while c.dodging:
		step([c], 1)
	step([c], seconds(VOLT.reload_time * 2.0) + 2)
	check(c.weapons.current.magazine == 10 and not c.weapons.is_reloading(), "it waits and goes on")


func test_a_press_too_early_does_not_break_off_a_reload() -> void:
	var c: Character = _armed()
	var shots: Array[ShotResult] = _record(c)
	_press(c)
	c.intent.reload = true
	step([c], 10)
	_press(c)
	step([c], 10)
	check(shots.size() == 1 and c.weapons.is_reloading(), "the bolt is still open")


func test_other_guns_reload_as_before() -> void:
	for id: StringName in [&"smg", &"pistol", &"sniper"]:
		var def: WeaponDef = WeaponDef.find(id)
		check(not def.reload_per_round and def.rounds_per_cell == 1 and not def.lightning and not def.bots_aim, "%s has none of the new options" % id)
		var c: Character = spawn(Vector3(0, 0, 12))
		if c.weapons.get_weapon(id) == null:
			c.weapons.take(def, def.magazine_size, def.reserve_ammo)
		equip(c, id)
		var shots: Array[ShotResult] = _record(c)
		c.weapons.current.magazine = 2
		c.intent.reload = true
		step([c], 1)
		step([c], seconds(def.reload_time * 0.6))
		_press(c)
		check(shots.is_empty() and c.weapons.is_reloading() and c.weapons.current.magazine == 2, "%s: a press changes nothing" % id)
		step([c], seconds(def.reload_time * 0.4) + 2)
		check(c.weapons.current.magazine == def.magazine_size, "%s: all at once at the end" % id)
		c.free()


# --- The picture --------------------------------------------------------------------------------

func _looks(rack: CellRack) -> Array:
	return range(rack.rounds.size()).map(func(i: int) -> int: return rack.get_shown(i))


## What the rack shows with so many rounds in the magazine and nothing left to throw off.
func _rack_of(magazine: int) -> Array:
	return range(5).map(func(i: int) -> int: return LIVE if magazine >= 2 * i + 2 else DIM if magazine == 2 * i + 1 else GONE)


## Dimmed by the first shot from a cell, thrown off by the second, all the way down.
func test_a_cell_dims_and_then_pops_over_ten_shots() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 10, 0)
	var other: Character = _armed(Vector3(3, 0, 12), 10, 0) # Seen from outside.
	var view: Viewmodel = _rig(c).viewmodel
	var body: AvatarVisual = other.visual as AvatarVisual
	for i: int in 5:
		view._process(0.1)
	body._process(DT)
	var rack: CellRack = view._racks[&"volt_rifle"]
	var log: Array[String] = _log_cells(c)
	check(_looks(rack) == _rack_of(10) and _looks(body._rack) == _rack_of(10), "five lit")
	for left: int in range(9, -1, -1):
		var fallen: int = Fx._next_cell
		var bolts: int = Fx._next_bolt
		log.clear()
		other.intent.fire_pressed = true
		c.intent.fire_pressed = true
		step([c, other], 1)
		view._process(DT)
		body._process(DT)
		var burnt: Array = _rack_of(left)
		if left % 2 == 0:
			burnt[left / 2] = DIM # Until the bolt is drawn.
		check(c.weapons.current.magazine == left and _looks(rack) == burnt and _looks(body._rack) == burnt, "%d left: %s" % [left, _looks(rack)])
		check(Fx._next_cell == fallen, "%d left: nothing flies yet" % left)
		var pulled: float = 0.0
		for i: int in _pop_ticks():
			step([c, other], 1)
			view._process(DT)
			body._process(DT)
			pulled = maxf(pulled, view._get_bolt().y)
		check(pulled > 0.2, "%d left: the bolt is worked after every shot" % left)
		check(Fx._next_bolt == (bolts + 3) % Fx.LIGHTNING_POOL, "%d left: two shots, and the barrel seen from outside vents" % left)
		check(_looks(rack) == _rack_of(left) and _looks(body._rack) == _rack_of(left), "%d left, bolt drawn: %s" % [left, _looks(rack)])
		check(log == (["volt_rifle out %d" % (left / 2)] if left % 2 == 0 else []), "%d left: %s" % [left, log])
		check(Fx._next_cell == (fallen + (2 if left % 2 == 0 else 0)) % Fx.CELL_POOL, "%d left: one cell each for two shots" % left)
		step([c, other], seconds(VOLT.fire_interval))


func test_the_rack_while_loading() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 7, 4)
	var view: Viewmodel = _rig(c).viewmodel
	for i: int in 5:
		view._process(0.1)
	var rack: CellRack = view._racks[&"volt_rifle"]
	var fresh: MeshInstance3D = view._fresh[&"volt_rifle"]
	var hand: CellRack = view._fresh_looks[&"volt_rifle"]
	check(_looks(rack) == [LIVE, LIVE, LIVE, DIM, GONE], "seven: %s" % [_looks(rack)])
	var thrown: int = Fx._next_cell
	c.intent.reload = true
	step([c], 1)
	step([c], seconds(VOLT.reload_time * 0.8))
	view._process(DT)
	check(fresh.visible and hand.get_shown(0) == LIVE, "a full one in the hand")
	check(_looks(rack) == [LIVE, LIVE, LIVE, DIM, GONE] and Fx._next_cell == thrown, "the half-used one is still on")
	step([c], seconds(VOLT.reload_time * 0.2) + 1)
	view._process(DT)
	check(_looks(rack) == [LIVE, LIVE, LIVE, LIVE, GONE], "swapped: %s" % [_looks(rack)])
	check(Fx._next_cell == (thrown + 1) % Fx.CELL_POOL, "the old one flies off")
	step([c], seconds(VOLT.reload_time * 0.5))
	_press(c)
	view._process(DT)
	check(_looks(rack) == [LIVE, LIVE, LIVE, DIM, GONE] and c.weapons.current.magazine == 7 and c.weapons.current.reserve == 3, "broken off by a shot: %s" % [_looks(rack)])
	check(not fresh.visible, "nothing left in the hand")
	var cell: Fx.Cell = Fx._cells[thrown]
	check(cell.mesh.find_children("*", "CollisionObject3D", true, false).is_empty(), "nothing solid")
	for i: int in 70:
		Fx._process(DT)
	check(not cell.mesh.visible, "the old one is gone within a second")
	# One round left for an empty place.
	step([c], seconds(VOLT.fire_interval))
	c.weapons.current.magazine = 6
	c.weapons.current.reserve = 1
	c.intent.reload = true
	step([c], 1)
	step([c], seconds(VOLT.reload_time * 0.8))
	view._process(DT)
	check(fresh.visible and hand.get_shown(0) == DIM, "the last round comes in a dimmed one")
	step([c], seconds(VOLT.reload_time * 0.2) + 1)
	view._process(DT)
	check(_looks(rack) == [LIVE, LIVE, LIVE, DIM, GONE], "and stays dimmed: %s" % [_looks(rack)])


## Ticks from a shot until its cell has left.
func _pop_ticks() -> int:
	return seconds(VOLT.fire_interval * VOLT.eject_at) + 1


func _log_cells(c: Character) -> Array[String]:
	var log: Array[String] = []
	c.round_ejected.connect(func(w: WeaponInstance, slot: int) -> void: log.append("%s out %d" % [w.def.id, slot]))
	c.round_loaded.connect(func(w: WeaponInstance, slot: int) -> void: log.append("%s in %d" % [w.def.id, slot]))
	return log


func test_the_last_cell_leaves_an_empty_rack() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 1, 0)
	var view: Viewmodel = _rig(c).viewmodel
	for i: int in 5:
		view._process(0.1)
	var log: Array[String] = _log_cells(c)
	_press(c)
	var pulled: float = 0.0
	for i: int in _pop_ticks():
		step([c], 1)
		view._process(DT)
		pulled = maxf(pulled, view._get_bolt().y)
	check(log == ["volt_rifle out 0"] and pulled > 0.2, "the bolt is worked after the last one too: %s, %.2f" % [log, pulled])
	check(_looks(view._racks[&"volt_rifle"]) == [GONE, GONE, GONE, GONE, GONE], "nothing left on the rifle")


func test_a_reload_before_the_bolt_is_done() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 9, 30)
	var log: Array[String] = _log_cells(c)
	_press(c)
	c.intent.reload = true
	step([c], 1)
	check(c.weapons.is_reloading() and c.weapons.current.spent_slot == 4, "reloading with the burnt cell still on")
	step([c], seconds(VOLT.reload_time) + 2)
	check(log == ["volt_rifle out 4", "volt_rifle in 4"], "off first, then the fresh one: %s" % [log])
	check(c.weapons.current.magazine == 10 and c.weapons.current.spent_slot == -1, "full")


func test_putting_it_away_with_the_bolt_open() -> void:
	for how: String in ["switch", "swap", "death"]:
		var c: Character = _armed(Vector3(0, 0, 12), 5, 5)
		var held: WeaponInstance = c.weapons.current
		var log: Array[String] = _log_cells(c)
		var fallen: int = Fx._next_cell
		_press(c)
		step([c], 4)
		check(log.is_empty() and held.spent_slot == 2, "%s: still on" % how)
		if how == "switch":
			equip(c, &"pistol")
		elif how == "swap":
			c.weapons.take(SMG, 40, 40)
		else:
			c.kill()
		check(log == ["volt_rifle out 2"] and held.spent_slot == -1, "%s: gone at once: %s" % [how, log])
		if how != "death":
			step([c], seconds(VOLT.fire_interval) + 5)
		if how == "switch":
			equip(c, &"volt_rifle")
			step([c], seconds(VOLT.draw_time) + 2)
			(c.visual as AvatarVisual)._process(DT)
			check(_looks((c.visual as AvatarVisual)._rack) == [LIVE, LIVE, GONE, GONE, GONE], "not back when it is drawn again")
		check(log.size() == 1 and Fx._next_cell == (fallen + 1) % Fx.CELL_POOL, "%s: only once: %s" % [how, log])
		c.free()


## With unlimited ammunition the magazine is full again before the bolt is drawn.
func test_a_magazine_filled_in_the_meantime() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 9)
	var log: Array[String] = _log_cells(c)
	_press(c)
	c.weapons.current.magazine = VOLT.magazine_size
	step([c], _pop_ticks())
	check(log == ["volt_rifle out 4"] and c.weapons.current.spent_slot == -1, "still one thrown off: %s" % [log])
	var body: AvatarVisual = c.visual as AvatarVisual
	body._process(DT)
	check(_looks(body._rack) == [LIVE, LIVE, LIVE, LIVE, LIVE], "and five in the rack")


func test_many_shooters_never_have_more_than_ten_cells_in_the_air() -> void:
	var cast: Array[Character] = []
	for i: int in 13:
		cast.append(_armed(Vector3(-9.0 + i * 1.5, 0, 12), 9))
	var thrown: Array[int] = [0]
	for c: Character in cast:
		c.round_ejected.connect(func(_w: WeaponInstance, _s: int) -> void: thrown[0] += 1)
		c.intent.fire_pressed = true
	step(cast, 1)
	step(cast, _pop_ticks())
	check(thrown[0] == cast.size(), "everybody threw one: %d" % thrown[0])
	check(Fx._cells.size() == Fx.CELL_POOL and Fx._cells.filter(func(k: Fx.Cell) -> bool: return k.mesh.visible).size() == Fx.CELL_POOL,
			"the oldest make room")


## The shooter's own cell flies across the picture, but not over what they aim at.
func test_a_thrown_cell_keeps_off_the_aim_point() -> void:
	for aimed: bool in [false, true]:
		var c: Character = _armed(Vector3(0, 0, 12), 10, 100)
		var rig: PlayerController = _rig(c)
		if aimed:
			_raise(c)
		step([c], 1)
		rig._update_camera(0.0)
		for i: int in 5:
			rig.viewmodel._process(0.1)
		var middle: Vector2 = get_viewport().get_visible_rect().size * 0.5
		var pixel: float = middle.y / 360.0
		var nearest: float = INF
		var seen: int = 0
		for turn: int in 5:
			var cell: Fx.Cell = Fx._cells[Fx._next_cell]
			c.weapons.current.magazine = 9 - 2 * turn
			_press(c)
			step([c], _pop_ticks())
			rig._update_camera(0.0)
			while cell.mesh.visible:
				for end: float in [-0.058, 0.0, 0.058]:
					var point: Vector3 = cell.mesh.global_transform * Vector3(0, end, 0)
					if not rig.camera.is_position_behind(point):
						seen += 1
						nearest = minf(nearest, rig.camera.unproject_position(point).distance_to(middle) / pixel)
				Fx._process(DT)
			step([c], seconds(VOLT.fire_interval))
		check(seen > 20 and nearest > 40.0, "aimed %s: nearest %.0f pixels of 720" % [aimed, nearest])
		c.free()


func test_others_and_the_pad_show_the_cells_too() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 7, 0)
	var body: AvatarVisual = c.visual as AvatarVisual
	body._process(DT)
	check(_looks(body._rack) == [LIVE, LIVE, LIVE, DIM, GONE], "on the body: %s" % [_looks(body._rack)])
	_press(c)
	body._process(DT)
	check(_looks(body._rack) == [LIVE, LIVE, LIVE, DIM, GONE], "after a shot: %s" % [_looks(body._rack)])
	var bolts: int = Fx._next_bolt
	for i: int in _pop_ticks():
		step([c], 1)
		body._process(DT)
	check(_looks(body._rack) == [LIVE, LIVE, LIVE, GONE, GONE], "and once the bolt is drawn: %s" % [_looks(body._rack)])
	check(Fx._next_bolt == (bolts + 1) % Fx.LIGHTNING_POOL, "the barrel vents with it")
	var pickup: WeaponPickup = WeaponPickup.drop(c, c.weapons.current)
	pickup.set_physics_process(false)
	check(_looks(pickup._rack) == [LIVE, LIVE, LIVE, GONE, GONE], "on the ground: %s" % [_looks(pickup._rack)])
	c.weapons.current.magazine = 5
	var half: WeaponPickup = WeaponPickup.drop(c, c.weapons.current)
	half.set_physics_process(false)
	check(_looks(half._rack) == [LIVE, LIVE, DIM, GONE, GONE], "with a half-used one: %s" % [_looks(half._rack)])


func test_lightning_ends_on_the_muzzle_and_the_hit() -> void:
	var c: Character = _armed()
	var shots: Array[ShotResult] = _record(c)
	var muzzle: Vector3 = (c.get_node("CharacterFx") as CharacterFx).get_muzzle_position()
	var tracers: int = Fx._next_tracer
	var next: int = Fx._next_bolt
	_press(c)
	var bolt: LightningBolt = Fx._bolts[next]
	check(Fx._next_bolt != next and bolt.visible and Fx._next_tracer == tracers, "lightning in place of a tracer")
	for i: int in 12:
		check(bolt.points[0].distance_to(muzzle) < 0.05, "starts at the muzzle: %s" % bolt.points[0].distance_to(muzzle))
		check(bolt.points[-1] == shots[0].end, "ends where the shot did")
		var line: Vector3 = (bolt.to - bolt.from).normalized()
		var worst: float = 0.0
		for point: Vector3 in bolt.points:
			worst = maxf(worst, (point - bolt.from).cross(line).length())
		check(worst > 0.01 and worst <= LightningBolt.WOBBLE_MAX, "jagged, and near the line: %.2f m" % worst)
		bolt.advance(DT)
	check(bolt._rerolls == LightningBolt.REROLL_AT.size(), "has changed its shape")
	bolt.advance(0.05)
	check(not bolt.visible and VOLT.trail_sec >= 0.15 and VOLT.trail_sec <= 0.25, "gone after %.2f s" % VOLT.trail_sec)


## In the sights as at the hip: from the tip of the barrel as it is drawn to where the shot went, nowhere else.
func test_own_lightning_starts_at_the_drawn_muzzle() -> void:
	for aimed: bool in [false, true]:
		var c: Character = _armed()
		var rig: PlayerController = _rig(c)
		var view: Viewmodel = rig.viewmodel
		var shots: Array[ShotResult] = _record(c)
		if aimed:
			_raise(c)
		step([c], 1)
		rig._update_camera(0.0)
		for i: int in 5:
			view._process(0.1)
		var middle: Vector2 = get_viewport().get_visible_rect().size * 0.5
		var pixel: float = middle.y / 360.0
		# Where the weapon's own field of view puts the front end of the model.
		var tip: Vector3 = view._models[&"volt_rifle"].transform * VOLT.muzzle_offset
		var drawn: Vector2 = Vector2(tip.x, -tip.y) / -tip.z / tan(deg_to_rad(rig.tuning.viewmodel_fov) * 0.5) * middle.y
		var next: int = Fx._next_bolt
		_press(c)
		var bolt: LightningBolt = Fx._bolts[next]
		var start: Vector2 = rig.camera.unproject_position(bolt.points[0]) - middle
		check(start.distance_to(drawn) < pixel, "aimed %s: starts at %s, the muzzle is at %s" % [aimed, start / pixel, drawn / pixel])
		check(bolt.points[-1] == shots[0].end, "aimed %s: ends where the shot did" % aimed)
		view._process(DT)
		check(view._flash.global_position.distance_to(view._muzzles[&"volt_rifle"].global_position) < 0.001, "the flash is there too")
		if aimed:
			check(absf(start.x) < pixel * 2.0 and start.y > pixel * 40.0 and start.y < pixel * 90.0, "right below the line of sight: %s" % (start / pixel))
		c.free()


func test_the_bolt_moves_with_the_hand() -> void:
	var c: Character = _armed()
	var rig: PlayerController = _rig(c)
	var view: Viewmodel = rig.viewmodel
	for i: int in 5:
		view._process(0.1)
	var model: Node3D = view._models[&"volt_rifle"]
	var bolt: Node3D = view._bolts[&"volt_rifle"][0]
	var rest: Vector3 = CellRack.get_place(bolt, model).origin
	_press(c)
	var most: float = 0.0
	for i: int in seconds(VOLT.fire_interval):
		step([c], 1)
		view._process(DT)
		most = maxf(most, (CellRack.get_place(bolt, model).origin - rest).z)
	check_near(most, FirstPersonArms.BOLT_PULL.z, 0.005, "drawn back")
	view._process(0.1)
	check(CellRack.get_place(bolt, model).origin.distance_to(rest) < 0.001, "and closed")


func test_left_hand_goes_from_cell_to_cell() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 0, 30)
	var rig: PlayerController = _rig(c)
	var view: Viewmodel = rig.viewmodel
	for i: int in 5:
		view._process(0.1)
	c.intent.reload = true
	step([c], 1)
	var at: Array[Vector3] = []
	c.round_loaded.connect(func(_w: WeaponInstance, _s: int) -> void:
		var weapon: Transform3D = view._models[&"volt_rifle"].transform
		at.append(weapon.affine_inverse() * view._arms.get_palm(FirstPersonArms.LEFT)))
	for i: int in seconds(VOLT.reload_time * 5.0) + 4:
		step([c], 1)
		view._process(DT)
	check(at.size() == 5, "five cells")
	var rack: CellRack = view._racks[&"volt_rifle"]
	for i: int in range(1, 5):
		check(at[i].distance_to(rack.places[i].origin) < 0.16, "cell %d: the hand is there, %.2f m" % [i, at[i].distance_to(rack.places[i].origin)])
		check(at[i].z < at[i - 1].z - 0.02, "cell %d: farther along" % i)
	for i: int in 40:
		view._process(DT)
	var grip: Vector3 = view._models[&"volt_rifle"].transform * VOLT.left_hand_offset
	check(view._arms.get_palm(FirstPersonArms.LEFT).distance_to(grip) < 0.01, "and back on the rifle")


# --- On the map ---------------------------------------------------------------------------------

func test_two_mirrored_pads_on_the_arena() -> void:
	level.free()
	level = (load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	var at: Array[Vector3] = []
	for spot: String in ["pickup_05", "pickup_06"]:
		var found: Array[WeaponPickup] = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.get_parent().name == spot)
		check(found.size() == 1, "%s is on the map" % spot)
		if found.is_empty():
			return
		at.append(found[0].global_position)
		check( found[0].def == VOLT and found[0].respawn_sec == 30.0, "%s: the rifle, back after 30 s" % spot)
	check(absf(at[0].x + at[1].x) < 0.1 and absf(at[0].z) < 0.1 and absf(at[1].z) < 0.1, "mirrored: %s" % [at])


func test_taking_and_dropping_it() -> void:
	var c: Character = _armed(Vector3(0, 0, 12), 4, 9)
	check(c.weapons.get_weapon(&"smg") == null and c.weapons.current.def == VOLT, "in place of the machine gun, in the hands")
	check(c.weapons.take_ammo(VOLT, 25) == 21 and c.weapons.current.reserve == 30, "rounds fill the reserve")
	c.kill()
	var drops: Array[WeaponPickup] = WeaponPickup.get_drops().filter(func(p: WeaponPickup) -> bool: return p.def == VOLT)
	check(drops.size() == 1 and drops[0].magazine == 4 and drops[0].reserve == 30, "falls with its rounds")
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 12)))
	check(c.weapons.get_weapon(&"volt_rifle") == null, "and is not in the hands of the next life")


func test_has_a_name_and_an_icon() -> void:
	check(WeaponDef.find(&"volt_rifle") == VOLT and VOLT.display_name == "VOLT RIFLE", "by its id")
	check(VOLT.icon_polygon.size() > 3 and not Geometry2D.triangulate_polygon(VOLT.icon_polygon).is_empty(), "an icon that can be filled")
	for point: Vector2 in VOLT.icon_polygon:
		check(Rect2(0, 0, 100, 40).has_point(point), "inside its box: %s" % point)


# --- Bots ---------------------------------------------------------------------------------------

func test_bots_miss_with_it_by_skill() -> void:
	var tuning: BotTuning = BotBrain.TUNING
	check(tuning.easy.rifle_error_scale > tuning.normal.rifle_error_scale and tuning.normal.rifle_error_scale > tuning.hard.rifle_error_scale, "steadier with skill")
	check(tuning.easy.rifle_settle_sec > tuning.hard.rifle_settle_sec and tuning.hard.rifle_error_scale > 0.0, "quicker with skill, never perfect")


## Takes it from a pad, kills with it from the sights at mid range, puts it away up close.
func test_bot_takes_it_and_fires_it() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 512
	Engine.max_physics_steps_per_frame = 32
	var marker: Marker3D = Marker3D.new()
	add_child(marker)
	marker.global_position = Vector3(-16, 0, 14)
	var pad: WeaponPickup = WeaponPickup.place(marker, VOLT)
	var bot: Character = spawn(Vector3(-16, 0, 6), 0)
	bot.set_physics_process(true)
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = MatchConfig.Difficulty.HARD
	brain.seed_value = 3
	bot.add_child(brain)
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain._grab._verdicts[pad.get_instance_id()] = Vector2i(0, 1)
	for i: int in seconds(8.0):
		await get_tree().physics_frame
		if not pad.available:
			break
	check(bot.weapons.get_in_slot(WeaponDef.Slot.PRIMARY).def == VOLT, "swaps for it")
	bot.respawn(Transform3D(Basis.IDENTITY, Vector3(16, 0, 14)))
	bot.weapons.take(VOLT, 10, 30)
	var with: Array[StringName] = []
	var sighted: Array[bool] = []
	bot.fired.connect(func(w: WeaponInstance, _s: ShotResult) -> void:
		if w.def == VOLT:
			sighted.append(bot.weapons.aim.progress == 1.0))
	var enemy: Character = spawn(Vector3(16, 0, -4), 1)
	enemy.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: with.append(id))
	for i: int in seconds(25.0):
		await get_tree().physics_frame
		if not enemy.alive:
			break
	check(with == [&"volt_rifle"], "a kill at mid range: %s after %d shots" % [with, sighted.size()])
	check(not sighted.is_empty() and sighted[0], "from the sights")
	enemy.respawn(Transform3D(Basis.IDENTITY, bot.global_position + bot.global_basis * Vector3(0, 0, -3)))
	enemy.health = 10000.0
	var switched: bool = false
	for i: int in seconds(3.0):
		await get_tree().physics_frame
		switched = switched or bot.weapons.current.def != VOLT
	check(switched, "puts it away up close")


func test_bot_shoots_before_it_is_full_again() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.start_match()
	var bot: Character = _armed(Vector3(0, 0, 12), 0, 30)
	var enemy: Character = spawn(Vector3(0, 0, -8), 1)
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = MatchConfig.Difficulty.HARD
	brain.seed_value = 5
	bot.add_child(brain)
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain.set_physics_process(false)
	enemy.health = 10000.0
	var left: Array[int] = []
	bot.fired.connect(func(w: WeaponInstance, _s: ShotResult) -> void:
		if w.def == VOLT:
			left.append(w.magazine))
	bot.intent.reload = true
	for i: int in seconds(4.0):
		brain._physics_process(DT)
		step([bot], 1)
	check(not left.is_empty() and left[0] < 8, "does not wait for five cells: %s" % [left])


## A bolt is heard like any other gun.
func test_bots_hear_where_a_bolt_came_from() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.start_match()
	var bot: Character = spawn(Vector3(0, 0, 0), 1, 0.0)
	var shooter: Character = _armed(Vector3(0, 0, 16))
	var brain: BotBrain = BotBrain.new()
	bot.add_child(brain)
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain.set_physics_process(false)
	brain.senses.tick()
	check(brain.senses.contacts.is_empty(), "a quiet enemy behind it")
	aim(shooter, Vector3(6, 1, -10))
	_press(shooter)
	brain.now += 0.5
	brain.senses.tick()
	check(brain.senses.contacts.values().any(func(k: BotContact) -> bool: return k.who == shooter), "knows of the shooter after a bolt")
