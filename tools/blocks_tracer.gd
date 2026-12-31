extends SceneTree
## Research for ticket #79: the map's blocks asked directly (`NeonTrial.sweep`, a line against blocks grown by the body, as the shooters of around 2000 did it)
## beside the engine's one test of a move, for the same moves of a real match: what each costs and whether they agree on how far the body gets.
## Then as a filter: how often it finds the way clear for a body that is wider by some centimetres, for all moves recorded, and whether the engine ever met something there.
##   godot --headless --path . -s tools/blocks_tracer.gd -- [--states=800] [--rounds=5] [--from=blocks|triangles]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	var world: GDScript = load("res://tools/blocks_world.gd")
	var bench: Object = ClassDB.instantiate(&"NeonBench")
	var rounds: int = args.get("rounds", "5").to_int()
	for map: String in world.MAPS:
		var trial: Object = ClassDB.instantiate(&"NeonTrial")
		if args.get("from", "blocks") == "triangles": # Of the map as it is: no help from the map scripts needed.
			var scene: Node = (load("res://assets/maps/%s.glb" % map) as PackedScene).instantiate()
			for node: Node in scene.find_children("*", "CollisionShape3D", true, false):
				trial.add_triangles((node.shape as ConcavePolygonShape3D).get_faces())
			scene.free()
		else:
			var data: Dictionary = world.read(map)
			for piece: Dictionary in data.pieces:
				trial.add_block(world.points_of(piece.points))
			for group: String in data.rest:
				trial.add_triangles(world.points_of(data.rest[group]))
		var began: int = Time.get_ticks_usec()
		trial.build()
		print("%s: tree over the blocks in %.2f ms" % [map, (Time.get_ticks_usec() - began) / 1000.0])
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 79
		var states: Array = (FileAccess.open(world.FOLDER + map + "_states.dat", FileAccess.READ).get_var() as Array).filter(func(s: Array) -> bool: return s[3] > 1.7 and s[1].length() > 0.5)
		var picked: Array = []
		for i: int in args.get("states", "800").to_int():
			picked.append(states[rng.randi() % states.size()])
		for kind: String in ["mesh", "blocks, one by one"]:
			var branch: Node3D = Node3D.new()
			root.add_child(branch)
			world.build(branch, map, kind)
			var body: CharacterBody3D = CharacterBody3D.new()
			body.collision_layer = 0
			var node: CollisionShape3D = CollisionShape3D.new()
			node.shape = load("res://tools/blocks_bench.gd").make_shape("cylinder", 1.8)
			node.position.y = 0.9
			body.add_child(node)
			root.add_child(body)
			for i: int in 3:
				await physics_frame
			for wider: float in [0.0, 0.01, 0.02, 0.05]:
				_filter(trial, body, states, wider)
			for length: float in [1.0 / 64.0, 0.2]: # A tick; and a fifth of a second, to have it meet more.
				var motion: PhysicsTestMotionParameters3D = PhysicsTestMotionParameters3D.new()
				motion.margin = 0.0
				var result: PhysicsTestMotionResult3D = PhysicsTestMotionResult3D.new()
				var ratios: PackedFloat64Array = []
				var costs: Vector2 = Vector2.ZERO
				var both: int = 0
				var only_engine: int = 0
				var only_own: int = 0
				var offs: PackedFloat64Array = []
				trial.take_counts()
				for turn: int in rounds:
					var spent: Vector2 = Vector2.ZERO
					for state: Array in picked:
						var from: Vector3 = state[0] + Vector3.UP * 0.02 # Off the floor by 2 cm, as the game's mover does it.
						var way: Vector3 = Vector3(state[1].x, maxf(state[1].y, 0.0) if state[2] else state[1].y, state[1].z) * length
						motion.from = Transform3D(Basis.IDENTITY, from)
						motion.motion = way
						var at: int = Time.get_ticks_usec()
						bench.motions(body.get_rid(), motion, result, 16)
						spent.x += (Time.get_ticks_usec() - at) / 16.0
						var own: PackedFloat64Array = trial.sweep(from, way, 0.38, 1.8, 64)
						spent.y += own[0]
						if turn > 0:
							continue
						var hit: bool = PhysicsServer3D.body_test_motion(body.get_rid(), motion, result)
						var engine_far: float = (result.get_travel().length() if hit else way.length())
						var own_far: float = own[1] * way.length()
						both += int(hit and own[1] < 1.0)
						only_engine += int(hit and own[1] >= 1.0)
						only_own += int(not hit and own[1] < 1.0)
						offs.append(absf(engine_far - own_far))
						if args.has("show") and offs[-1] > 0.01:
							print("    ", state, " engine ", engine_far, " ", result.get_collision_normal(), " own ", own)
					ratios.append(spent.y / spent.x)
					costs += spent / picked.size() / rounds
				offs.sort()
				ratios.sort()
				print("  %-20s %.0f ms of way: engine %.2f us, own %.3f us, ratio %.3f (%.3f to %.3f), %.1f blocks looked at; meet something: both %d, engine only %d, own only %d of %d; way apart: 90 %% %.4f m, 98 %% %.4f, worst %.3f" % [
						kind, length * 1000.0, costs.x, costs.y, ratios[ratios.size() / 2], ratios[0], ratios[-1], trial.take_counts()[0], both, only_engine, only_own, picked.size(),
						offs[int(offs.size() * 0.9)], offs[int(offs.size() * 0.98)], offs[-1]])
			body.free()
			branch.free()
			await physics_frame
	quit()


func _filter(trial: Object, body: CharacterBody3D, states: Array, wider: float) -> void:
	var motion: PhysicsTestMotionParameters3D = PhysicsTestMotionParameters3D.new()
	motion.margin = 0.0
	var clear: int = 0
	var wrong: int = 0
	for state: Array in states:
		var from: Vector3 = state[0] + Vector3.UP * 0.02
		var way: Vector3 = Vector3(state[1].x, maxf(state[1].y, 0.0) if state[2] else state[1].y, state[1].z) / 64.0
		if trial.sweep(from, way, 0.38 + wider, 1.8 + wider, 1)[1] < 1.0:
			continue
		clear += 1
		motion.from = Transform3D(Basis.IDENTITY, from)
		motion.motion = way
		wrong += int(PhysicsServer3D.body_test_motion(body.get_rid(), motion))
	print("    as a filter, %.0f cm wider: %.1f %% of %d moves clear, the engine met something in %d of those" % [wider * 100.0, 100.0 * clear / states.size(), states.size(), wrong])
