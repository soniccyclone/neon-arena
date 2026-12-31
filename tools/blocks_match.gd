extends SceneTree
## Research for ticket #79: what a whole game tick costs when the map under a running match of 16 bots is swapped, every second or two, between today's
## triangle meshes and other ways of building the same map (tools/blocks_world.gd).
##   godot --headless --path . --fixed-fps 64 -s tools/blocks_match.gd -- [--maps=arena,rooftops] [--kinds=mesh;blocks, one by one] [--seconds=120] [--seed=3]
##       [--every=64]    ticks between two swaps     [--perf-on=NAME,.. --perf-off=NAME,..]
## The same match on the same machine within the same seconds, so nothing else has to be equal. The ticks right after a swap are left out. The order of the
## kinds is drawn anew for every turn. A turn is one pass through all kinds; the ratios are to the first kind, turn by turn, with the standard error of their mean.
## The bots' chart of the ground is made from the meshes before the first swap (`BotGround` reads triangle meshes only).

const SKIP: int = 8

var _stamps: Dictionary[StringName, int] = {}


class Marker extends Node:
	var tool: Object
	var stamp: StringName

	func _physics_process(_delta: float) -> void:
		tool._stamps[stamp] = Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	for map: String in (args.get("maps", "arena,rooftops") as String).split(","):
		await _measure(map, args)
	quit()


func _measure(map: String, args: Dictionary) -> void:
	var world: GDScript = load("res://tools/blocks_world.gd")
	var kinds: PackedStringArray = (args.get("kinds", ";".join(world.KINDS.keys())) as String).split(";")
	var game: Node = root.get_node("Game")
	game.config.time_limit_sec = 0.0
	game.config.kill_limit = 0
	var scene: Node = (load(world.MAPS[map]) as PackedScene).instantiate()
	root.add_child(scene)
	var sim: Node3D = (load("res://game/bots/debug/bot_sim.gd") as GDScript).new()
	root.add_child(sim)
	await sim.wait_for_navigation(self)
	sim.base_seed = args.get("seed", "3").to_int()
	sim.start(8)
	var markers: Array[Node] = []
	for row: Array in [[&"start", -(1 << 31)], [&"bots", -1], [&"end", (1 << 31) - 1]]:
		var marker: Marker = Marker.new()
		marker.tool = self
		marker.stamp = row[0]
		marker.process_physics_priority = row[1]
		root.add_child(marker)
		markers.append(marker)
	for i: int in 64 * 6:
		await process_frame
	# Today's bodies out of the map, and every kind as a branch of its own that is in the tree or not.
	for body: Node in scene.get_node("Map").find_children("*", "StaticBody3D", true, false):
		body.free()
	var branches: Array[Node3D] = []
	for kind: String in kinds:
		var branch: Node3D = Node3D.new()
		world.build(branch, map, kind)
		branches.append(branch)
	var every: int = args.get("every", "64").to_int()
	var turns: int = maxi(2, int(args.get("seconds", "120").to_float() * 64.0 / every / kinds.size()))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 79
	# [part][kind] -> mean per turn, and all ticks for the dear ones.
	var parts: Array[String] = ["whole tick", "characters, weapons", "bot brains"]
	var means: Array = []
	var all: Array = []
	for p: int in parts.size():
		means.append([])
		all.append([])
		for k: int in kinds.size():
			means[p].append(PackedFloat64Array())
			all[p].append(PackedFloat64Array())
	for turn: int in turns:
		var order: Array = range(kinds.size())
		for i: int in range(order.size() - 1, 0, -1):
			var other: int = rng.randi() % (i + 1)
			var kept: int = order[i]
			order[i] = order[other]
			order[other] = kept
		for k: int in order:
			root.add_child(branches[k])
			var sums: PackedFloat64Array = [0.0, 0.0, 0.0]
			var brains_before: int = sim.brain_usec
			for tick: int in every:
				await process_frame
				var now: int = Time.get_ticks_usec()
				var brains: float = sim.brain_usec - brains_before
				brains_before = sim.brain_usec
				if tick < SKIP:
					continue
				var values: PackedFloat64Array = [brains + now - _stamps[&"bots"], _stamps[&"end"] - _stamps[&"bots"], brains]
				for p: int in parts.size():
					sums[p] += values[p]
					all[p][k].append(values[p])
			for p: int in parts.size():
				means[p][k].append(sums[p] / (every - SKIP) / 1000.0)
			root.remove_child(branches[k])
	print("\n%s: %d turns of %d ticks per kind, seed %d, %d kills, %d deaths by falling%s" % [map, turns, every - SKIP, sim.base_seed, sim.kills, sim.world_deaths,
			", switches: " + load("res://game/perf/perf_switches.gd").get_changed()])
	print("  %-22s %-22s %s" % ["", "ms per tick", "ratio to %s, turn by turn, ± standard error; the dearest 5 %% / 1 %% of the ticks begin at" % kinds[0]])
	for p: int in parts.size():
		print("  " + parts[p])
		for k: int in kinds.size():
			var ratio: PackedFloat64Array = []
			var mean: float = 0.0
			var of_all: float = 0.0
			for turn: int in turns:
				ratio.append(means[p][k][turn] - means[p][0][turn])
				mean += ratio[turn] / turns
				of_all += means[p][k][turn] / turns
			var error: float = 0.0
			for r: float in ratio:
				error += (r - mean) * (r - mean)
			error = sqrt(error / (turns - 1) / turns)
			var base: float = of_all - mean
			var list: PackedFloat64Array = all[p][k]
			list.sort()
			print("    %-20s %.3f   %+.3f ±%.3f ms  (%.2f ±%.2f)   %.3f / %.3f" % [kinds[k], of_all, mean, error, of_all / base, error / base,
					list[int(list.size() * 0.95)] / 1000.0, list[int(list.size() * 0.99)] / 1000.0])
	for branch: Node3D in branches:
		branch.free()
	for marker: Node in markers:
		marker.free()
	game.reset_match()
	sim.free()
	scene.free()
	for i: int in 3:
		await process_frame
