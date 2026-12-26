class_name AudioHook
extends RefCounted
## Calls the optional `Audio` autoload. Every method is a no-op while it (or the method) is missing.


static func ui(sound: StringName) -> void:
	_call(&"ui", sound)


static func music(track: StringName) -> void:
	_call(&"music", track)


static func stinger(sound: StringName) -> void:
	_call(&"stinger", sound)


static func _call(method: StringName, argument: StringName) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var audio: Node = tree.root.get_node_or_null(^"Audio") if tree != null else null
	if audio != null and audio.has_method(method):
		audio.call(method, argument)
