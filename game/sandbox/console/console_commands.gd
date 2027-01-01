class_name ConsoleCommands
extends RefCounted
## The commands of the developer console. Most are one call into `SandboxTools`. Add one: a line in the fitting `_add_*`. The developer
## menu then shows it on the tab of that section, with a field for each argument.

const CHEAT: Array[String] = ["cheat"]
const NONE: Array[String] = []
const OVERLAY_WORDS: Dictionary[String, StringName] = {
	"hitboxes": &"show_hitboxes", "reach": &"show_reach", "damage": &"show_damage_numbers", "speed": &"show_speed",
	"distance": &"show_distance", "roles": &"show_roles", "swings": &"show_swings",
}

## The words of a place start here in `bot_add`, `pickup` and so on.
const AT: String = "at"

var _console: DevConsole
var _pause_brought_freecam: bool = false


static func register(console: DevConsole) -> void:
	var commands: ConsoleCommands = ConsoleCommands.new()
	commands._console = console
	console.command_sets.append(commands)
	commands._add_general()
	console.section = "player"
	commands._add_player()
	console.section = "bots"
	commands._add_bots()
	console.section = "pickups"
	commands._add_pickups()
	console.section = "world"
	commands._add_world()
	console.section = "recipes"
	commands._add_recipes()
	console.section = ""


func _tools() -> SandboxTools:
	return SandboxTools.of(_console.session)


# --- General ------------------------------------------------------------------------------------

func _add_general() -> void:
	_console.add("help", [_arg("[command]", _names)], "lists the commands, or explains one", NONE, _help)
	_console.add_variable("cheats", "bool", "1 allows cheats in a normal match, until it ends", ["game"],
			func() -> bool: return _console.cheats, _set_cheats)
	_console.add_variable("perf", "int", "what the screen shows about where the time goes: 1 numbers, 2 budget bars too, 3 the last frames too, 0 nothing", NONE,
			func() -> int: return UserSettings.perf_overlay, _set_perf)
	_console.add_variable("perf_record", "bool", "1 measures this match and the next ones for the performance report, 0 no more (what else needs it goes on)", NONE,
			func() -> bool: return _console.app.perf.recording if _console.app != null else Perf.asked, _set_perf_record)
	_console.add("perf_level", [_arg("[name]", func() -> PackedStringArray: return PackedStringArray(Perf.SWITCH_NAMES.keys())), _arg("[on:bool]")],
			"measures more closely, each costs something: lists the levels, or switches one", NONE, _perf_level)
	_console.add("perf_tour", [_arg("[what:rest]")],
			"what does each thing cost: plays the same stretch again and again without one of them. Ends this match. `perf_tour list` for the names, `perf_tour long`", NONE, _perf_tour)
	_console.add_variable("fps", "bool", "1 shows the frame rate and the 1 % low in the top left corner", NONE,
			func() -> bool: return UserSettings.fps_counter, func(on: bool) -> void: UserSettings.set_value(&"fps_counter", on))
	_console.add("perf_switch", [_arg("[name]", func() -> PackedStringArray: return PackedStringArray(PerfSwitches.LIST.keys())), _arg("[on:bool]")],
			"changes made for speed that might show: lists them, or switches one off or on at once", NONE, _perf_switch)
	_console.add("net_stats", [], "in a net match: ping, and how smoothly the news of the others arrive", ["game"],
			func(_args: Array) -> Variant:
				return (_console.session as NetSession).get_stats() if _console.session is NetSession else DevConsole.fail("this is no net match"))
	_console.add("clear", [], "empties the console", NONE, func(_args: Array) -> String:
		_console.clear_requested.emit()
		return "")


func _set_cheats(on: bool) -> Variant:
	if on and Net.is_active():
		return DevConsole.fail("no cheats in a net match")
	if not on and _console.cheats and not _console.session is SandboxSession:
		_tools().free() # Ends whatever was cheated.
	_console.cheats = on
	return null


func _set_perf(level: int) -> Variant:
	if level < 0 or level > PerfOverlay.LEVELS:
		return DevConsole.fail("perf is 0 to %d" % PerfOverlay.LEVELS)
	UserSettings.set_value(&"perf_overlay", level)
	if level > 0 and not Perf.is_available():
		return DevConsole.Result.new(true, "perf = %d, but only the time of a frame: %s" % [level, Perf.why_not()])
	return null


