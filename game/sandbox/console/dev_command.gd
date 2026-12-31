class_name DevCommand
extends RefCounted
## One command of the developer console: name, arguments, help and what it does. Made by `DevConsole.add` / `add_variable`.


## One argument. `type` is word, int, float, bool or rest (all remaining words, which the command reads itself).
class Arg:
	var name: String
	var type: String = "word"
	var optional: bool = false
	## `func() -> PackedStringArray`: the only words allowed, or for `rest` just suggestions.
	var choices: Callable = Callable()

	func _init(spec: String, from: Callable = Callable()) -> void:
		optional = spec.begins_with("[")
		var bare: String = spec.trim_prefix("[").trim_suffix("]")
		name = bare.get_slice(":", 0)
		type = bare.get_slice(":", 1) if bare.contains(":") else "word"
		choices = from

	func get_choices() -> PackedStringArray:
		if choices.is_valid():
			return choices.call()
		return ["0", "1"] if type == "bool" else []

	## The converted value, or a DevConsole.Result with the error.
	func read(text: String) -> Variant:
		match type:
			"int":
				return text.to_int() if text.is_valid_int() else _wrong(text, "a whole number")
			"float":
				return text.to_float() if text.is_valid_float() else _wrong(text, "a number")
			"bool":
				if text.to_lower() in ["1", "on", "true"]:
					return true
				return false if text.to_lower() in ["0", "off", "false"] else _wrong(text, "0 or 1")
		if choices.is_valid() and not get_choices().has(text):
			return _wrong(text, "one of: " + ", ".join(get_choices()))
		return text

	func _wrong(text: String, wanted: String) -> DevConsole.Result:
		return DevConsole.Result.new(false, "<%s> is \"%s\", must be %s" % [name, text, wanted])


var name: String
var args: Array[Arg] = []
## Keys in it are named like "{dodge}".
var help: String: get = get_help
## Refused in a normal match without `cheats 1`.
var cheat: bool = false
## Needs a running match or sandbox.
var needs_game: bool = false
## A console variable: without an argument it prints its value.
var is_variable: bool = false
## Which part of the developer menu shows it (`DevMenu.PANELS`); "" = none.
var section: String = ""
## `func(choice: String) -> Variant`: the present value of a variable or a switch, for the developer menu. `choice` is the
## first argument of a command that switches several things (`show`). Invalid for commands that just do something.
var state: Callable
## `func(args: Array) -> Variant`: the text to print, or a DevConsole.Result. Missing optional arguments are not in the array.
var run: Callable


func get_help() -> String:
	return InputDevice.fill_keys(help)


func get_usage() -> String:
	var parts: PackedStringArray = [name]
	for arg: Arg in args:
		var shown: String = arg.name + ("..." if arg.type == "rest" else "")
		parts.append(("[%s]" if arg.optional else "<%s>") % shown)
	return " ".join(parts)
