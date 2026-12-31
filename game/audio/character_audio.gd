class_name CharacterAudio
extends Node
## All of one Character's sounds. Child of its CharacterFx, which knows whether it is the local player.

## Fall speeds (m/s) for a soft and a hard landing.
const LAND_MIN: float = 3.0
const LAND_HARD: float = 8.0
## Fraction of the reload at which the magazine is seated.
const RELOAD_MID: float = 0.55
const WHIZ_RADIUS: float = 2.2
const WHIZ_INTERVAL_MS: int = 130
const ZAP_INTERVAL_MS: int = 120
const LOW_HEALTH: float = 25.0

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

static var _last_whiz_ms: int = -1000

var _character: Character
var _fx: CharacterFx
var _mid_played: bool = true
## Seconds until the bolt is heard, or negative.
var _cycle_in: float = -1.0
var _last_zap_ms: int = -1000
var _heartbeat_left: float = 0.0
var _crouch_distance: float = 0.0
var _last_position: Vector3 = Vector3.ZERO


func _ready() -> void:
	_fx = get_parent() as CharacterFx
	_character = _fx.get_parent() as Character
	_character.fired.connect(_on_fired)
	_character.dry_fired.connect(func(w: WeaponInstance) -> void: _play(w.def.dry_sound, -6.0))
	_character.melee_swung.connect(func(w: WeaponInstance) -> void: _play(w.def.fire_sound, w.def.fire_volume_db))
	_character.melee_landed.connect(_on_melee_landed)
	_character.shockwave_released.connect(func(w: WeaponInstance, at: Vector3, _v: Array[Character]) -> void:
		_play(w.def.shockwave_sound, -1.0, func() -> Vector3: return at))
	_character.weapon_changed.connect(_on_weapon_changed)
	_character.weapon_picked_up.connect(func(_w: WeaponInstance) -> void: _play(SoundBank.PICKUP, -5.0))
	_character.ammo_picked_up.connect(func(_w: WeaponInstance, _n: int) -> void: _play(SoundBank.PICKUP, -7.0))
	_character.healed.connect(func(_amount: float) -> void: _play(SoundBank.PICKUP, -5.0))
	_character.reload_started.connect(_on_reload_started)
	_character.reload_finished.connect(func(w: WeaponInstance) -> void:
		if not w.def.reload_per_round:
			_play(w.def.reload_end_sound, -6.0))
	# Round by round, the sounds of the middle and the end belong to every single one.
	_character.round_ejected.connect(func(w: WeaponInstance, _slot: int) -> void: _play(w.def.eject_sound, -3.0))
	_character.round_loaded.connect(func(w: WeaponInstance, _slot: int) -> void: _play(w.def.reload_end_sound, -6.0))
	_character.jumped.connect(func() -> void: _play(SoundBank.JUMP, -16.0 if _fx.is_local else -8.0))
	_character.slide_changed.connect(_on_slide_changed)
	_character.dodge_changed.connect(_on_dodge_changed)
	_character.landed.connect(_on_landed)
	_character.footstep.connect(_on_footstep)
	_character.splashed.connect(func(at: Vector3) -> void: _play(SoundBank.SPLASH, -3.0, func() -> Vector3: return at))
	_character.damaged.connect(_on_damaged)
	_character.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: _play(SoundBank.DEATH, -5.0))
	_character.respawned.connect(_on_respawned)


func _physics_process(delta: float) -> void:
	if perf_on: # Once more, as a zone.
		perf_on = false
		perf_core.enter(PerfZones.Id.SOUNDS)
		_physics_process(delta)
		perf_core.leave()
		perf_on = true
		return
	if _character == null or not _character.alive:
		return
	if not _mid_played:
		_tick_reload()
	if _cycle_in >= 0.0:
		_tick_cycle(delta)
	if _character.crouching:
		_tick_crouch_steps()
	else:
		_last_position = _character.get_global_position()
	if _fx.is_local:
		_tick_heartbeat(delta)


func _on_fired(weapon: WeaponInstance, shot: ShotResult) -> void:
	_play(weapon.def.fire_sound, weapon.def.fire_volume_db, _fx.get_muzzle_position)
	_cycle_in = weapon.def.cycle_at * weapon.def.fire_interval if weapon.def.cycle_sound != null else -1.0
	if shot.hit_world:
		Fx.play_at(SoundBank.IMPACT, shot.end, -10.0, 0.1)
	_maybe_whiz(shot)


## A crack past the local player's head when an enemy round misses closely.
func _maybe_whiz(shot: ShotResult) -> void:
	var listener: Character = Game.local_player
	if _fx.is_local or not is_instance_valid(listener) or not listener.alive \
			or listener.team == _character.team or shot.victim == listener:
		return
	var head: Vector3 = listener.get_eye_position()
	var closest: Vector3 = Geometry3D.get_closest_point_to_segment(head, shot.from, shot.end)
	# Not a miss if the closest point is the shooter's end or where the bullet stopped.
	if closest.distance_to(head) > WHIZ_RADIUS or closest.distance_to(shot.from) < 4.0 or closest.distance_to(shot.end) < 0.2:
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_whiz_ms >= WHIZ_INTERVAL_MS:
		_last_whiz_ms = now
		Fx.play_at(SoundBank.WHIZ, closest, -4.0, 0.08)


