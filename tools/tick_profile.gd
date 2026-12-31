extends SceneTree
## Where the time of a game tick goes: a bots-only match of 16 with a fixed seed, headless, on each map.
##   godot --headless --path . --fixed-fps 64 -s tools/tick_profile.gd -- [--map=arena|rooftops|both] [--seconds=40] [--seed=1]
##       [--level=0|1|2]     0: only the four parts of a tick, as undisturbed as it gets (these are the numbers to compare)
##                           1: every `_physics_process` as well (default)
##                           2: every function in FILES and the engine calls in `tick_probe.gd`, with their number per tick, and who
##                              asks the engine what, how far and with which collision mask
##       [--top=45]          rows of the table
##       [--view]            a camera in the head of the first bot, as a player has one: what is out of view then costs what it costs in a game
##       [--perf-on=NAME,.. --perf-off=NAME,..]    see game/perf/perf_switches.gd
## "a frame, without its tick" is what is left on the processor per frame without a window: poses, shadows on the ground, smoothing between ticks.
## Each map also gets a fingerprint: a hash over the place, view, health and rounds of everybody after every single tick. Two versions of the game
## with the same one have played the very same match, to the last bit: that is how a change that must lose nothing is checked.
## The game's scripts hold nothing for this, so it costs a match nothing: before the match starts this rewrites their source in
## memory, with a stamp at the start and the end of every function. What the stamps cost themselves is measured and taken off, but tiny
## functions that run very often still look a little dearer than they are.
## The same seed plays the same match, so two runs of the same code differ only by what else the machine is doing: take a few, quiet ones.

const WARM_UP: int = 64 * 6
const FILES: Array[String] = [
	"res://game/character/character.gd", "res://game/character/character_motor.gd", "res://game/character/character_dodge.gd",
	"res://game/character/character_slide.gd", "res://game/character/character_stamina.gd",
	"res://game/weapons/weapon_handler.gd", "res://game/weapons/weapon_aim.gd", "res://game/weapons/hitscan.gd",
	"res://game/pickups/weapon_pickup.gd", "res://game/audio/character_audio.gd", "res://game/fx/character_fx.gd",
	"res://game/bots/bot_brain.gd", "res://game/bots/bot_senses.gd", "res://game/bots/bot_aim.gd", "res://game/bots/bot_gun.gd",
	"res://game/bots/bot_nav.gd", "res://game/bots/bot_vault.gd", "res://game/bots/bot_world.gd", "res://game/bots/bot_squad.gd",
	"res://game/bots/behaviours/bot_roam.gd", "res://game/bots/behaviours/bot_fight.gd", "res://game/bots/behaviours/bot_hunt.gd",
	"res://game/bots/behaviours/bot_cover.gd", "res://game/bots/behaviours/bot_grab.gd", "res://game/bots/behaviours/bot_perch.gd",
	"res://game/visuals/avatar_visual.gd", "res://game/match/spawn_selector.gd", "res://game/fx/fx.gd",
	"res://game/visuals/blob_shadow.gd", "res://game/visuals/stride_modifier.gd", "res://game/visuals/aim_pitch_modifier.gd",
]
const MAPS: Dictionary[String, String] = {"arena": "res://game/maps/arena/arena.tscn", "rooftops": "res://game/maps/rooftops/rooftops.tscn"}

var _probe: GDScript
var _stamps: Dictionary[StringName, int] = {}


class Marker extends Node:
	var tool: Object
	var stamp: StringName

	func _physics_process(_delta: float) -> void:
		tool._stamps[stamp] = Time.get_ticks_usec()


## What `--view` looks through.
class Eye extends Camera3D:
	var of: Node3D

	func _process(_delta: float) -> void:
		global_transform = Transform3D(Basis.from_euler(Vector3(of.pitch, of.yaw, 0.0)),
				of.get_global_transform_interpolated().origin + Vector3.UP * of.get_interpolated_view_height())


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var args: Dictionary = root.get_node("CmdArgs").extra
	var level: int = args.get("level", "1").to_int()
	_probe = load("res://tools/tick_probe.gd")
	_probe.add("everything else")
	for name: String in _probe.ENGINE_CALLS:
		_probe.add("engine: " + name)
	if level > 0:
		for file: String in FILES:
			_instrument(file, level == 1)
		# Once more, for those that were compiled against the inner classes of one that came later. Those that have inner classes keep them.
		for file: String in FILES + ["res://game/bots/debug/bot_census.gd", "res://game/bots/debug/bot_sim.gd"] as Array[String]:
			var script: GDScript = load(file)
			var error: Error = OK if script.source_code.contains("\nclass ") and file in FILES else script.reload()
			if error != OK:
				push_error("%s: %s" % [file, error_string(error)])
	var wanted: String = args.get("map", "both")
	for map: String in MAPS:
		if wanted == "both" or wanted == map:
			await _measure(map, level, args)
	quit()


