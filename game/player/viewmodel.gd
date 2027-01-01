class_name Viewmodel
extends Node3D
## First-person weapon and arms in front of the camera, with procedural motion. Models come from
## `WeaponDef.model`; weapons without one get a box placeholder. Materials are adjusted so the
## weapon uses its own field of view and never clips into walls (see `CheapMaterials.apply_lit`).

const HOLSTER_SEC: float = 0.07
## Where the weapon shifts to while sliding, metres in view space.
const SLIDE_OFFSET: Vector3 = Vector3(-0.015, -0.012, 0.02)
## And while sprinting: lower and tipped forward, further away from the aim point.
const SPRINT_OFFSET: Vector3 = Vector3(-0.01, -0.035, 0.025)
const SPRINT_TURN_DEG: Vector3 = Vector3(-9.0, 7.0, 7.0)
## And while dodging.
const DODGE_OFFSET: Vector3 = Vector3(0.1, -0.13, 0.04)
const DODGE_PITCH_DEG: float = -14.0
## Tilt of the weapon while its bolt is worked, degrees.
const BOLT_TURN_DEG: Vector3 = Vector3(3.0, 0.0, 9.0)
## Shift and tilt of the weapon while single rounds go in: the side with the rounds turns up to the eye.
const ROUNDS_OFFSET: Vector3 = Vector3(0.0, -0.02, 0.02)
const ROUNDS_TURN_DEG: Vector3 = Vector3(8.0, -10.0, -20.0)
const ROUNDS_EASE: float = 16.0
## The jolt of a round that is slammed in, metres and degrees.
const SLAM_OFFSET: Vector3 = Vector3(0.012, -0.012, 0.0)
const SLAM_TURN_DEG: Vector3 = Vector3(-1.5, -1.5, 5.0)
const SLAM_RETURN: float = 16.0
## Katana swing keys: time 0..1, position offset (m), rotation (deg) about the grip in view space:
## x tips the blade forward (negative), z sweeps it across the screen (positive = to the left).
## Two cuts alternate, right to left and back.
const SWING_KEYS: Array[Array] = [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.14, Vector3(0.05, 0.07, 0.04), Vector3(8, 0, -62)],
	[0.44, Vector3(-0.26, 0.03, -0.14), Vector3(-34, 0, 48)],
	[0.62, Vector3(-0.38, -0.08, -0.06), Vector3(-42, 0, 84)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]
