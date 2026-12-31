extends SceneTree
## Plays seeded bots-only matches of 16, headless, and boils each down to three numbers: two versions of the game that print the same ones have played,
## sounded and looked the very same, to the last bit. That is the proof for a change that must lose nothing.
##   godot --headless --path . --fixed-fps 64 -s tools/match_fingerprint.gd -- [--map=arena|rooftops|both] [--seeds=1,2,3] [--seconds=60]
##       [--look=0]          leaves out the third number, which takes a while
##       [--stats]           also what happened, for changes that do alter the match: kills, falls, stuck and still time, shots
##       [--perf-on=NAME,..] [--perf-off=NAME,..]    see game/perf/perf_switches.gd
##       [--charted]         begins only when the bots know the ground: else about one match in 200 goes differently, by the pace of a thread
##       [--measure]         with a `PerfRecorder` running, and with --perf-levels=all everything it can measure: the numbers must stay the same
##       [--flip=NAME,..]    these switches change over again and again during the match, each at its own pace
## play:  place, speed, view, health, stamina, weapon and rounds of everybody after every tick; every shot with its end; every kill and death.
## heard: every sound that is asked for, and where.
## look:  poses (hands, feet, head, weapon) and blob shadows in every frame. Without a camera everybody counts as seen.

const MAPS: Dictionary[String, String] = {"arena": "res://game/maps/arena/arena.tscn", "rooftops": "res://game/maps/rooftops/rooftops.tscn"}
const BONES: Array[StringName] = [&"pelvis", &"head", &"hand_l", &"hand_r", &"foot_l", &"foot_r", &"weapon_r"]

var _play: int = 0
var _heard: int = 0
var _look: int = 0
## By character.
var _poses: Dictionary = {}
var _shots: int = 0
var _hits: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	root.get_node("Fx").sounds.requested.connect(func(stream: AudioStream, at: Vector3, positional: bool) -> void:
		if stream != SoundBank.SUIT_ZAP: # Held back by the clock on the wall, so it differs from run to run.
			_heard = hash([_heard, stream.resource_path, at, positional]))
	var wanted: String = args.get("map", "both")
	for map: String in MAPS:
		if wanted == "both" or wanted == map:
			for number: String in (args.get("seeds", "1,2,3") as String).split(",", false):
				await _match(map, number.to_int(), args)
	quit()


func _match(map: String, seed_value: int, args: Dictionary) -> void:
	var game: Node = root.get_node("Game")
	game.config.time_limit_sec = 0.0
	game.config.kill_limit = 0
	var scene: Node = (load(MAPS[map]) as PackedScene).instantiate()
	root.add_child(scene)
	var sim: Node3D = (load("res://game/bots/debug/bot_sim.gd") as GDScript).new()
	root.add_child(sim)
	await sim.wait_for_navigation(self)
	var world: RefCounted = await sim.wait_for_chart(self) if args.has("charted") else null
	sim.base_seed = seed_value
	_poses.clear()
	_play = 0
	_heard = 0
	_look = 0
	_shots = 0
	_hits = 0
	sim.start(8)
	world = null
	var looking: bool = args.get("look", "1") != "0"
	for c: Node in game.characters:
		_watch(c, looking)
	var killed: Callable = func(killer: Node, victim: Node, weapon: StringName, headshot: bool) -> void:
		_play = hash([_play, killer.display_name if killer != null else "", victim.display_name, String(weapon), headshot])
	game.kill_reported.connect(killed)
	var recorder: Node = null
	if args.has("measure"):
		recorder = (load("res://game/debug/perf_recorder.gd") as GDScript).new()
		root.add_child(recorder)
		recorder.start(null)
	var switches: GDScript = load("res://game/perf/perf_switches.gd")
	var flipped: PackedStringArray = (args.get("flip", "") as String).split(",", false)
	var ticks: int = int(args.get("seconds", "60").to_float() * 64.0)
	for i: int in ticks:
		for n: int in flipped.size():
			if i % (37 + n * 10) == 0:
				switches.turn(flipped[n], not switches.is_on(flipped[n]))
		await process_frame
		for c: Node in game.characters:
			if looking:
				_add_look(c)
			var held: Object = c.weapons.current
			_play = hash([_play, c.global_position, c.velocity, c.yaw, c.pitch, c.health, c.alive, c.crouching, c.sprinting, c.eye_height, c.view_step_offset,
					c.stamina.value, String(held.def.id), held.magazine, held.reserve, c.weapons.recoil])
	if recorder != null:
		var told: Dictionary = recorder.snapshot()
		print("    measured %d ticks, %d places, levels %s, %d zones and marks a tick" % [told.ticks, told.zones.size(), told.run.levels, roundi(told.overhead.tick_zones) if told.has("overhead") else 0])
		recorder.stop()
		recorder.free()
	var deaths: int = 0
	for c: Node in game.characters:
		deaths += c.deaths
	print("%s seed %d, %d ticks: play %08x heard %08x look %s | kills %d deaths %d shots %d hits %d" % [map, seed_value, ticks, _play & 0xffffffff,
			_heard & 0xffffffff, "%08x" % (_look & 0xffffffff) if looking else "-", sim.kills, deaths, _shots, _hits])
	if args.has("stats"):
		var stuck: int = 0
		var travelled: float = 0.0
		for t: Object in sim.tracks:
			stuck += t.brain.nav.stuck_count
			travelled += t.travelled
		print("    falls %d, stuck %d times, longest still %.1f s, travelled %.0f m" % [sim.world_deaths, stuck, sim.get_worst_still().worst_still_sec, travelled])
	game.kill_reported.disconnect(killed)
	game.reset_match()
	sim.free()
	scene.free()
	for i: int in 3:
		await process_frame


func _watch(c: Node, looking: bool) -> void:
	c.fired.connect(func(_w: Object, shot: Object) -> void:
		_shots += 1
		_hits += int(shot.victim != null)
		_play = hash([_play, shot.from, shot.end, shot.headshot]))
	c.footstep.connect(func() -> void: _play = hash([_play, "step"]))
	c.landed.connect(func(speed: float) -> void: _play = hash([_play, speed]))
	if not looking:
		return
	_poses[c] = 0
	c.visual.posed.connect(func() -> void:
		var skeleton: Skeleton3D = c.visual.skeleton
		var pose: Array = []
		for bone: StringName in BONES:
			pose.append(skeleton.get_bone_global_pose(skeleton.find_bone(bone)))
		_poses[c] = hash(pose))


## What there is to see of a character now. A body that is not posed again looks as it did.
func _add_look(c: Node) -> void:
	var shadow: MeshInstance3D = c.visual.find_children("*", "MeshInstance3D", false, false)[0]
	_look = hash([_look, _poses[c], c.visual.model.transform, c.visual.model.visible, c.visual.weapon_model.visible, shadow.visible,
			shadow.global_transform if shadow.visible else Transform3D.IDENTITY, shadow.material_override.get_shader_parameter(&"strength") if shadow.visible else 0.0])
