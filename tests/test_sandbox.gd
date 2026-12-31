extends SandboxTestBase
## The sandbox: switch, map, tools, directives, recipes and the console's command layer. Runs in real physics frames.

const TEMP_DIR: String = "user://test_recipes"

func _menu_texts() -> PackedStringArray:
	var texts: PackedStringArray = []
	for node: Node in app.find_children("*", "Button", true, false):
		texts.append((node as Button).text)
	return texts


# --- Switch -------------------------------------------------------------------------------------

func test_switch_off_shows_and_changes_nothing() -> void:
	await _open_app()
	check(not UserSettings.developer_tools, "off by default")
	check(not _menu_texts().has("SANDBOX") and _menu_texts().has("PLAY"), "no menu entry")
	check(app.console == null, "no console")
	app.start_match()
	app.session.warmup_left = 0.001
	await _ticks(4)
	check(app.console == null and app.session.find_children("*", "SandboxTools", true, false).is_empty(), "a match has no tools")
	check(not (app.session is SandboxSession) and Game.characters.size() == 16, "a normal match")
	check(Game.config.kill_limit == 50 and Engine.time_scale == 1.0, "normal rules")
	check(Game.characters.all(func(c: Character) -> bool: return not c.invulnerable), "nobody is invulnerable")
	await _close()


func test_switch_is_a_setting_that_works_at_once() -> void:
	await _open_app()
	app.do_action(&"settings")
	check(_menu_texts().size() > 3, "settings are open")
	UserSettings.set_value(&"developer_tools", true)
	check(app.console != null, "the console is there at once")
	app.do_action(&"back")
	check(_menu_texts().has("SANDBOX"), "menu entry")
	app.do_action(&"sandbox")
	await _ticks(6)
	check(app.session is SandboxSession, "the entry opens the sandbox")
	check(Game.characters.size() == 1 and Game.state == Game.MatchState.PLAYING, "only the player")
	app.do_action(&"menu")
	UserSettings.set_value(&"developer_tools", false)
	app.show_main()
	await _ticks(2)
	check(app.console == null and not _menu_texts().has("SANDBOX"), "gone again")
	await _close()


func test_opening_by_argument_leaves_the_switch_alone() -> void:
	CmdArgs.extra["sandbox"] = "katana_roll"
	await _open_app()
	CmdArgs.extra.erase("sandbox")
	await _ticks(8)
	check(app.session is SandboxSession and app.console != null, "sandbox with a console")
	if app.session is SandboxSession:
		check((app.session as SandboxSession).tools.recipe.id == "katana_roll", "the recipe asked for")
	check(not UserSettings.developer_tools, "the setting is still off")
	app.do_action(&"restart")
	await _ticks(8)
	check((app.session as SandboxSession).tools.recipe.id == "katana_roll", "restart opens the recipe again")
	app.do_action(&"menu")
	await _ticks(2)
	check(app.console == null and not _menu_texts().has("SANDBOX"), "back in the menu nothing is left of it")
	await _close()


func test_unknown_recipe_opens_the_empty_map_and_says_so() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("../secret"))
	check(tools.notice.get_text().contains("no such recipe"), "says what is wrong: %s" % tools.notice.get_text())
	check(tools.player.alive and (app.session as SandboxSession).map == "sandbox", "the empty map is open")
	app.do_action(&"restart")
	await _ticks(8)
	tools = (app.session as SandboxSession).tools
	check(tools != null and tools.notice.get_text().contains("no such recipe"), "restart tries it again")
	await _close()


# --- Map and session ----------------------------------------------------------------------------

func test_map_markers_have_ground_and_paths() -> void:
	var tools: SandboxTools = await _open()
	await _ticks(15)
	var map: RID = get_world_3d().navigation_map
	for marker: String in tools.get_markers():
		var at: Vector3 = tools.get_markers()[marker].global_position
		var ground: Dictionary = Hitscan.cast_world(tools.player, at + Vector3.UP * 0.5, at + Vector3.DOWN * 0.5)
		check(not ground.is_empty() and absf(ground.position.y - at.y) < 0.02, "%s stands on something" % marker)
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, Vector3(3, 0, 6), at, true)
		check(not path.is_empty() and path[-1].distance_to(at) < 0.8, "%s can be reached on foot" % marker)
	for name_wanted: String in ["start", "lane_0", "lane_10", "lane_25", "lane_50", "ledge", "cover", "ramp_top"]:
		check(tools.get_markers().has(name_wanted), "marker " + name_wanted)
	await _close()


func test_player_returns_at_once_where_they_died() -> void:
	var tools: SandboxTools = await _open()
	check(Game.config.kill_limit == 0 and Game.config.time_limit_sec == 0.0, "no limits")
	tools.teleport("lane_25")
	await _ticks(5)
	tools.player.kill()
	await _ticks(3)
	check(tools.player.alive and _flat(tools.player.global_position, Vector3(0, 0, -25)) < 0.1, "back on the spot")
	tools.teleport("ledge")
	await _ticks(5)
	tools.player.global_position = Vector3(24, 0, -50) # Over the pit.
	for i: int in 120:
		await get_tree().physics_frame
		if tools.player.deaths == 2:
			break
	check(tools.player.deaths == 2, "the pit kills")
	await _ticks(10)
	check(tools.player.alive and _flat(tools.player.global_position, Vector3(24, 0, -45)) < 0.5, "back on the ledge, not in the pit: %s" % tools.player.global_position)
	tools.respawn_at = "start"
	tools.player.kill()
	await _ticks(3)
	check(_flat(tools.player.global_position, Vector3(3, 0, 6)) < 0.1, "or at the start")
	await _close()


# --- Player tools -------------------------------------------------------------------------------

