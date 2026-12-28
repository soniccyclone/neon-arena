extends TestBase
## The stamina pool: draining, refilling, the lock-out at empty, spending, and the HUD bar.


## Forward with sprint held, on open floor. Moves the runner back now and then to stay on it.
func _sprint(c: Character, ticks: int) -> void:
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	for i: int in ticks:
		step([c], 1)
		if c.global_position.z < 12.0:
			c.global_position.z += 6.0


func _run_dry(c: Character) -> void:
	for i: int in seconds(20.0):
		if c.stamina.exhausted:
			return
		_sprint(c, 1)


func test_sprinting_drains_for_the_tuned_time() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	check(c.stamina.get_fraction() == 1.0 and not c.sprinting, "starts full")
	_sprint(c, seconds(1.0))
	check(c.sprinting, "sprinting")
	check_near(c.stamina.value, c.tuning.stamina_max - c.tuning.stamina_sprint_drain, 4.0, "after one second")
	var ticks: int = seconds(1.0)
	while not c.stamina.exhausted and ticks < seconds(20.0):
		_sprint(c, 1)
		ticks += 1
	check_near(ticks * DT, c.tuning.stamina_max / c.tuning.stamina_sprint_drain, 0.3, "seconds from full to empty")


func test_running_and_strafing_are_free() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.move = Vector2(0, 1)
	step([c], seconds(0.7))
	c.intent.sprint = true
	c.intent.move = Vector2(1, 0)
	step([c], seconds(0.7))
	check(c.stamina.get_fraction() == 1.0 and not c.sprinting, "no cost below sprint speed")


func test_holding_sprint_without_sprinting_is_free() -> void:
	var c: Character = spawn(Vector3(0, 0, 15))
	c.intent.sprint = true
	step([c], seconds(1.0))
	check(c.stamina.get_fraction() == 1.0, "standing still")
	c.intent.crouch = true
	c.intent.move = Vector2(0, 1)
	step([c], seconds(1.0))
	check(c.stamina.get_fraction() == 1.0, "crouch-walking")
	# The 1 m box north of here blocks walking.
	var blocked: Character = spawn(Vector3(-5, 0, 7))
	blocked.intent.move = Vector2(0, 1)
	blocked.intent.sprint = true
	step([blocked], seconds(1.0))
	blocked.stamina.reset()
	step([blocked], seconds(2.0))
	check(blocked.get_horizontal_speed() < 1.0, "the wall stops it")
	check(blocked.stamina.get_fraction() == 1.0 and not blocked.sprinting, "pushing against a wall")


func test_refill_waits_then_fills() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	_sprint(c, seconds(2.0))
	c.intent.sprint = false
	c.intent.move = Vector2.ZERO
	var left: float = c.stamina.value
	step([c], seconds(c.tuning.stamina_refill_delay) - 2)
	check(c.stamina.value == left, "nothing comes back during the delay")
	step([c], seconds(1.0) + 3)
	check_near(c.stamina.value, left + c.tuning.stamina_refill, 1.5, "one second of refill")
	step([c], seconds(10.0))
	check(c.stamina.value == c.tuning.stamina_max, "stops at full")


func test_exhausted_runs_until_the_minimum_is_back() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	var changes: Array[bool] = []
	c.stamina.exhausted_changed.connect(func(now: bool) -> void: changes.append(now))
	_run_dry(c)
	check(c.stamina.exhausted and c.stamina.value == 0.0 and changes == [true], "runs dry and says so once")
	# Sprint stays held throughout.
	_sprint(c, seconds(0.7))
	check_near(c.get_horizontal_speed(), c.tuning.run_speed, 0.05, "drops to a run")
	var locked: float = 0.7
	while c.stamina.exhausted and locked < 20.0:
		check(c.get_horizontal_speed() < c.tuning.run_speed + 0.05, "no flicker while locked out")
		_sprint(c, 1)
		locked += DT
	check_near(locked, c.tuning.stamina_refill_delay + c.tuning.stamina_recover_min / c.tuning.stamina_refill, 0.1, "lock-out")
	check(changes == [true, false], "release is announced")
	_sprint(c, seconds(0.5))
	check_near(c.get_horizontal_speed(), c.tuning.sprint_speed, 0.05, "sprints again")


