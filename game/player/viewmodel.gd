class_name Viewmodel
extends Node3D
## First-person weapon in front of the camera, with procedural motion. Models come from
## `WeaponDef.model`; weapons without one get a box placeholder. Materials are adjusted so the
## weapon uses its own field of view and never clips into walls (see `prepare_model`).

const HOLSTER_SEC: float = 0.07
const SWING_SEC: float = 0.36
## Katana swing keys: time 0..1, position offset (m), rotation offset (deg). Mirrored every other swing.
const SWING_KEYS: Array[Array] = [
	[0.0, Vector3.ZERO, Vector3.ZERO],
	[0.16, Vector3(0.07, 0.1, 0.05), Vector3(10, -40, -35)],
	[0.45, Vector3(-0.3, 0.12, -0.18), Vector3(-44, 52, 45)],
	[0.62, Vector3(-0.44, 0.02, -0.1), Vector3(-54, 78, 55)],
	[1.0, Vector3.ZERO, Vector3.ZERO],
]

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
var _swing_time: float = 1.0
var _swing_mirror: bool = false
var _flash_time: float = 0.0
var _flash: MeshInstance3D


func bind(controller: PlayerController) -> void:
	_controller = controller
	_character = controller.character
	_tuning = controller.tuning
	_flash = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.26, 0.15)
	_flash.mesh = quad
	_flash.material_override = _apply_view_settings(Fx.make_glow_material(Game.team_color(_character.team)))
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	add_child(_flash)
	_character.weapon_changed.connect(_on_weapon_changed)
	_character.fired.connect(_on_fired)
	_character.melee_swung.connect(_on_melee_swung)
	_character.landed.connect(func(speed: float) -> void: _land_dip = clampf(speed * 0.004, 0.0, 0.05))
	_character.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: visible = false)
	_character.respawned.connect(func() -> void: visible = true)
	_pending = _character.weapons.current.def
	_show_pending()


func add_look_delta(radians: Vector2) -> void:
	_sway = (_sway + radians * _tuning.sway_per_radian).limit_length(_tuning.sway_max)


## World point that lines up on screen with the drawn muzzle, for tracers.
func get_muzzle_position() -> Vector3:
	var camera: Camera3D = _controller.camera
	var local: Vector3 = camera.global_transform.affine_inverse() * _muzzles[_shown.id].global_position
	var ratio: float = tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(_tuning.viewmodel_fov) * 0.5)
	return camera.global_transform * Vector3(local.x * ratio, local.y * ratio, local.z)


## Makes every mesh under `root` render as a viewmodel. Call for anything added here (e.g. arms).
func prepare_model(root: Node) -> void:
	var nodes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.append(root)
	for node: Node in nodes:
		var mesh: MeshInstance3D = node as MeshInstance3D
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i: int in mesh.mesh.get_surface_count():
			var material: BaseMaterial3D = mesh.get_active_material(i) as BaseMaterial3D
			if material != null:
				mesh.set_surface_override_material(i, _apply_view_settings(material.duplicate() as BaseMaterial3D))


func _process(delta: float) -> void:
	if _shown == null:
		return
	_switch_time += delta
	if _pending != null and _switch_time >= HOLSTER_SEC:
		_show_pending()
	_sway *= exp(-_tuning.sway_return * delta)
	_kick *= exp(-_tuning.kick_return * delta)
	_land_dip *= exp(-9.0 * delta)
	_swing_time = minf(1.0, _swing_time + delta / SWING_SEC)
	_flash_time -= delta
	_flash.visible = _flash_time > 0.0
	_apply_pose(delta)