func test_player_tools() -> void:
	var tools: SandboxTools = await _open({"bots": [{"name": "Enemy", "at": "lane_10", "directives": {"dummy": true}}]})
	var me: Character = tools.player
	var enemy: Character = tools.bots.find("Enemy")
	check(tools.give_weapon(&"sniper") == "" and me.weapons.current.def.id == &"sniper", "sniper in hand")
	check(me.weapons.get_weapon(&"smg") == null and me.weapons.weapons.size() == 3, "it took the slot of the machine gun")
	check(tools.give_weapon(&"spoon").contains("unknown weapon"), "unknown weapon")
	me.weapons.current.magazine = 0
	me.weapons.current.reserve = 0
	tools.refill_ammo()
	check(me.weapons.current.magazine == 4 and me.weapons.current.reserve == 8, "refilled")
	me.kill()
	await _ticks(3)
	check(me.weapons.current.def.id == &"sniper", "still there in the next life")
	tools.set_health(40.0)
	check(me.health == 40.0, "health")
	tools.cheats.god = true
	check(me.take_damage(500.0, enemy, &"smg") == 500.0 and me.alive and me.health == 40.0, "god mode: hit but unhurt")
	tools.cheats.god = false
	me.take_damage(10.0, enemy, &"smg")
	check(me.health == 30.0, "mortal again")
	tools.cheats.infinite_ammo = true
	me.weapons.current.magazine = 1
	await _ticks(2)
	check(me.weapons.current.magazine == 4, "endless ammo")
	tools.cheats.infinite_stamina = true
	me.stamina.spend(60.0)
	await _ticks(2)
	check(me.stamina.get_fraction() == 1.0, "endless stamina")
	check(tools.teleport([5, 0, -30]) == "" and me.global_position.distance_to(Vector3(5, 0, -30)) < 0.05, "teleport to a point")
	check(tools.teleport("nowhere").contains("no marker"), "unknown marker")
	check(tools.teleport("ramp_top") == "" and absf(me.global_position.y - 2.4) < 0.05, "teleport to a marker")
	await _ticks(2)
	check(absf(angle_difference(me.yaw, PI)) < 0.01, "looking the way of the marker")
	tools.reset_position()
	check(_flat(me.global_position, Vector3(3, 0, 6)) < 0.05, "reset")
	await _close()


func test_noclip_flies_and_ends() -> void:
	var tools: SandboxTools = await _open()
	var me: Character = tools.player
	tools.cheats.noclip = true
	app.session.controller.spectate = true # The test writes the intent.
	me.intent.pitch = 0.5
	me.intent.move = Vector2(0, 1)
	await _ticks(64)
	check(me.global_position.y > 3.0 and me.global_position.z < 0.0, "up and away: %s" % me.global_position)
	me.intent.clear()
	tools.cheats.noclip = false
	await _ticks(100)
	check(me.is_on_floor() and me.collision_layer != 0, "falls and is solid again")
	await _close()


func test_time_scale_pause_and_step() -> void:
	var tools: SandboxTools = await _open()
	tools.clock.time_scale = 0.25
	check(Engine.time_scale == 0.25, "slow motion")
	tools.clock.time_scale = 1.0
	tools.clock.frozen = true
	await _ticks(3)
	var before: float = Game.time_elapsed
	await _ticks(10)
	check(Game.time_elapsed == before, "frozen")
	tools.clock.step(5)
	await _ticks(20)
	check_near((Game.time_elapsed - before) / DT, 5.0, 0.01, "exactly five ticks")
	app.pause()
	app.resume()
	await _ticks(5)
	check(get_tree().paused, "still frozen after the pause menu")
	tools.clock.frozen = false
	await _ticks(3)
	check(Game.time_elapsed > before + 5.5 * DT, "running again")
	await _close()


func test_pickups() -> void:
	var tools: SandboxTools = await _open({"pickups": [{"weapon": "sniper", "at": "lane_10", "respawn_sec": 0.5},
			{"weapon": "hammer", "at": [2, 0, -5]}]})
	check(WeaponPickup.all.size() == 2, "both are there")
	tools.teleport("lane_10")
	check(WeaponPickup.use(tools.player), "the sniper rifle can be taken")
	tools.teleport([2, 0, -5])
	check(WeaponPickup.use(tools.player), "the hammer can be taken")
	await _ticks(60)
	var left: Array[WeaponPickup] = WeaponPickup.all.filter(func(p: WeaponPickup) -> bool: return p.available)
	var ids: Array = left.map(func(p: WeaponPickup) -> StringName: return p.def.id)
	check(ids.has(&"sniper") and not ids.has(&"hammer"), "the pad is full again, the other is gone: %s" % [ids])
	check((tools.to_recipe().get_list("pickups") as Array).size() == 1, "only the pad is saved")
	await _close()


func test_damage_log() -> void:
	var tools: SandboxTools = await _open({"bots": [{"name": "D", "at": "lane_10", "god": true, "directives": {"dummy": true}}]})
	var dummy: Character = tools.bots.find("D")
	var heard: Array[Dictionary] = []
	tools.log.damage_recorded.connect(func(e: Dictionary) -> void: heard.append(e))
	dummy.take_damage(24.0, tools.player, &"smg", true)
	dummy.take_damage(200.0, tools.player, &"smg")
	check(dummy.alive and tools.log.get_damage_taken(dummy)["total"] == 224.0 and tools.log.get_damage_taken(dummy)["hits"] == 2, "added up")
	check(heard.size() == 2 and heard[0]["headshot"] and heard[0]["weapon"] == &"smg" and absf(heard[0]["distance"] - 10.0) < 8.0, "reported: %s" % [heard])
	await _close()


