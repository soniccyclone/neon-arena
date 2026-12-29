class_name InputHold
extends Node
## Keeps the player's hands off a PlayerController (`input_enabled = false`) while a panel or the free camera has the keys. Several can
## hold it at once; the last one to let go gives the input back, as far as the match still wants it. Exists only while held.

var _controller: PlayerController
var _reasons: Array[StringName] = []
## Input was on, or was switched on meanwhile.
var _took_input: bool = false
var _took_look: bool = false


## Can be repeated as often as you like.
static func hold(controller: PlayerController, reason: StringName) -> void:
	var node: InputHold = _find(controller)
	if node == null:
		node = InputHold.new()
		node._controller = controller
		controller.add_child(node)
	if not node._reasons.has(reason):
		node._reasons.append(reason)
	node._take()


static func release(controller: PlayerController, reason: StringName) -> void:
	var node: InputHold = _find(controller)
	if node != null:
		node._reasons.erase(reason)
		if node._reasons.is_empty():
			node._give_back()


static func _find(controller: PlayerController) -> InputHold:
	for child: Node in controller.get_children():
		if child is InputHold:
			return child
	return null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -11 # Just before the controller reads the keys.


func _physics_process(_delta: float) -> void:
	_take() # The countdown of a match may have ended.


func _take() -> void:
	if _controller.input_enabled:
		_took_input = true
		_controller.input_enabled = false
	if _controller.look_while_disabled:
		_took_look = true
		_controller.look_while_disabled = false


func _give_back() -> void:
	if Game.state != Game.MatchState.ENDED:
		_controller.look_while_disabled = _took_look and not _took_input
		if _took_input:
			_controller.input_enabled = true
	_controller.remove_child(self)
	queue_free()
