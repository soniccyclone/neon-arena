extends SceneTree
## Headless test runner: godot --headless --path . -s tests/run_tests.gd [-- --only=substring]
## Runs every `test_*` method of every tests/test_*.gd. Exit code 0 = all passed.
## Suites are loaded late because autoloads do not exist yet when this script is compiled.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	# Leaving the settings menu saves: never into the settings of whoever runs the tests.
	root.get_node("UserSettings").path = "user://test_run_settings.cfg"
	# Nor a test's host into the JOIN list of whoever plays meanwhile.
	root.get_node("CmdArgs").extra["no-announce"] = ""
	var only: String = root.get_node("CmdArgs").extra.get("only", "")
	var passed: int = 0
	var failed: int = 0
	var files: PackedStringArray = DirAccess.get_files_at("res://tests")
	for file: String in files:
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_base.gd":
			continue
		var script: GDScript = load("res://tests/" + file) as GDScript
		if script == null or not script.can_instantiate():
			failed += 1
			print("FAIL  %s does not compile" % file)
			continue
		for method: Dictionary in script.get_script_method_list():
			var test_name: String = method.name
			if not test_name.begins_with("test_") or not (only.is_empty() or (file + test_name).contains(only)):
				continue
			var suite: Node = script.new()
			root.add_child(suite)
			await suite.setup()
			await suite.call(test_name)
			var failures: PackedStringArray = suite.failures
			if suite.checks == 0:
				failures.append("made no checks (aborted by a script error?)")
			suite.free()
			await process_frame
			if failures.is_empty():
				passed += 1
				print("ok    %s :: %s" % [file, test_name])
			else:
				failed += 1
				print("FAIL  %s :: %s" % [file, test_name])
				for f: String in failures:
					print("        " + f)
	DirAccess.remove_absolute("user://test_run_settings.cfg")
	print("\n%d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 and passed > 0 else 1)