func _set_perf_record(on: bool) -> Variant:
	Perf.asked = on
	if _console.app != null:
		_console.app.update_perf()
	return DevConsole.Result.new(true, "perf_record = true, but only the frame times: " + Perf.why_not()) if on and not Perf.is_available() else null


func _perf_tour(args: Array) -> Variant:
	if _console.app == null:
		return DevConsole.fail("only in the game itself")
	var spec: String = ",".join(PackedStringArray(args))
	if spec == "list":
		var lines: PackedStringArray = []
		for name: String in PerfTourItems.LIST:
			lines.append("%-12s %s" % [name, PerfTourItems.LIST[name][0]])
		return "\n".join(lines) + "\nand the names of perf_switch"
	var error: String = _console.app.start_perf_tour(spec)
	return DevConsole.fail(error) if not error.is_empty() else "the tour begins; Esc ends it, the result will be here: %s" % ProjectSettings.globalize_path(PerfTour.FOLDER)


func _perf_level(args: Array) -> Variant:
	var help: Dictionary[String, String] = {
		"detail": "zones inside zones: single steps of bots and characters", "queries": "every question to the engine by itself: who asks, how long it takes",
		"slow": "keeps the frames that take too long with all their zones", "frames": "all zones of every frame, as a table beside the report",
		"trace": "%.0f s for a trace viewer, beside the report" % Perf.trace_sec}
	if not Perf.is_available():
		return DevConsole.fail(Perf.why_not())
	if args.size() > 1:
		Perf.turn(Perf.SWITCH_NAMES[args[0]], args[1])
		if _console.app != null:
			_console.app.update_perf()
	var lines: PackedStringArray = []
	for name: String in Perf.SWITCH_NAMES:
		if args.is_empty() or args[0] == name:
			lines.append("%-10s %d  %s" % [name, int(Perf.has(Perf.SWITCH_NAMES[name])), help[name]])
	return "\n".join(lines)


func _perf_switch(args: Array) -> Variant:
	if args.is_empty():
		var lines: PackedStringArray = []
		for name: String in PerfSwitches.LIST:
			lines.append("%-20s %d  (usually %d)  %s" % [name, int(PerfSwitches.is_on(name)), int(PerfSwitches.LIST[name][0]), PerfSwitches.LIST[name][1]])
		return "\n".join(lines)
	if args.size() > 1 and not PerfSwitches.turn(args[0], args[1]):
		return DevConsole.fail("there is no switch %s" % args[0])
	return "%s %d" % [args[0], int(PerfSwitches.is_on(args[0]))]


func _names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray(_console.commands.keys())
	names.sort()
	return names


func _help(args: Array) -> String:
	if not args.is_empty():
		var command: DevCommand = _console.commands[args[0]]
		var lines: PackedStringArray = [command.get_usage(), "  " + command.help + ("  (cheat)" if command.cheat else "")]
		for arg: DevCommand.Arg in command.args:
			if arg.choices.is_valid():
				lines.append("  %s: %s" % [arg.name, ", ".join(arg.get_choices())])
		return "\n".join(lines)
	var all: PackedStringArray = []
	for command_name: String in _names():
		var command: DevCommand = _console.commands[command_name]
		all.append("%s - %s%s" % [command.get_usage(), command.help, " (cheat)" if command.cheat else ""])
	return "\n".join(all)


# --- Player -------------------------------------------------------------------------------------

