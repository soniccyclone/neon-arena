class_name CharacterFx
extends Node
## Turns a Character's signals into sounds, tracers and sparks. Child of every Character.

const JUMP_SOUND: AudioStream = preload("res://assets/audio/jump.wav")
const LAND_SOUND: AudioStream = preload("res://assets/audio/land.wav")
const STEP_SOUND: AudioStream = preload("res://assets/audio/step.wav")
const IMPACT_SOUND: AudioStream = preload("res://assets/audio/impact.wav")
const DEATH_SOUND: AudioStream = preload("res://assets/audio/death.wav")
const HURT_SOUND: AudioStream = preload("res://assets/audio/hurt.wav")
const RESPAWN_SOUND: AudioStream = preload("res://assets/audio/respawn.wav")
const WORLD_SPARK_COLOR: Color = Color(1.0, 0.85, 0.55)

## Set by PlayerController: own sounds become non-positional.
var is_local: bool = false
## Optional `func() -> Vector3` replacing the visual's muzzle (first-person viewmodel).
var muzzle_provider: Callable = Callable()

@onready var _character: Character = get_parent() as Character


func _ready() -> void:
	_character.fired.connect(_on_fired)
	_character.dry_fired.connect(func(w: WeaponInstance) -> void: _play(w.def.dry_sound))
	_character.melee_swung.connect(func(w: WeaponInstance) -> void: _play(w.def.fire_sound, w.def.fire_volume_db))
	_character.melee_landed.connect(_on_melee_landed)
	_character.reload_started.connect(func(w: WeaponInstance) -> void: _play(w.def.reload_start_sound, -4.0))
	_character.reload_finished.connect(func(w: WeaponInstance) -> void: _play(w.def.reload_end_sound, -4.0))
	_character.jumped.connect(func() -> void: _play(JUMP_SOUND, -14.0))
	_character.landed.connect(_on_landed)
	_character.footstep.connect(func() -> void: _play(STEP_SOUND, -16.0 if is_local else -8.0))
	_character.damaged.connect(_on_damaged)
	_character.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: _play(DEATH_SOUND, -4.0))
	_character.respawned.connect(_on_respawned)


func get_muzzle_position() -> Vector3:
	if muzzle_provider.is_valid():
		return muzzle_provider.call()
	if _character.visual != null:
		return _character.visual.get_muzzle_position()
	return _character.get_eye_position()


func _on_fired(weapon: WeaponInstance, shot: ShotResult) -> void:
	var color: Color = Game.team_color(_character.team)
	var muzzle: Vector3 = get_muzzle_position()
	_play(weapon.def.fire_sound, weapon.def.fire_volume_db)
	Fx.tracer(muzzle, shot.end, color)
	# The viewmodel draws its own flash, so only cast the light in first person.
	Fx.muzzle_flash(muzzle, color, not is_local)
	_show_hit(shot, 1.0)
	if shot.hit_world:
		Fx.play_at(IMPACT_SOUND, shot.end, -12.0, 0.15)


func _on_melee_landed(weapon: WeaponInstance, shot: ShotResult) -> void:
	_show_hit(shot, 1.8)
	Fx.play_at(weapon.def.hit_sound if shot.victim != null else weapon.def.wall_sound, shot.end)


func _show_hit(shot: ShotResult, size: float) -> void:
	if shot.victim != null:
		Fx.impact(shot.end, shot.normal, Game.team_color(shot.victim.team), size * 1.5)
	elif shot.hit_world:
		Fx.impact(shot.end, shot.normal, WORLD_SPARK_COLOR, size)


func _on_landed(fall_speed: float) -> void:
	if fall_speed > 3.0:
		_play(LAND_SOUND, clampf(-20.0 + fall_speed, -16.0, -4.0))


func _on_damaged(_amount: float, _attacker: Character, _from: Vector3, _headshot: bool) -> void:
	if is_local:
		_play(HURT_SOUND, -4.0)


func _on_respawned() -> void:
	if is_local:
		_play(RESPAWN_SOUND, -8.0)


func _play(stream: AudioStream, volume_db: float = 0.0) -> void:
	if is_local:
		Fx.play_flat(stream, volume_db, &"SFX", 0.04)
	else:
		Fx.play_at(stream, _character.global_position + Vector3.UP * 1.3, volume_db)
