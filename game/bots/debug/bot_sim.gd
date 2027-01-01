class_name BotSim
extends Node3D
## Bots-only match with statistics, for tests and balancing. As a scene:
##   godot --headless --path . --fixed-fps 64 res://game/bots/debug/bot_sim.tscn -- --minutes=3 --per-team=8
##       [--map=res://...tscn] [--difficulty=0|1|2] [--team1=0|1|2] [--bot-debug] [--seed=N]
##       [--no-pads]                        no weapons on the map and none dropped
##       [--proxy]                          the first bot plays like an average person (HUMAN)
##       [--set=normal.aim_error_deg:2,roam_linger_sec:4,...]   try BotTuning values without editing files
## It drives the brains itself (just before the characters) so their cost can be measured.

const CHARACTER: PackedScene = preload("res://game/character/character.tscn")
const ARENA: String = "res://game/maps/arena/arena.tscn"
const GREYBOX: String = "res://game/levels/greybox.tscn"
const SAMPLE_SEC: float = 0.5
const STILL_RADIUS: float = 1.0
## Stand-in for an average player. Calibrated by its hit rate, 18-22 %.
const HUMAN: Dictionary[StringName, float] = {
	&"reaction_sec": 0.36, &"fov_deg": 100.0, &"sight_range": 60.0, &"hear_guns_range": 45.0, &"hear_steps_range": 10.0,
	&"turn_rate_deg": 500.0, &"turn_gain": 10.0, &"aim_error_deg": 1.0, &"first_error_scale": 2.2, &"settle_sec": 0.5,
	&"error_per_angular_speed": 0.03, &"error_per_metre": 0.005, &"tracking": 0.6, &"recoil_control": 0.5, &"head_aim_chance": 0.1,
	&"burst_near_sec": 1.5, &"burst_far_sec": 0.45, &"burst_pause_sec": 0.2, &"pistol_interval": 0.25,
	&"pistol_swap_chance": 0.6, &"aggression": 0.6, &"dodge": 0.75, &"dodge_jumps_per_sec": 0.1, &"retreat_health": 35.0,
}
## Score that would end a default match.
const MATCH_KILLS: int = 50


class Track:
	var character: Character
	var brain: BotBrain
	var respawn_in: float = -1.0
	var anchor: Vector3
	var still_sec: float = 0.0
	var worst_still_sec: float = 0.0
	var worst_at: Vector3
	## The same for a bot that holds a vantage point, which is allowed to wait there (`BotPerch.is_holding`). Not in `worst_still_sec`.
	var perched_sec: float = 0.0
	var worst_perched_sec: float = 0.0
	var worst_state: String = ""
	var travelled: float = 0.0
	var last: Vector3
	var stuck_seen: int = 0
	var shots: int = 0
	var hits: int = 0


var tracks: Array[Track] = []
var kills_by_weapon: Dictionary[StringName, int] = {}
## Weapons swapped for, times that rounds were taken and how many, and times that a map pickup gave either.
var pickups: Dictionary[String, int] = {"swaps": 0, "restocks": 0, "rounds": 0, "map": 0}
## Hammers taken, swings that came down, kills by the swing itself and by the shockwave, victims thrown, and deaths in the sea or the street after that.
var hammer: Dictionary[String, int] = {"taken": 0, "swings": 0, "lunges": 0, "missed": 0, "wave": 0, "thrown": 0, "sea": 0}
## Dropped weapons lying around: summed over the ticks, and the most at once.
var drops_sum: int = 0
var drops_peak: int = 0
## Ticks with as many as `PickupTuning.max_drops` allows.
var drops_full: int = 0
var kills: int = 0
var headshots: int = 0
var world_deaths: int = 0
var kill_distances: PackedFloat32Array = []
## Weapon -> how often it was taken, its shots, hits and hits to the head, and the distances of its kills.
var by_weapon: Dictionary[StringName, Dictionary] = {}
## Rounded position -> number of times the stuck recovery fired there.
var stuck_spots: Dictionary[Vector3i, int] = {}
var state_ticks: Dictionary[String, int] = {}
## Samples of living bots: all, sprinting, out of stamina.
var stamina_ticks: Array[int] = [0, 0, 0]
## Samples per lane of the map (by position, not by assignment).
var lane_ticks: Array[int] = [0, 0, 0]
var brain_usec: int = 0
var worst_tick_usec: int = 0
var ticks: int = 0
var elapsed: float = 0.0
## How the map is used.
var census: BotCensus = BotCensus.new()