## Every function `f` of a script becomes `_tp_<script>_f`, and a new `f` calls it between two stamps.
func _instrument(file: String, only_ticks: bool) -> void:
	var script: GDScript = load(file)
	var tag: String = file.get_file().get_basename()
	var head: RegEx = RegEx.create_from_string("^(static )?func (\\w+)\\((.*)\\) -> (.+):$")
	var lines: PackedStringArray = script.source_code.split("\n")
	var wrappers: PackedStringArray = ["", "const _TP = preload(\"res://tools/tick_probe.gd\")"]
	for i: int in lines.size():
		var found: RegExMatch = head.search(lines[i])
		if found == null or found.get_string(2) in ["_init", "add"] or (only_ticks and found.get_string(2) != "_physics_process") \
				or _awaits(lines, i) or script.source_code.contains("set = " + found.get_string(2)): # A setter would call itself.
			continue
		var name: String = found.get_string(2)
		var inner: String = "_tp_%s_%s" % [tag, name]
		var id: int = _probe.add("%s.%s" % [tag, name])
		var call: String = "%s(%s)" % [inner, ", ".join(_names_of(found.get_string(3)))]
		lines[i] = lines[i].replace("func " + name, "func " + inner)
		wrappers.append("%sfunc %s(%s) -> %s:" % [found.get_string(1), name, found.get_string(3), found.get_string(4)])
		wrappers.append("\t_TP.enter(%d)" % id)
		if found.get_string(4) == "void":
			wrappers.append("\t%s\n\t_TP.leave()" % call)
		else:
			wrappers.append("\tvar result: %s = %s\n\t_TP.leave()\n\treturn result" % [found.get_string(4), call])
	var source: String = "\n".join(lines)
	if not only_ticks:
		for name: String in _probe.ENGINE_CALLS:
			var call: RegEx = RegEx.create_from_string("([A-Za-z_]\\w*(?:\\(\\))?(?:\\.\\w+(?:\\(\\))?)*)\\.%s\\((\\)?)" % name)
			source = call.sub(source, "_TP.%s($1, $2" % name, true)
	script.source_code = source + "\n".join(wrappers) + "\n"
	script.reload()


func _awaits(lines: PackedStringArray, from: int) -> bool:
	for i: int in range(from + 1, lines.size()):
		if not lines[i].is_empty() and not lines[i].begins_with("\t"):
			return false
		if lines[i].contains("await "):
			return true
	return false


func _names_of(parameters: String) -> PackedStringArray:
	var names: PackedStringArray = []
	var depth: int = 0
	var start: int = 0
	for i: int in parameters.length() + 1:
		var c: String = parameters[i] if i < parameters.length() else ","
		depth += int(c in "([") - int(c in ")]")
		if c == "," and depth == 0 and i > start:
			names.append(parameters.substr(start, i - start).get_slice(":", 0).get_slice("=", 0).strip_edges())
			start = i + 1
	return names


func _measure(map: String, level: int, args: Dictionary) -> void:
	var game: Node = root.get_node("Game")
	game.config.time_limit_sec = 0.0
	game.config.kill_limit = 0
	var scene: Node = (load(MAPS[map]) as PackedScene).instantiate()
	root.add_child(scene)
	var sim: Node3D = (load("res://game/bots/debug/bot_sim.gd") as GDScript).new()
	root.add_child(sim)
	await sim.wait_for_navigation(self)
	sim.base_seed = args.get("seed", "1").to_int()
	sim.start(8)
	var markers: Array[Node] = []
	if args.has("view"):
		var eye: Eye = Eye.new()
		eye.of = game.characters[0]
		eye.fov = 74.0
		eye.far = 600.0
		eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		root.add_child(eye)
		eye.make_current()
		eye.of.visual.set_first_person(true)
		markers.append(eye)
	for row: Array in [[&"start", -(1 << 31)], [&"bots", -1], [&"end", (1 << 31) - 1]]:
		var marker: Marker = Marker.new()
		marker.tool = self
		marker.stamp = row[0]
		marker.process_physics_priority = row[1]
		root.add_child(marker)
		markers.append(marker)
	for i: int in WARM_UP:
		await process_frame
	_probe.clear()
	var brains_before: int = sim.brain_usec
	var ticks: int = int(args.get("seconds", "40").to_float() * 64.0)
	var fingerprint: int = 0
	var parts: Array[PackedFloat64Array] = [[], [], [], [], []]
	var frame_began: int = Time.get_ticks_usec()
	for i: int in ticks:
		var before: int = Engine.get_physics_frames()
		await process_frame
		var now: int = Time.get_ticks_usec() # First thing in the frame, right after the tick.
		if Engine.get_physics_frames() != before + 1:
			push_error("Run it with --fixed-fps 64")
			return
		var brains: float = sim.brain_usec - brains_before
		brains_before = sim.brain_usec
		parts[0].append(brains)
		parts[1].append(_stamps[&"end"] - _stamps[&"bots"])
		parts[2].append(now - _stamps[&"end"])
		parts[3].append(brains + now - _stamps[&"bots"])
		parts[4].append(_stamps[&"start"] - frame_began)
		fingerprint = _add_to(fingerprint, game.characters)
		frame_began = Time.get_ticks_usec()
	print("\n%s: %d ticks, seed %d, %d kills, fingerprint %08x" % [map, ticks, sim.base_seed, sim.kills, fingerprint & 0xffffffff])
	print("  ms per tick                          mean  median     95%     99%    most")
	for i: int in parts.size():
		var list: PackedFloat64Array = parts[i]
		var sum: float = 0.0
		for value: float in list:
			sum += value
		list.sort()
		print("  %-34s %6.3f  %6.3f  %6.3f  %6.3f  %6.3f" % [["bot brains", "characters, weapons, pickups", "physics engine, navigation", "whole tick", "a frame, without its tick"][i],
				sum / ticks / 1000.0, list[ticks / 2] / 1000.0, list[int(ticks * 0.95)] / 1000.0, list[int(ticks * 0.99)] / 1000.0, list[-1] / 1000.0])
	if level > 0:
		_print_functions(ticks, args.get("top", "45").to_int())
	for marker: Node in markers:
		marker.free()
	game.reset_match()
	sim.free()
	scene.free()
	for i: int in 3:
		await process_frame