const SWING_BACK_KEYS: Array[Array] = [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.14, Vector3(-0.26, 0.0, 0.02), Vector3(-8, 0, 58)],
	[0.44, Vector3(-0.02, 0.0, -0.14), Vector3(-38, 0, -46)],
	[0.62, Vector3(0.1, -0.06, -0.06), Vector3(-44, 0, -80)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## The smash of a weapon with `viewmodel_smash`, rotations as above (about the grip, view axes, x positive = the head goes up
## and back). SMASH_HIT is the moment it lands, `melee_hit_delay` after the start.
const SMASH_HIT: float = 0.444
const SMASH_KEYS: Array[Array] = [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.3, Vector3(0.05, 0.13, 0.04), Vector3(50, 20, 20)],
	[0.36, Vector3(0.04, 0.14, 0.03), Vector3(48, 28, 26)],
	[SMASH_HIT, Vector3(-0.02, -0.02, -0.12), Vector3(-42, 46, 20)],
	[0.6, Vector3(-0.02, -0.04, -0.12), Vector3(-45, 46, 20)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

## Where tracers start in view space behind the scope picture: just outside it, to the lower right, so that the
## trail runs into the centre from the side and not up along the target.
const SCOPED_MUZZLE: Vector3 = Vector3(0.12, -0.13, -0.8)

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _controller: PlayerController
var _character: Character
var _tuning: ViewTuning
var _models: Dictionary[StringName, Node3D] = {}
var _muzzles: Dictionary[StringName, Node3D] = {}
var _shown: WeaponDef
var _pending: WeaponDef
var _switch_time: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _bob_phase: float = 0.0
var _bob_weight: float = 0.0
var _kick: float = 0.0
var _land_dip: float = 0.0
var _slide_weight: float = 0.0
## The same rules as on the body that others see. Only its `arms` count here.
var _sprint: SprintPose = SprintPose.new()
## How far the weapon is down for a dodge roll, 0..1, how far it was at the last start or early end of
## one, and how long ago that was.
var _lowered: float = 0.0
var _lowered_from: float = 0.0
var _lowered_age: float = INF
var _swing_time: float = 1.0
var _swing_mirror: bool = true
## Since the last shot, 0..1 of the time to the next one.
var _cycle: float = 1.0
## The rounds that a model shows, by weapon.
var _racks: Dictionary[StringName, CellRack] = {}
## A fresh round on its way in the hand, by weapon.
var _fresh: Dictionary[StringName, MeshInstance3D] = {}
var _fresh_looks: Dictionary[StringName, CellRack] = {}
## How far the weapon and the left hand are in their pose for loading single rounds, 0..1, and which one the hand is at.
var _rounds_weight: float = 0.0
var _round_slot: float = 0.0
var _slam: float = 0.0
## The pump of the weapons that have one: [node, where it rests, the way back for `pump_travel`].
var _pumps: Dictionary[StringName, Array] = {}
## The small discharge around a round that is slammed in, drawn like the weapon.
var _arc: LightningBolt
var _flash_time: float = 0.0
var _flash_size: float = 1.0
var _flash: MeshInstance3D
var _arms: FirstPersonArms


func bind(controller: PlayerController) -> void:
	_controller = controller
	_character = controller.character
	_tuning = controller.tuning
	_flash = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.46, 0.32)
	_flash.mesh = quad
	_flash.material_override = CheapMaterials.apply_view(
			Fx.make_glow_material(Fx.flash_color(Game.team_color(_character.team))), _tuning)
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	add_child(_flash)
	_arc = LightningBolt.new()
	_arc.use_weapon_view(_tuning)
	add_child(_arc)
	_arms = FirstPersonArms.new()
	add_child(_arms)
	_build_arms()
	_character.identity_changed.connect(_build_arms)
	_character.weapon_changed.connect(_on_weapon_changed)
	_character.fired.connect(_on_fired)
	_character.melee_swung.connect(_on_melee_swung)
	_character.round_ejected.connect(_on_round_ejected)
	_character.round_loaded.connect(_on_round_loaded)
	_character.dodge_changed.connect(_on_dodge_changed)
	_character.landed.connect(func(speed: float) -> void: _land_dip = clampf(speed * 0.004, 0.0, 0.05))
	_character.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: visible = false)
	_character.respawned.connect(func() -> void:
		visible = true
		_sprint.reset())
	_pending = _character.weapons.current.def
	_show_pending()


func add_look_delta(radians: Vector2) -> void:
	_sway = (_sway + radians * _tuning.sway_per_radian).limit_length(_tuning.sway_max)


## World point that lines up on screen with the drawn muzzle, for tracers.
func get_muzzle_position() -> Vector3:
	var camera: Camera3D = _controller.camera
	if not _models[_shown.id].visible:
		return camera.global_transform * SCOPED_MUZZLE
	return _to_camera_view(_muzzles[_shown.id].global_position)


## The world point that is drawn, with the field of view of the camera, where the viewmodel shows `point` with its own.
func _to_camera_view(point: Vector3) -> Vector3:
	var camera: Camera3D = _controller.camera
	var local: Vector3 = camera.global_transform.affine_inverse() * point
	var ratio: float = _get_view_ratio()
	return camera.global_transform * Vector3(local.x * ratio, local.y * ratio, local.z)


func _get_view_ratio() -> float:
	return tan(deg_to_rad(_controller.camera.fov) * 0.5) / tan(deg_to_rad(_tuning.viewmodel_fov) * 0.5)


