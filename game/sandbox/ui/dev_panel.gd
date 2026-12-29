class_name DevPanel
extends VBoxContainer
## One tab of the developer menu. It decides nothing itself: every control runs a console line with `run`, and shows what the commands
## say about the present state (`DevCommand.state`). Subclasses lay out the commands they know in `_build`; every other command of the same
## section follows below by itself, with a field for each argument.

var console: DevConsole
## `DevCommand.section` of the commands that belong here.
var section: String = ""
## Commands that have a control here, or need none.
var laid_out: PackedStringArray = []

## Called with every refresh, to bring controls up to date.
var _refreshers: Array[Callable] = []


func _init(of: DevConsole, of_section: String) -> void:
	console = of
	section = of_section
	name = of_section.capitalize()
	add_theme_constant_override("separation", 7)


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build()
	_add_others()


func _build() -> void:
	pass


func run(line: String) -> DevConsole.Result:
	return console.execute(line)


func refresh() -> void:
	for refresher: Callable in _refreshers:
		refresher.call()


# --- Controls -----------------------------------------------------------------------------------

func heading(text: String) -> void:
	var label: Label = MenuStyle.label(text, 14, MenuStyle.AMBER)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(label)


## A row that wraps.
func row() -> HFlowContainer:
	var node: HFlowContainer = HFlowContainer.new()
	node.add_theme_constant_override("h_separation", 6)
	node.add_theme_constant_override("v_separation", 6)
	add_child(node)
	return node


func label(parent: Control, text: String, width: float = 0.0) -> Label:
	var node: Label = MenuStyle.label(text, 15, HudStyle.DIM)
	node.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	node.custom_minimum_size.x = width
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(node)
	return node


## Runs `line`: a text, or a function that puts it together from other controls.
func button(parent: Control, text: String, line: Variant, commands: PackedStringArray = []) -> Button:
	var node: Button = Button.new()
	node.text = text
	MenuStyle.add_sounds(node)
	node.pressed.connect(func() -> void: run(line if line is String else (line as Callable).call()))
	_claim(PackedStringArray([(line as String).get_slice(" ", 0)]) if line is String else commands, node)
	parent.add_child(node)
	return node


## On or off: `command 1`, or `command choice 1` for one that switches several things.
func toggle(parent: Control, text: String, command: String, choice: String = "") -> Button:
	var node: Button = Button.new()
	node.text = text
	node.toggle_mode = true
	MenuStyle.add_sounds(node)
	node.toggled.connect(func(on: bool) -> void:
		run(" ".join(PackedStringArray([command, choice, str(int(on))] if not choice.is_empty() else [command, str(int(on))])))
		refresh())
	_refreshers.append(func() -> void: node.set_pressed_no_signal(console.may_cheat() and console.commands[command].state.call(choice)))
	_claim([command], node)
	parent.add_child(node)
	return node


func choice(parent: Control, words: Callable, width: float = 150.0, blank: String = "") -> WordChoice:
	var node: WordChoice = WordChoice.new(words, blank)
	node.custom_minimum_size.x = width
	_refreshers.append(node.refill)
	parent.add_child(node)
	return node


## The words that argument number `index` of a command accepts: the same as with tab completion.
func words_of(command: String, index: int = 0) -> Callable:
	return console.commands[command].args[index].get_choices


func field(parent: Control, placeholder: String, width: float = 110.0) -> LineEdit:
	var node: LineEdit = LineEdit.new()
	node.placeholder_text = placeholder
	node.custom_minimum_size.x = width
	node.context_menu_enabled = false
	parent.add_child(node)
	return node


## A number of a console variable. Runs when it is let go.
func slider(parent: Control, command: String, low: float, high: float, step: float, format: String) -> HSlider:
	var node: HSlider = HSlider.new()
	node.min_value = low
	node.max_value = high
	node.step = step
	node.custom_minimum_size = Vector2(230, 26)
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(node)
	var readout: Label = label(parent, "", 52)
	var dragging: Array[bool] = [false]
	var apply: Callable = func() -> void: run("%s %s" % [command, snappedf(node.value, step)])
	node.drag_started.connect(func() -> void: dragging[0] = true)
	node.drag_ended.connect(func(changed: bool) -> void:
		dragging[0] = false
		if changed:
			apply.call())
	node.value_changed.connect(func(value: float) -> void:
		readout.text = format % value
		if not dragging[0]:
			apply.call())
	_refreshers.append(func() -> void:
		if not dragging[0]:
			var now: float = console.commands[command].state.call("")
			node.set_value_no_signal(now)
			readout.text = format % now)
	_claim([command], node)
	return node


static func words(parts: Array) -> String:
	return " ".join(parts.filter(func(part: String) -> bool: return not part.is_empty()))


## `commands` have their place in the menu; the first one explains `node`.
func _claim(commands: PackedStringArray, node: Control = null) -> void:
	for command: String in commands:
		assert(console.commands.has(command), "no console command " + command)
		if not laid_out.has(command):
			laid_out.append(command)
	if node != null and not commands.is_empty():
		node.tooltip_text = "%s\n%s" % [console.commands[commands[0]].get_usage(), console.commands[commands[0]].help]


# --- Commands without a place of their own ------------------------------------------------------

func _add_others() -> void:
	var others: Array = console.commands.values().filter(func(c: DevCommand) -> bool: return c.section == section and not laid_out.has(c.name))
	if others.is_empty():
		return
	heading("MORE")
	for command: DevCommand in others:
		_add_generic(command)


func _add_generic(command: DevCommand) -> void:
	var line: HFlowContainer = row()
	var shown: String = command.name.replace("_", " ").to_upper()
	if command.state.is_valid() and command.args.size() == 1 and command.args[0].type == "bool":
		toggle(line, shown, command.name)
		return
	var inputs: Array[Control] = []
	label(line, shown, 130.0)
	for arg: DevCommand.Arg in command.args:
		if arg.type != "rest" and (arg.choices.is_valid() or arg.type == "bool"):
			inputs.append(choice(line, arg.get_choices, 120.0, "(%s)" % arg.name if arg.optional else ""))
		else:
			inputs.append(field(line, arg.name))
	button(line, "SET" if command.is_variable else "RUN", func() -> String:
		var parts: Array = [command.name]
		for i: int in inputs.size():
			var word: String = (inputs[i] as WordChoice).get_word() if inputs[i] is WordChoice else (inputs[i] as LineEdit).text.strip_edges()
			parts.append(word if command.args[i].type == "rest" or word.is_empty() else DevConsole.quote(word))
		return words(parts), [command.name])