func _add_to(fingerprint: int, characters: Array) -> int:
	for c: Object in characters:
		var held: Object = c.weapons.current
		fingerprint = hash([fingerprint, c.global_position, c.velocity, c.yaw, c.pitch, c.health, c.stamina.value, held.magazine, held.reserve])
	return fingerprint


## What a pair of stamps adds to the function itself, and to the one that calls it, microseconds.
func _calibrate() -> Vector2:
	const TURNS: int = 20000
	var kept: Array = [_probe.worst.duplicate(), _probe.totals.duplicate(), _probe.own.duplicate(), _probe.calls.duplicate(), _probe.inner_calls.duplicate(), _probe.asked.duplicate()]
	_probe.clear()
	var began: int = Time.get_ticks_usec()
	for i: int in TURNS:
		_probe.enter(0)
		_probe.leave()
	var all: float = float(Time.get_ticks_usec() - began) / TURNS
	var inside: float = float(_probe.totals[0]) / TURNS
	_probe.worst = kept[0]
	_probe.totals = kept[1]
	_probe.own = kept[2]
	_probe.calls = kept[3]
	_probe.inner_calls = kept[4]
	_probe.asked = kept[5]
	return Vector2(inside, all - inside + 0.05) # And the call of the wrapper.


func _print_functions(ticks: int, top: int) -> void:
	var cost: Vector2 = _calibrate()
	var rows: Array[Array] = []
	for id: int in range(1, _probe.names.size()):
		if _probe.calls[id] > 0:
			var own: float = _probe.own[id] - _probe.calls[id] * cost.x - _probe.inner_calls[id] * cost.y
			rows.append([_probe.names[id], maxf(0.0, own) / ticks / 1000.0, _probe.totals[id] / 1000.0 / ticks, float(_probe.calls[id]) / ticks, _probe.worst[id] / 1000.0])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	print("  stamps: %.2f us inside, %.2f us outside of each call, taken off the first column" % [cost.x, cost.y])
	print("  ms per tick                              own  with what it calls   calls  longest call")
	for row: Array in rows.slice(0, top):
		print("  %-38s %6.4f              %6.4f %7.2f        %6.3f" % row)
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[4] > b[4])
	print("  longest single calls, ms, with what they call: ")
	for row: Array in rows.slice(0, 24):
		print("    %-38s %6.3f, %.3f calls a tick" % [row[0], row[4], row[3]])
	_print_asked(ticks)


func _print_asked(ticks: int) -> void:
	if _probe.asked.is_empty():
		return
	var keys: Array = _probe.asked.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _probe.asked[a][1] > _probe.asked[b][1])
	print("  who asks the engine                                              calls a tick  us each  metres    hits  mask")
	for key: Vector2i in keys:
		var sums: PackedFloat64Array = _probe.asked[key]
		print("    %-36s %-24s %8.2f %8.2f %7.2f %6.0f%%  %4d" % [_probe.names[key.x], (_probe.names[key.y] as String).trim_prefix("engine: "),
				sums[0] / ticks, sums[1] / sums[0], sums[2] / sums[0], 100.0 * sums[3] / sums[0], int(sums[4])])