## Makes every mesh under `root` render as a viewmodel, in the team colour. Call for anything added here.
func prepare_model(root: Node) -> void:
	CheapMaterials.apply_lit(root, Game.team_color(_character.team), false, _tuning)


func _process(delta: float) -> void:
	if perf_on: perf_core.enter(PerfZones.Id.VIEW_MODEL)
	_move(delta)
	if perf_on: perf_core.leave()


func _move(delta: float) -> void:
	if _shown == null:
		return
	_switch_time += delta
	if _pending != null and _switch_time >= HOLSTER_SEC:
		_show_pending()
	_sway *= exp(-_tuning.sway_return * delta)
	_kick *= exp(-_tuning.kick_return * delta)
	_land_dip *= exp(-9.0 * delta)
	_slam *= exp(-SLAM_RETURN * delta)
	_swing_time = minf(1.0, _swing_time + delta / _shown.swing_sec)
	_cycle = minf(1.0, _cycle + delta / maxf(0.01, _shown.fire_interval))
	# Checked before counting down, so every shot flashes for at least one frame.
	_flash.visible = _flash_time > 0.0
	_flash_time -= delta
	_apply_pose(delta)


func _apply_pose(delta: float) -> void:
	var grounded: bool = _character.is_on_floor() and _character.alive
	# No steps in a slide or a roll, so no bob: the weapon is held low and canted instead.
	var speed: float = _character.get_horizontal_speed() if grounded and not _character.sliding \
			and not _character.dodging else 0.0
	_slide_weight = lerpf(_slide_weight, 1.0 if _character.sliding else 0.0, 1.0 - exp(-12.0 * delta))
	_bob_weight = lerpf(_bob_weight, clampf(speed / _character.tuning.run_speed, 0.0, 1.3), 1.0 - exp(-10.0 * delta))
	_bob_phase = fposmod(_bob_phase + speed * _tuning.bob_frequency * delta, TAU * 2.0)
	var bob: Vector2 = Vector2(cos(_bob_phase * 0.5 + PI * 0.5), -absf(sin(_bob_phase * 0.5))) * _tuning.bob_amount * _bob_weight

	# In the iron sights the weapon keeps still, or they would not show where the shots go.
	var aim: float = _character.get_interpolated_aim() if _shown == _character.weapons.aim.weapon else 0.0
	var hidden: bool = _shown.scope and aim >= ScopeOverlay.COVERED
	_models[_shown.id].visible = not hidden
	_arms.visible = not hidden
	if hidden:
		_flash.visible = false
	var steady: float = lerpf(1.0, _tuning.aim_motion_scale, aim)
	var sway: Vector2 = _sway * steady
	bob *= steady
	var sights: Transform3D = _shown.get_sight_pose()
	if _shown.scope:
		aim = smoothstep(0.0, ScopeOverlay.COVERED, aim) # At the eye by the time the scope picture takes over.
	var at: Vector3 = _shown.viewmodel_offset.lerp(sights.origin, aim)
	at += Vector3(bob.x + sway.x * -0.6, bob.y + sway.y * -0.6 - _land_dip * steady, _kick * _shown.viewmodel_kick)
	at.y -= _get_switch_dip() * _tuning.draw_dip
	var turn: Vector3 = _shown.viewmodel_rotation_deg.lerp(sights.basis.get_euler() * (180.0 / PI), aim)
	var flip: float = _kick * _shown.viewmodel_kick_deg * lerpf(1.0, _tuning.aim_kick_scale, aim)
	turn += Vector3(flip - rad_to_deg(sway.y), rad_to_deg(sway.x), 0.0)
	turn.x -= _get_switch_dip() * 30.0
	if _character.weapons.is_reloading() or _pending != null:
		_sprint.keep_weapon_up(delta * 2.0) # Beyond this frame.
	_sprint.update(_character, Vector2.ZERO, delta)
	at += SPRINT_OFFSET * _sprint.arms * (1.0 - aim)
	turn += SPRINT_TURN_DEG * _sprint.arms * (1.0 - aim)
	at += SLIDE_OFFSET * _slide_weight * (1.0 - aim)
	turn.z += _character.tuning.slide_weapon_roll_deg * _slide_weight * (1.0 - aim)
	# Down in the first part of a roll, and back up by its end.
	var roll: float = _character.get_interpolated_dodge_progress()
	_lowered_age += delta
	if _character.dodging or not _character.dodge_cut_short:
		_lowered = lerpf(_lowered_from, 1.0, smoothstep(0.0, 0.25, roll)) * (1.0 - smoothstep(0.65, 1.0, roll))
	else:
		_lowered = _lowered_from * (1.0 - smoothstep(0.0, PlayerController.JUMP_EASE_SEC, _lowered_age))
	# A melee weapon stays up: it can cut during a roll.
	var down: float = 0.0 if _shown.kind == WeaponDef.Kind.MELEE else _lowered
	at += DODGE_OFFSET * down
	turn += Vector3(DODGE_PITCH_DEG, 0.0, _character.tuning.dodge_weapon_roll_deg) * down
	var single: bool = _shown.reload_per_round
	var progress: float = _character.weapons.get_reload_progress() if _shown == _character.weapons.current.def else 0.0
	_rounds_weight = lerpf(_rounds_weight, 1.0 if single and progress > 0.0 else 0.0, 1.0 - exp(-ROUNDS_EASE * delta))
	at += ROUNDS_OFFSET * _rounds_weight + SLAM_OFFSET * _slam
	turn += ROUNDS_TURN_DEG * _rounds_weight + SLAM_TURN_DEG * _slam
	var reload: float = 0.0 if single else sin(PI * progress)
	at += Vector3(-0.03, -0.09, 0.03) * reload
	turn += Vector3(22.0, 8.0, -28.0) * reload
	var bolt: Vector2 = _get_bolt()
	turn += BOLT_TURN_DEG * bolt.x * (1.0 - aim)
	var pumped: float = 0.0
	if _pumps.has(_shown.id):
		pumped = bolt.y
		bolt = Vector2.ZERO # The right hand stays where it is.
		var pump: Array = _pumps[_shown.id]
		(pump[0] as Node3D).position = pump[1] + pump[2] * pumped
	var swing: Basis = Basis.IDENTITY
	if _swing_time < 1.0:
		var pose: Array[Vector3] = _sample_swing(_swing_time)
		at += pose[0]
		swing = Basis.from_euler(pose[1] * (PI / 180.0))
	var model: Node3D = _models[_shown.id]
	model.transform = Transform3D(swing * Basis.from_euler(turn * (PI / 180.0)), at)
	# Muzzle flip and sway never lift the front post over the target.
	var post: Vector3 = model.transform * _shown.sight_front
	model.position.y -= maxf(0.0, post.y - WeaponDef.SIGHT_GAP * post.z) * aim
	_flash.global_position = _muzzles[_shown.id].global_position
	_flash.scale = Vector3.ONE * _flash_size * lerpf(1.0, _tuning.aim_flash_scale, aim)
	var round_hand: Vector2 = Vector2.ZERO
	var round_at: Vector3 = Vector3.ZERO
	if single:
		round_hand = Vector2(_rounds_weight if _rounds_weight > 0.01 else 0.0, _get_round_drop(progress))
		round_at = _pose_rounds(model, progress, round_hand.y, delta)
	_arms.pose(_shown, model.transform, 0.0 if single else progress, _kick, 1.0 if _shown.viewmodel_smash else _swing_time, bolt,
			round_hand, round_at, _shown.pump_travel * pumped)


