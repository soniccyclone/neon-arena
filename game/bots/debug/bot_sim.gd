class_name BotSim
extends Node3D
## Bots-only match with statistics, for tests and balancing. As a scene:
##   godot --headless --path . --fixed-fps 64 res://game/bots/debug/bot_sim.tscn -- --minutes=3 --per-team=8
##       [--map=res://...tscn] [--difficulty=0|1|2] [--team1=0|1|2] [--bot-debug]
## It drives the brains itself (just before the characters) so their cost can be measured.

const CHARACTER: PackedScene = preload("res://game/character/character.tscn")
const ARENA: String = "res://game/maps/arena/arena.tscn"
const GREYBOX: String = "res://game/levels/greybox.tscn"
const SAMPLE_SEC: float = 0.5
const STILL_RADIUS: float = 1.0


class Track:
	var character: Character
	var brain: BotBrain
	var respawn_in: float = -1.0
	var anchor: Vector3
	var still_sec: float = 0.0
	var worst_still_sec: float = 0.0
	var worst_at: Vector3
	var worst_state: String = ""
	var travelled: float = 0.0
	var last: Vector3
	var stuck_seen: int = 0


var tracks: Array[Track] = []
var kills_by_weapon: Dictionary[StringName, int] = {}
var kills: int = 0
var headshots: int = 0
var world_deaths: int = 0
var kill_distances: PackedFloat32Array = []
## Rounded position -> number of times the stuck recovery fired there.
var stuck_spots: Dictionary[Vector3i, int] = {}
var state_ticks: Dictionary[String, int] = {}
## Samples per lane of the map (by position, not by assignment).
var lane_ticks: Array[int] = [0, 0, 0]
var brain_usec: int = 0
var worst_tick_usec: int = 0
var ticks: int = 0
var elapsed: float = 0.0

var _next_sample: float = 0.0
var _limit_sec: float = 0.0


func _init() -> void:
	process_physics_priority = -10


func _ready() -> void:
	if get_tree().current_scene != self:
		return
	var args: Dictionary[String, String] = CmdArgs.extra
	var map: String = args.get("map", ARENA if ResourceLoader.exists(ARENA) else GREYBOX)
	add_child((load(map) as PackedScene).instantiate())
	var minutes: float = args.get("minutes", "2").to_float()
	Game.config.time_limit_sec = 0.0
	Game.config.kill_limit = 0
	await get_tree().physics_frame
	var level_0: int = args.get("difficulty", "1").to_int()
	print("map %s, %s min" % [map, minutes])
	start(args.get("per-team", "8").to_int(), level_0, args.get("team1", str(level_0)).to_int())
	_limit_sec = minutes * 60.0


func start(per_team: int, difficulty_0: int = 1, difficulty_1: int = 1) -> void:
	Game.kill_reported.connect(_on_kill)
	for i: int in per_team * 2:
		var track: Track = Track.new()
		var c: Character = CHARACTER.instantiate() as Character
		c.team = i % 2
		c.display_name = "Bot%02d" % i
		add_child(c)
		c.respawn(SpawnPoints.pick(get_tree(), c.team))
		track.character = c
		track.brain = BotBrain.new()
		track.brain.difficulty = (difficulty_0 if c.team == 0 else difficulty_1) as MatchConfig.Difficulty
		c.add_child(track.brain)
		track.brain.set_physics_process(false)
		track.last = c.global_position
		track.anchor = track.last
		tracks.append(track)
	Game.start_match()


func _physics_process(delta: float) -> void:
	if tracks.is_empty() or Game.state != Game.MatchState.PLAYING:
		return
	elapsed += delta
	ticks += 1
	for t: Track in tracks:
		if not t.character.alive:
			t.respawn_in -= delta
			if t.respawn_in <= 0.0:
				t.character.respawn(SpawnPoints.pick(get_tree(), t.character.team), Game.config.spawn_protection_sec)
				t.last = t.character.global_position
				t.anchor = t.last
				t.still_sec = 0.0
	var began: int = Time.get_ticks_usec()
	for t: Track in tracks:
		t.brain._physics_process(delta)
	var spent: int = Time.get_ticks_usec() - began
	brain_usec += spent
	if elapsed > 1.0: # The first ticks build the shared point list.
		worst_tick_usec = maxi(worst_tick_usec, spent)
	if elapsed >= _next_sample:
		_next_sample = elapsed + SAMPLE_SEC
		_sample()
	if _limit_sec > 0.0 and elapsed >= _limit_sec:
		_limit_sec = 0.0
		print(get_report())
		Game.end_match()
		get_tree().quit()


