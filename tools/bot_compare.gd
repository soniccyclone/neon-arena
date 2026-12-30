extends SceneTree
## Do bots still play the same after a change that alters matches in detail? Plays seeded bots-only matches of 16, headless, writes down what matters
## of each, and compares two sets of them: means, their spread, and whether they differ by more than chance.
##   godot --headless --path . --fixed-fps 64 -s tools/bot_compare.gd -- --out=FILE [--map=arena|rooftops|both] [--seeds=1-20] [--minutes=4]
##       [--difficulty=0|1|2] [--perf-on=NAME,.. --perf-off=NAME,..]      plays, and adds one line per match to FILE
##   godot --headless --path . -s tools/bot_compare.gd -- --compare=FILE,FILE,..
##                                                                          a table per map: the first file against each of the others
## Reaction: an enemy comes into view (range, field of view and a ray of its own, every second tick; out of view for a second before that) of a bot
## with nobody to fight. "to target" is the time until the bot fights this one, "to shot" until its first shot at it. Those that go out of view
## again before that count as "missed".

const MAPS: Dictionary[String, String] = {"arena": "res://game/maps/arena/arena.tscn", "rooftops": "res://game/maps/rooftops/rooftops.tscn"}
## An enemy may be hidden this long, seconds, and it is still the same occasion.
const BLINK: float = 0.25
const FRESH: float = 1.0
## Key -> what the table calls it.
const SHOWN: Dictionary[String, String] = {
	"kills_per_min": "kills a minute", "hit_rate": "shots that hit, %", "headshots": "kills by headshot, %", "to_target": "reaction, to target, s",
	"to_shot": "reaction, to first shot, s", "missed": "came into view and went, %", "falls": "falls by themselves", "stuck": "times stuck", "still": "longest still, s",
	"vaults": "jumps over cover", "vault_misses": "jumps that failed", "vantage_time": "time on vantage points, %", "high": "time on high ground, %",
	"coverage": "map visited, %", "crowding": "time in the busiest tenth, %", "swaps": "weapons fetched", "restocks": "rounds fetched", "pads": "of both, from pads",
	"travelled": "metres per bot", "sprinting": "time sprinting, %", "kill_distance": "median range of kills, m", "long_kills": "kills by LONG, %",
	"close_kills": "kills by CLOSE, %", "mid_kills": "kills by MID, %", "fight": "time fighting, %", "cover": "time in cover, %", "hunt": "time hunting, %",
	"grab": "time fetching, %", "raider_depth": "time in the enemy third, %",
}


## One bot and one enemy.
class Meeting:
	var seen_at: float = -100.0
	var began: float = -1.0
	var targeted: float = -1.0


var _meetings: Dictionary[Vector2i, Meeting] = {}
var _to_target: Array[float] = []
var _to_shot: Array[float] = []
var _missed: int = 0
var _now: float = 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	if args.has("compare"):
		_compare((args["compare"] as String).split(",", false))
		quit()
		return
	var span: PackedStringArray = (args.get("seeds", "1-20") as String).split("-")
	for map: String in MAPS:
		if args.get("map", "both") in ["both", map]:
			for number: int in range(span[0].to_int(), span[-1].to_int() + 1):
				var row: Dictionary = await _match(map, number, args)
				print(JSON.stringify(row))
				var path: String = args["out"]
				var file: FileAccess = FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
				file.seek_end()
				file.store_line(JSON.stringify(row))
				file.close()
	quit()


func _match(map: String, seed_value: int, args: Dictionary) -> Dictionary:
	var game: Node = root.get_node("Game")
	game.config.time_limit_sec = 0.0
	game.config.kill_limit = 0
	var scene: Node = (load(MAPS[map]) as PackedScene).instantiate()
	root.add_child(scene)
	var sim: Node3D = (load("res://game/bots/debug/bot_sim.gd") as GDScript).new()
	root.add_child(sim)
	await sim.wait_for_navigation(self)
	sim.base_seed = seed_value
	_meetings.clear()
	_to_target.clear()
	_to_shot.clear()
	_missed = 0
	_now = 0.0
	var level: int = args.get("difficulty", "1").to_int()
	sim.start(8, level, level)
	for t: Object in sim.tracks:
		t.character.fired.connect(_on_fired.bind(t))
	var ticks: int = int(args.get("minutes", "4").to_float() * 60.0 * 64.0)
	for i: int in ticks:
		await process_frame
		_now += 1.0 / 64.0
		if i % 2 == 0:
			_watch(sim.tracks)
	var row: Dictionary = _sum_up(sim, map, seed_value)
	game.reset_match()
	sim.free()
	scene.free()
	for i: int in 3:
		await process_frame
	return row


func _watch(tracks: Array) -> void:
	for a: Object in tracks:
		var me: Node3D = a.character
		var brain: Node = a.brain
		if not me.alive or brain.senses == null:
			continue
		var eye: Vector3 = me.get_eye_position()
		var facing: Vector3 = Basis.from_euler(Vector3(me.pitch, me.yaw, 0.0)) * Vector3.FORWARD
		var reach: float = brain.get_sight_range()
		var half: float = deg_to_rad(brain.skill.fov_deg) * 0.5
		var space: PhysicsDirectSpaceState3D = me.get_world_3d().direct_space_state
		for b: Object in tracks:
			if b.character.team == me.team:
				continue
			var key: Vector2i = Vector2i(_index_of(me), _index_of(b.character))
			var meeting: Meeting = _meetings.get(key)
			if meeting == null:
				meeting = Meeting.new()
				_meetings[key] = meeting
			var to: Vector3 = b.character.get_aim_point() - eye
			var seen: bool = b.character.alive and to.length() < reach and facing.angle_to(to) < half \
					and (_is_clear(space, eye, b.character.get_aim_point()) or _is_clear(space, eye, b.character.get_head_position()))
			if meeting.began >= 0.0 and meeting.targeted < 0.0 and brain.target != null and brain.target.who == b.character:
				meeting.targeted = _now
				_to_target.append(_now - meeting.began)
			if seen:
				if _now - meeting.seen_at > FRESH:
					meeting.began = _now if brain.target == null else -1.0
					meeting.targeted = -1.0
				meeting.seen_at = _now
			elif meeting.began >= 0.0 and _now - meeting.seen_at > BLINK:
				_missed += int(meeting.targeted < 0.0)
				meeting.began = -1.0