# --- Directives ---------------------------------------------------------------------------------

func _with_bot(directives: Dictionary, at: Variant = "lane_10", player_at: Variant = "lane_0", extra: Dictionary = {}) -> Character:
	var bot: Dictionary = {"name": "B", "at": at, "difficulty": "hard", "directives": directives}
	bot.merge(extra, true)
	var tools: SandboxTools = await _open({"player": {"at": player_at}, "cheats": {"god": true}, "bots": [bot]})
	return tools.bots.find("B")


## Shots and swings of a bot over some ticks.
func _count_attacks(bot: Character, ticks: int) -> Vector2i:
	var seen: Array[int] = [0, 0]
	bot.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void: seen[0] += 1)
	bot.melee_swung.connect(func(_w: WeaponInstance) -> void: seen[1] += 1)
	await _ticks(ticks)
	return Vector2i(seen[0], seen[1])


func test_still_bot_stays_but_shoots() -> void:
	var bot: Character = await _with_bot({"move": "still"})
	var attacks: Vector2i = await _count_attacks(bot, 256)
	check(attacks.x > 0, "its brain still shoots at an enemy in view")
	check(_flat(bot.global_position, Vector3(0, 0, -10)) < 0.1, "but it does not move: %s" % bot.global_position)
	await _close()


func test_harmless_bot_moves_but_never_shoots() -> void:
	var bot: Character = await _with_bot({"never_shoot": true})
	var attacks: Vector2i = await _count_attacks(bot, 256)
	check(attacks == Vector2i.ZERO, "no attack with an enemy in view: %s" % attacks)
	check(_flat(bot.global_position, Vector3(0, 0, -10)) > 0.3, "it still moves about")
	await _close()


func test_dummy_composes_with_crouch() -> void:
	var bot: Character = await _with_bot({"dummy": true, "crouch": true})
	var attacks: Vector2i = await _count_attacks(bot, 128)
	check(attacks == Vector2i.ZERO and bot.crouching, "crouched and harmless")
	check(_flat(bot.global_position, Vector3(0, 0, -10)) < 0.05, "and still")
	var tools: SandboxTools = (app.session as SandboxSession).tools
	check(tools.bots.set_directives(bot, {}) == "", "orders ended")
	attacks = await _count_attacks(bot, 256)
	check(attacks.x > 0 and tools.bots.get_directives(bot).is_empty(), "a normal bot again")
	await _close()


func test_walking_and_strafing_go_back_and_forth() -> void:
	for spec: Array in [[{"move": "walk", "walk_to": [4, 0, -10], "never_shoot": true}, 0.0, 4.0],
			[{"move": "strafe", "strafe_width": 3, "never_shoot": true, "face": "player"}, -1.5, 1.5]]:
		var bot: Character = await _with_bot(spec[0])
		var low: float = INF
		var high: float = -INF
		var turns: int = 0
		var side: float = 0.0
		for i: int in 320:
			await get_tree().physics_frame
			low = minf(low, bot.global_position.x)
			high = maxf(high, bot.global_position.x)
			if absf(bot.velocity.x) > 2.0 and signf(bot.velocity.x) != side:
				side = signf(bot.velocity.x)
				turns += 1
		check(turns >= 3, "%s: turns round (%d)" % [spec[0]["move"], turns])
		check(low > spec[1] - 0.6 and low < spec[1] + 0.4 and high > spec[2] - 0.4 and high < spec[2] + 0.6, "%s: %.2f to %.2f" % [spec[0]["move"], low, high])
		check(absf(bot.global_position.z + 10.0) < 0.3, "in a line")
		if spec[0].has("face"):
			check((-bot.global_basis.z).angle_to(Vector3.BACK) < 0.4, "looking at the player")
	await _close()


func test_jump_loop() -> void:
	var bot: Character = await _with_bot({"dummy": true, "jump_every": 1.0})
	var jumps: Array[int] = [0]
	bot.jumped.connect(func() -> void: jumps[0] += 1)
	await _ticks(256)
	check(jumps[0] >= 3 and jumps[0] <= 5, "about once a second: %d in 4 s" % jumps[0])
	await _close()


func test_timers() -> void:
	var bot: Character = await _with_bot({"dummy": true, "melee_every": 1.0})
	var attacks: Vector2i = await _count_attacks(bot, 256)
	check(attacks.y >= 3 and attacks.y <= 5 and attacks.x == 0, "a swing a second: %s" % attacks)
	bot = await _with_bot({"dummy": true, "fire_every": 0.5}, "lane_10", "lane_0", {"weapon": "pistol"})
	var tools: SandboxTools = (app.session as SandboxSession).tools
	attacks = await _count_attacks(bot, 256)
	check(attacks.x >= 6 and attacks.x <= 9 and attacks.y == 0, "two shots a second: %s" % attacks)
	check(tools.log.get_damage_taken(tools.player)["hits"] > 3, "at the player")
	check(tools.bots.set_directives(bot, {"fire_every": 0.5, "fire_at": "ledge"}) == "", "or at a place")
	await _ticks(5)
	check(bot.get_aim_direction().angle_to(Vector3(24, 1.2, -45) - bot.get_eye_position()) < 0.1, "aims there")
	await _close()


func test_only_weapon() -> void:
	var bot: Character = await _with_bot({"only_weapon": "katana"}, "lane_10")
	check(bot.weapons.weapons.size() == 1 and bot.weapons.current.def.id == &"katana", "carries nothing else")
	var attacks: Vector2i = await _count_attacks(bot, 400)
	check(attacks.y > 0 and attacks.x == 0, "comes over and cuts: %s" % attacks)
	await _close()


