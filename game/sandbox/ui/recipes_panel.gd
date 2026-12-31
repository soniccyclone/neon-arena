class_name RecipesPanel
extends DevPanel
## Saved situations: open one, read what it is about, save the present one.

var _list: VBoxContainer = VBoxContainer.new()
var _listed: PackedStringArray = []


func _build() -> void:
	_claim(["recipe_list", "recipe_load"])
	heading("PRESENT SITUATION")
	var now: HFlowContainer = row()
	button(now, "START OVER", _get_reload_line)
	toggle(now, "SHOW NOTES", "notes")
	label(now, "MAP")
	for map: String in words_of("map").call():
		button(now, map.to_upper(), "map " + map)
	heading("SAVE IT AS A RECIPE")
	var names: HFlowContainer = row()
	var id: LineEdit = field(names, "id, for example: my_test", 200.0)
	var title: LineEdit = field(names, "title", 320.0)
	var notes: TextEdit = TextEdit.new()
	notes.placeholder_text = "What to try, and what should happen. One sentence a line."
	notes.custom_minimum_size.y = 74.0
	notes.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	notes.context_menu_enabled = false
	add_child(notes)
	button(row(), "SAVE", func() -> String: return get_save_line(id.text, title.text, notes.text), ["recipe_save"])
	heading("RECIPES")
	_list.add_theme_constant_override("separation", 7)
	add_child(_list)
	_refreshers.append(_update_list)


static func get_save_line(id: String, title: String, notes: String) -> String:
	var parts: PackedStringArray = ["recipe_save", DevConsole.quote(id.strip_edges())]
	var lines: Array = Array(notes.split("\n", false)).map(func(line: String) -> String: return line.strip_edges())
	lines = lines.filter(func(line: String) -> bool: return not line.is_empty())
	if not title.strip_edges().is_empty() or not lines.is_empty():
		parts.append(DevConsole.quote(title.strip_edges()))
	for line: String in lines:
		parts.append(DevConsole.quote(line))
	return " ".join(parts)


## Reads the file again, so edits show.
func _get_reload_line() -> String:
	var session: SandboxSession = console.session as SandboxSession
	if session == null:
		return "map sandbox"
	var recipe: SandboxRecipe = session.tools.recipe
	return "recipe_load " + recipe.id if recipe != null and SandboxRecipe.list_ids().has(recipe.id) else "map " + session.map


func _update_list() -> void:
	var ids: PackedStringArray = words_of("recipe_load").call()
	if ids == _listed:
		return
	_listed = ids
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for id: String in ids:
		var recipe: SandboxRecipe = SandboxRecipe.load_id(id)
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		_list.add_child(line)
		var load_it: Button = button(line, "LOAD", "recipe_load " + id)
		load_it.name = id
		load_it.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var about: Label = MenuStyle.label("%s  (%s)\n%s" % [recipe.get_title(), id, InputDevice.fill_keys(" ".join(recipe.get_notes())) if recipe.errors.is_empty() else " ".join(recipe.errors)], 15,
				HudStyle.TEXT if recipe.errors.is_empty() else DevStyle.ERROR)
		about.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(about)
