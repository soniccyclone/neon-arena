extends TestBase
## The rules of moving exist twice, in script (CharacterMotor and its parts) and in C++ (`NeonMotor`), and must not drift apart: the same inputs have to
## come to the same places to the last bit. `NeonMover`, which moves a body that meets nothing new, cannot be the engine's `move_and_slide` to the last bit;
## here is how far it may be off. Longer runs of the same: tools/mover_proof.gd, tools/ledge_compare.gd, tools/mover_soak.gd.
## Without the library there is only one of everything, and these pass by comparing it with itself.

const MovesRun: GDScript = preload("res://tests/moves_run.gd")
const STRETCH: int = 64 * 6

var _said: Array = []


func _turn(motor: bool, mover: bool) -> void:
	PerfSwitches.turn("native_motor", motor)
	PerfSwitches.turn("native_mover", mover)


func _defaults() -> void:
	for name: String in ["native_motor", "native_mover"]:
		PerfSwitches.turn(name, PerfSwitches.LIST[name][0])


## 90 seconds of every move there is. What it says of itself on the way goes to `_said`, with the numbers that others read.
func _play(seed_value: int, after: Callable = Callable()) -> PackedVector3Array:
	var c: Character = spawn(Vector3(0, 0, 15))
	_said = []
	var tell: Callable = func(what: Variant) -> void:
		_said.append([what, c.velocity, c.stamina.value, c.sprinting, c.wants_sprint, c.sliding, c.dodging, c.crouching, c.get_dodge_progress(), c.eye_height])
	c.jumped.connect(tell.bind("jump"))
	c.footstep.connect(tell.bind("step"))
	c.landed.connect(tell)
	c.slide_changed.connect(tell)
	c.dodge_changed.connect(tell)
	c.crouch_changed.connect(tell)
	c.stamina.exhausted_changed.connect(tell)
	var each: Callable = func(tick: int) -> void:
		if after.is_valid():
			after.call(tick)
		tell.call(c.view_step_offset)
	var way: PackedVector3Array = MovesRun.play(c, DT, MovesRun.STARTS, seed_value, each)
	c.free()
	return way


func test_the_same_rules_in_script_and_cpp() -> void:
	for seed_value: int in [64, 65, 66]:
		_turn(false, false)
		var script: PackedVector3Array = _play(seed_value)
		var said: Array = _said
		_turn(true, false)
		var native: PackedVector3Array = _play(seed_value)
		check(script == native, "run %d: every place and speed to the last bit" % seed_value)
		check(said == _said, "run %d: and every signal and state (%d)" % [seed_value, said.size()])
	_defaults()


func test_changing_over_in_the_middle() -> void:
	_turn(false, false)
	var script: PackedVector3Array = _play(67)
	var said: Array = _said
	_turn(true, false)
	var mixed: PackedVector3Array = _play(67, func(tick: int) -> void:
		if tick % 37 == 0:
			PerfSwitches.turn("native_motor", not PerfSwitches.native_motor))
	check(script == mixed, "in rolls, slides, throws and jumps: nobody can tell")
	check(said == _said, "nor hear")
	_defaults()


func test_a_throw_that_can_be_dodged_out_of() -> void:
	var tuning: MovementTuning = load("res://game/tuning/movement.tres")
	tuning.knockback_dodge_escapes = true
	_turn(false, false)
	var script: PackedVector3Array = _play(68)
	_turn(true, false)
	check(script == _play(68), "tuning that is changed while the game runs counts in both")
	tuning.knockback_dodge_escapes = false
	_defaults()


func test_own_mover_goes_where_the_engine_goes() -> void:
	for seed_value: int in [64, 65]:
		_turn(true, false)
		var engine: PackedVector3Array = _play(seed_value)
		_turn(true, true)
		var own: PackedVector3Array = _play(seed_value)
		var close: int = 0
		var speeds: Vector2 = Vector2.ZERO
		for stretch: int in engine.size() / 2 / STRETCH:
			var worst: float = 0.0
			for tick: int in range(stretch * STRETCH, (stretch + 1) * STRETCH):
				worst = maxf(worst, engine[tick * 2].distance_to(own[tick * 2]))
				speeds += Vector2(Vector2(engine[tick * 2 + 1].x, engine[tick * 2 + 1].z).length(), Vector2(own[tick * 2 + 1].x, own[tick * 2 + 1].z).length())
			close += int(worst < 0.005)
		# A wall hit a hair earlier or later can make a different way of the rest of a stretch, with the engine's own mover as well.
		check(close >= 11, "run %d: %d of 15 stretches of 6 s stay within 5 mm" % [seed_value, close])
		check(absf(speeds.y / speeds.x - 1.0) < 0.003, "run %d: as fast (%.4f)" % [seed_value, speeds.y / speeds.x])
	_defaults()


# --- Places of their own ------------------------------------------------------------------------

func _block(at: Vector3, size: Vector3, turned: float = 0.0) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = box.create_trimesh_shape() # As the maps are.
	body.add_child(shape)
	body.position = at
	body.rotation.x = turned
	add_child(body)
	return body


