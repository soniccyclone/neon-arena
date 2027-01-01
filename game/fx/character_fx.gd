class_name CharacterFx
extends Node
## Turns a Character's signals into tracers and sparks (sounds: CharacterAudio). Child of every Character.

## Your own trail starts right under the eye. Seen through a scope it is this much thinner, to be a line and not a
## wedge over the target.
const SCOPED_TRAIL_WIDTH: float = 0.15
## A flash of lightning: half its width in metres, and how far it swerves per metre of its length.
const LIGHTNING_WIDTH: float = 0.075
const LIGHTNING_SWERVE: float = 0.025
## The shooter looks along it, so that every swerve shows as an angle: at most this, as a slope.
const OWN_SWERVE: float = 0.022
## And seen over the shoulder.
const OUTSIDE_SWERVE: float = 0.012
## Size of the own muzzle flash seen over the shoulder, which is much nearer than anybody else's.
const OUTSIDE_FLASH: float = 0.5
const WORLD_SPARK_COLOR: Color = Color(1.0, 0.85, 0.55)
## The sparks of a single pellet, and how far from the last ones they have to be to be drawn at all: up close all pellets hit the same spot.
const PELLET_SPARKS: float = 0.6
const PELLET_SPARKS_APART: float = 0.2

## Set by PlayerController: own sounds become non-positional.
var is_local: bool = false
## Optional `func() -> Vector3` replacing the visual's muzzle (first-person viewmodel).
var muzzle_provider: Callable = Callable()
## The local player is seen from outside (third person): the muzzle is that of the body.
var outside: bool = false

## Own effects that hang on the muzzle of the body: [tracer, flash or bolt, its serial].
var _hanging: Array[Array] = []

@onready var _character: Character = get_parent() as Character


func _ready() -> void:
	_character.fired.connect(_on_fired)
	_character.melee_landed.connect(func(_w: WeaponInstance, shot: ShotResult) -> void: _show_hit(shot, 1.8))
	_character.shockwave_released.connect(func(w: WeaponInstance, at: Vector3, _v: Array[Character]) -> void:
		Fx.shockwave(at, w.def.shockwave_radius, Game.team_color(_character.team)))
	_character.splashed.connect(Fx.splash)
	add_child(CharacterAudio.new())


func get_muzzle_position() -> Vector3:
	if muzzle_provider.is_valid() and not outside:
		return muzzle_provider.call()
	if _character.visual != null:
		return _character.visual.get_drawn_muzzle_position() if is_local else _character.visual.get_muzzle_position()
	return _character.get_eye_position()


func _on_fired(weapon: WeaponInstance, shot: ShotResult) -> void:
	var color: Color = Game.team_color(_character.team)
	var muzzle: Vector3 = get_muzzle_position()
	var width: float = weapon.def.tracer_scale
	if is_local and not outside and weapon.def.scope and _character.weapons.aim.progress >= ScopeOverlay.COVERED:
		width *= SCOPED_TRAIL_WIDTH
	if weapon.def.lightning:
		_strike(weapon.def, muzzle, shot, color)
	elif shot.pellets.is_empty():
		_trace(muzzle, shot.end, color, width, weapon.def.trail_sec)
	else:
		for pellet: ShotResult in shot.pellets:
			_trace(muzzle, pellet.end, color, width, weapon.def.trail_sec)
	# The viewmodel draws its own flash.
	if not is_local:
		Fx.muzzle_flash(muzzle, color, weapon.def.flash_scale)
	elif outside:
		var flash: Fx.Flash = Fx.muzzle_flash(muzzle, color, weapon.def.flash_scale * OUTSIDE_FLASH)
		_hanging.append([flash, flash.serial])
	if shot.pellets.is_empty():
		_show_hit(shot, 1.0)
	else:
		_show_pellets(shot)


func _trace(muzzle: Vector3, end: Vector3, color: Color, width: float, trail_sec: float) -> void:
	var tracer: Fx.Tracer = Fx.tracer(muzzle, end, color, width, trail_sec, outside)
	if outside and tracer != null:
		_hanging.append([tracer, tracer.serial])


func _show_pellets(shot: ShotResult) -> void:
	var drawn: PackedVector3Array = PackedVector3Array()
	for pellet: ShotResult in shot.pellets:
		var near: bool = false
		for at: Vector3 in drawn:
			near = near or at.distance_squared_to(pellet.end) < PELLET_SPARKS_APART * PELLET_SPARKS_APART
		if not near and pellet.hit_anything():
			drawn.append(pellet.end)
			_show_hit(pellet, PELLET_SPARKS)


func _strike(def: WeaponDef, muzzle: Vector3, shot: ShotResult, color: Color) -> void:
	var narrow: float = 1.0
	if is_local:
		narrow = OUTSIDE_SWERVE if outside else OWN_SWERVE
	var bolt: LightningBolt = Fx.lightning(muzzle, shot.end, color, def.trail_sec, LIGHTNING_WIDTH * def.tracer_scale,
			muzzle.distance_to(shot.end) * LIGHTNING_SWERVE, narrow)
	if outside:
		_hanging.append([bolt, bolt.serial])
	if shot.victim != null or shot.hit_world:
		Fx.impact(shot.end, shot.normal, color, 2.0)
		Fx.muzzle_flash(shot.end + shot.normal * 0.05, color, 0.8)


func _show_hit(shot: ShotResult, size: float) -> void:
	if shot.victim != null:
		Fx.impact(shot.end, shot.normal, Game.team_color(shot.victim.team), size * 1.5)
	elif shot.hit_world:
		Fx.impact(shot.end, shot.normal, WORLD_SPARK_COLOR, size)


## The body has its pose for this frame (`CharacterVisual.posed`; only connected for the local player). The shot was fired in a physics tick, before that, so its effects move to where the gun is
## drawn now. A tracer only starts there, a trail lets go soon (`Fx.TRAIL_HANG_SEC`); a flash and lightning stay on the gun while they last.
func follow_muzzle() -> void:
	if _hanging.is_empty():
		return
	var muzzle: Vector3 = _character.visual.get_drawn_muzzle_position()
	var staying: Array[Array] = []
	for entry: Array in _hanging:
		if outside and entry[0].serial == entry[1] and Fx.hang(entry[0], muzzle):
			staying.append(entry)
	_hanging = staying
