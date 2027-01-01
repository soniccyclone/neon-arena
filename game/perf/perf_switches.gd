class_name PerfSwitches
extends RefCounted
## Every change made for speed that somebody might see or feel, each with its own switch, so that the game can be played with and without it.
## What loses nothing has no switch. The list with what each one does and saves: docs/research/performance/CHANGELOG.md.
##   command line, also of an exported game:   -- --perf-off=NAME,NAME --perf-on=NAME    ("all" is all of them)
##   console, at any time in a match:          perf_switch                 lists them
##                                             perf_switch NAME 0|1
## None of them needs a restart.

## Name -> [on by default, what it does].
const LIST: Dictionary[String, Array] = {
	"rest_while_turning": [true, "bodies that stand still are not tried against the map again while they only turn"],
	"pose_only_seen": [true, "characters out of the picture are not animated, nor are their shadows on the ground looked for"],
	"one_dear_thought": [true, "one bot per tick measures a jump over cover; others wait for the next tick"],
	"native_motor": [true, "the rules of moving (walking, jumps, rolls, slides, throws, stamina) run in C++, if its library is there"],
	"native_characters": [true, "the whole tick of a living character (view, eye, a weapon that is only held) runs in C++; needs native_motor"],
	"native_pickups": [true, "whether anybody is near a weapon on the ground is watched in C++; needs native_motor"],
	"native_stride": [true, "the legs of a runner are stretched to the length of the step in C++, per drawn frame"],
	"native_mover": [true, "a body that meets nothing new is moved by one or two questions to the engine instead of its whole move; needs native_motor"],
	"draw_ahead": [true, "all effects and weapons are drawn once behind the loading screen, not for the first time in a fight; from the next match on"],
	"hull_margin": [false, "the rim of the hull is rounded by 4 cm: cheaper to try against the map"],
	"fewer_pushouts": [false, "the engine pushes a body out of walls in up to 2 rounds per move, not 4"],
	"no_edge_removal": [false, "the engine does not smooth over the seams between triangles"],
	# Bots.
	"bots_think_when_due": [false, "bots with nobody to fight decide half as often, and at once when something happens"],
	"native_bots": [true, "what a bot does in every tick (its way, its view, the edges of the map, looking round) runs in C++"],
	"bots_take_turns": [true, "so many decisions of bots per tick, one search for a place or a jump; the others wait for the next tick"],
	"bots_share_sight": [false, "a bot that sees nothing of an enemy answers for a tenth of a second whether the enemy sees it"],
}
const JOLT: String = "physics/jolt_physics_3d/motion_queries/"

static var rest_while_turning: bool = LIST["rest_while_turning"][0]
static var pose_only_seen: bool = LIST["pose_only_seen"][0]
static var one_dear_thought: bool = LIST["one_dear_thought"][0]
static var native_motor: bool = LIST["native_motor"][0]
static var native_characters: bool = LIST["native_characters"][0]
static var native_pickups: bool = LIST["native_pickups"][0]
static var native_stride: bool = LIST["native_stride"][0]
static var native_mover: bool = LIST["native_mover"][0]
static var draw_ahead: bool = LIST["draw_ahead"][0]
static var hull_margin: bool = LIST["hull_margin"][0]
static var fewer_pushouts: bool = LIST["fewer_pushouts"][0]
static var no_edge_removal: bool = LIST["no_edge_removal"][0]
# Bots.
static var bots_think_when_due: bool = LIST["bots_think_when_due"][0]
static var native_bots: bool = LIST["native_bots"][0]
static var bots_take_turns: bool = LIST["bots_take_turns"][0]
static var bots_share_sight: bool = LIST["bots_share_sight"][0]


## From the command line, before anything else happens.
static func read(args: Dictionary[String, String]) -> void:
	for key: String in ["perf-off", "perf-on"]:
		for switch: String in args.get(key, "").split(",", false):
			for name: String in LIST.keys() if switch == "all" else [switch]:
				if not turn(name, key == "perf-on"):
					printerr("PerfSwitches: there is no \"%s\". There are: %s" % [name, ", ".join(LIST.keys())])


## False if there is no such switch.
static func turn(name: String, on: bool) -> bool:
	if not LIST.has(name):
		return false
	(load("res://game/perf/perf_switches.gd") as GDScript).set(name, on)
	match name:
		"native_motor", "native_characters", "native_mover", "rest_while_turning":
			_tell_characters(&"update_motor")
			WeaponPickup.update_watches()
		"native_bots", "bots_think_when_due":
			if Engine.get_main_loop() is SceneTree:
				(Engine.get_main_loop() as SceneTree).call_group(&"bot_brains", &"update_fast")
		"native_pickups":
			WeaponPickup.update_watches()
		"hull_margin":
			_tell_characters(&"update_hull_rim")
		"fewer_pushouts": # The physics engine reads these again whenever a setting changes.
			ProjectSettings.set_setting(JOLT + "recovery_iterations", 2 if on else 4)
		"no_edge_removal":
			ProjectSettings.set_setting(JOLT + "use_enhanced_internal_edge_removal", not on)
	return true


static func _tell_characters(what: StringName) -> void:
	if Engine.get_main_loop() is SceneTree:
		(Engine.get_main_loop() as SceneTree).call_group(&"characters", what)


static func is_on(name: String) -> bool:
	return (load("res://game/perf/perf_switches.gd") as GDScript).get(name)


## Those that are not as they come, for reports: "+hull_margin -pose_only_seen", or "".
static func get_changed() -> String:
	var parts: PackedStringArray = []
	for name: String in LIST:
		if is_on(name) != LIST[name][0]:
			parts.append(("+" if is_on(name) else "-") + name)
	return " ".join(parts)
