class_name LoadingScreen
extends MenuScreen
## Shown while the arena and the combatants are built.


func _build() -> void:
	add_heading("LOADING", 56)
	body.add_child(MenuStyle.label("Deploying 16 combatants", 20, HudStyle.DIM))