func _add_player() -> void:
	_console.add("give", [_arg("weapon", SandboxKit.get_weapon_ids)], "puts a weapon into its slot and your hands", CHEAT,
			func(args: Array) -> Variant: return _said(_tools().give_weapon(args[0]), "got the %s" % args[0]))
	_console.add("ammo", [], "fills up all your weapons", CHEAT, func(_args: Array) -> String:
		_tools().refill_ammo()
		return "ammo is full")
	_console.add_variable("health", "float", "your health", CHEAT, func() -> float: return _tools().player.health,
			func(value: float) -> Variant:
				if value <= 0.0:
					return DevConsole.fail("must be above 0")
				_tools().set_health(value)
				return null)
	_add_toggle("god", "hits cost you no health")
	_add_toggle("noclip", "fly through walls along the view; no shooting meanwhile")
	for cheat: String in ["infinite_ammo", "infinite_stamina"]:
		_console.add_variable(cheat, "bool", "your %s never runs out" % cheat.trim_prefix("infinite_"), CHEAT,
				func() -> bool: return _tools().cheats.get(cheat), func(on: bool) -> void: _tools().cheats.set(cheat, on))
	_console.add("hammer", [_arg("[what]", func() -> PackedStringArray: return PackedStringArray(["all"] + SandboxHammer.FIELDS.keys())), _arg("[value:rest]",
			func() -> PackedStringArray: return PackedStringArray(["old", "new"]))],
			"the shock hammer, for everybody: lists its numbers, or sets one: `old` as it was before it got faster, `new`, or any number", CHEAT, _hammer)
	_console.add("smg_old", [_arg("[on:bool]")], "the machine gun of everybody with its numbers from before ticket #99 (1) or those of today (0); alone it switches over", CHEAT,
			func(args: Array) -> String:
				_tools() # They end it when the match or the cheats end.
				SandboxSmg.use_old(args[0] if not args.is_empty() else not SandboxSmg.is_old())
				return "smg_old = %d: %s" % [int(SandboxSmg.is_old()), SandboxSmg.describe()]).state = func(_choice: String) -> bool: return SandboxSmg.is_old()
	_console.add("tp", [_arg("place:rest", _places)], "teleports you to a marker, x y z, or the crosshair", CHEAT,
			func(args: Array) -> Variant:
				var place: Variant = _read_place(args)
				return place if place is DevConsole.Result else _said(_tools().teleport(place), "teleported"))
	_console.add("reset", [], "takes you back to the start", CHEAT, func(_args: Array) -> String:
		_tools().reset_position()
		return "back at the start")


func _hammer(args: Array) -> Variant:
	_tools() # They put the numbers back when the match or the cheats end.
	var chosen: Array = SandboxHammer.FIELDS.keys() if args.is_empty() or args[0] == "all" else [args[0]]
	if args.size() > 1:
		var value: String = args[1]
		if value not in ["old", "new"] and (args[0] == "all" or not value.is_valid_float() or value.to_float() < 0.0):
			return DevConsole.fail("<value> is old or new" if args[0] == "all" else "<value> is old, new or a number")
		for what: String in chosen:
			if value == "new" or value == "old":
				SandboxHammer.set_value(what, SandboxHammer.get_shipped(what) if value == "new" else SandboxHammer.OLD.get(what, SandboxHammer.get_shipped(what)))
			elif what == "hit" and value.to_float() <= 0.0:
				return DevConsole.fail("must be above 0")
			else:
				SandboxHammer.set_value(what, value.to_float())
	var lines: PackedStringArray = []
	for what: String in chosen:
		lines.append("hammer %-10s %-6s new %s, old %s  (%s)" % [what, SandboxHammer.get_value(what), SandboxHammer.get_shipped(what),
				SandboxHammer.OLD.get(what, "-"), SandboxHammer.HELP[what]])
	return "\n".join(lines)


## Without an argument it switches over, like in the Source games.
func _add_toggle(cheat: String, help: String) -> void:
	_console.add(cheat, [_arg("[on:bool]")], help, CHEAT, func(args: Array) -> String:
		var cheats: SandboxCheats = _tools().cheats
		cheats.set(cheat, args[0] if not args.is_empty() else not cheats.get(cheat))
		return "%s = %d" % [cheat, int(cheats.get(cheat))]).state = func(_choice: String) -> bool: return _tools().cheats.get(cheat)


# --- Bots and pickups ---------------------------------------------------------------------------