## Kills by the victim's lane.
var lane_kills: Array[int] = [0, 0, 0]
var early_world_deaths: int = 0
var match_minutes: float = 0.0
var use_proxy: bool = false
## Not 0: seeds every bot and weapon, so a run can be repeated exactly.
var base_seed: int = 0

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
	await wait_for_navigation(get_tree())
	_apply_overrides(args.get("set", ""))
	use_proxy = args.has("proxy")
	if args.has("no-pads"):
		for pickup: WeaponPickup in WeaponPickup.all.duplicate():
			pickup.free()
		Game.character_registered.connect(func(c: Character) -> void:
			c.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: c.weapons.death_drops.clear()))
	if args.has("seed"):
		base_seed = args["seed"].to_int()
	var level_0: int = args.get("difficulty", "1").to_int()
	print("map %s, %s min" % [map, minutes])
	start(args.get("per-team", "8").to_int(), level_0, args.get("team1", str(level_0)).to_int())
	_limit_sec = minutes * 60.0


## The navigation map syncs on worker threads; starting before it is done would make runs differ.
static func wait_for_navigation(tree: SceneTree) -> void:
	for i: int in 300:
		await tree.physics_frame
		var marker: Node3D = tree.get_first_node_in_group(&"cover_point") as Node3D
		if marker == null:
			if i > 10:
				return
			continue
		var map: RID = marker.get_world_3d().navigation_map
		if NavigationServer3D.map_get_iteration_id(map) > 0 \
				and NavigationServer3D.map_get_closest_point(map, marker.global_position).distance_to(marker.global_position) < 1.5:
			await tree.physics_frame
			return


## Waits for what the bots know about the ground, which a thread finds out: else the same match goes differently now and then, whenever it comes in at another
## tick. Hold on to what this returns until `start`.
static func wait_for_chart(tree: SceneTree) -> BotWorld:
	var world: BotWorld = BotWorld.acquire()
	for i: int in 1200:
		if world.prepare(tree, tree.root.get_world_3d().navigation_map) and world.ground.is_ready(true):
			break
		await tree.physics_frame
	return world


func start(per_team: int, difficulty_0: int = 1, difficulty_1: int = 1) -> void:
	if base_seed != 0:
		MatchDice.throw(base_seed)
	Game.kill_reported.connect(_on_kill)
	census.survey(get_tree())
	for pickup: WeaponPickup in WeaponPickup.all:
		pickup.taken.connect(func(_by: Character) -> void:
			pickups["map"] += 1
			census.add_pad(pickup.def.id))
	for i: int in per_team * 2:
		var track: Track = Track.new()
		var c: Character = CHARACTER.instantiate() as Character
		c.team = i % 2
		c.display_name = "Bot%02d" % i
		var at: Transform3D = SpawnSelector.pick(get_tree(), c.team)
		c.transform = at
		add_child(c)
		c.respawn(at)
		c.fired.connect(func(w: WeaponInstance, shot: ShotResult) -> void:
			track.shots += 1
			track.hits += int(shot.victim != null)
			var used: Dictionary = _get_use(w.def.id)
			used["shots"] += 1
			used["hits"] += int(shot.victim != null)
			used["heads"] += int(shot.victim != null and shot.headshot))
		c.weapon_picked_up.connect(func(w: WeaponInstance) -> void:
			pickups["swaps"] += 1
			_get_use(w.def.id)["taken"] += 1
			hammer["taken"] += int(w.def.shockwave_radius > 0.0))
		c.lunged.connect(func(_target: Character, _distance: float) -> void: hammer["lunges"] += 1)
		var blows: Array[int] = [0]
		c.melee_landed.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: blows[0] += 1)
		c.melee_swung.connect(func(_w: WeaponInstance) -> void: blows[0] = 0)
		c.shockwave_released.connect(func(_w: WeaponInstance, _at: Vector3, victims: Array[Character]) -> void:
			hammer["swings"] += 1
			hammer["missed"] += int(blows[0] == 0 and victims.is_empty())
			hammer["thrown"] += victims.size()
			hammer["wave"] += victims.filter(func(v: Character) -> bool: return not v.alive).size())
		c.ammo_picked_up.connect(func(_w: WeaponInstance, rounds: int) -> void:
			pickups["restocks"] += 1
			pickups["rounds"] += rounds)
		track.character = c
		track.brain = BotBrain.new()
		track.brain.difficulty = (difficulty_0 if c.team == 0 else difficulty_1) as MatchConfig.Difficulty
		if base_seed != 0:
			MatchDice.give(base_seed, i, c, track.brain)
		c.add_child(track.brain)
		if use_proxy and i == 0:
			c.display_name = "HUMAN"
			track.brain.skill_override = _make_human()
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
				t.character.respawn(SpawnSelector.pick(get_tree(), t.character.team, t.character), Game.config.spawn_protection_sec)
				t.last = t.character.global_position
				t.anchor = t.last
				t.still_sec = 0.0
				t.perched_sec = 0.0
	var began: int = Time.get_ticks_usec()
	for t: Track in tracks:
		t.brain._physics_process(delta)
	var spent: int = Time.get_ticks_usec() - began
	brain_usec += spent
	if elapsed > 1.0: # The first ticks build the shared point list.
		worst_tick_usec = maxi(worst_tick_usec, spent)
	var drops: int = WeaponPickup.get_drops().size()
	drops_sum += drops
	drops_peak = maxi(drops_peak, drops)
	drops_full += int(drops >= WeaponPickup.TUNING.max_drops)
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


