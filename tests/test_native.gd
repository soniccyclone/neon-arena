extends TestBase
## The C++ part of the game against its scripts. Without a library (tools/native_build.sh) the comparisons only test the way around it.


func setup() -> void:
	pass


func test_cpp_and_script_agree() -> void:
	var points: PackedVector3Array = []
	for i: int in 1000:
		points.append(Vector3(randf_range(-50.0, 50.0), randf_range(-5.0, 5.0), randf_range(-50.0, 50.0)))
	check(Native.sum(points) == Native.sum_in_script(points), "the same sum to the last bit, C++ part: " + Native.describe())
	check(Native.sum([]) == Vector3.ZERO, "of nothing too")


func test_the_same_movement_sums() -> void:
	var bench: GDScript = load("res://tools/native_bench.gd")
	var start: PackedVector3Array = bench.make_velocities()
	var script: PackedVector3Array = bench.drive(start, 500, DT)
	check(script != start and script[0].length() > 1.0, "they move")
	var fast: RefCounted = Native.make(&"NeonBench")
	if fast != null:
		check(fast.call(&"drive", start, 500, DT) == script, "friction, acceleration and limit agree to the last bit")


func test_without_the_library() -> void:
	check(Native.make(&"NoSuchNeonClass") == null, "an unknown class is no object and no error")
	var was: bool = Native.off
	Native.off = true
	check(not Native.is_available() and Native.make(Native.PROBE) == null, "--no-native turns it off")
	check(Native.sum([Vector3.ONE, Vector3.UP]) == Vector3(1.0, 2.0, 1.0), "and the script does the work")
	Native.off = was
	check(not Native.describe().contains("WRONG"), Native.describe())


## A library that Godot does not know of would leave everybody on the scripts without a word.
func test_a_built_library_is_loaded() -> void:
	const FOLDER: String = "res://game/native/bin/"
	const NAME: String = "libneon_native.linux.template_debug%s.x86_64.so"
	var dev: bool = FileAccess.file_exists(FOLDER + NAME % ".dev")
	var normal: bool = FileAccess.file_exists(FOLDER + NAME % "")
	if not OS.has_feature("linux"):
		check(true, "only looked at on Linux")
		return
	check(ClassDB.class_exists(Native.PROBE) == (dev or normal), "built: %s, C++ part: %s" % [dev or normal, Native.describe()])
	# Which of the two is what the list says, and only one of them has the instrumentation in it.
	if dev or normal:
		var list: String = FileAccess.get_file_as_string(FOLDER + "neon_native.gdextension")
		check(ClassDB.class_exists(&"NeonPerf") == list.contains(NAME % ".dev"), "the flavour that the list names")
	for flavour: String in ["", ".dev"]:
		if FileAccess.file_exists(FOLDER + NAME % flavour):
			var has: bool = FileAccess.get_file_as_bytes(FOLDER + NAME % flavour).hex_encode().contains("NeonPerf".to_ascii_buffer().hex_encode())
			check(has == (flavour == ".dev"), "instrumentation in %s: %s" % [NAME % flavour, has])