func test_attack_picks_the_enemy() -> void:
	# The player is in plain view of the amber bot, another enemy of it too.
	var tools: SandboxTools = await _open({"player": {"at": "lane_0"}, "cheats": {"god": true}, "bots": [
			{"name": "A", "at": "lane_10", "difficulty": "hard", "directives": {"move": "still", "attack": "bots"}},
			{"name": "Friend", "at": [4, 0, 0], "team": "cyan", "god": true, "directives": {"dummy": true}}]})
	await _ticks(320)
	var friend: Character = tools.bots.find("Friend")
	check(tools.log.get_damage_taken(tools.player)["hits"] == 0 and tools.log.get_damage_taken(friend)["hits"] > 0, "bots: leaves the player alone")
	tools.bots.set_directives(tools.bots.find("A"), {"move": "still", "attack": "player"})
	await _ticks(64)
	tools.log.clear()
	await _ticks(320)
	check(tools.log.get_damage_taken(tools.player)["hits"] > 0, "player: attacks the player")
	check(tools.log.get_damage_taken(friend)["hits"] <= tools.log.get_damage_taken(tools.player)["hits"] / 4, "and hardly anybody else")
	await _close()


## Behind the platform and out of sight: only the directive tells it where the player is.
func test_attack_player_finds_them() -> void:
	var bot: Character = await _with_bot({"attack": "player"}, [30, 0, -25], "lane_0")
	var from: float = bot.global_position.distance_to((app.session as SandboxSession).tools.player.global_position)
	var fired: bool = false
	for i: int in 64 * 15:
		await get_tree().physics_frame
		if (app.session as SandboxSession).tools.log.get_damage_taken((app.session as SandboxSession).tools.player)["hits"] > 0:
			fired = true
			break
	check(fired, "it came and shot the player, from %.0f m to %.0f m" % [from, bot.global_position.distance_to(Vector3.ZERO)])
	await _close()


# --- Recipes ------------------------------------------------------------------------------------

func test_shipped_recipes_set_up_what_they_say() -> void:
	var ids: PackedStringArray = SandboxRecipe.list_ids()
	for id: String in ["dummy_range", "hammer_ledge", "katana_roll", "slide_dodge"]:
		check(ids.has(id), "ships " + id)
	for id: String in ids:
		var recipe: SandboxRecipe = SandboxRecipe.load_id(id)
		check(recipe.errors.is_empty(), "%s is valid: %s" % [id, recipe.errors])
		check(not recipe.get_title().is_empty() and not recipe.get_notes().is_empty(), "%s has title and notes" % id)
		var tools: SandboxTools = await _open_recipe(recipe)
		check(tools.recipe == recipe, "%s is set up: %s" % [id, tools.notice.get_text()])
		check(tools.notice.get_text().contains(recipe.get_title()), "%s shows its title" % id)
		var spec: Dictionary = recipe.get_section("player")
		check(_flat(tools.player.global_position, tools.find_place(spec.get("at", "start")).origin) < 0.1, "%s: player at the start" % id)
		if spec.has("hold"):
			check(tools.player.weapons.current.def.id == StringName(spec["hold"]), "%s: holds %s" % [id, spec["hold"]])
		if spec.has("weapons"):
			check(tools.player.weapons.weapons.size() == spec["weapons"].size(), "%s: carries what it says" % id)
		check(tools.bots.get_all().size() == recipe.get_list("bots").size(), "%s: number of bots" % id)
		for bot_spec: Dictionary in recipe.get_list("bots"):
			var bot: Character = tools.bots.find(bot_spec["name"])
			check(bot != null and _flat(bot.global_position, tools.find_place(bot_spec["at"]).origin) < 0.1, "%s: %s in place" % [id, bot_spec["name"]])
			check(bot != null and tools.bots.get_directives(bot) == bot_spec.get("directives", {}), "%s: %s has its orders" % [id, bot_spec["name"]])
	await _close()


func test_hammer_recipe_throws_dummies_into_the_pit() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("hammer_ledge"))
	await _ticks(40)
	tools.teleport([24, 0, -41.3])
	tools.player.intent.fire_pressed = true
	app.session.controller.spectate = true
	for i: int in 160:
		tools.player.intent.fire_pressed = i < 3
		await get_tree().physics_frame
	check(tools.player.kills == 3, "one smashed, two over the edge: %d kills" % tools.player.kills)
	await _close()


func test_hammer_blast_recipe_shows_the_edge() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("hammer_blast"))
	await _ticks(40)
	app.session.controller.spectate = true
	for i: int in 30:
		tools.player.intent.fire_pressed = i < 3
		await get_tree().physics_frame
	var hurt: float = Character.MAX_HEALTH - tools.player.weapons.current.def.shockwave_damage
	for spec: Array in [["Old 5 m", hurt], ["New 7.4 m", hurt], ["Beyond 8 m", Character.MAX_HEALTH]]:
		var bot: Character = tools.bots.find(spec[0])
		check(bot.health == spec[1], "%s: %.0f health" % [spec[0], bot.health])
	await _close()


