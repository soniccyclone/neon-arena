extends Node3D
## Sea-and-wind bed plus the lighthouse lamp's hum. Add `arena_ambience.tscn` to the arena.
## The hum moves to the node named `lighthouse_top` when the scene has one.

@onready var _hum: AudioStreamPlayer3D = $LampHum


func _ready() -> void:
	_place_hum.call_deferred()


func _place_hum() -> void:
	if not is_inside_tree(): # Closed again in the same frame.
		return
	var marker: Node3D = get_tree().root.find_child("lighthouse_top", true, false) as Node3D
	if marker != null:
		_hum.global_position = marker.global_position
