extends SceneTree
## Research for ticket #79: what the same questions cost on a map of triangle meshes and on the same map of convex blocks, for several shapes of the body.
##   godot --headless --path . -s tools/blocks_bench.gd -- [--maps=arena,rooftops] [--states=300] [--rounds=7] [--calls=4] [--bodies=all] [--kinds=all]
## Needs .ticket/blocks/ (tools/blocks_dump.py in the Blender repo, tools/blocks_record.gd here).
## The questions are those of a real match: places and speeds of its bodies. Every way of building the map has a physics space of its own; for each state all
## of them are asked one right after another, in an order that moves on by one each time, so that whatever else the machine does hits all alike.
## step: one move as the game makes it (its own mover, and move_and_slide where that gives up; without the step rules). engine: move_and_slide for the same move.
## test: one body_test_motion along it. ray: a shot of 60 m from the eye.
## Per state the median of the rounds, then the mean over the states; in brackets the ratio to today's map and body, with the spread (standard deviation) of
## that ratio over the rounds. "dear" are the 5 % of the states that cost most today, picked by a round that is not counted.

const BODIES: Array[String] = ["cylinder", "cylinder, margin", "capsule", "box"]
const DT: float = 1.0 / 64.0
const RADIUS: float = 0.38
const DEAR: float = 0.05

var _world: GDScript
var _bench: Object
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	_world = load("res://tools/blocks_world.gd")
	_bench = ClassDB.instantiate(&"NeonBench")
	_rng.seed = 79
	for map: String in (args.get("maps", "arena,rooftops") as String).split(","):
		await _measure(map, args)
	quit()


static func make_shape(what: String, height: float) -> Shape3D:
	match what:
		"capsule":
			var capsule: CapsuleShape3D = CapsuleShape3D.new()
			capsule.radius = RADIUS
			capsule.height = height
			return capsule
		"box": # As wide as the cylinder, never turned.
			var box: BoxShape3D = BoxShape3D.new()
			box.size = Vector3(RADIUS * 2.0, height, RADIUS * 2.0)
			box.margin = 0.0
			return box
	var cylinder: CylinderShape3D = CylinderShape3D.new()
	cylinder.radius = RADIUS
	cylinder.height = height
	cylinder.margin = 0.04 if what == "cylinder, margin" else 0.0 # The engine makes 3 cm of it: 8 % of the radius at most.
	return cylinder