func test_hammer_power_recipe() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("hammer_power"))
	check(tools.bots.get_all().size() == 8 and tools.player.weapons.current.def.id == &"hammer" and tools.player.invulnerable, "a crowd, three with guns, the hammer")
	await _ticks(40)
	for name: String in ["SMG 3 m", "SMG 6 m", "SMG 10 m"]:
		check(tools.bots.find(name).weapons.weapons.size() == 1, "%s has nothing else" % name)
		_good("bot_kick \"%s\"" % name)
	app.session.controller.spectate = true
	var read_out: Control = (tools.find_children("*", "SandboxOverlays", true, false)[0] as SandboxOverlays).active[&"show_swings"]
	var c: Character = tools.player
	for spec: Array in [["new", 0.125, 0.703, true], ["old", 0.1875, 1.0, false]]:
		_good("hammer all " + spec[0])
		tools.teleport([0, 0, -4.6])
		c.intent.yaw = 0.0
		c.intent.pitch = 0.0
		await _ticks(100)
		c.intent.fire_pressed = true
		await get_tree().physics_frame
		c.intent.fire_pressed = false
		await _ticks(75)
		check_near(read_out.hit_sec, spec[1], 0.001, spec[0] + ": the blow")
		check_near(read_out.ready_sec, spec[2], 0.001, spec[0] + ": the next swing")
		check((read_out.lunge > 2.0) == spec[3] and (read_out.killed > 0) == spec[3], "%s: %s" % [spec[0], read_out.text])
	_good("hammer lunge new; hammer arc 90")
	var def: WeaponDef = c.weapons.current.def
	check(def.lunge_distance == 3.0 and def.melee_arc_deg == 90.0 and def.fire_interval == 1.0, "one by one, or any number")
	_bad("hammer arc wide", "a number")
	_bad("hammer all 3", "old or new")
	_bad("hammer hit 0", "above 0")
	await _close()
	check(def.melee_arc_deg == 100.0 and def.fire_interval == 0.7 and def.melee_hit_delay == 0.12, "back to the file when it closes")


func test_hammer_spent_recipe() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("hammer_spent"))
	await _ticks(40)
	app.session.controller.spectate = true
	var me: Character = tools.player
	var hammer: WeaponInstance = me.weapons.current
	check(hammer.def.id == &"hammer" and hammer.magazine == 1, "one charge left")
	for i: int in 100:
		me.intent.fire_pressed = i < 3
		await get_tree().physics_frame
	check(not tools.bots.find("Near").alive, "the one in front is smashed")
	check(hammer.is_depleted() and me.weapons.get_in_slot(3) == hammer and me.weapons.current != hammer, "spent, put away, still carried")
	me.global_position = Vector3(2.5, 0.05, 4)
	await _ticks(10)
	check(hammer.magazine == 5, "the full one behind charges it: %d" % hammer.magazine)
	await _close()


func test_hammer_walk_in_recipe() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("hammer_walk_in"))
	app.session.controller.spectate = true
	var runner: Character = tools.bots.find("Runner")
	for i: int in 200:
		await get_tree().physics_frame
		if _flat(runner.global_position, tools.player.global_position) < 7.0:
			break
	tools.player.intent.fire_pressed = true
	var thrown: Array[Character] = []
	runner.knocked_back.connect(func(by: Character) -> void: thrown.append(by))
	var from: float = 0.0
	var farthest: float = 0.0
	for i: int in 80:
		await get_tree().physics_frame
		if thrown.is_empty():
			from = runner.global_position.z
		farthest = maxf(farthest, from - runner.global_position.z)
	check(thrown == [tools.player] and farthest > 2.0, "the runner flies back: %.1f m" % farthest)
	# The other half: the player runs at a hammer.
	var smasher: Character = tools.bots.find("Smasher")
	tools.teleport([0, 0, -26])
	var hits: Array[Character] = []
	tools.player.knocked_back.connect(func(by: Character) -> void: hits.append(by))
	for turn: int in 2: # More than once: its charges do not run out.
		var before: int = hits.size()
		for i: int in 200:
			await get_tree().physics_frame
			if hits.size() > before:
				break
		from = tools.player.global_position.z
		farthest = 0.0
		for i: int in 40:
			tools.player.intent.yaw = 0.0
			tools.player.intent.move = Vector2(0, 1)
			await get_tree().physics_frame
			farthest = maxf(farthest, tools.player.global_position.z - from)
		tools.player.intent.move = Vector2.ZERO
		check(hits.size() > before and hits[-1] == smasher and farthest > 1.5, "the player as well: %.1f m" % farthest)
		tools.teleport([0, 0, -26])
	await _close()


## On the arena: the dummy on the pier flies into the sea, then the player walks off and comes back.
func test_sea_recipe() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("sea_edges"))
	await _ticks(40)
	app.session.controller.spectate = true
	for i: int in 130:
		tools.player.intent.fire_pressed = i < 3
		await get_tree().physics_frame
	check(tools.player.kills == 1 and tools.bots.find("Pier").deaths == 1, "the kill in the water: %d" % tools.player.kills)
	tools.player.intent.yaw = -PI * 0.5
	for i: int in 200:
		tools.player.intent.move = Vector2(0, 1) if tools.player.deaths == 0 else Vector2.ZERO
		await get_tree().physics_frame
	check(tools.player.deaths == 1 and tools.player.kills == 1, "walked off")
	check(tools.player.alive and _flat(tools.player.global_position, Vector3(2.3, 0, 37)) < 0.3, "back on the pier: %s" % tools.player.global_position)
	await _close()


## On the rooftops: bots fight beside the edge for a while and stay up there; the player walks off, once, and comes back.
func test_rooftops_edges_recipe() -> void:
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("rooftops_edges"))
	app.session.controller.spectate = true
	var falls: Array[String] = []
	var kills: Array[int] = [0]
	var note: Callable = func(killer: Character, victim: Character, _id: StringName, _headshot: bool) -> void:
		kills[0] += int(killer != null)
		if killer == null:
			falls.append(victim.display_name)
	Game.kill_reported.connect(note)
	_fast(true)
	await _ticks(seconds(20.0))
	check(falls.is_empty() and kills[0] > 0, "nobody falls, they fight: %s, %d kills" % [falls, kills[0]])
	tools.teleport([-21, 4.05, 24])
	var before: int = tools.player.deaths
	for i: int in seconds(6.0):
		tools.player.intent.yaw = PI
		tools.player.intent.move = Vector2(0, 1) if tools.player.deaths == before else Vector2.ZERO
		await get_tree().physics_frame
	_fast(false)
	Game.kill_reported.disconnect(note)
	check(falls.count(tools.player.display_name) == 1 and tools.player.deaths == before + 1, "one death: %s" % [falls])
	check(tools.player.alive and _flat(tools.player.global_position, Vector3(-21, 0, 24)) < 0.3, "back on the roof: %s" % tools.player.global_position)
	await _close()


