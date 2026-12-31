extends SandboxTestBase
## `PerfSwitches` (console, command line) and bodies at rest: what stands still is not tried against the map again, but notices everything that moves it.


func _defaults() -> void:
	for name: String in PerfSwitches.LIST:
		PerfSwitches.turn(name, PerfSwitches.LIST[name][0])


func test_console_and_command_line() -> void:
	_defaults()
	check(PerfSwitches.get_changed() == "", "as they come: %s" % PerfSwitches.get_changed())
	await _open()
	for name: String in PerfSwitches.LIST:
		var usual: bool = PerfSwitches.LIST[name][0]
		check(_good("perf_switch").contains(name), "the list has " + name)
		_good("perf_switch %s %d" % [name, int(not usual)])
		check(PerfSwitches.is_on(name) != usual, name + " is turned")
		check(PerfSwitches.get_changed() == ("-" if usual else "+") + name, "and named: " + PerfSwitches.get_changed())
		_good("perf_switch %s %d" % [name, int(usual)])
	_bad("perf_switch nonsense 1", "nonsense")
	PerfSwitches.read({"perf-off": "all"})
	check(PerfSwitches.LIST.keys().all(func(n: String) -> bool: return not PerfSwitches.is_on(n)), "all off")
	PerfSwitches.read({"perf-on": "rest_while_turning,one_dear_thought"})
	check(PerfSwitches.rest_while_turning and PerfSwitches.one_dear_thought and not PerfSwitches.pose_only_seen, "two on")
	_defaults()
	await _close()


## On a floor of its own, `ticks` after it came to a stop.
func _stand(floor_at: Vector3) -> Array:
	var ground: StaticBody3D = StaticBody3D.new()
	ground.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(8, 1, 8)
	ground.add_child(shape)
	add_child(ground)
	ground.position = floor_at + Vector3.DOWN * 0.5
	var c: Character = spawn(floor_at)
	await get_tree().physics_frame
	step([c], 40)
	return [c, ground]


func _rests(c: Character) -> bool:
	return c._motor.show()._rested > 0


func test_a_body_at_rest_wakes() -> void:
	_defaults()
	var stand: Array = await _stand(Vector3(300, 50, 0))
	var c: Character = stand[0]
	step([c], 1)
	step([c], 2)
	check(_rests(c) or _rested_lately(c), "stands and rests")
	var at: Vector3 = c.global_position
	step([c], 200)
	check(c.global_position == at and c.is_on_floor(), "and is where it was")
	c.intent.move = Vector2(0, 1)
	step([c], 1)
	check(c.global_position != at, "walks on the tick of the key")
	c.intent.move = Vector2.ZERO
	step([c], 100)
	c.intent.jump = true
	step([c], 1)
	check(c.velocity.y > 1.0 and c.global_position.y > at.y, "jumps on the tick of the key")
	c.intent.jump = false
	step([c], 100)
	c.apply_knockback(Vector3(5, 3, 0))
	step([c], 2)
	check(c.global_position.y > at.y and not c.is_on_floor(), "is thrown")
	step([c], 150)
	c.respawn(Transform3D(Basis.IDENTITY, at + Vector3(1, 2, 1)))
	step([c], 5)
	check(c.velocity.y < -0.5, "falls from where it is put")
	step([c], 100)
	check(c.is_on_floor(), "stands again")
	(stand[1] as Node).free()
	await get_tree().physics_frame
	step([c], CharacterMotor.REST_TICKS + 4)
	check(c.velocity.y < -0.01, "falls when the floor is taken away")
	c.free()


func _rested_lately(c: Character) -> bool:
	step([c], 1)
	return _rests(c)


## An enemy who walks into it is stopped by it, and it does not sink into them.
func test_an_enemy_wakes_it() -> void:
	var stand: Array = await _stand(Vector3(300, 50, 40))
	var c: Character = stand[0]
	var other: Character = spawn(Vector3(300, 50, 43), 1)
	other.intent.move = Vector2(0, 1)
	await get_tree().physics_frame
	for i: int in 60:
		step([c, other], 1)
		await get_tree().physics_frame
	check(other.global_position.z - c.global_position.z > 0.7, "%.2f m apart" % (other.global_position.z - c.global_position.z))
	check(not _rests(c), "tries its moves again")
	c.free()
	other.free()
	(stand[1] as Node).free()