func _add_bots() -> void:
	var options: Callable = func() -> PackedStringArray:
		return PackedStringArray(SandboxRecipe.TEAMS + SandboxRecipe.DIFFICULTIES + SandboxRecipe.AVATARS + [AT]) \
				+ SandboxKit.get_weapon_ids() + _places()
	_console.add("bot_add", [_arg("[team, weapon, difficulty, avatar, at place:rest", options)],
			"adds a bot, by default an enemy at the crosshair; words in any order", CHEAT, _bot_add)
	_console.add("bot_dummy", [_arg("[place:rest", _places)], "adds a dummy: stands still, never shoots; by default at the crosshair", CHEAT,
			func(args: Array) -> Variant:
				var place: Variant = _read_place(args)
				return place if place is DevConsole.Result else _spawned({"at": place, "directives": {"dummy": true}}))
	_console.add("bot_kick", [_arg("name", _bot_names)], "removes a bot, or all", CHEAT, func(args: Array) -> String:
		var chosen: Array[Character] = _chosen_bots(args[0])
		for bot: Character in chosen:
			_tools().bots.remove(bot)
		return "removed %d" % chosen.size())
	_console.add("bot_do", [_arg("name", _bot_names), _arg("directive:rest", _directive_words)],
			"gives a bot, or all, orders on top of those it has; `clear` ends them, `directives` explains them", CHEAT, _bot_do)
	_console.add("bot_god", [_arg("name", _bot_names), _arg("[on:bool]")], "hits cost a bot, or all, no health", CHEAT, func(args: Array) -> String:
		var chosen: Array[Character] = _chosen_bots(args[0])
		for bot: Character in chosen:
			_tools().bots.set_god(bot, args[1] if args.size() > 1 else not bot.invulnerable)
		return ", ".join(chosen.map(func(c: Character) -> String: return "%s = %d" % [c.display_name, int(c.invulnerable)])))
	_console.add("score", [_arg("name", _everybody), _arg("[kills:int]"), _arg("[deaths:int]")],
			"kills and deaths of a bot, of all bots, or of `me`: shows or sets them", CHEAT, _score)
	_console.add("directives", [], "explains the orders for bot_do and recipes", NONE, func(_args: Array) -> String:
		var lines: PackedStringArray = []
		for key: String in SandboxDirectives.TYPES:
			lines.append("%s - %s" % [key, SandboxDirectives.HELP[key]])
		for word: String in SandboxDirectives.WORDS:
			lines.append("%s = %s=%s" % [word, SandboxDirectives.WORDS[word][0], SandboxDirectives.WORDS[word][1]])
		return "\n".join(lines))
	_console.add("bot_list", [], "lists the bots and their orders", ["game"], func(_args: Array) -> String:
		var lines: PackedStringArray = []
		for c: Character in Game.characters:
			if c != _console.session.player:
				var orders: Dictionary = _tools().bots.get_directives(c) if _console.may_cheat() else {}
				lines.append("%s  %s  %d health  %s" % [c.display_name, SandboxRecipe.TEAMS[c.team], ceili(c.health),
						JSON.stringify(orders) if not orders.is_empty() else ""])
		return "\n".join(lines) if not lines.is_empty() else "no bots")


func _add_pickups() -> void:
	_console.add("pickup", [_arg("weapon", SandboxKit.get_weapon_ids), _arg("[place:rest", _places)],
			"lays a weapon down, once; by default at the crosshair", CHEAT, func(args: Array) -> Variant: return _lay(args, 1, 0.0))
	_console.add("pad", [_arg("weapon", SandboxKit.get_weapon_ids), _arg("respawn_sec:float"), _arg("[place:rest", _places)],
			"makes a pad where the weapon comes back; by default at the crosshair", CHEAT, func(args: Array) -> Variant:
				return _lay(args, 2, args[1]) if args[1] > 0.0 else DevConsole.fail("<respawn_sec> must be above 0"))
	_console.add("lay_health", [_arg("size", _health_sizes), _arg("[place:rest", _places)],
			"lays health down, until somebody hurt takes it; by default at the crosshair", CHEAT, func(args: Array) -> Variant:
				var place: Variant = _read_place(args.slice(1))
				if place is DevConsole.Result:
					return place
				var drop: HealthDrop = _tools().place_health(_health_sizes().find(args[0]) as HealthDrop.Tier, place)
				return "laid down %d health" % roundi(drop.get_heal()) if drop != null else DevConsole.fail(_tools().last_error))
	_console.add("drop_health", [_arg("[what]", _health_modes)],
			"what the killed leave: usual (by chance), off, always (some size by the odds), or always that size", CHEAT, func(args: Array) -> String:
				if not args.is_empty():
					_tools() # They end it when the match or the cheats end.
					HealthDrop.mode = _health_modes().find(args[0]) as HealthDrop.Mode
				return "drop_health = %s" % _health_modes()[HealthDrop.mode])
	_console.add("pickup_clear", [], "removes the weapons and pads placed here, and all dropped weapons and health", CHEAT, func(_args: Array) -> String:
		_tools().remove_pickups()
		return "removed")


func _health_sizes() -> PackedStringArray:
	return PackedStringArray(HealthDrop.Tier.keys().map(func(key: String) -> String: return key.to_lower()))


func _health_modes() -> PackedStringArray:
	return PackedStringArray(HealthDrop.Mode.keys().map(func(key: String) -> String: return key.to_lower()))


