class_name BotsPanel
extends DevPanel
## Adding bots, and orders for one of them or for all. The orders are made from `SandboxDirectives`, so a new one shows up by itself.

const OFF: String = "-"

## Whose orders the lower half shows and changes: a name or "all".
var who: WordChoice
## Order -> its control.
var orders: Dictionary[String, Control] = {}

var _list: VBoxContainer = VBoxContainer.new()
var _listed: String = ""


func _build() -> void:
	_claim(["bot_do", "bot_list", "directives"])
	heading("ADD")
	var add: HFlowContainer = row()
	var team: WordChoice = choice(add, func() -> PackedStringArray: return SandboxRecipe.TEAMS, 100.0, "(enemy)")
	var weapon: WordChoice = choice(add, SandboxKit.get_weapon_ids, 110.0, "(weapon)")
	var difficulty: WordChoice = choice(add, func() -> PackedStringArray: return SandboxRecipe.DIFFICULTIES, 100.0, "(normal)")
	var avatar: WordChoice = choice(add, func() -> PackedStringArray: return SandboxRecipe.AVATARS, 90.0, "(male)")
	var place: WordChoice = choice(add, words_of("bot_dummy"), 130.0)
	button(add, "ADD BOT", func() -> String: return words(
			["bot_add", team.get_word(), weapon.get_word(), difficulty.get_word(), avatar.get_word(), "at", place.get_word()]), ["bot_add"])
	button(add, "ADD DUMMY", func() -> String: return "bot_dummy " + place.get_word(), ["bot_dummy"])
	button(add, "REMOVE ALL", "bot_kick all")
	heading("BOTS")
	_list.add_theme_constant_override("separation", 4)
	add_child(_list)
	_refreshers.append(_update_list)
	heading("ORDERS FOR")
	var chosen: HFlowContainer = row()
	who = choice(chosen, words_of("bot_do"), 170.0)
	who.chosen.connect(func(_word: String) -> void: refresh())
	button(chosen, "DUMMY", func() -> String: return _order("clear dummy"), ["bot_do"])
	button(chosen, "ATTACK ME", func() -> String: return _order("clear attack=player"), ["bot_do"])
	button(chosen, "NO ORDERS", func() -> String: return _order("clear"), ["bot_do"])
	button(chosen, "NO DAMAGE", func() -> String: return "bot_god " + DevConsole.quote(who.get_word()), ["bot_god"])
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 5)
	add_child(grid)
	for key: String in SandboxDirectives.TYPES:
		_add_order(grid, key)
	_refreshers.append(_show_orders)


func _order(text: String) -> String:
	return "bot_do %s %s" % [DevConsole.quote(who.get_word()), text]


func _give(key: String, value: String) -> void:
	var line: String = "%s=%s" % [key, value if not value.is_empty() else "off"]
	if key == "move" and value == "walk" and _get_common("walk_to") == null:
		line += " walk_to=crosshair" # A walk needs somewhere to go.
	run(_order(line))
	refresh()


func _add_order(grid: GridContainer, key: String) -> void:
	var type: String = SandboxDirectives.TYPES[key]
	label(grid, key.replace("_", " "), 96.0).tooltip_text = SandboxDirectives.HELP[key]
	var node: Control
	if type == "positive":
		var number: LineEdit = field(grid, OFF, 150.0)
		number.text_submitted.connect(func(text: String) -> void:
			number.release_focus()
			_give(key, text.strip_edges()))
		node = number
	else:
		var source: Callable = func() -> PackedStringArray: return ["1", "0"]
		if type.begins_with("enum:"):
			source = func() -> PackedStringArray: return type.trim_prefix("enum:").split("|")
		elif type == "weapon":
			source = SandboxKit.get_weapon_ids
		elif type in ["place", "target"]:
			source = func() -> PackedStringArray:
				var places: PackedStringArray = words_of("bot_dummy").call()
				return PackedStringArray(["player"]) + places if type == "target" else places
		var pick: WordChoice = choice(grid, source, 150.0, OFF)
		pick.chosen.connect(func(word: String) -> void: _give(key, word))
		node = pick
	node.tooltip_text = SandboxDirectives.HELP[key]
	orders[key] = node


func _get_chosen() -> Array[Character]:
	var bots: SandboxBots = SandboxTools.of(console.session).bots
	if who.get_word() == "all":
		return bots.get_all()
	var bot: Character = bots.find(who.get_word())
	if bot == null: # Removed since it was chosen.
		return []
	return [bot]


## The value of an order if all chosen bots have the same one, else null.
func _get_common(key: String) -> Variant:
	var bots: SandboxBots = SandboxTools.of(console.session).bots
	var chosen: Array[Character] = _get_chosen()
	if chosen.is_empty():
		return null
	var value: Variant = bots.get_directives(chosen[0]).get(key)
	return value if chosen.all(func(c: Character) -> bool: return str(bots.get_directives(c).get(key)) == str(value)) else null


func _show_orders() -> void:
	for key: String in orders:
		var value: Variant = _get_common(key)
		var text: String = ""
		if value is bool:
			text = str(int(value))
		elif value is Array:
			text = ",".join((value as Array).map(func(v: float) -> String: return str(v)))
		elif value != null:
			text = str(value)
		if orders[key] is WordChoice:
			var pick: WordChoice = orders[key]
			if not pick.get_popup().visible:
				pick.show_word(text)
		elif not orders[key].has_focus():
			(orders[key] as LineEdit).text = text


func _update_list() -> void:
	var tools: SandboxTools = SandboxTools.of(console.session)
	var rows: Array[Dictionary] = []
	for bot: Character in tools.bots.get_all():
		var given: Dictionary = tools.bots.get_directives(bot)
		var said: PackedStringArray = []
		for key: String in given:
			said.append(key if given[key] is bool and given[key] else "%s=%s" % [key, str(given[key]).replace(" ", "")])
		if bot.invulnerable:
			said.append("no damage")
		rows.append({"name": bot.display_name, "team": bot.team, "orders": ", ".join(said)})
	if str(rows) == _listed:
		return
	_listed = str(rows)
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	if rows.is_empty():
		label(_list, "none")
	for entry: Dictionary in rows:
		var line: HBoxContainer = HBoxContainer.new()
		_list.add_child(line)
		var pick: Button = Button.new()
		pick.text = entry["name"]
		pick.custom_minimum_size.x = 130.0
		pick.tooltip_text = "shows its orders below"
		pick.add_theme_color_override("font_color", Game.team_color(entry["team"]))
		pick.pressed.connect(func() -> void: who.choose(entry["name"]))
		line.add_child(pick)
		var about: Label = label(line, entry["orders"] if not entry["orders"].is_empty() else "no orders")
		about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		about.clip_text = true
		about.tooltip_text = about.text
		about.mouse_filter = Control.MOUSE_FILTER_PASS
		button(line, "REMOVE", "bot_kick " + DevConsole.quote(entry["name"]))