func _fast(on: bool) -> void:
	Engine.time_scale = 8.0 if on else 1.0
	Engine.physics_ticks_per_second = 512 if on else 64
	Engine.max_physics_steps_per_frame = 32 if on else 8


func test_state_round_trip() -> void:
	var source: Dictionary = {"title": "Round trip", "notes": ["one", "two"],
		"player": {"at": "lane_25", "yaw": 90, "team": "amber", "avatar": "female", "health": 70,
				"weapons": [{"id": "sniper", "magazine": 2, "reserve": 3}, "pistol", "hammer"], "hold": "hammer"},
		"cheats": {"infinite_stamina": true},
		"bots": [{"name": "One", "at": "lane_50", "yaw": 45, "weapon": "sniper", "difficulty": "hard", "directives": {"dummy": true, "crouch": true}},
				{"name": "Two", "at": [6, 0, -40], "team": "amber", "avatar": "female", "health": 50, "god": true, "directives": {"dummy": true}}],
		"pickups": [{"weapon": "smg", "at": "cover", "respawn_sec": 12}],
		"world": {"time_scale": 0.5, "respawn": "start", "respawn_delay_sec": 2}, "overlays": {"show_speed": true}}
	var tools: SandboxTools = await _open(source)
	await _ticks(10)
	var first: SandboxRecipe = tools.to_recipe("copy", "Round trip", ["one", "two"])
	check(first.errors.is_empty(), "what it writes is valid: %s" % first.errors)
	for path: Array in [["player", "at"], ["player", "yaw"], ["player", "team"], ["player", "weapons"], ["player", "hold"], ["player", "health"]]:
		check(str(first.data[path[0]][path[1]]).replace(".0", "") == str(source[path[0]][path[1]]), "%s: %s" % [path, first.data[path[0]][path[1]]])
	var again: SandboxTools = await _open_recipe(SandboxRecipe.parse(first.to_text(), "copy"))
	await _ticks(10)
	var second: SandboxRecipe = again.to_recipe("copy", "Round trip", ["one", "two"])
	check(first.to_text() == second.to_text(), "the same again:\n%s\n%s" % [first.to_text(), second.to_text()])
	check(again.player.avatar_id == &"female" and again.player.team == 1, "avatar and team")
	check(again.bots.find("Two").health == 50.0 and again.bots.find("One").weapons.current.def.id == &"sniper", "bots")
	await _close()


func test_recipe_errors_name_recipe_and_field() -> void:
	for spec: Array in [
		[{"titel": "x"}, "titel"], [{"player": {"weapon": "smg"}}, "player.weapon"], [{"map": "moon"}, "map"],
		[{"bots": [{"at": "lane_0", "directives": {"wlak": true}}]}, "bots[0].directives.wlak"],
		[{"bots": [{"at": "lane_0", "team": "red"}]}, "bots[0].team"], [{"bots": [{"name": "x"}]}, "bots[0]"],
		[{"player": {"weapons": ["spoon"]}}, "player.weapons"], [{"world": {"time_scale": 0}}, "world.time_scale"],
		[{"player": {"weapons": ["smg"], "hold": "pistol"}}, "player.hold"], [{"pickups": [{"at": "lane_0"}]}, "pickups[0]"],
		[{"bots": [{"at": "lane_0", "directives": {"move": "walk"}}]}, "bots[0].directives"],
		[{"overlays": {"show_all": true}}, "overlays.show_all"], [{"player": "me"}, "player"], [{"bots": {}}, "bots"]]:
		var recipe: SandboxRecipe = SandboxRecipe.from_dict(spec[0], "broken")
		check(recipe.errors.size() == 1 and recipe.errors[0].contains("\"broken\"") and recipe.errors[0].contains(spec[1]),
				"%s: %s" % [spec[1], recipe.errors])
	check(SandboxRecipe.parse("{\n\"title\": \"a\",\n\"map\" \"b\"}", "broken").errors[0].contains("line 3"), "broken JSON names the line")
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.from_dict({"bots": [{"at": "mars"}]}, "broken"))
	check(tools.notice.get_text().contains("bots[0].at") and tools.bots.get_all().is_empty(), "unknown marker: %s" % tools.notice.get_text())
	await _close()


func test_recipe_files() -> void:
	var recipe: SandboxRecipe = SandboxRecipe.from_dict({"title": "T", "player": {"at": [1.5, 0, -2]}}, "saved")
	DirAccess.remove_absolute(TEMP_DIR + "/saved.json")
	var path: String = recipe.save(false, TEMP_DIR)
	check(path.ends_with("saved.json") and FileAccess.file_exists(path), "reports the path: %s" % path)
	check(SandboxRecipe.parse(FileAccess.get_file_as_string(path), "saved").data["player"]["at"] == [1.5, 0.0, -2.0], "reads back")
	check(recipe.save(false, TEMP_DIR).is_empty() and recipe.errors[-1].contains("exists"), "does not overwrite unasked")
	DirAccess.remove_absolute(path)
	recipe = SandboxRecipe.from_dict({}, "dummy_range")
	check(recipe.save(true, TEMP_DIR).is_empty(), "a player's recipe cannot hide a shipped one")
	recipe = SandboxRecipe.from_dict({}, "../x")
	check(recipe.save(true, TEMP_DIR).is_empty(), "no paths in ids")
	DirAccess.remove_absolute(TEMP_DIR)
	check(SandboxRecipe.get_save_dir() == "res://sandbox/recipes", "from the project folder into the project")


