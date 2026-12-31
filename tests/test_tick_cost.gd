extends TestBase
## Keeps a tick cheap: how often sixteen fighting bots ask the engine for the dear things, per tick on average. Numbers of calls and not
## times, so that it says the same on a slow or a busy machine; the match has a fixed seed. If this fails, something new asks in every
## tick what it could ask now and then: `tools/tick_profile.gd` tells what (see "Where the time of a tick goes" in docs/ARCHITECTURE.md).

const PROFILE: Array[String] = ["--headless", "--fixed-fps", "64", "-s", "tools/tick_profile.gd", "--", "--map=arena", "--seconds=15", "--level=2",
		"--top=1000", "--perf-off=native_motor,native_bots"] # What C++ asks cannot be counted here; the scripts go the same way.
## About half as many again as in ticket #64.
const LIMITS: Dictionary[String, float] = {
	"engine: move_and_slide": 16.5,
	"engine: intersect_ray": 50.0,
	"engine: intersect_shape": 18.0,
	"engine: cast_motion": 3.0,
	"engine: test_move": 1.5,
	"engine: map_get_closest_point": 2.0,
	"bot_brain._think": 2.0,
	"spawn_selector.pick": 0.05,
}


func test_a_tick_asks_the_engine_little() -> void:
	var arguments: PackedStringArray = ["--path", ProjectSettings.globalize_path("res://")]
	arguments.append_array(PROFILE)
	var output: Array = []
	check(OS.execute(OS.get_executable_path(), arguments, output, true) == 0, "the profile runs")
	var said: String = "".join(output)
	check(not said.contains("SCRIPT ERROR"), "without errors")
	check(said.contains("fingerprint"), "to its end")
	for what: String in LIMITS:
		# Own time, with what it calls, calls per tick, longest.
		var found: RegExMatch = RegEx.create_from_string("(?m)^  \\Q%s\\E +[\\d.]+ +[\\d.]+ +([\\d.]+) +[\\d.]+$" % what).search(said)
		var calls: float = found.get_string(1).to_float() if found != null else 0.0
		check(calls <= LIMITS[what], "%s: %.2f a tick, no more than %.2f" % [what, calls, LIMITS[what]])
		if what == "engine: intersect_ray":
			check(calls > 1.0, "and they are counted")
