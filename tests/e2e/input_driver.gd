class_name InputDriver
extends Node
## Plays the part of a person's hands: real input events through `Input.parse_input_event`.


func frames(count: int = 2) -> void:
	for i: int in count:
		await get_tree().process_frame
		await get_tree().physics_frame


func seconds(duration: float) -> void:
	await get_tree().create_timer(duration, true, true).timeout


func key(code: Key, down: bool) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func tap(code: Key) -> void:
	key(code, true)
	await frames()
	key(code, false)
	await frames()


func button(index: MouseButton, down: bool, at: Vector2 = get_viewport().get_visible_rect().size * 0.5) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = index
	event.pressed = down
	if down and index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if index == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	event.position = get_tree().root.get_final_transform() * at
	event.global_position = event.position
	Input.parse_input_event(event)


func wheel(direction: int) -> void:
	var index: MouseButton = MOUSE_BUTTON_WHEEL_DOWN if direction > 0 else MOUSE_BUTTON_WHEEL_UP
	button(index, true)
	button(index, false)
	await frames()


func click_at(at: Vector2) -> void:
	var move: InputEventMouseMotion = InputEventMouseMotion.new()
	move.position = get_tree().root.get_final_transform() * at
	move.global_position = move.position
	Input.parse_input_event(move)
	await frames()
	button(MOUSE_BUTTON_LEFT, true, at)
	await frames()
	button(MOUSE_BUTTON_LEFT, false, at)
	await frames()


func look(counts: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.relative = counts
	event.screen_relative = counts
	event.position = get_viewport().get_visible_rect().size * 0.5
	Input.parse_input_event(event)
	await frames()


func pad_button(index: JoyButton, down: bool) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = down
	Input.parse_input_event(event)


func pad_tap(index: JoyButton) -> void:
	pad_button(index, true)
	await frames()
	pad_button(index, false)
	await frames()


func pad_axis(axis: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