func get_worst_perched_sec() -> float:
	return tracks.map(func(t: Track) -> float: return t.worst_perched_sec).max()


func get_mean_tick_ms() -> float:
	return brain_usec / 1000.0 / maxi(1, ticks)


func get_report() -> String:
	var lines: PackedStringArray = []
	lines.append("%.0f s, kills %d (cyan %d, amber %d), headshot %d, world deaths %d, weapons %s" % [
			elapsed, kills, Game.scores[0], Game.scores[1], headshots, world_deaths, kills_by_weapon])
	var shots: int = 0
	var hits: int = 0
	for t: Track in tracks:
		shots += t.shots
		hits += t.hits
	lines.append("FALLS %d by themselves, %d thrown over the edge" % [world_deaths, hammer["sea"]])
	lines.append("RATE %.1f kills/min, first to %d at %.1f min, kills per lane %s, hit rate %.0f %%, world deaths in the first 10 s: %d" % [
			kills / elapsed * 60.0, MATCH_KILLS, match_minutes if match_minutes > 0.0 else elapsed / 60.0 * MATCH_KILLS / maxf(1.0, Game.scores.max()),
			lane_kills, 100.0 * hits / maxi(1, shots), early_world_deaths])
	lines.append("PICKUPS %d swaps, %d restocks with %d rounds; %d of both from map pickups; drops alive: mean %.1f, peak %d, %.1f %% of the time at the limit" % [
			pickups["swaps"], pickups["restocks"], pickups["rounds"], pickups["map"], float(drops_sum) / maxi(1, ticks), drops_peak, 100.0 * drops_full / maxi(1, ticks)])
	var direct: int = kills_by_weapon.get(&"hammer", 0) - hammer["wave"] - hammer["sea"]
	lines.append("HAMMER %d taken, %d swings (%d with a lunge, %d at nothing), %d kills by the swing, %d thrown by the shockwave, %d of them killed by it, %d by the fall" % [
			hammer["taken"], hammer["swings"], hammer["lunges"], hammer["missed"], direct, hammer["thrown"], hammer["wave"], hammer["sea"]])
	for id: StringName in by_weapon:
		var used: Dictionary = by_weapon[id]
		var distances: Array = used["distances"]
		distances.sort()
		lines.append("WEAPON %s: %d taken, %d shots, %d hits, %d to the head, %d kills, median %.1f m" % [id, used["taken"], used["shots"],
				used["hits"], used["heads"], distances.size(), distances[distances.size() / 2] if not distances.is_empty() else 0.0])
	var jumps: Vector2i = Vector2i.ZERO
	for t: Track in tracks:
		if t.brain.nav != null:
			jumps += Vector2i(t.brain.nav.vault.done_count, t.brain.nav.vault.miss_count)
	lines.append("VAULT %d jumps over cover, %d failed" % [jumps.x, jumps.y])
	if use_proxy:
		var h: Track = tracks[0]
		lines.append("HUMAN %d kills, %d deaths, hit rate %.0f %%" % [h.character.kills, h.character.deaths, 100.0 * h.hits / maxi(1, h.shots)])
	var worst: Track = get_worst_still()
	lines.append("STILL %.1f s, %s at %s (%s)" % [worst.worst_still_sec, worst.character.display_name, worst.worst_at.snappedf(0.1), worst.worst_state])
	lines.append("STILL on a vantage point %.1f s" % get_worst_perched_sec())
	kill_distances.sort()
	if not kill_distances.is_empty():
		lines.append("kill distance median %.1f m, max %.1f m" % [kill_distances[kill_distances.size() / 2], kill_distances[-1]])
	lines.append(census.get_report())
	lines.append("brains: mean %.3f ms, worst %.3f ms per tick for %d bots" % [
			get_mean_tick_ms(), worst_tick_usec / 1000.0, tracks.size()])
	var total: float = 0.0
	for n: int in state_ticks.values():
		total += n
	for state: String in state_ticks:
		lines.append("  %-6s %4.1f %%" % [state, 100.0 * state_ticks[state] / total])
	lines.append("  sprinting %.1f %%, exhausted %.1f %%" % [100.0 * stamina_ticks[1] / maxi(1, stamina_ticks[0]),
			100.0 * stamina_ticks[2] / maxi(1, stamina_ticks[0])])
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
		for i: int in world.vantages.bad_points:
			lines.append("  unreachable vantage point %s" % world.vantages.names[i])
		for i: int in world.bad_points:
			lines.append("  unreachable point %s" % world.points[i])
	return "\n".join(lines)