func test_slopes_take_as_long() -> void:
	for degrees: float in [5.0, 20.0, 35.0, 44.0]:
		_block(Vector3(500.0 + degrees * 10.0, 0, 0), Vector3(40, 0.2, 60), deg_to_rad(degrees))
	await get_tree().physics_frame
	for degrees: float in [5.0, 20.0, 35.0, 44.0]:
		for heading: float in [0.0, 45.0, 180.0]:
			var ways: Array[Vector3] = []
			for own: bool in [false, true]:
				_turn(true, own)
				var c: Character = spawn(Vector3(500.0 + degrees * 10.0, 0.13 / cos(deg_to_rad(degrees)) + 0.38 * tan(deg_to_rad(degrees)), 0), 0, heading)
				step([c], 10)
				var from: Vector3 = c.global_position
				c.intent.move = Vector2(0, 1)
				for i: int in 64:
					step([c], 1)
					check(c.is_on_floor(), "%d degrees, heading %d: on the ground" % [degrees, heading])
				ways.append(c.global_position - from)
				c.free()
			check(ways[1].distance_to(ways[0]) < 0.012 * ways[0].length(), "%d degrees, heading %d: %s and %s" % [degrees, heading, ways[0], ways[1]])
	_defaults()


func test_thin_places_carry() -> void:
	_block(Vector3(700, 5, 0), Vector3(0.1, 10, 0.1)) # A mast.
	_block(Vector3(710, 5, 0), Vector3(0.05, 10, 30)) # The top of a wall.
	await get_tree().physics_frame
	_turn(true, true)
	var c: Character = spawn(Vector3(700.2, 10.05, 0.2))
	step([c], 100)
	check(c.is_on_floor() and absf(c.global_position.y - 10.0) < 0.01, "stands on a mast, off its middle: %s" % c.global_position)
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(710.3, 10.05, 12)))
	step([c], 10)
	c.intent.move = Vector2(0, 1)
	c.intent.sprint = true
	step([c], 128)
	check(c.is_on_floor() and c.global_position.z < -2.0 and absf(c.global_position.y - 10.0) < 0.01, "runs along the top of a wall: %s" % c.global_position)
	_defaults()


func test_edges_end_in_the_same_tick() -> void:
	_block(Vector3(730, 2, 0), Vector3(8, 4, 8))
	await get_tree().physics_frame
	for heading: float in [0.0, 25.0, 70.0]:
		var left: Array[int] = []
		for own: bool in [false, true]:
			_turn(true, own)
			var c: Character = spawn(Vector3(730, 4.0, 0), 0, heading)
			step([c], 10)
			c.intent.move = Vector2(0, 1)
			var ticks: int = 0
			while c.is_on_floor() and ticks < 200:
				step([c], 1)
				ticks += 1
			left.append(ticks)
			c.free()
		check(absi(left[0] - left[1]) <= 1 and left[0] < 200, "heading %d: off the edge after %d and %d ticks" % [heading, left[0], left[1]])
	_defaults()


func test_heads_are_no_floor_of_the_map() -> void:
	_block(Vector3(760, -0.5, 0), Vector3(20, 1, 20))
	await get_tree().physics_frame
	_turn(true, true)
	var below: Character = spawn(Vector3(760, 0, 0), 1)
	var above: Character = spawn(Vector3(760.1, 1.85, 0), 0)
	# Two frames: a body that has just been put somewhere carries whoever stands on it at the speed of that jump.
	await get_tree().physics_frame
	await get_tree().physics_frame
	step([above, below], 20)
	check(above.is_on_floor() and absf(above.global_position.y - 1.8) < 0.02, "stands on a head: %.3f" % above.global_position.y)
	above.intent.move = Vector2(1, 0)
	for i: int in 40:
		step([above], 1)
	check(above.is_on_floor() and above.global_position.y < 0.01, "and walks off it, down to the ground: %.3f" % above.global_position.y)
	below.respawn(Transform3D(Basis.IDENTITY, Vector3(763, 0, 3)))
	above.respawn(Transform3D(Basis.IDENTITY, Vector3(763, 1.85, 3)))
	await get_tree().physics_frame
	await get_tree().physics_frame
	step([above, below], 20)
	below.respawn(Transform3D(Basis.IDENTITY, Vector3(755, 0, -5)))
	await get_tree().physics_frame
	step([above], 64)
	check(above.global_position.y < 0.01, "falls when the head goes: %.3f" % above.global_position.y)
	_defaults()


func test_nobody_goes_through_a_wall() -> void:
	_block(Vector3(800, -0.5, 0), Vector3(40, 1, 40))
	_block(Vector3(800, 3, -5), Vector3(40, 6, 0.02))
	await get_tree().physics_frame
	_turn(true, true)
	for i: int in 60:
		var c: Character = spawn(Vector3(800, 0, -1.0 - i * 0.05), 0, -40.0 + i * 1.5)
		c.apply_knockback(Vector3(-sin(c.yaw), 0, -cos(c.yaw)) * 20.0 + Vector3.UP * (i % 4) * 2.0)
		c.intent.move = Vector2(0, 1)
		c.intent.dodge = i % 2 == 0
		step([c], 40)
		check(c.global_position.z > -4.65 and c.global_position.y > -0.01, "thrown and rolling at a wall 2 cm thick: %s" % c.global_position)
		c.free()
	_defaults()


## In a sandbox the ground may go from under somebody.
func test_the_floor_goes() -> void:
	var floor_body: StaticBody3D = _block(Vector3(900, -0.5, 0), Vector3(30, 1, 30))
	await get_tree().physics_frame
	_turn(true, true)
	var c: Character = spawn(Vector3(900, 0, 0))
	c.intent.move = Vector2(0, 1)
	step([c], 20)
	floor_body.free()
	await get_tree().physics_frame
	step([c], 2)
	check(not c.is_on_floor(), "falls at once")
	_defaults()