## The left hand while a round goes in: down for a new one, and up to the empty place with it.
func _get_round_drop(progress: float) -> float:
	if progress <= 0.0:
		return 0.0
	return smoothstep(0.0, 0.35, progress) * (1.0 - smoothstep(0.5, 0.97, progress))


## Shows the rounds in the model and the fresh one in the hand. Returns how far the hand is from the middle one, weapon space.
func _pose_rounds(model: Node3D, progress: float, drop: float, delta: float) -> Vector3:
	var rack: CellRack = _racks.get(_shown.id)
	var weapon: WeaponInstance = _character.weapons.get_weapon(_shown.id)
	if rack == null or weapon == null:
		return Vector3.ZERO
	rack.show_weapon(weapon)
	var slot: int = mini(weapon.get_open_slot(), rack.places.size() - 1)
	if progress > 0.0:
		_round_slot = lerpf(_round_slot, slot, 1.0 - exp(-20.0 * delta))
	var fresh: MeshInstance3D = _fresh[_shown.id]
	if progress > 0.0: # The last round of the reserve makes a dimmed one.
		_fresh_looks[_shown.id].show_round(0, CellRack.get_look(weapon.def, weapon.magazine + weapon.get_next_rounds(), slot))
	fresh.visible = progress > 0.4
	if fresh.visible:
		fresh.transform = model.transform * rack.places[slot]
		fresh.position += FirstPersonArms.RELOAD_DROP * drop
	var step: Vector3 = (rack.places[-1].origin - rack.places[0].origin) / maxf(1.0, rack.places.size() - 1)
	return step * (_round_slot - (rack.places.size() - 1) * 0.5)


