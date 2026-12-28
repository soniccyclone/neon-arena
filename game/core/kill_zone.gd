class_name KillZone
extends Area3D
## Kills every Character that enters (water, pits). Add CollisionShape3D children.

@export var cause: StringName = &"world"


func _ready() -> void:
	collision_layer = Layers.TRIGGERS
	collision_mask = Layers.ALL_BODIES
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	var character: Character = body as Character
	if character != null:
		character.kill_by_world.call_deferred(cause)