func _get_use(id: StringName) -> Dictionary:
	if not by_weapon.has(id):
		by_weapon[id] = {"taken": 0, "shots": 0, "hits": 0, "heads": 0, "distances": []}
	return by_weapon[id]


func _make_human() -> BotSkill:
	var human: BotSkill = BotSkill.new()
	for key: StringName in HUMAN:
		human.set(key, HUMAN[key])
	return human


func _apply_overrides(spec: String) -> void:
	for entry: String in spec.split(",", false):
		var key: String = entry.get_slice(":", 0)
		var value: float = entry.get_slice(":", 1).to_float()
		if key == "respawn":
			Game.config.respawn_delay_sec = value
			continue
		var target: Resource = BotBrain.TUNING
		if key.contains("."):
			target = target.get(key.get_slice(".", 0))
			key = key.get_slice(".", 1)
		assert(target.get(key) != null, "unknown tuning value " + entry)
		target.set(key, value)


func _sample() -> void:
	for t: Track in tracks:
		var c: Character = t.character
		if not c.alive:
			continue
		var state: String = t.brain.get_state_name()
		state_ticks[state] = state_ticks.get(state, 0) + 1
		if t.brain.world != null and not t.brain.world.points.is_empty():
			lane_ticks[t.brain.world.get_lane_at(c.global_position)] += 1
		census.add(c)
		census.add_role(t.brain)
		stamina_ticks[0] += 1
		stamina_ticks[1] += int(c.sprinting)
		stamina_ticks[2] += int(c.stamina.exhausted)
		t.travelled += t.last.distance_to(c.global_position)
		t.last = c.global_position
		if t.brain.nav != null and t.brain.nav.stuck_count != t.stuck_seen:
			t.stuck_seen = t.brain.nav.stuck_count
			var spot: Vector3i = Vector3i(c.global_position.round())
			stuck_spots[spot] = stuck_spots.get(spot, 0) + 1
		if c.global_position.distance_to(t.anchor) > STILL_RADIUS:
			t.anchor = c.global_position
			t.still_sec = 0.0
			t.perched_sec = 0.0
			continue
		if t.brain.role == BotRole.Kind.LONG and t.brain.perch.is_holding():
			t.perched_sec += SAMPLE_SEC
			t.worst_perched_sec = maxf(t.worst_perched_sec, t.perched_sec)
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
		early_world_deaths += int(elapsed < 10.0)
		var doing: String = ""
		for t: Track in tracks:
			if t.character == victim:
				doing = t.brain.get_state_name()
		print("world death: %s (%s) at %s, velocity %s, %s, %.0f s" % [victim.display_name, weapon_id, victim.global_position, victim.velocity, doing, elapsed])
		return
	kills += 1
	if match_minutes <= 0.0 and Game.scores.max() >= MATCH_KILLS:
		match_minutes = elapsed / 60.0
	if not tracks.is_empty() and tracks[0].brain.world != null:
		lane_kills[tracks[0].brain.world.get_lane_at(victim.global_position)] += 1
	headshots += int(headshot)
	hammer["sea"] += int(weapon_id == &"hammer" and (victim.in_sea or victim.global_position.y < KillZone.drop_level))
	kills_by_weapon[weapon_id] = kills_by_weapon.get(weapon_id, 0) + 1
	kill_distances.append(killer.global_position.distance_to(victim.global_position))
	census.add_kill(kill_distances[-1])
	for t: Track in tracks:
		if t.character == killer:
			census.add_role_kill(t.brain.role, weapon_id)
		elif t.character == victim:
			census.add_death(t.brain)
	(_get_use(weapon_id)["distances"] as Array).append(kill_distances[-1])