func _bot_add(args: Array) -> Variant:
	var spec: Dictionary = {}
	var place: Variant = "crosshair"
	for i: int in args.size():
		var word: String = args[i]
		if word == AT:
			place = _read_place(args.slice(i + 1), false)
			break
		if SandboxRecipe.TEAMS.has(word):
			spec["team"] = word
		elif SandboxRecipe.DIFFICULTIES.has(word):
			spec["difficulty"] = word
		elif SandboxRecipe.AVATARS.has(word):
			spec["avatar"] = word
		elif SandboxKit.get_weapon_ids().has(word):
			spec["weapon"] = word
		else:
			return DevConsole.fail("\"%s\" is no team, weapon, difficulty or avatar; a place comes after `at`" % word)
	if place is DevConsole.Result:
		return place
	spec["at"] = place
	return _spawned(spec)


func _everybody() -> PackedStringArray:
	return PackedStringArray(["me"]) + _bot_names()


func _score(args: Array) -> Variant:
	var chosen: Array[Character] = []
	if args[0] == "me":
		chosen.append(_tools().player)
	else:
		chosen = _chosen_bots(args[0])
	if args.size() == 2:
		return DevConsole.fail("needs both <kills> and <deaths>, or neither")
	if args.size() > 2:
		if args[1] < 0 or args[2] < 0:
			return DevConsole.fail("<kills> and <deaths> must be 0 or more")
		for c: Character in chosen:
			c.kills = args[1]
			c.deaths = args[2]
	var lines: PackedStringArray = []
	for c: Character in chosen:
		var chances: PackedFloat64Array = HealthDrop.tuning.get_chances(c.kills, c.deaths + 1) # The next death counts.
		lines.append("%s  %d kills  %d deaths  leaves health when killed: small %.0f %%, medium %.0f %%, large %.0f %%" % [c.display_name, c.kills, c.deaths,
				chances[0] * 100.0, chances[1] * 100.0, chances[2] * 100.0])
	return "\n".join(lines) if not lines.is_empty() else "nobody"


func _spawned(spec: Dictionary) -> Variant:
	var bot: Character = _tools().bots.spawn(spec)
	return "added %s" % bot.display_name if bot != null else DevConsole.fail(_tools().last_error)


func _bot_do(args: Array) -> Variant:
	var chosen: Array[Character] = _chosen_bots(args[0])
	var here: Variant = null
	for bot: Character in chosen:
		var orders: Variant = SandboxDirectives.parse_words(PackedStringArray(args.slice(1)), _tools().bots.get_directives(bot))
		if orders is Dictionary: # The crosshair moves on; the order means where it is now.
			for key: String in orders:
				if SandboxDirectives.TYPES[key] in ["place", "target"] and orders[key] is String and orders[key] == "crosshair":
					here = _tools().find_place("crosshair") if here == null else here
					if here == null:
						return DevConsole.fail(_tools().last_error)
					orders[key] = SandboxTools.to_spec((here as Transform3D).origin)
		var error: String = orders if orders is String else _tools().bots.set_directives(bot, orders)
		if not error.is_empty():
			return DevConsole.fail(error)
	return "%d bot%s ordered" % [chosen.size(), "" if chosen.size() == 1 else "s"]


func _lay(args: Array, skip: int, respawn_sec: float) -> Variant:
	var place: Variant = _read_place(args.slice(skip))
	if place is DevConsole.Result:
		return place
	var pickup: WeaponPickup = _tools().place_pickup(args[0], place, respawn_sec)
	return "placed a %s" % args[0] if pickup != null else DevConsole.fail(_tools().last_error)


func _chosen_bots(who: String) -> Array[Character]:
	if who == "all":
		return _tools().bots.get_all()
	return [_tools().bots.find(who)]


# --- World --------------------------------------------------------------------------------------