func _on_round_ejected(weapon: WeaponInstance, slot: int) -> void:
	var rack: CellRack = _racks.get(weapon.def.id)
	if rack == null or weapon.def != _shown or _controller.third_person:
		return
	var from: Transform3D = rack.rounds[slot].global_transform
	from.origin = _to_camera_view(from.origin)
	from.basis = from.basis.scaled(Vector3.ONE * _get_view_ratio())
	var view: Basis = _controller.camera.global_basis
	# To the left and hardly up: from the hip the rack is to the lower right of the aim point, and nothing may fly across that.
	var velocity: Vector3 = view * Vector3(randf_range(-2.6, -2.2), randf_range(0.2, 0.5), randf_range(-0.4, -0.2))
	Fx.eject_cell(rack.rounds[slot], from, velocity + _character.velocity, Game.team_color(_character.team))


func _on_round_loaded(weapon: WeaponInstance, slot: int) -> void:
	var rack: CellRack = _racks.get(weapon.def.id)
	if rack == null or weapon.def != _shown:
		return
	_slam = 1.0
	if not weapon.def.lightning:
		return
	var place: Transform3D = _models[_shown.id].transform * rack.places[slot]
	var up: Vector3 = place.basis.y.normalized() * 0.05
	_arc.strike(place * Vector3.ZERO - up, place * Vector3.ZERO + up * 1.6, Game.team_color(_character.team), 0.12, 0.005, 0.03)


## Working the bolt between two shots: x = how far the right hand has gone to it, y = how far it is pulled back.
func _get_bolt() -> Vector2:
	if _shown.cycle_sound == null or _cycle >= 1.0 or (_character.weapons.current.is_empty() and _shown.pump_node.is_empty()):
		return Vector2.ZERO
	var from: float = _shown.cycle_at
	var reach: float = smoothstep(from - 0.15, from, _cycle) - smoothstep(from + 0.34, from + 0.52, _cycle)
	return Vector2(reach, smoothstep(from, from + 0.14, _cycle) - smoothstep(from + 0.2, from + 0.34, _cycle))


func _on_dodge_changed(_dodging: bool) -> void:
	_lowered_from = _lowered
	_lowered_age = 0.0


## 1 = fully lowered. Old weapon drops during HOLSTER_SEC, then the new one rises.
func _get_switch_dip() -> float:
	if _pending != null:
		return clampf(_switch_time / HOLSTER_SEC, 0.0, 1.0)
	var rise: float = clampf((_switch_time - HOLSTER_SEC) / maxf(0.05, _shown.draw_time - HOLSTER_SEC), 0.0, 1.0)
	return pow(1.0 - rise, 3.0)


