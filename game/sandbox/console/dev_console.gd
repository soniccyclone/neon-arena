class_name DevConsole
extends Node
## The developer console without its screen (that is `ConsoleScreen`): takes a line of text, runs it and returns what to print. Owned by
## `App` and there only while the developer tools are on. Commands register with `add` and `add_variable`; the game's own are in `ConsoleCommands`.

## After every line, also a failed one. For a scrollback.
signal executed(line: String, result: Result)
## The command `clear`: empty the scrollback.
signal clear_requested()


class Result:
	var ok: bool
	var text: String
	## Of a line that failed: the start of `text`, printed by the commands before the one that went wrong.
	var done: String = ""

	func _init(success: bool, message: String = "") -> void:
		ok = success
		text = message


## Null outside the game (tests, recipes run without a menu).
var app: App
## The running match or sandbox, or null.
var session: MatchSession:
	get: return session if app == null else app.session
	set(value):
		session = value
## `cheats 1`: cheats run in a normal match. Ends with the match.
var cheats: bool = false
## A recipe is being set up: commands that would leave it are refused.
var in_recipe: bool = false
## Keeps the objects behind the commands alive.
var command_sets: Array[RefCounted] = []
## Given to every command added from now on: `DevCommand.section`.
var section: String = ""
## By name.
var commands: Dictionary[String, DevCommand] = {}


func _init(of: App = null) -> void:
	app = of
	name = "DevConsole"
	process_mode = Node.PROCESS_MODE_ALWAYS
	ConsoleCommands.register(self)


## `args` are DevCommand.Arg. `flags` may hold "cheat" (implies "game") and "game" (needs a running session).
func add(command_name: String, args: Array[DevCommand.Arg], help: String, flags: Array[String], run: Callable) -> DevCommand:
	assert(not commands.has(command_name), "console command registered twice: " + command_name)
	var command: DevCommand = DevCommand.new()
	command.name = command_name
	command.args = args
	command.help = help
	command.cheat = flags.has("cheat")
	command.needs_game = command.cheat or flags.has("game")
	command.run = run
	command.section = section
	commands[command_name] = command
	return command


## `name` prints what `read` returns, `name value` calls `write` with the converted value.
func add_variable(variable: String, type: String, help: String, flags: Array[String], read: Callable, write: Callable) -> DevCommand:
	var command: DevCommand = add(variable, [DevCommand.Arg.new("[value:%s]" % type)], help, flags, func(args: Array) -> Variant:
		if not args.is_empty():
			var problem: Variant = write.call(args[0])
			if problem is Result:
				return problem
		return "%s = %s" % [variable, _show(read.call())])
	command.is_variable = true
	command.state = func(_choice: String) -> Variant: return read.call()
	return command


## Whether cheats run now: always in the sandbox, after `cheats 1` in a match, never in a net match.
func may_cheat() -> bool:
	return not Net.is_active() and (session is SandboxSession or (session != null and cheats))


## `word` as it has to be typed. There is no way to write a double quote inside a word.
static func quote(word: String) -> String:
	word = word.replace("\"", "'")
	return "\"%s\"" % word if word.is_empty() or word.contains(" ") or word.contains(";") or word.contains("\t") else word


static func fail(text: String) -> Result:
	return Result.new(false, text)


## Runs a line. Several commands are separated by `;`, words with spaces go in double quotes. Stops at the first error.
func execute(line: String) -> Result:
	var texts: PackedStringArray = []
	var ok: bool = true
	var done: String = ""
	for words: PackedStringArray in _split(line):
		var result: Result = _run(words)
		if not result.ok and not texts.is_empty():
			done = "\n".join(texts) + "\n"
		if not result.text.is_empty():
			texts.append(result.text)
		if not result.ok:
			ok = false
			break
	var whole: Result = Result.new(ok, "\n".join(texts))
	whole.done = done
	executed.emit(line, whole)
	return whole