func get_worst_still() -> Track:
	var worst: Track = tracks[0]
	for t: Track in tracks:
		if t.worst_still_sec > worst.worst_still_sec:
			worst = t
	return worst


func get_mean_tick_ms() -> float:
	return brain_usec / 1000.0 / maxi(1, ticks)


func get_report() -> String:
	var lines: PackedStringArray = []
	lines.append("%.0f s, kills %d (cyan %d, amber %d), headshot %d, world deaths %d, weapons %s" % [
			elapsed, kills, Game.scores[0], Game.scores[1], headshots, world_deaths, kills_by_weapon])
	kill_distances.sort()
	if not kill_distances.is_empty():
		lines.append("kill distance median %.1f m, max %.1f m" % [kill_distances[kill_distances.size() / 2], kill_distances[-1]])
	lines.append("brains: mean %.3f ms, worst %.3f ms per tick for %d bots" % [
			get_mean_tick_ms(), worst_tick_usec / 1000.0, tracks.size()])
	var total: float = 0.0
	for n: int in state_ticks.values():
		total += n
	for state: String in state_ticks:
		lines.append("  %-6s %4.1f %%" % [state, 100.0 * state_ticks[state] / total])
	lines.append("  samples per lane: %s" % [lane_ticks])
	for t: Track in tracks:
		lines.append("  %s k%d d%d travelled %.0f m, longest still %.1f s at %s (%s)" % [t.character.display_name,
				t.character.kills, t.character.deaths, t.travelled, t.worst_still_sec, t.worst_at.snappedf(0.1), t.worst_state])
	var spots: Array[Vector3i] = stuck_spots.keys()
	spots.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return stuck_spots[a] > stuck_spots[b])
	for spot: Vector3i in spots.slice(0, 12):
		lines.append("  stuck x%d near %s" % [stuck_spots[spot], spot])
	if not tracks.is_empty() and tracks[0].brain.world != null:
		var world: BotWorld = tracks[0].brain.world
		for i: int in world.bad_points:
			lines.append("  unreachable point %s" % world.points[i])
	return "\n".join(lines)


func _sample() -> void:
	for t: Track in tracks:
		var c: Character = t.character
		if not c.alive:
			continue
		var state: String = t.brain.get_state_name()
		state_ticks[state] = state_ticks.get(state, 0) + 1
		if t.brain.world != null and not t.brain.world.points.is_empty():
			lane_ticks[t.brain.world.get_lane_at(c.global_position)] += 1
		t.travelled += t.last.distance_to(c.global_position)
		t.last = c.global_position
		if t.brain.nav != null and t.brain.nav.stuck_count != t.stuck_seen:
			t.stuck_seen = t.brain.nav.stuck_count
			var spot: Vector3i = Vector3i(c.global_position.round())
			stuck_spots[spot] = stuck_spots.get(spot, 0) + 1
		if c.global_position.distance_to(t.anchor) > STILL_RADIUS:
			t.anchor = c.global_position
			t.still_sec = 0.0
			continue
		t.still_sec += SAMPLE_SEC
		if fmod(t.still_sec, 4.0) == 0.0:
			print("still for %.0f s: %s (%s) at %s, move %s, target %s, goal %s, failed %s, crouch %s, %s hp %d" % [
					t.still_sec, c.display_name, state, c.global_position, c.intent.move, t.brain.target != null,
					t.brain.nav.goal if t.brain.nav.has_goal else Vector3.INF, t.brain.nav.failed, c.crouching,
					c.weapons.current.def.id, c.health])
		if t.still_sec > t.worst_still_sec:
			t.worst_still_sec = t.still_sec
			t.worst_at = c.global_position
			t.worst_state = state


func _on_kill(killer: Character, victim: Character, weapon_id: StringName, headshot: bool) -> void:
	for t: Track in tracks:
		if t.character == victim:
			t.respawn_in = Game.config.respawn_delay_sec
	if killer == null:
		world_deaths += 1
		print("world death: %s (%s) at %s, velocity %s" % [victim.display_name, weapon_id, victim.global_position, victim.velocity])
		return
	kills += 1
	headshots += int(headshot)
	kills_by_weapon[weapon_id] = kills_by_weapon.get(weapon_id, 0) + 1
	kill_distances.append(killer.global_position.distance_to(victim.global_position))