func _apply_pose(delta: float) -> void:
	var grounded: bool = _character.is_on_floor() and _character.alive
	var speed: float = _character.get_horizontal_speed() if grounded else 0.0
	_bob_weight = lerpf(_bob_weight, clampf(speed / _character.tuning.run_speed, 0.0, 1.3), 1.0 - exp(-10.0 * delta))
	_bob_phase = fposmod(_bob_phase + speed * _tuning.bob_frequency * delta, TAU * 2.0)
	var bob: Vector2 = Vector2(cos(_bob_phase * 0.5 + PI * 0.5), -absf(sin(_bob_phase * 0.5))) * _tuning.bob_amount * _bob_weight

	var at: Vector3 = _shown.viewmodel_offset
	at += Vector3(bob.x + _sway.x * -0.6, bob.y + _sway.y * -0.6 - _land_dip, _kick * _shown.viewmodel_kick)
	at.y -= _get_switch_dip() * _tuning.draw_dip
	var turn: Vector3 = _shown.viewmodel_rotation_deg
	turn += Vector3(_kick * _shown.viewmodel_kick_deg - rad_to_deg(_sway.y), rad_to_deg(_sway.x), 0.0)
	turn.x -= _get_switch_dip() * 30.0
	var reload: float = sin(PI * _character.weapons.get_reload_progress())
	at += Vector3(-0.03, -0.09, 0.03) * reload
	turn += Vector3(22.0, 8.0, -28.0) * reload
	if _swing_time < 1.0:
		var pose: Array[Vector3] = _sample_swing(_swing_time)
		at += pose[0]
		turn += pose[1]
	var model: Node3D = _models[_shown.id]
	model.transform = Transform3D(Basis.from_euler(turn * (PI / 180.0)), at)
	_flash.global_position = _muzzles[_shown.id].global_position


## 1 = fully lowered. Old weapon drops during HOLSTER_SEC, then the new one rises.
func _get_switch_dip() -> float:
	if _pending != null:
		return clampf(_switch_time / HOLSTER_SEC, 0.0, 1.0)
	var rise: float = clampf((_switch_time - HOLSTER_SEC) / maxf(0.05, _shown.draw_time - HOLSTER_SEC), 0.0, 1.0)
	return pow(1.0 - rise, 3.0)


func _sample_swing(t: float) -> Array[Vector3]:
	for i: int in range(1, SWING_KEYS.size()):
		if t <= float(SWING_KEYS[i][0]):
			var a: Array = SWING_KEYS[i - 1]
			var b: Array = SWING_KEYS[i]
			var w: float = smoothstep(0.0, 1.0, inverse_lerp(float(a[0]), float(b[0]), t))
			var at: Vector3 = (a[1] as Vector3).lerp(b[1] as Vector3, w)
			var turn: Vector3 = (a[2] as Vector3).lerp(b[2] as Vector3, w)
			if _swing_mirror:
				# Second cut comes back lower and flatter so repeated swings read as a combo.
				at = Vector3(at.x, at.y - 0.06 * sin(PI * t), at.z)
				turn = Vector3(turn.x * 1.25, turn.y, turn.z * 1.5)
			return [at, turn]
	return [Vector3.ZERO, Vector3.ZERO]


func _show_pending() -> void:
	for model: Node3D in _models.values():
		model.visible = false
	_shown = _pending
	_pending = null
	if not _models.has(_shown.id):
		_create_model(_shown)
	_models[_shown.id].visible = true


func _create_model(def: WeaponDef) -> void:
	var model: Node3D = def.instantiate_model()
	add_child(model)
	prepare_model(model)
	TeamGlow.apply(model, Game.team_color(_character.team))
	var muzzle: Node3D = model.find_child(def.muzzle_node, true, false) as Node3D
	if muzzle == null:
		muzzle = Node3D.new()
		muzzle.position = def.muzzle_offset
		model.add_child(muzzle)
	_models[def.id] = model
	_muzzles[def.id] = muzzle


func _apply_view_settings(material: BaseMaterial3D) -> BaseMaterial3D:
	material.use_z_clip_scale = true
	material.z_clip_scale = _tuning.viewmodel_depth_scale
	material.use_fov_override = true
	material.fov_override = _tuning.viewmodel_fov
	return material


func _on_weapon_changed(weapon: WeaponInstance, _previous: WeaponInstance) -> void:
	_pending = weapon.def
	_switch_time = 0.0
	_swing_time = 1.0
	_kick = 0.0


func _on_fired(_weapon: WeaponInstance, _shot: ShotResult) -> void:
	_kick = minf(1.6, _kick + 1.0)
	_flash_time = 0.035
	_flash.rotation.z = randf() * TAU
	_flash.scale = Vector3.ONE * randf_range(0.7, 1.15)


func _on_melee_swung(_weapon: WeaponInstance) -> void:
	_swing_mirror = not _swing_mirror
	_swing_time = 0.0