func _add_world() -> void:
	_console.add_variable("timescale", "float", "speed of the game, 1 is normal", CHEAT, func() -> float: return _tools().clock.time_scale,
			func(value: float) -> Variant:
				if value < SandboxClock.MIN_SCALE or value > SandboxClock.MAX_SCALE:
					return DevConsole.fail("must be from %s to %s; `pause` stops the game" % [SandboxClock.MIN_SCALE, SandboxClock.MAX_SCALE])
				_tools().clock.time_scale = value
				return null)
	_console.add("pause", [_arg("[on:bool]")], "freezes the game, or lets it go on", CHEAT, func(args: Array) -> String:
		var clock: SandboxClock = _tools().clock
		clock.frozen = args[0] if not args.is_empty() else not clock.frozen
		# A frozen view cannot turn, so freezing brings the free camera along; it goes again only if freezing brought it.
		var camera: SandboxFreecam = _tools().freecam
		if clock.frozen and not camera.active:
			camera.active = true
			_pause_brought_freecam = true
		elif not clock.frozen and _pause_brought_freecam:
			camera.active = false
			_pause_brought_freecam = false
		return "frozen, free camera on (`freecam 0` puts it back)" if clock.frozen else "running").state = func(_choice: String) -> bool: return _tools().clock.frozen
	_console.add("step", [_arg("[ticks:int]")], "runs a frozen game for some ticks (1; there are 64 a second)", CHEAT,
			func(args: Array) -> Variant:
				var ticks: int = args[0] if not args.is_empty() else 1
				if ticks < 1:
					return DevConsole.fail("<ticks> must be above 0")
				_tools().clock.step(ticks)
				return "stepping %d" % ticks)
	_console.add("freecam", [_arg("[on:bool]")], "flies a camera about while you stay where you are, also in a frozen game; moves like you, {jump} and {crouch} for up and down, {sprint} for faster",
			CHEAT, func(args: Array) -> String:
				var camera: SandboxFreecam = _tools().freecam
				camera.active = args[0] if not args.is_empty() else not camera.active
				return "freecam = %d" % int(camera.active)).state = func(_choice: String) -> bool: return _tools().freecam.active
	_console.add("third_person", [_arg("[on:bool]")], "looks at yourself from over the shoulder, or through your eyes again; the same as the key {toggle_third_person}",
			["game"], func(args: Array) -> String:
				var controller: PlayerController = _console.session.controller
				controller.third_person = args[0] if not args.is_empty() else not controller.third_person
				return "third_person = %d" % int(controller.third_person)).state = func(_choice: String) -> bool: return _console.session.controller.third_person
	_console.add("show", [_arg("overlay", func() -> PackedStringArray: return PackedStringArray(OVERLAY_WORDS.keys())), _arg("[on:bool]")],
			"switches a debug overlay", CHEAT, func(args: Array) -> String:
				var flag: StringName = OVERLAY_WORDS[args[0]]
				_tools().set_overlay(flag, args[1] if args.size() > 1 else not _tools().is_overlay_on(flag))
				return "%s = %d" % [flag, int(_tools().is_overlay_on(flag))]).state = func(choice: String) -> bool: return _tools().is_overlay_on(OVERLAY_WORDS[choice])
	_console.add("damage_reset", [], "sets the damage counted for each character (`show damage`) back to nothing", CHEAT, func(_args: Array) -> String:
		_tools().log.clear()
		return "counting from zero")
	_console.add_variable("respawn_delay", "float", "seconds until the dead return", CHEAT,
			func() -> float: return Game.config.respawn_delay_sec,
			func(value: float) -> void: Game.config.respawn_delay_sec = maxf(0.0, value))
	_console.add("respawn_at", [_arg("[place:rest", _respawn_places)], "where you return in the sandbox: death, start or a place", CHEAT, _respawn_at)


func _respawn_places() -> PackedStringArray:
	return PackedStringArray(["death", "start"]) + _places()


func _respawn_at(args: Array) -> Variant:
	if not _console.session is SandboxSession:
		return DevConsole.fail("only in the sandbox")
	if not args.is_empty():
		var place: Variant = args[0] if args[0] in ["death", "start"] else _read_place(args)
		if place is DevConsole.Result:
			return place
		if place is String and place == "crosshair":
			var found: Variant = _tools().find_place(place)
			if found == null:
				return DevConsole.fail(_tools().last_error)
			place = SandboxTools.to_spec((found as Transform3D).origin)
		_tools().respawn_at = place
	return "respawn_at = " + str(_tools().respawn_at)


# --- Recipes ------------------------------------------------------------------------------------

