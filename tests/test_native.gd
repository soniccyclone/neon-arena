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
	var built: bool = FileAccess.file_exists("res://game/native/bin/libneon_native.linux.template_debug.x86_64.so")
	check(ClassDB.class_exists(Native.PROBE) == built or not OS.has_feature("linux"), "built: %s, C++ part: %s" % [built, Native.describe()])