func test_jumping_and_speed_in_the_air_are_free() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	c.intent.move = Vector2(0, 1)
	step([c], seconds(0.5))
	c.intent.jump = true
	step([c], seconds(0.8))
	check(c.stamina.get_fraction() == 1.0, "a running jump is free")
	c.intent.jump = false
	_sprint(c, seconds(0.6))
	c.intent.jump = true
	c.intent.sprint = false
	step([c], 1)
	var before: float = c.stamina.value
	step([c], 32)
	check(not c.is_on_floor() and c.sprinting, "airborne at sprint speed")
	check(c.stamina.value >= before - 0.01, "sprint speed in the air costs nothing")
	# Hopping on at sprint speed with the key held: never a sprint on the ground, so it refills.
	c.intent.sprint = true
	for i: int in seconds(3.0):
		c.intent.jump = c.is_on_floor()
		step([c], 1)
	check(c.get_horizontal_speed() > c.tuning.run_speed + 1.0, "still hopping at %.1f m/s" % c.get_horizontal_speed())
	check(c.stamina.value > before + 10.0, "and stamina came back meanwhile: %.0f from %.0f" % [c.stamina.value, before])


func test_sprinting_up_a_ramp_drains() -> void:
	var c: Character = spawn(Vector3(-3.5, 0, -15), 0, 90.0)
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], seconds(0.5))
	var before: float = c.stamina.value
	step([c], seconds(0.3))
	check(c.global_position.y > 0.1, "on the ramp")
	check(before - c.stamina.value > c.tuning.stamina_sprint_drain * 0.25, "climbing costs the same")


func test_spending() -> void:
	var c: Character = spawn(Vector3(0, 0, 15))
	check(c.stamina.can_spend(30.0) and c.stamina.spend(30.0), "affordable")
	check(c.stamina.value == c.tuning.stamina_max - 30.0, "taken from the pool")
	step([c], seconds(c.tuning.stamina_refill_delay) - 2)
	check(c.stamina.value == c.tuning.stamina_max - 30.0, "spending starts the refill delay")
	check(not c.stamina.spend(c.stamina.value + 1.0) and c.stamina.value == c.tuning.stamina_max - 30.0,
			"refused without taking anything")
	check(c.stamina.spend(c.stamina.value) and c.stamina.exhausted, "spending the last of it exhausts")
	step([c], seconds(c.tuning.stamina_refill_delay + 0.5))
	check(c.stamina.value > 5.0 and not c.stamina.spend(5.0), "nothing can be spent while exhausted")


func test_respawn_restores_stamina() -> void:
	var c: Character = spawn(Vector3(0, 0, 18))
	_run_dry(c)
	c.kill()
	check(not c.sprinting, "the dead do not sprint")
	step([c], 5)
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 15)))
	check(c.stamina.get_fraction() == 1.0 and not c.stamina.exhausted, "full and unlocked")


func test_bar_shows_only_while_not_full() -> void:
	var c: Character = spawn(Vector3(0, 0, 15))
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	var bar: StaminaBar = rig.hud.stamina_bar
	bar.set_process(false)
	bar._process(1.0)
	check(bar.modulate.a == 0.0, "hidden when full")
	c.stamina.spend(10.0)
	bar._process(1.0)
	check(bar.modulate.a == 1.0, "shown after spending")
	c.stamina.reset()
	bar._process(StaminaBar.FADE_OUT_SEC * 0.5)
	check(bar.modulate.a > 0.1 and bar.modulate.a < 0.9, "fades out")
	bar._process(1.0)
	check(bar.modulate.a == 0.0, "gone")
	c.stamina.spend(10.0)
	bar._process(1.0)
	c.kill()
	bar._process(DT)
	check(bar.modulate.a == 0.0, "hidden when dead")


func test_bar_clears_the_health_and_ammo_panels() -> void:
	for view: Vector2 in [Vector2(1280, 720), Vector2(1720, 720)]:
		var rect: Rect2 = StaminaBar.get_panel_rect(view)
		check(rect.position.x > Vitals.MARGIN + Vitals.HEALTH_WIDTH + 20.0, "right of health at %s" % view)
		check(rect.end.x < view.x - Vitals.MARGIN - Vitals.AMMO_WIDTH - 20.0, "left of ammo at %s" % view)
		check(rect.end.y < view.y, "on screen at %s" % view)