func test_same_tools_on_the_arena() -> void:
	var tools: SandboxTools = await _open({"map": "arena", "bots": [{"at": "spawn_t1_01", "directives": {"dummy": true}}]})
	await _ticks(30)
	check((app.session as SandboxSession).map == "arena" and app.session.level is Arena, "on the arena")
	check(tools.player.alive and tools.player.is_on_floor() and tools.bots.get_all()[0].alive, "everybody stands")
	check(tools.apply(SandboxRecipe.load_id("katana_roll"), app.console).is_empty(), "and over to another map")
	await _ticks(30)
	check(tools.player.is_on_floor() and _flat(tools.player.global_position, Vector3.ZERO) < 0.1, "on the sandbox lane")
	await _close()


# --- Console ------------------------------------------------------------------------------------

func test_console_commands_run() -> void:
	var tools: SandboxTools = await _open({"player": {"at": "lane_0"}})
	var me: Character = tools.player
	_good("give sniper")
	check(me.weapons.current.def.id == &"sniper", "give")
	_good("GOD")
	check(tools.cheats.god, "god switches on, whatever the case")
	_good("god 0; infinite_ammo 1; infinite_stamina on")
	check(not tools.cheats.god and tools.cheats.infinite_ammo and tools.cheats.infinite_stamina, "several on a line")
	check(_good("infinite_ammo") == "infinite_ammo = 1", "a variable prints its value")
	_good("health 55")
	check(me.health == 55.0 and _good("health") == "health = 55.0", "health")
	_good("ammo")
	_good("tp lane_10")
	check(_flat(me.global_position, Vector3(0, 0, -10)) < 0.05, "tp to a marker")
	_good("tp 3 0 -12.5")
	check(_flat(me.global_position, Vector3(3, 0, -12.5)) < 0.05, "tp to a point")
	_good("reset")
	check(_flat(me.global_position, Vector3.ZERO) < 0.05, "reset")
	_good("bot_add cyan pistol hard female at lane_25")
	var bot: Character = tools.bots.get_all()[0]
	check(bot.team == 0 and bot.avatar_id == &"female" and bot.weapons.current.def.id == &"pistol", "bot_add")
	_good("bot_do %s still never_shoot jump_every=2" % bot.display_name)
	_good("bot_do all crouch")
	check(tools.bots.get_directives(bot) == {"move": "still", "never_shoot": true, "jump_every": 2.0, "crouch": true}, "orders add up: %s" % tools.bots.get_directives(bot))
	_good("bot_do all clear walk lane_10 1,0,-4")
	check(tools.bots.get_directives(bot) == {"move": "walk", "walk_from": "lane_10", "walk_to": [1.0, 0.0, -4.0]}, "walk")
	_good("bot_dummy lane_5")
	check(_good("bot_list").split("\n").size() == 2, "bot_list")
	_good("bot_kick all")
	check(tools.bots.get_all().is_empty(), "bot_kick")
	_good("pickup hammer lane_5; pad sniper 20 at lane_10")
	check(WeaponPickup.all.size() == 2, "pickup and pad")
	_good("pickup_clear")
	_good("timescale 0.5")
	check(Engine.time_scale == 0.5, "timescale")
	_good("timescale 1; pause; step 3; pause")
	_good("show hitboxes 1; show reach")
	check(tools.is_overlay_on(&"show_hitboxes") and tools.is_overlay_on(&"show_reach"), "show")
	_good("respawn_at 1 0 2")
	check(tools.to_recipe("x").errors.is_empty(), "a point to respawn at can be saved")
	_good("respawn_at start; respawn_delay 2; respawn_at")
	_good("noclip 1; noclip 0; directives")
	check(_good("recipe_list").contains("katana_roll - "), "recipe_list")
	_good("recipe_load katana_roll")
	await _ticks(3)
	check(tools.recipe.id == "katana_roll" and tools.bots.get_all().size() == 1, "recipe_load")
	_good("map arena")
	check((app.session as SandboxSession).map == "arena", "map")
	await _close()


func test_console_crosshair() -> void:
	var tools: SandboxTools = await _open({"player": {"at": "lane_0"}})
	app.session.controller.set_view(Vector2(0, -0.2))
	await _ticks(2)
	_good("bot_dummy")
	var dummy: Character = tools.bots.get_all()[0]
	check_near(-dummy.global_position.z, 1.62 / tan(0.2), 0.2, "on the ground where the player looks")
	app.session.controller.set_view(Vector2(0, 0.8))
	await _ticks(2)
	_bad("bot_add", "no ground under the crosshair")
	await _close()


func test_console_errors_are_clear() -> void:
	await _open()
	_bad("fly", "unknown command \"fly\"")
	_bad("give", "<weapon> is missing")
	_bad("give spoon", "katana")
	_bad("give smg now", "too many arguments")
	_bad("health lots", "a number")
	_bad("health -5", "above 0")
	_bad("infinite_ammo maybe", "0 or 1")
	_bad("timescale 0", "must be from")
	_bad("tp mars", "no marker \"mars\"")
	_bad("tp 1 2", "a place is")
	_bad("tp a,b,c", "no marker")
	_bad("bot_add purple", "purple")
	_bad("bot_add at mars", "no marker")
	_bad("bot_kick nobody", "one of: all")
	_good("bot_dummy lane_10")
	_bad("bot_do all dance", "unknown directive \"dance\"")
	_bad("bot_do all jump_every=never", "above 0")
	_bad("bot_do all walk", "walk_to")
	_bad("pad smg 0 lane_5", "above 0")
	_bad("recipe_load nothing", "one of")
	_bad("show everything", "hitboxes")
	check(_run("").ok and _run("  ;; ").ok, "nothing typed is fine")
	await _close()


