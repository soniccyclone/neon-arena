extends SceneTree
## Every move a player has (`tests/moves_run.gd`, 90 s with fixed inputs), tick by tick, on the greybox of the tests and from the spawn points of both maps.
##   godot --headless --path . -s tools/move_compare.gd -- --save=FILE         keeps every place and speed, prints a hash over all their bits
##   godot --headless --path . -s tools/move_compare.gd -- --compare=FILE [--perf-on=NAME,.. --perf-off=NAME,..]
##       the same moves with other switches (game/perf/perf_switches.gd) or another version of the game: how far from the kept ones and where first. The run starts from a fixed place every six seconds, so an early difference does not spoil the rest.
## Also microseconds per tick of the character, which are only worth comparing on a quiet machine.

const STRETCH: int = 64 * 6
const TICKS: int = 64 * 90 # As in moves_run.gd.
const LEVELS: Dictionary[String, String] = {"greybox": "res://game/levels/greybox.tscn", "arena": "res://game/maps/arena/arena.tscn",
		"rooftops": "res://game/maps/rooftops/rooftops.tscn"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	var moves: GDScript = load("res://tests/moves_run.gd") # Not before the autoloads are there.
	var kept: Dictionary = FileAccess.open(args["compare"], FileAccess.READ).get_var() if args.has("compare") else {}
	var ways: Dictionary = {}
	for level: String in LEVELS:
		var scene: Node = (load(LEVELS[level]) as PackedScene).instantiate()
		root.add_child(scene)
		for i: int in 4:
			await physics_frame
		var starts: Array[Vector3] = []
		starts.assign(moves.STARTS)
		if level != "greybox":
			starts.clear()
			for i: int in 8:
				for team: int in 2:
					starts.append((get_nodes_in_group("spawn_team%d" % team)[i] as Node3D).global_position)
		var c: Node = (load("res://game/character/character.tscn") as PackedScene).instantiate()
		scene.add_child(c)
		c.set_physics_process(false)
		var began: int = Time.get_ticks_usec()
		ways[level] = moves.play(c, 1.0 / 64.0, starts)
		var spent: int = Time.get_ticks_usec() - began
		print("%s: %08x, %.1f us a tick" % [level, hash(ways[level]) & 0xffffffff, float(spent) / TICKS])
		if not kept.is_empty():
			_compare(kept[level], ways[level])
		scene.free()
		await process_frame
	if args.has("save"):
		FileAccess.open(args["save"], FileAccess.WRITE).store_var(ways)
	quit()


func _compare(before: PackedVector3Array, after: PackedVector3Array) -> void:
	var worst: float = 0.0
	var worst_at: int = 0
	var first: int = -1
	var apart: int = 0 # Stretches of six seconds that ended more than 1 mm apart from how they did.
	var far: int = 0
	var firsts: PackedStringArray = []
	var stretch_off: bool = false
	for tick: int in TICKS:
		if tick % STRETCH == 0:
			stretch_off = false
		var off: float = before[tick * 2].distance_to(after[tick * 2])
		if off > worst:
			worst = off
			worst_at = tick
		if off > 0.001 and not stretch_off:
			stretch_off = true
			apart += 1
			if first < 0:
				first = tick
			firsts.append("%.2f s (%s, speed %.1f)" % [tick / 64.0, before[tick * 2].snappedf(0.01), before[tick * 2 + 1].length()])
		far += int(off > 0.1)
	print("  largest distance %.6f m at %.2f s; over 1 mm in %d of 15 stretches; over 10 cm in %d of %d ticks" % [worst, worst_at / 64.0, apart, far, TICKS])
	if not firsts.is_empty():
		print("  first over 1 mm: %s" % ", ".join(firsts))
	print("  mean speed %.3f before, %.3f now" % [_speed(before), _speed(after)])



func _speed(way: PackedVector3Array) -> float:
	var sum: float = 0.0
	for tick: int in TICKS:
		sum += Vector2(way[tick * 2 + 1].x, way[tick * 2 + 1].z).length()
	return sum / TICKS