func _on_melee_landed(weapon: WeaponInstance, shot: ShotResult) -> void:
	Fx.play_at(weapon.def.hit_sound if shot.victim != null else weapon.def.wall_sound, shot.end,
			-2.0 if shot.victim != null else -5.0)


func _on_weapon_changed(weapon: WeaponInstance, previous: WeaponInstance) -> void:
	_mid_played = true
	_cycle_in = -1.0
	# No previous weapon means a fresh loadout on spawn, not a draw.
	if previous == null:
		return
	if previous.def.spent_sound != null and previous.is_depleted():
		_play(previous.def.spent_sound, -5.0)
	else:
		_play(previous.def.holster_sound, -10.0 if _fx.is_local else -14.0)
	_play(weapon.def.draw_sound, -8.0 if _fx.is_local else -10.0)


func _on_reload_started(weapon: WeaponInstance) -> void:
	_mid_played = weapon.def.reload_per_round
	_play(weapon.def.reload_start_sound, -6.0)


func _tick_reload() -> void:
	if _mid_played or not _character.weapons.is_reloading():
		return
	if _character.weapons.get_reload_progress() >= RELOAD_MID:
		_mid_played = true
		_play(_character.weapons.current.def.reload_mid_sound, -6.0)


func _tick_cycle(delta: float) -> void:
	if _cycle_in < 0.0:
		return
	_cycle_in -= delta
	if _cycle_in < 0.0:
		_play(_character.weapons.current.def.cycle_sound, -8.0)


func _on_footstep() -> void:
	var pace: float = clampf(_character.get_horizontal_speed() / _character.tuning.run_speed, 0.3, 1.3)
	_step(lerpf(-8.0, 0.0, (pace - 0.3) / 0.7))


## The motor emits no footstep while crouched, so count those strides here, much quieter.
func _tick_crouch_steps() -> void:
	var at: Vector3 = _character.get_global_position()
	var moved: float = Vector2(at.x - _last_position.x, at.z - _last_position.z).length()
	_last_position = at
	# A large jump is a teleport.
	if not _character.crouching or _character.sliding or _character.dodging or not _character.on_ground or moved > 1.0:
		return
	_crouch_distance += moved
	if _crouch_distance >= _character.tuning.footstep_distance * 0.75:
		_crouch_distance = 0.0
		_step(-11.0)


func _step(offset_db: float) -> void:
	_play(SoundBank.STEP_SOFT if _on_soft_ground() else SoundBank.STEP_HARD,
			(-15.0 if _fx.is_local else -2.0) + offset_db)


## The arena's "Ground" mesh is grass and earth; everything else counts as hard.
func _on_soft_ground() -> bool:
	var from: Vector3 = _character.get_global_position() + Vector3.UP * 0.3
	var hit: Dictionary = Hitscan.cast_world(_character, from, from + Vector3.DOWN * 0.8)
	if hit.is_empty():
		return false
	var body: Node = hit.collider as Node
	return str(body.name).begins_with("Ground") or str(body.get_parent().name).begins_with("Ground")


func _on_slide_changed(sliding: bool) -> void:
	if sliding:
		_play(SoundBank.SLIDE, -13.0 if _fx.is_local else 0.0)


func _on_dodge_changed(dodging: bool) -> void:
	if dodging:
		_play(SoundBank.ROLL, -12.0 if _fx.is_local else 0.0)


func _on_landed(fall_speed: float) -> void:
	if fall_speed <= LAND_MIN:
		return
	var hard: bool = fall_speed > LAND_HARD
	var volume: float = -8.0 if hard else -12.0
	_play(SoundBank.LAND_HARD if hard else SoundBank.LAND_SOFT, volume if _fx.is_local else volume + 6.0)


func _on_damaged(_amount: float, _attacker: Character, _from: Vector3, _headshot: bool) -> void:
	if _fx.is_local:
		_play(SoundBank.HURT, -4.0)
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_zap_ms >= ZAP_INTERVAL_MS:
		_last_zap_ms = now
		_play(SoundBank.SUIT_ZAP, -8.0)


func _on_respawned() -> void:
	_mid_played = true
	_heartbeat_left = 0.0
	_last_position = _character.get_global_position()
	_play(SoundBank.RESPAWN, -10.0)


func _tick_heartbeat(delta: float) -> void:
	if not _fx.is_local or _character.health >= LOW_HEALTH:
		_heartbeat_left = 0.0
		return
	_heartbeat_left -= delta
	if _heartbeat_left <= 0.0:
		# Faster the closer to death.
		_heartbeat_left = lerpf(0.65, 1.05, _character.health / LOW_HEALTH)
		Fx.play_flat(SoundBank.HEARTBEAT, -9.0)


## Own sounds are non-positional; others come from the chest, or from `source` if given.
func _play(stream: AudioStream, volume_db: float, source: Callable = Callable()) -> void:
	if _fx.is_local:
		Fx.play_flat(stream, volume_db, &"SFX", 0.04)
	else:
		var at: Vector3 = source.call() if source.is_valid() else _character.get_global_position() + Vector3.UP * 1.3
		Fx.play_at(stream, at, volume_db, 0.05)
