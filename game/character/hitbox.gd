class_name Hitbox
extends Area3D
## A damage zone found by hitscan rays. Lives under a Character.

@export var is_head: bool = false

var character: Character


func _init() -> void:
	collision_layer = Layers.HITBOXES
	collision_mask = 0
	monitoring = false