func test_console_help_and_completion() -> void:
	await _open()
	var console: DevConsole = app.console
	var help: String = _good("help")
	for command: String in console.commands:
		check(help.contains("\n" + command) or help.begins_with(command), "help lists " + command)
		check(not console.commands[command].help.is_empty() and _good("help " + command).contains(console.commands[command].help), "help " + command)
	check(help.split("\n").size() == console.commands.size(), "one line each")
	_bad("help me", "one of")
	check(console.complete("recipe_l") == PackedStringArray(["recipe_list", "recipe_load"]), "command names: %s" % console.complete("recipe_l"))
	var offered: PackedStringArray = console.complete("give s")
	check(offered.has("smg") and offered.has("sniper") and not offered.has("pistol"), "weapons: %s" % offered)
	check(console.complete("god; tp lane_1") == PackedStringArray(["lane_10"]), "markers, also in a second command")
	check(console.complete("recipe_load ").has("dummy_range"), "recipes")
	check(console.complete("give smg ").is_empty(), "nothing after the last argument")
	check(console.complete("bot_do all still ne") == PackedStringArray(["never_shoot"]), "directives")
	var seen: PackedStringArray = []
	console.executed.connect(func(line: String, _r: DevConsole.Result) -> void: seen.append(line))
	console.execute("reset")
	check(seen == PackedStringArray(["reset"]), "a scrollback can listen")
	await _close()


func test_cheats_are_gated_in_a_match() -> void:
	UserSettings.developer_tools = true
	await _open_app()
	_bad("give sniper", "only in a running game")
	_good("help")
	app.start_match()
	app.session.warmup_left = 0.001
	await _ticks(4)
	_bad("give sniper", "cheats 1")
	_bad("god", "cheats 1")
	_good("bot_list")
	check(app.session.find_children("*", "SandboxTools", true, false).is_empty(), "nothing was touched")
	check(_good("cheats") == "cheats = 0", "off by default")
	_good("cheats 1")
	_good("give sniper; god; timescale 0.5")
	var me: Character = app.session.player
	check(me.weapons.current.def.id == &"sniper" and me.invulnerable and Engine.time_scale == 0.5, "allowed now")
	var somebody: String = Game.get_team(1 - me.team)[0].display_name
	_good("bot_do \"%s\" still never_shoot" % somebody)
	_good("bot_kick \"%s\"" % somebody)
	_good("bot_add at %d %d %d" % [me.global_position.x, me.global_position.y + 1.0, me.global_position.z])
	check(Game.characters.size() == 16, "one out, one in")
	_bad("recipe_save x", "only in the sandbox")
	_good("cheats 0")
	check(not me.invulnerable and Engine.time_scale == 1.0, "ends what was cheated")
	_bad("god", "cheats 1")
	_good("cheats 1; god 1")
	Game.end_match()
	await _ticks(2)
	app.start_match()
	check(not app.console.cheats and not app.session.player.invulnerable, "off again in the next match")
	await _close()


func test_recipe_commands_run() -> void:
	var tools: SandboxTools = await _open({"commands": ["give sniper", "bot_dummy lane_10; bot_do all crouch"]})
	check(tools.player.weapons.current.def.id == &"sniper" and tools.bots.get_all().size() == 1, "the lines ran")
	tools = await _open_recipe(SandboxRecipe.from_dict({"commands": ["god 1", "give spoon"]}, "broken"))
	check(tools.notice.get_text().contains("commands[1]") and tools.notice.get_text().contains("spoon"), "errors show: %s" % tools.notice.get_text())
	tools = await _open_recipe(SandboxRecipe.from_dict({"commands": ["recipe_load dummy_range"]}, "broken"))
	check(tools.notice.get_text().contains("not from within a recipe"), "no recipes in recipes")
	await _close()


func test_health_drops_by_command() -> void:
	var tools: SandboxTools = await _open({"bots": [{"name": "Ace", "at": [0, 0, -8], "directives": {"dummy": true}}]})
	var ace: Character = tools.bots.find("Ace")
	_good("score Ace 20 4")
	check(ace.kills == 20 and ace.deaths == 4, "a score as told")
	_good("score me 1 2")
	check(tools.player.kills == 1 and tools.player.deaths == 2 and _good("score me").contains("1 kills  2 deaths"), "the player's too")
	_bad("score Ace 3", "needs both")
	_bad("score Ace -1 3", "0 or more")
	_good("drop_health large")
	ace.kill(tools.player)
	check(HealthDrop.all.size() == 1 and HealthDrop.all[0].tier == HealthDrop.Tier.LARGE, "the size asked for")
	_good("drop_health off")
	ace.respawn(ace.global_transform)
	ace.kill(tools.player)
	check(HealthDrop.all.size() == 1, "off: nothing more")
	_good("lay_health medium 3 0 -4")
	check(HealthDrop.all.size() == 2 and HealthDrop.all[1].tier == HealthDrop.Tier.MEDIUM and HealthDrop.all[1].time_left == 0.0, "laid down to stay")
	_bad("lay_health huge", "must be one of")
	_good("pickup_clear")
	check(HealthDrop.all.is_empty(), "all removed")
	await _close()
	check(HealthDrop.mode == HealthDrop.Mode.USUAL, "by chance again outside the sandbox")
