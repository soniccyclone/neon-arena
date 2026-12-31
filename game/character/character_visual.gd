class_name CharacterVisual
extends Node3D
## Base class for a Character's third-person look. Subclass it, make a scene, and assign the scene
## to `visual_scene` in `character.tscn`. The node sits at the character's feet, facing -Z, and
## turns with the character's yaw. React to `character` signals (weapon_changed, fired, died...).

## The model has its final pose for this frame.
signal posed()

var character: Character


## Called once, before the first frame, when the character enters the tree.
func bind(owner_character: Character) -> void:
	character = owner_character
	_on_bound()


## Hide the model from its own camera (true while a PlayerController drives this character).
func set_first_person(enabled: bool) -> void:
	visible = not enabled


## World position tracers and muzzle flashes start from.
func get_muzzle_position() -> Vector3:
	return character.get_eye_position() + character.get_aim_direction() * 0.6


## The same where it is drawn in this frame, between two physics ticks.
func get_drawn_muzzle_position() -> Vector3:
	return character.get_global_transform_interpolated() * character.get_global_transform().affine_inverse() * get_muzzle_position()


## Override: build or connect here. Team and avatar can change later; see `Character.identity_changed`.
func _on_bound() -> void:
	pass
