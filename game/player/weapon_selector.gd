class_name WeaponSelector
extends RefCounted
## State machine behind the weapon selector row. Wheel and slot keys open it and move the
## highlight, `confirm` picks, and it closes by itself after `timeout_sec` without switching.

signal changed()

var timeout_sec: float = 1.6
var is_open: bool = false
## Weapon under the highlight while open, else null.
var highlighted: WeaponInstance = null

var _handler: WeaponHandler
var _time_left: float = 0.0


func _init(handler: WeaponHandler) -> void:
	_handler = handler


## Wheel: moves through every weapon in slot order, starting from the one in hand. Wraps.
func cycle(direction: int) -> void:
	if _handler.weapons.is_empty():
		return
	var from: WeaponInstance = highlighted if is_open else _handler.current
	var index: int = _handler.weapons.find(from)
	_highlight(_handler.weapons[posmod(index + direction, _handler.weapons.size())])


## Number key: first weapon of the slot; pressing the same key again steps through the slot.
func press_slot(slot: int) -> void:
	var in_slot: Array[WeaponInstance] = _handler.get_slot(slot)
	if in_slot.is_empty():
		return
	var index: int = in_slot.find(highlighted) if is_open else -1
	_highlight(in_slot[(index + 1) % in_slot.size()])


## Closes and returns the chosen weapon id, or empty when it was not open.
func confirm() -> StringName:
	var id: StringName = highlighted.def.id if is_open else &""
	close()
	return id


func close() -> void:
	if is_open:
		is_open = false
		highlighted = null
		changed.emit()


func tick(delta: float) -> void:
	if is_open:
		_time_left -= delta
		if _time_left <= 0.0:
			close()


func _highlight(weapon: WeaponInstance) -> void:
	is_open = true
	highlighted = weapon
	_time_left = timeout_sec
	changed.emit()