func _sample_swing(t: float) -> Array[Vector3]:
	var keys: Array[Array] = SWING_BACK_KEYS if _swing_mirror else SWING_KEYS
	if _shown.viewmodel_smash:
		keys = SMASH_KEYS
	for i: int in range(1, keys.size()):
		if t <= float(keys[i][0]):
			var a: Array = keys[i - 1]
			var b: Array = keys[i]
			var w: float = inverse_lerp(float(a[0]), float(b[0]), t)
			# A smash comes down ever faster and stops dead.
			w = w * w if _shown.viewmodel_smash and b[0] == SMASH_HIT else smoothstep(0.0, 1.0, w)
			var at: Vector3 = (a[1] as Vector3).lerp(b[1] as Vector3, w)
			var turn: Vector3 = (a[2] as Vector3).lerp(b[2] as Vector3, w)
			return [at, turn]
	return [Vector3.ZERO, Vector3.ZERO]


func _show_pending() -> void:
	for model: Node3D in _models.values():
		model.visible = false
	for fresh: MeshInstance3D in _fresh.values():
		fresh.visible = false
	_shown = _pending
	_rounds_weight = 0.0
	_pending = null
	if not _models.has(_shown.id):
		_create_model(_shown)
	_models[_shown.id].visible = true


## Also called when the character's avatar or team changes.
func _build_arms() -> void:
	if _arms.skeleton == null or _arms.avatar_id != _character.avatar_id:
		_arms.build(_character.avatar_id, prepare_model)
	else:
		prepare_model(_arms)


func _create_model(def: WeaponDef) -> void:
	var model: Node3D = def.instantiate_model()
	add_child(model)
	prepare_model(model)
	var muzzle: Node3D = model.find_child(def.muzzle_node, true, false) as Node3D
	if muzzle == null:
		muzzle = Node3D.new()
		muzzle.position = def.muzzle_offset
		model.add_child(muzzle)
	var rack: CellRack = CellRack.of(model, def, CheapMaterials.glow_color(Game.team_color(_character.team)))
	if rack != null:
		_racks[def.id] = rack
		var fresh: MeshInstance3D = MeshInstance3D.new()
		fresh.mesh = rack.rounds[0].mesh
		fresh.visible = false
		add_child(fresh)
		prepare_model(fresh)
		_fresh[def.id] = fresh
		_fresh_looks[def.id] = CellRack.of_cell(fresh, CheapMaterials.glow_color(Game.team_color(_character.team)))
	var pump: Node3D = model.find_child(def.pump_node, true, false) as Node3D if not def.pump_node.is_empty() else null
	if pump != null:
		var around: Basis = CellRack.get_place(pump.get_parent() as Node3D, model).basis
		_pumps[def.id] = [pump, pump.position, around.inverse() * Vector3(0, 0, def.pump_travel)]
	_models[def.id] = model
	_muzzles[def.id] = muzzle


func _on_weapon_changed(weapon: WeaponInstance, _previous: WeaponInstance) -> void:
	_pending = weapon.def
	_switch_time = 0.0
	_swing_time = 1.0
	_cycle = 1.0
	_kick = 0.0


func _on_fired(weapon: WeaponInstance, _shot: ShotResult) -> void:
	_cycle = 0.0
	_kick = minf(1.6, _kick + 1.0)
	_sprint.keep_weapon_up(SprintPose.SHOT_SEC)
	_sprint.arms = 0.0 # At once: the tracer of this very shot starts at the muzzle.
	_flash_time = 0.035
	_flash.rotation.z = randf() * TAU
	_flash_size = randf_range(0.7, 1.15) * weapon.def.flash_scale


func _on_melee_swung(_weapon: WeaponInstance) -> void:
	_swing_mirror = not _swing_mirror
	_sprint.keep_weapon_up(_shown.swing_sec)
	_swing_time = 0.0
