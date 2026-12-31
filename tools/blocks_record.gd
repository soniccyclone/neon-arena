extends SceneTree
## Research for ticket #79: where bodies are in a real match and how they move, as the questions tools/blocks_bench.gd then asks of a map built in several ways.
##   godot --headless --path . --fixed-fps 64 -s tools/blocks_record.gd -- [--seconds=60] [--seed=5]
## Every 16th tick of everybody alive in a seeded match of 16 bots: [place of the feet, velocity, on the floor, height of the hull]. Into .ticket/blocks/.

const EVERY: int = 16


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	var world: GDScript = load("res://tools/blocks_world.gd")
	for map: String in world.MAPS:
		var game: Node = root.get_node("Game")
		game.config.time_limit_sec = 0.0
		game.config.kill_limit = 0
		var scene: Node = (load(world.MAPS[map]) as PackedScene).instantiate()
		root.add_child(scene)
		var sim: Node3D = (load("res://game/bots/debug/bot_sim.gd") as GDScript).new()
		root.add_child(sim)
		await sim.wait_for_navigation(self)
		sim.base_seed = args.get("seed", "5").to_int()
		sim.start(8)
		var states: Array[Array] = []
		for tick: int in int(args.get("seconds", "60").to_float() * 64.0):
			await process_frame
			if tick % EVERY == 0 and tick > 64 * 4:
				for c: Node in game.characters:
					if c.alive:
						states.append([c.global_position, c.velocity, c.is_on_floor(), c.get_hull_height()])
		var file: FileAccess = FileAccess.open(world.FOLDER + map + "_states.dat", FileAccess.WRITE)
		file.store_var(states)
		file.close()
		print("%s: %d states, %d on the floor, %d faster than 0.5 m/s" % [map, states.size(), states.filter(func(s: Array) -> bool: return s[2]).size(),
				states.filter(func(s: Array) -> bool: return s[1].length() > 0.5).size()])
		game.reset_match()
		sim.free()
		scene.free()
		for i: int in 3:
			await process_frame
	quit()