func _measure(map: String, args: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(_world.FOLDER + map + "_states.dat", FileAccess.READ)
	var states: Array = (file.get_var() as Array).filter(func(s: Array) -> bool: return s[3] > 1.7 and s[1].length() > 0.5)
	for i: int in range(states.size() - 1, 0, -1):
		var other: int = _rng.randi() % (i + 1)
		var kept: Array = states[i]
		states[i] = states[other]
		states[other] = kept
	states = states.slice(0, args.get("states", "300").to_int())
	var kinds: Array = _world.KINDS.keys() if args.get("kinds", "all") == "all" else Array((args.kinds as String).split(";"))
	var shapes: Array = BODIES if args.get("bodies", "all") == "all" else Array((args.bodies as String).split(";"))
	var combos: Array[Dictionary] = []
	for kind: String in kinds:
		var view: SubViewport = SubViewport.new()
		view.own_world_3d = true
		root.add_child(view)
		var began: int = Time.get_ticks_usec()
		var bodies: Array[StaticBody3D] = _world.build(view, map, kind)
		print("%s, %s: %d bodies, built in %.1f ms" % [map, kind, bodies.size(), (Time.get_ticks_usec() - began) / 1000.0])
		for what: String in shapes:
			var body: CharacterBody3D = CharacterBody3D.new()
			body.collision_layer = 0
			body.collision_mask = 1
			body.floor_max_angle = deg_to_rad(46.0)
			body.floor_snap_length = 0.45
			var node: CollisionShape3D = CollisionShape3D.new()
			node.shape = make_shape(what, 1.8)
			node.position.y = 0.9
			body.add_child(node)
			view.add_child(body)
			combos.append({"kind": kind, "what": what, "body": body, "shape": node.shape, "view": view})
	for i: int in 4:
		await physics_frame
	var calls: int = args.get("calls", "4").to_int()
	var rounds: int = args.get("rounds", "7").to_int()
	# [question][combo][state] -> the rounds
	var questions: Array[String] = ["step", "engine", "test", "ray"]
	var spent: Array = []
	for q: int in questions.size():
		spent.append([])
		for c: int in combos.size():
			spent[q].append([])
			for s: int in states.size():
				spent[q][c].append(PackedFloat64Array())
	var moved: PackedInt32Array = []
	moved.resize(combos.size())
	var first: PackedFloat64Array = []
	for turn: int in rounds + 1:
		for s: int in states.size():
			for n: int in combos.size():
				var c: int = (n + s + turn) % combos.size()
				var got: PackedFloat64Array = _ask(combos[c], states[s], calls)
				if turn == 0:
					if c == 0:
						first.append(got[0])
					continue
				for q: int in questions.size():
					spent[q][c][s].append(got[q])
				moved[c] += int(got[4])
	var order: Array = range(states.size())
	order.sort_custom(func(a: int, b: int) -> bool: return first[a] > first[b])
	for group: Array in [["all %d states" % states.size(), order], ["the dear ones, %d" % int(states.size() * DEAR), order.slice(0, int(states.size() * DEAR))]]:
		print("\n%s, %s: microseconds (ratio to the first row ± spread over %d rounds)" % [map, group[0], rounds])
		print("  %-20s %-18s %-26s %-26s %-26s %-26s %s" % (["map", "body"] + questions + ["own mover did"]))
		for c: int in combos.size():
			var cells: PackedStringArray = []
			for q: int in questions.size():
				cells.append("%-26s" % _sum_up(spent[q], c, group[1], rounds))
			print("  %-20s %-18s %s %.0f %%" % [combos[c].kind, combos[c].what, " ".join(cells), 100.0 * moved[c] / (rounds * states.size())])
	for combo: Dictionary in combos:
		if is_instance_valid(combo.view):
			combo.view.free()
	await process_frame


func _sum_up(of: Array, c: int, which: Array, rounds: int) -> String:
	var mean: float = 0.0
	var base: float = 0.0
	for s: int in which:
		mean += _median(of[c][s]) / which.size()
		base += _median(of[0][s]) / which.size()
	var ratios: PackedFloat64Array = []
	for turn: int in rounds:
		var a: float = 0.0
		var b: float = 0.0
		for s: int in which:
			a += of[c][s][turn]
			b += of[0][s][turn]
		ratios.append(a / b)
	var middle: float = 0.0
	for r: float in ratios:
		middle += r / rounds
	var spread: float = 0.0
	for r: float in ratios:
		spread += (r - middle) * (r - middle) / maxi(1, rounds - 1)
	return "%6.2f (%.2f ±%.2f)" % [mean, mean / base, sqrt(spread)]


static func _median(of: PackedFloat64Array) -> float:
	var list: PackedFloat64Array = of.duplicate()
	list.sort()
	return list[list.size() / 2]


## [step, engine, test, ray, whether the own mover did it]
func _ask(combo: Dictionary, state: Array, calls: int) -> PackedFloat64Array:
	var body: CharacterBody3D = combo.body
	body.global_position = state[0]
	body.velocity = Vector3.ZERO
	body.move_and_slide()
	body.move_and_slide()
	var grounded: bool = state[2]
	if grounded != body.is_on_floor(): # A capsule at an edge, or a hull that was in the air a hair above the floor.
		grounded = body.is_on_floor()
	var from: Vector3 = body.global_position
	var velocity: Vector3 = state[1]
	if grounded:
		velocity.y = 0.0
	var normal: Vector3 = body.get_floor_normal() if grounded else Vector3.UP
	var step: PackedFloat64Array = ClassDB.class_call_static(&"NeonTrial", &"steps", 1, body, combo.shape, RADIUS, 1.8, body.floor_max_angle, from, velocity, grounded, normal, calls)
	var engine: PackedFloat64Array = ClassDB.class_call_static(&"NeonTrial", &"steps", 2, body, combo.shape, RADIUS, 1.8, body.floor_max_angle, from, velocity, grounded, normal, calls)
	var motion: PhysicsTestMotionParameters3D = PhysicsTestMotionParameters3D.new()
	motion.from = Transform3D(Basis.IDENTITY, from)
	motion.motion = velocity * DT
	motion.recovery_as_collision = true
	var result: PhysicsTestMotionResult3D = PhysicsTestMotionResult3D.new()
	var began: int = Time.get_ticks_usec()
	_bench.motions(body.get_rid(), motion, result, calls * 4)
	var test: float = float(Time.get_ticks_usec() - began) / (calls * 4)
	var eye: Vector3 = state[0] + Vector3.UP * 1.62
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(eye, eye + Vector3(state[1].x, -0.5, state[1].z).normalized() * 60.0, 1)
	began = Time.get_ticks_usec()
	_bench.rays(body.get_world_3d().direct_space_state, ray, calls * 8)
	return [step[0], engine[0], test, float(Time.get_ticks_usec() - began) / (calls * 8), step[1]]
