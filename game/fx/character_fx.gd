class_name CharacterFx
extends Node
## Turns a Character's signals into tracers and sparks (sounds: CharacterAudio). Child of every Character.

const WORLD_SPARK_COLOR: Color = Color(1.0, 0.85, 0.55)

## Set by PlayerController: own sounds become non-positional.
var is_local: bool = false
## Optional `func() -> Vector3` replacing the visual's muzzle (first-person viewmodel).
var muzzle_provider: Callable = Callable()

@onready var _character: Character = get_parent() as Character


func _ready() -> void:
	_character.fired.connect(_on_fired)
	_character.melee_landed.connect(func(_w: WeaponInstance, shot: ShotResult) -> void: _show_hit(shot, 1.8))
	add_child(CharacterAudio.new())


func get_muzzle_position() -> Vector3:
	if muzzle_provider.is_valid():
		return muzzle_provider.call()
	if _character.visual != null:
		return _character.visual.get_muzzle_position()
	return _character.get_eye_position()


func _on_fired(weapon: WeaponInstance, shot: ShotResult) -> void:
	var color: Color = Game.team_color(_character.team)
	var muzzle: Vector3 = get_muzzle_position()
	Fx.tracer(muzzle, shot.end, color)
	# The viewmodel draws its own flash, so only cast the light in first person.
	Fx.muzzle_flash(muzzle, color, not is_local)
	_show_hit(shot, 1.0)


func _show_hit(shot: ShotResult, size: float) -> void:
	if shot.victim != null:
		Fx.impact(shot.end, shot.normal, Game.team_color(shot.victim.team), size * 1.5)
	elif shot.hit_world:
		Fx.impact(shot.end, shot.normal, WORLD_SPARK_COLOR, size)