## What the last word of `line` can become: commands for the first word, then the choices of that argument.
func complete(line: String) -> PackedStringArray:
	var last: Vector2i = _find_last_word(line)
	var parts: Array[PackedStringArray] = _split(line.substr(last.x, last.y - last.x))
	var words: PackedStringArray = parts[0] if not parts.is_empty() else PackedStringArray()
	var typed: String = line.substr(last.y).replace("\"", "").to_lower()
	words.append(typed)
	var choices: PackedStringArray = []
	if words.size() == 1:
		choices = PackedStringArray(commands.keys())
		choices.sort()
	elif commands.has(words[0].to_lower()):
		var command: DevCommand = commands[words[0].to_lower()]
		if not command.args.is_empty():
			var index: int = mini(words.size() - 2, command.args.size() - 1)
			if index == words.size() - 2 or command.args[index].type == "rest":
				choices = command.args[index].get_choices()
	var fitting: PackedStringArray = []
	for choice: String in choices:
		if choice.to_lower().begins_with(typed) and not fitting.has(choice):
			fitting.append(choice)
	return fitting


## `line` with its last word completed as far as `complete` is sure of it.
func complete_line(line: String) -> String:
	var found: PackedStringArray = complete(line)
	if found.is_empty():
		return line
	var common: String = found[0]
	for word: String in found:
		while not word.to_lower().begins_with(common.to_lower()):
			common = common.left(-1)
	var start: String = line.left(_find_last_word(line).y)
	if found.size() == 1:
		return start + quote(common) + ("" if common.ends_with("=") else " ")
	return start + (quote(common).trim_suffix("\"") if quote(common) != common and not common.is_empty() else common)


## Where the last command (x) and the last word (y) of a line begin.
static func _find_last_word(line: String) -> Vector2i:
	var found: Vector2i = Vector2i.ZERO
	var quoted: bool = false
	for i: int in line.length():
		if line[i] == "\"":
			quoted = not quoted
		elif not quoted and line[i] in [" ", "\t", ";"]:
			found.y = i + 1
			if line[i] == ";":
				found.x = i + 1
	return found


func _run(words: PackedStringArray) -> Result:
	var command: DevCommand = commands.get(words[0].to_lower())
	if command == null:
		return fail("unknown command \"%s\" (try `help`)" % words[0])
	if command.needs_game and session == null:
		return fail("%s: only in a running game" % command.name)
	if command.cheat and not may_cheat():
		return fail("%s is a cheat: in a match it needs `cheats 1` first" % command.name)
	var values: Array = []
	for i: int in command.args.size():
		var arg: DevCommand.Arg = command.args[i]
		if arg.type == "rest":
			values.append_array(words.slice(i + 1))
			if values.size() <= i and not arg.optional:
				return fail("%s: <%s> is missing\nusage: %s" % [command.name, arg.name, command.get_usage()])
			break
		if i + 1 >= words.size():
			if arg.optional:
				break
			return fail("%s: <%s> is missing\nusage: %s" % [command.name, arg.name, command.get_usage()])
		var value: Variant = arg.read(words[i + 1])
		if value is Result:
			return fail("%s: %s\nusage: %s" % [command.name, (value as Result).text, command.get_usage()])
		values.append(value)
	var takes_rest: bool = not command.args.is_empty() and command.args[-1].type == "rest"
	if words.size() - 1 > command.args.size() and not takes_rest:
		return fail("%s: too many arguments\nusage: %s" % [command.name, command.get_usage()])
	var output: Variant = command.run.call(values)
	if output is Result:
		var result: Result = output
		if not result.ok:
			result.text = "%s: %s" % [command.name, result.text]
		return result
	return Result.new(true, str(output))


static func _show(value: Variant) -> String:
	if value is bool:
		return "1" if value else "0"
	return str(snappedf(value, 0.001)) if value is float else str(value)


## Commands of a line, each as its words.
static func _split(line: String) -> Array[PackedStringArray]:
	var all: Array[PackedStringArray] = []
	var words: PackedStringArray = []
	var word: String = ""
	var quoted: bool = false
	var started: bool = false
	for letter: String in line + ";":
		if letter == "\"":
			quoted = not quoted
			started = true
		elif not quoted and letter in [" ", "\t", ";"]:
			if started:
				words.append(word)
			word = ""
			started = false
			if letter == ";" and not words.is_empty():
				all.append(words)
				words = PackedStringArray()
		else:
			word += letter
			started = true
	if started or not words.is_empty(): # An open quote.
		words.append(word.trim_suffix(";"))
		all.append(words)
	return all
