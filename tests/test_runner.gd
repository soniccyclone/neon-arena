extends TestBase
## tests/run_tests.gd itself, in a process of its own, on the samples in tests/runner/.


func setup() -> void:
	pass


func _run(only: String, more: PackedStringArray = []) -> Dictionary:
	var output: Array = []
	var args: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "tests/run_tests.gd", "--",
			"--dir=res://tests/runner", "--only=" + only]
	args.append_array(more)
	var code: int = OS.execute(OS.get_executable_path(), args, output, true)
	return {"code": code, "said": "".join(output)}


func test_says_which_tests_fail() -> void:
	var run: Dictionary = _run("")
	for good: String in ["test_good", "test_warnings_are_no_errors", "test_good_after_the_others"]:
		check(run.said.contains("ok    test_sample.gd :: %s\n" % good), good + " passes")
	for bad: String in ["test_wrong", "test_silent", "test_stops_half_way", "test_stops_after_a_wait", "test_calls_what_breaks"]:
		check(run.said.contains("FAIL  test_sample.gd :: %s\n" % bad), bad + " fails")
	check(run.said.contains("        script error in test_stops_half_way (res://tests/runner/test_sample.gd:"), "and says where it stopped")
	check(run.said.contains("3 passed, 5 failed") and run.code == 1, "counted, exit code %d" % run.code)


func test_exit_code_of_one_script_error() -> void:
	check(_run("test_stops_half_way").code == 1, "a script error alone is a failure")
	check(_run("test_good_after_the_others").code == 0, "without one it is not")
	check(_run("no_such_test").code == 1, "nor is a run without any test a success")
