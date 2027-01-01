extends SandboxTestBase
## The recipe of ticket #99, and the command that brings the machine gun's old numbers back for comparison.

## No constant: Godot would read its numbers once, when it compiles this.
var _smg: WeaponDef = load("res://game/weapons/defs/smg.tres")


func test_recipe_has_dummies_at_the_distances_it_says() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("smg_range"))
	app.session.controller.spectate = true
	await _ticks(40)
	var me: Character = tools.player
	for old: bool in [false, true]:
		_good("smg_old %d" % int(old))
		for row: Array in [["Dummy 10", 10.0, 9, 9], ["Dummy 25", 25.0, 11, 9], ["Dummy 45", 45.0, 21, 11]]:
			var dummy: Character = tools.bots.find(row[0])
			check_near(_flat(me.global_position, dummy.global_position), row[1], 0.1, "%s stands there" % row[0])
			var hit: ShotResult = Hitscan.shoot(me, me.get_eye_position(), (dummy.get_aim_point() - me.get_eye_position()).normalized(), _smg.max_range)
			check(hit.victim == dummy, "%s: nothing in the way" % row[0])
			var needed: int = ceili(Character.MAX_HEALTH / _smg.get_damage_at(hit.from.distance_to(hit.end)))
			check(needed == row[3 if old else 2], "%s, old %s: %d body hits" % [row[0], old, needed])
	await _close()
	check(not SandboxSmg.is_old() and _smg.falloff_start == 15.0, "today's numbers again outside the sandbox")


func test_old_numbers_by_command() -> void:
	await _open()
	check(_good("smg_old").begins_with("smg_old = 1") and SandboxSmg.is_old(), "alone it switches over")
	check([_smg.falloff_start, _smg.falloff_end, _smg.falloff_min] == [22.0, 60.0, 0.6] and _smg.aim_bloom_scale < 0.0, "as it was: %s" % SandboxSmg.describe())
	_good("smg_old 1")
	check(_good("smg_old").begins_with("smg_old = 0"), "and back")
	check([_smg.falloff_start, _smg.falloff_end, _smg.falloff_min, _smg.aim_bloom_scale] == [15.0, 40.0, 0.4, 0.75], "as it is")
	_good("smg_old 1")
	await _open()
	check(not SandboxSmg.is_old(), "a recipe starts with today's numbers")
	await _close()


func test_no_old_numbers_without_cheats() -> void:
	UserSettings.developer_tools = true
	await _open_app()
	app.start_match()
	await _ticks(2)
	_bad("smg_old 1", "cheats 1")
	check(not SandboxSmg.is_old(), "nothing changed")
	_good("cheats 1; smg_old 1; cheats 0")
	check(not SandboxSmg.is_old(), "they end with the cheats")
	Net.host(find_free_port())
	_bad("cheats 1", "net match")
	check(not _run("smg_old 1").ok and not SandboxSmg.is_old(), "never in a net match")
	Net.close()
	await _close()