func _add_recipes() -> void:
	_console.add("map", [_arg("name", func() -> PackedStringArray: return PackedStringArray(SandboxRecipe.MAPS.keys()))],
			"opens the empty sandbox on a map", NONE, func(args: Array) -> Variant: return _open(SandboxRecipe.empty(args[0])))
	_console.add("recipe_list", [], "lists the recipes", NONE, func(_args: Array) -> String:
		var lines: PackedStringArray = []
		for id: String in SandboxRecipe.list_ids():
			lines.append("%s - %s" % [id, SandboxRecipe.load_id(id).get_title()])
		return "\n".join(lines))
	_console.add("recipe_load", [_arg("id", SandboxRecipe.list_ids)], "opens the sandbox with a recipe", NONE,
			func(args: Array) -> Variant: return _open(SandboxRecipe.load_id(args[0])))
	_console.add("recipe_save", [_arg("id"), _arg("[title]"), _arg("[note:rest")],
			"saves the present situation as a recipe, over an older one of that name; put each text with spaces in double quotes, every further one is a line of the notes", CHEAT, _recipe_save)
	_console.add("notes", [_arg("[on:bool]")], "shows or hides title and notes of the recipe (key in the sandbox: that of the scoreboard)", CHEAT,
			func(args: Array) -> Variant:
				var notice: SandboxNotice = _tools().notice
				if notice.is_empty():
					return DevConsole.fail("there is no recipe with notes")
				notice.shown = args[0] if not args.is_empty() else not notice.shown
				return "notes = %d" % int(notice.shown)).state = func(_choice: String) -> bool: return _tools().notice.shown


func _open(recipe: SandboxRecipe) -> Variant:
	if _console.in_recipe:
		return DevConsole.fail("not from within a recipe")
	var errors: PackedStringArray = recipe.errors
	if errors.is_empty() and _console.session is SandboxSession:
		errors = _tools().apply(recipe, _console)
	elif errors.is_empty():
		if _console.app == null:
			return DevConsole.fail("needs the sandbox")
		_console.app.launch_sandbox(recipe)
	if not errors.is_empty():
		return DevConsole.fail("\n".join(errors))
	return "loading %s" % recipe.get_title()


func _recipe_save(args: Array) -> Variant:
	if not _console.session is SandboxSession:
		return DevConsole.fail("only in the sandbox")
	if _console.in_recipe:
		return DevConsole.fail("not from within a recipe")
	# What is not given stays as it was in the recipe of that name.
	var old: SandboxRecipe = SandboxRecipe.load_id(args[0]) if SandboxRecipe.list_ids().has(args[0]) else null
	var title: String = args[1] if args.size() > 1 else (old.get_title() if old != null else "")
	var notes: Array = args.slice(2) if args.size() > 2 else (Array(old.get_notes()) if old != null else [])
	var recipe: SandboxRecipe = _tools().to_recipe(args[0], title, notes)
	var path: String = recipe.save(true)
	return "saved %s" % path if not path.is_empty() else DevConsole.fail("\n".join(recipe.errors))


# --- Arguments ----------------------------------------------------------------------------------

func _arg(spec: String, choices: Callable = Callable()) -> DevCommand.Arg:
	return DevCommand.Arg.new(spec, choices)


## `error` as a failure, or `text` if there is none.
func _said(error: String, text: String) -> Variant:
	return text if error.is_empty() else DevConsole.fail(error)


func _places() -> PackedStringArray:
	var names: PackedStringArray = ["crosshair"]
	if _console.session != null and _console.may_cheat():
		names.append_array(PackedStringArray(_tools().get_markers().keys()))
	return names


func _bot_names() -> PackedStringArray:
	var names: PackedStringArray = ["all"]
	for c: Character in Game.characters:
		if _console.session != null and c != _console.session.player:
			names.append(c.display_name)
	return names


func _directive_words() -> PackedStringArray:
	var words: PackedStringArray = PackedStringArray(["clear"] + SandboxDirectives.WORDS.keys())
	for key: String in SandboxDirectives.TYPES:
		words.append(key if SandboxDirectives.TYPES[key] == "bool" else key + "=")
	return words


## A marker, `x y z`, `x,y,z` or `crosshair`, with or without `at` before it. Nothing at all is the crosshair, where that is allowed.
func _read_place(words: Array, may_be_empty: bool = true) -> Variant:
	var rest: Array = words.slice(1) if not words.is_empty() and words[0] == AT else words
	if rest.is_empty() and may_be_empty:
		return "crosshair"
	if rest.size() == 3 and rest.all(func(w: String) -> bool: return w.is_valid_float()):
		return rest.map(func(w: String) -> float: return w.to_float())
	if rest.size() != 1:
		return DevConsole.fail("a place is a marker, x y z or `crosshair`")
	return SandboxDirectives.to_place(rest[0])
