class_name PerfTourItems
extends RefCounted
## What `PerfTour` can take out of a match, one at a time, and how. The game knows nothing of it. Nothing here is meant to change what the bots do, apart from
## `bots`; whether it did is looked at in every stretch.

## Name: [what is gone, headless too]. The others cost something only where a picture is drawn.
const LIST: Dictionary[String, Array] = {
	"hud": ["the HUD, its scripts and its drawing", true],
	"viewmodel": ["the weapon in the hands", true],
	"shadows": ["the blob shadows under characters", true],
	"characters": ["the drawing of the characters; they are still posed", false],
	"poses": ["animation and poses of the characters; they are still drawn, stiff", true],
	"effects": ["tracers, flashes, sparks, shockwaves", true],
	"audio": ["all sound, and the scripts that ask for it", true],
	"sky": ["the sky", false],
	"sea": ["the sea", false],
	"map": ["the drawing of the map; it is still solid", false],
	"pixels": ["four fifths of the pixels of the 3D view", false],
	"bots": ["the bots' thinking: they stand still", true],
}

var _app: App
## Nodes that others may show again: hidden anew in every frame.
var _hidden: Array[Node] = []
## What outlives a match: [object, property, value before].
var _before: Array[Array] = []


func _init(app: App) -> void:
	_app = app


## Whether there is such an item: one of LIST, or a switch of `PerfSwitches`.
static func has(name: String) -> bool:
	return LIST.has(name) or PerfSwitches.LIST.has(name)


static func get_help(name: String) -> String:
	if LIST.has(name):
		return LIST[name][0]
	return "speed switch turned %s: %s" % ["off" if PerfSwitches.LIST[name][0] else "on", PerfSwitches.LIST[name][1]]


## Once the match is being played, between two ticks.
func take_out(name: String) -> void:
	var session: MatchSession = _app.session
	if PerfSwitches.LIST.has(name):
		_before.append([null, name, PerfSwitches.is_on(name)])
		PerfSwitches.turn(name, not PerfSwitches.is_on(name))
		return
	match name:
		"hud":
			for layer: Node in [session.controller.hud] + session.find_children("*", "MatchHud", false, false):
				_stop(layer)
		"viewmodel": _stop(session.controller.viewmodel)
		"shadows":
			for shadow: Node in session.find_children("*", "BlobShadow", true, false):
				_stop(shadow)
		"characters":
			for c: Character in Game.characters:
				_hidden.append(c.visual)
		"poses":
			for c: Character in Game.characters:
				_set_for_now(c.visual, &"process_mode", Node.PROCESS_MODE_DISABLED)
		"effects":
			_set_for_now(Fx, &"visible", false)
			for part: Node in Fx.get_children():
				if part != Fx.sounds:
					_set_for_now(part, &"process_mode", Node.PROCESS_MODE_DISABLED)
			Fx.set_process(false)
		"audio":
			_set_for_now(Fx.sounds, &"process_mode", Node.PROCESS_MODE_DISABLED)
			_set_for_now(_app.get_node(^"/root/Audio"), &"process_mode", Node.PROCESS_MODE_DISABLED)
			for player: Node in session.find_children("*", "CharacterAudio", true, false) + session.find_children("*", "AudioStreamPlayer*", true, false):
				player.process_mode = Node.PROCESS_MODE_DISABLED
		"sky", "sea", "map":
			var node: Node = session.level.get_node_or_null(name.capitalize())
			if node != null:
				_hidden.append(node)
		"pixels":
			_set_for_now(_app.get_window(), &"scaling_3d_scale", _app.get_window().scaling_3d_scale * sqrt(0.2))
		"bots":
			for brain: Node in session._brains:
				brain.process_mode = Node.PROCESS_MODE_DISABLED
	keep_out()


## In every frame: a respawn shows some things again.
func keep_out() -> void:
	for node: Node in _hidden:
		if is_instance_valid(node) and node.get(&"visible"):
			node.set(&"visible", false)


## What does not go with the match.
func put_back() -> void:
	_hidden.clear()
	for change: Array in _before:
		if change[0] == null:
			PerfSwitches.turn(change[1], change[2])
		elif is_instance_valid(change[0]):
			change[0].set(change[1], change[2])
	_before.clear()
	Fx.set_process(true)


func _stop(node: Node) -> void:
	node.process_mode = Node.PROCESS_MODE_DISABLED
	_hidden.append(node)


func _set_for_now(object: Object, property: StringName, value: Variant) -> void:
	_before.append([object, property, object.get(property)])
	object.set(property, value)
