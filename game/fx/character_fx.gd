class_name CharacterFx
extends Node
## Turns a Character's signals into tracers and sparks (sounds: CharacterAudio). Child of every Character.

## Your own trail starts right under the eye. Seen through a scope it is this much thinner, to be a line and not a
## wedge over the target.
const SCOPED_TRAIL_WIDTH: float = 0.15
## A flash of lightning: half its width in metres, how far it swerves per metre of its length, and what is left of that swerve
## and of its thickness near the eye for the shooter in the sights, so that it hides nothing and never seems to miss.
const LIGHTNING_WIDTH: float = 0.075
const LIGHTNING_SWERVE: float = 0.025
const SIGHTED_SWERVE: float = 0.4
const SIGHTED_SLENDER: float = 0.35
## The shooter looks along it, so that every swerve shows as an angle: at most this, as a slope, at the hip and in the sights.
const OWN_SWERVE: float = 0.022
const OWN_SIGHTED_SWERVE: float = 0.006
const WORLD_SPARK_COLOR: Color = Color(1.0, 0.85, 0.55)

## Set by PlayerController: own sounds become non-positional.
var is_local: bool = false
## Optional `func() -> Vector3` replacing the visual's muzzle (first-person viewmodel).
var muzzle_provider: Callable = Callable()

@onready var _character: Character = get_parent() as Character


func _ready() -> void:
	_character.fired.connect(_on_fired)
	_character.melee_landed.connect(func(_w: WeaponInstance, shot: ShotResult) -> void: _show_hit(shot, 1.8))
	_character.shockwave_released.connect(func(w: WeaponInstance, at: Vector3, _v: Array[Character]) -> void:
		Fx.shockwave(at, w.def.shockwave_radius, Game.team_color(_character.team)))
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
	var width: float = weapon.def.tracer_scale
	if is_local and weapon.def.scope and _character.weapons.aim.progress >= ScopeOverlay.COVERED:
		width *= SCOPED_TRAIL_WIDTH
	if weapon.def.lightning:
		_strike(weapon.def, muzzle, shot, color)
	else:
		Fx.tracer(muzzle, shot.end, color, width, weapon.def.trail_sec)
	# The viewmodel draws its own flash.
	if not is_local:
		Fx.muzzle_flash(muzzle, color, weapon.def.flash_scale)
	_show_hit(shot, 1.0)


func _strike(def: WeaponDef, muzzle: Vector3, shot: ShotResult, color: Color) -> void:
	var sighted: float = _character.weapons.aim.progress if is_local else 0.0
	var swerve: float = muzzle.distance_to(shot.end) * LIGHTNING_SWERVE * lerpf(1.0, SIGHTED_SWERVE, sighted)
	Fx.lightning(muzzle, shot.end, color, def.trail_sec, LIGHTNING_WIDTH * def.tracer_scale, swerve, lerpf(1.0, SIGHTED_SLENDER, sighted),
			lerpf(OWN_SWERVE, OWN_SIGHTED_SWERVE, sighted) if is_local else 1.0)
	if shot.victim != null or shot.hit_world:
		Fx.impact(shot.end, shot.normal, color, 2.0)
		Fx.muzzle_flash(shot.end + shot.normal * 0.05, color, 0.8)


func _show_hit(shot: ShotResult, size: float) -> void:
	if shot.victim != null:
		Fx.impact(shot.end, shot.normal, Game.team_color(shot.victim.team), size * 1.5)
	elif shot.hit_world:
		Fx.impact(shot.end, shot.normal, WORLD_SPARK_COLOR, size)