func _is_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()


func _on_fired(_weapon: Object, _shot: Object, track: Object) -> void:
	var target: Object = track.brain.target
	if target == null:
		return
	var mine: int = _index_of(track.character)
	var other: Meeting = _meetings.get(Vector2i(mine, _index_of(target.who)))
	if other != null and other.began >= 0.0:
		_to_shot.append(_now - other.began)
		other.began = -1.0


func _index_of(c: Object) -> int:
	return (c.display_name as String).trim_prefix("Bot").to_int()


func _sum_up(sim: Node, map: String, seed_value: int) -> Dictionary:
	var shots: int = 0
	var hits: int = 0
	var stuck: int = 0
	var travelled: float = 0.0
	var vaults: Vector2i = Vector2i.ZERO
	for t: Object in sim.tracks:
		shots += t.shots
		hits += t.hits
		stuck += t.brain.nav.stuck_count
		travelled += t.travelled / sim.tracks.size()
		vaults += Vector2i(t.brain.nav.vault.done_count, t.brain.nav.vault.miss_count)
	var census: Object = sim.census
	var kills: float = maxf(1.0, sim.kills)
	var states: float = 0.0
	for n: int in sim.state_ticks.values():
		states += n
	var distances: Array = Array(sim.kill_distances)
	distances.sort()
	return {
		"map": map, "seed": seed_value, "kills_per_min": sim.kills / sim.elapsed * 60.0, "hit_rate": 100.0 * hits / maxi(1, shots),
		"headshots": 100.0 * sim.headshots / kills, "to_target": _median(_to_target), "to_shot": _median(_to_shot), "meetings": _to_target.size(),
		"missed": 100.0 * _missed / maxi(1, _missed + _to_target.size()), "falls": sim.world_deaths, "stuck": stuck, "still": sim.get_worst_still().worst_still_sec,
		"vaults": vaults.x, "vault_misses": vaults.y, "vantage_time": 100.0 * census.get_vantage_time(), "high": 100.0 * census.get_high_time(),
		"coverage": 100.0 * census.get_coverage(), "crowding": 100.0 * census.get_crowding(), "swaps": sim.pickups["swaps"], "restocks": sim.pickups["restocks"],
		"pads": sim.pickups["map"], "travelled": travelled, "sprinting": 100.0 * sim.stamina_ticks[1] / maxi(1, sim.stamina_ticks[0]),
		"kill_distance": distances[distances.size() / 2] if not distances.is_empty() else 0.0,
		"mid_kills": 100.0 * census.roles[0].get("kills", 0) / kills, "long_kills": 100.0 * census.roles[1].get("kills", 0) / kills,
		"close_kills": 100.0 * census.roles[2].get("kills", 0) / kills, "fight": 100.0 * sim.state_ticks.get("fight", 0) / states,
		"cover": 100.0 * sim.state_ticks.get("cover", 0) / states, "hunt": 100.0 * sim.state_ticks.get("hunt", 0) / states,
		"grab": 100.0 * sim.state_ticks.get("grab", 0) / states, "raider_depth": 100.0 * census.thirds[2] / maxi(1, census.samples),
	}


func _median(list: Array[float]) -> float:
	if list.is_empty():
		return 0.0
	list.sort()
	return list[list.size() / 2]


# --- Comparing ----------------------------------------------------------------------------------

func _compare(files: PackedStringArray) -> void:
	var sets: Array[Array] = []
	for path: String in files:
		var rows: Array = []
		for line: String in FileAccess.get_file_as_string(path).split("\n", false):
			rows.append(JSON.parse_string(line))
		sets.append(rows)
	for map: String in MAPS:
		var first: Array = _of_map(sets[0], map)
		if first.is_empty():
			continue
		for i: int in range(1, sets.size()):
			var other: Array = _of_map(sets[i], map)
			print("\n%s: %s (%d matches) against %s (%d). ± is the standard error of a mean; the last column is the difference in standard errors, 2 and less is chance" % [
					map, files[0].get_file(), first.size(), files[i].get_file(), other.size()])
			for key: String in SHOWN:
				var a: Vector2 = _mean(first, key)
				var b: Vector2 = _mean(other, key)
				var error: float = sqrt(a.y * a.y + b.y * b.y)
				var off: float = (b.x - a.x) / error if error > 0.0 else 0.0
				print("  %-30s %8.2f ±%5.2f   %8.2f ±%5.2f   %+5.1f%s" % [SHOWN[key], a.x, a.y, b.x, b.y, off, "  <--" if absf(off) > 2.0 else ""])


func _of_map(rows: Array, map: String) -> Array:
	return rows.filter(func(row: Dictionary) -> bool: return row["map"] == map)


## Mean and its standard error.
func _mean(rows: Array, key: String) -> Vector2:
	var sum: float = 0.0
	for row: Dictionary in rows:
		sum += row[key]
	var mean: float = sum / rows.size()
	var squares: float = 0.0
	for row: Dictionary in rows:
		squares += (row[key] - mean) ** 2
	return Vector2(mean, sqrt(squares / maxi(1, rows.size() - 1) / rows.size()))
