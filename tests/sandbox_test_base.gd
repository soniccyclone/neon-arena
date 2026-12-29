class_name SandboxTestBase
extends TestBase
## Helpers for tests that run the whole app with a sandbox in it, in real physics frames.

var app: App


func setup() -> void:
	get_tree().paused = false
	Game.reset_match()
	Game.config = MatchConfig.new()
	UserSettings.developer_tools = false


func _open_app() -> void:
	app = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(app)
	await get_tree().process_frame


func _open(content: Dictionary = {}) -> SandboxTools:
	var recipe: SandboxRecipe = SandboxRecipe.from_dict(content, "test")
	check(recipe.errors.is_empty(), "recipe is valid: %s" % recipe.errors)
	return await _open_recipe(recipe)


func _open_recipe(recipe: SandboxRecipe) -> SandboxTools:
	if app == null:
		await _open_app()
	app.start_sandbox(recipe)
	await _ticks(3)
	return (app.session as SandboxSession).tools


func _close() -> void:
	app.free()
	app = null
	UserSettings.developer_tools = false
	await _ticks(2)
	check(Game.characters.is_empty() and WeaponPickup.all.is_empty(), "nothing left behind")
	check(Engine.time_scale == 1.0 and not get_tree().paused, "time is normal again")


func _ticks(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _run(line: String) -> DevConsole.Result:
	return app.console.execute(line)


func _good(line: String) -> String:
	var result: DevConsole.Result = _run(line)
	check(result.ok, "`%s` runs: %s" % [line, result.text])
	return result.text


func _bad(line: String, reason: String) -> void:
	var result: DevConsole.Result = _run(line)
	check(not result.ok and result.text.contains(reason), "`%s` fails with \"%s\": %s" % [line, reason, result.text])
