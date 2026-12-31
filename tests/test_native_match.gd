extends TestBase
## What runs in C++ besides the rules of moving (`NeonMotor.run`, `NeonBot`, `NeonPickupWatch`) exists in script as well, and must not drift apart: the same
## match of sixteen bots has to come out the same to the last bit, sounds and poses included. Without the library both are the scripts, and these pass.
## Longer, and on both maps: tools/match_fingerprint.gd with and without `--perf-off=native_bots`.

const SWITCHES: String = "native_characters,native_pickups,native_bots,native_stride"


func _play(map: String, extra: PackedStringArray) -> String:
	var arguments: PackedStringArray = ["--headless", "--fixed-fps", "64", "--path", ProjectSettings.globalize_path("res://"), "-s", "tools/match_fingerprint.gd", "--",
			"--map=" + map, "--seeds=11", "--seconds=20"]
	arguments.append_array(extra)
	var output: Array = []
	check(OS.execute(OS.get_executable_path(), arguments, output, true) == 0, "%s %s runs" % [map, extra])
	var said: String = "".join(output)
	check(not said.contains("SCRIPT ERROR"), "without errors")
	var found: RegExMatch = RegEx.create_from_string("(?m)^%s seed .*$" % map).search(said)
	check(found != null, "to its end")
	return found.get_string() if found != null else ""


func test_a_match_is_the_same_in_script_and_cpp() -> void:
	for map: String in ["arena", "rooftops"]:
		var usual: String = _play(map, [])
		check(not usual.contains("shots 0 "), "they fight: " + usual)
		var script: String = _play(map, ["--perf-off=" + SWITCHES])
		check(script == usual, "with the scripts: " + script)
		var mixed: String = _play(map, ["--flip=" + SWITCHES])
		check(mixed == usual, "changing over in the middle: " + mixed)
