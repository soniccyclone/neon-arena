extends SceneTree
## Headless test runner: godot --headless --path . -s tests/run_tests.gd [-- --only=substring] [--seed=N] [--dir=res://tests/...]
## Runs every `test_*` method of every tests/test_*.gd. Exit code 0 = all passed.
## A test fails when a check fails, when it makes none, or when a script error is logged while it runs: that ends a function on the spot,
## and whatever it would have checked after that is not known.
## `--seed`: other dice than the usual ones (see `TestBase.seed_chance`), to find out how much a test owes to luck.
## Suites are loaded late because autoloads do not exist yet when this script is compiled.


## Script errors since the last `take`. They can come from any thread.
class ScriptErrors extends Logger:
	var _found: PackedStringArray = []
	var _mutex: Mutex = Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, type: int,
			_backtraces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_SCRIPT:
			return
		_mutex.lock()
		_found.append("script error in %s (%s:%d): %s" % [function, file, line, rationale if not rationale.is_empty() else code])
		_mutex.unlock()

	func take() -> PackedStringArray:
		_mutex.lock()
		var taken: PackedStringArray = _found.duplicate()
		_found.clear()
		_mutex.unlock()
		return taken


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# Leaving the settings menu saves: never into the settings of whoever runs the tests.
	root.get_node("UserSettings").path = "user://test_run_settings.cfg"
	# Nor a test's host into the JOIN list of whoever plays meanwhile.
	var extra: Dictionary = root.get_node("CmdArgs").extra
	extra["no-announce"] = ""
	var only: String = extra.get("only", "")
	var dir: String = extra.get("dir", "res://tests")
	var seed_value: int = int(extra.get("seed", "1"))
	var passed: int = 0
	var failed: int = 0
	var errors: ScriptErrors = ScriptErrors.new()
	OS.add_logger(errors)
	var files: PackedStringArray = DirAccess.get_files_at(dir)
	for file: String in files:
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_base.gd":
			continue
		var script: GDScript = load(dir.path_join(file)) as GDScript
		if script == null or not script.can_instantiate():
			failed += 1
			print("FAIL  %s does not compile" % file)
			continue
		for method: Dictionary in script.get_script_method_list():
			var test_name: String = method.name
			if not test_name.begins_with("test_") or not (only.is_empty() or (file + test_name).contains(only)):
				continue
			errors.take()
			var suite: Node = script.new()
			root.add_child(suite)
			suite.seed_chance(seed_value)
			await suite.setup()
			await suite.call(test_name)
			var failures: PackedStringArray = suite.failures
			if suite.checks == 0:
				failures.append("made no checks")
			suite.free()
			await process_frame
			failures.append_array(errors.take())
			if failures.is_empty():
				passed += 1
				print("ok    %s :: %s" % [file, test_name])
			else:
				failed += 1
				print("FAIL  %s :: %s" % [file, test_name])
				for f: String in failures:
					print("        " + f)
	OS.remove_logger(errors)
	DirAccess.remove_absolute("user://test_run_settings.cfg")
	print("\n%d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 and passed > 0 else 1)
