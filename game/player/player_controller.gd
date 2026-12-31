class_name PlayerController
extends Node
## Keyboard, mouse and gamepad brain (see also PadInput), first-person camera, viewmodel and HUD for one Character.
## Instance `player_rig.tscn` and add it as a child of a Character that is already in the tree.
##
## Mouse look is raw: it is applied to the camera the moment the event arrives, with no smoothing.
## Only the camera's position and recoil are interpolated between physics ticks.

const SELECTOR_MOVE_SOUND: AudioStream = preload("res://assets/audio/selector_move.wav")
const SELECTOR_CONFIRM_SOUND: AudioStream = preload("res://assets/audio/selector_confirm.wav")
const SLOT_ACTIONS: Array[StringName] = [&"slot_1", &"slot_2", &"slot_3"]
const PAD_SLOT_ACTIONS: Array[StringName] = [&"pad_slot_1", &"pad_slot_2", &"pad_slot_3"]
## The lean of a dodge roll that another one cuts short is gone after this long, and after a jump.
const CANCEL_EASE_SEC: float = 0.2
const JUMP_EASE_SEC: float = 0.1
## The third-person camera stays this far above a sea: it may swing low behind a body that floats in it.
const SEA_CLEARANCE: float = 0.15

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

@export var tuning: ViewTuning = preload("res://game/tuning/view.tres")
## false: the player's keys and mouse do nothing (menus, match over).
@export var input_enabled: bool = true: set = set_input_enabled
## true: the mouse still turns the view while `input_enabled` is false (the warm-up countdown).
@export var look_while_disabled: bool = false
## true: something else writes the character's intent (a bot, a test) and the camera just follows.
@export var spectate: bool = false
## Third-person view: the camera sits over the shoulder (`ThirdPersonCamera`) and the body is drawn in place of the first-person
## arms and weapon. Only the picture changes: shots come from the eye as ever, and the reticle is drawn where they land.
## The key is the input action `toggle_third_person` in project.godot.
var third_person: bool = false: set = set_third_person
## The picture is taken from outside the body: third person, but for the look through a telescopic sight.
var outside: bool = false
## Third person: where a shot without spread would land now.
var aim_spot: Vector3 = Vector3.ZERO

var character: Character
var selector: WeaponSelector
var pad: PadInput

var _yaw: float = 0.0
var _pitch: float = 0.0
var _jump_latch: bool = false
var _fire_latch: bool = false
var _reload_latch: bool = false
var _dodge_latch: bool = false
var _use_latch: bool = false
## The aim button was pressed since the last tick, and, with the "toggle aim" option, what it switched on.
var _aim_latch: bool = false
var _aim_toggled: bool = false
## Crouch switched on with the toggle key (C). Holding Ctrl crouches as well.
var _crouch_toggled: bool = false
## C was pressed since the last tick.
var _toggle_latch: bool = false
## Sprint held with forward, as of the last tick.
var _was_sprinting: bool = false
var _select_id: StringName = &""
var _select_last: bool = false
## Set when a click confirmed the selector: that click must not also shoot.
var _swallow_fire: bool = false
var _roll: float = 0.0
var _slam: float = 0.0
var _death_roll: float = 0.0
var _slide_roll: float = 0.0
## Lean of a dodge roll. What another roll or a jump cuts short is eased out from `_dodge_tilt_from`.
var _dodge_tilt: Vector2 = Vector2.ZERO
var _dodge_tilt_from: Vector2 = Vector2.ZERO
var _dodge_tilt_age: float = INF

@onready var camera: Camera3D = $Camera
@onready var viewmodel: Viewmodel = $Camera/Viewmodel
@onready var hud: Hud = $Hud
var _fx: CharacterFx
var _rumble: PadRumble
var _shoulder: ThirdPersonCamera


func _ready() -> void:
	process_physics_priority = -10
	character = get_parent() as Character
	assert(character != null and character.is_node_ready(), "Add PlayerController to a ready Character")
	selector = WeaponSelector.new(character.weapons)
	pad = PadInput.new(character)
	_rumble = PadRumble.new(character)
	_yaw = character.yaw
	Game.local_player = character
	_fx = character.get_node("CharacterFx") as CharacterFx
	_fx.is_local = true
	_fx.muzzle_provider = viewmodel.get_muzzle_position
	_shoulder = ThirdPersonCamera.new(character, tuning)
	if character.visual != null:
		character.visual.set_first_person(true)
		character.visual.posed.connect(_fx.follow_muzzle)
	character.respawned.connect(_on_respawned)
	character.dodge_changed.connect(_on_dodge_changed)
	character.weapon_picked_up.connect(func(_w: WeaponInstance) -> void: selector.close()) # It may show the old one.
	character.shockwave_released.connect(func(_w: WeaponInstance, _at: Vector3, _v: Array[Character]) -> void: _slam = 1.0)
	character.damaged.connect(_on_damaged)
	character.died.connect(_on_died)
	viewmodel.bind(self)
	hud.bind(self)
	camera.make_current()
	third_person = CmdArgs.extra.has("third-person")
	_update_camera(0.0)


func set_third_person(enabled: bool) -> void:
	third_person = enabled
	if viewmodel == null or character == null:
		return
	viewmodel.visible = character.alive and not enabled
	_shoulder.reset()
	_set_outside(enabled and not _is_scoped())


## The rifle's scope is a picture of its own, from the eye. A free camera sees the body all the same.
func _is_scoped() -> bool:
	var aimed: WeaponDef = character.weapons.aim.weapon
	return character.alive and aimed != null and aimed.scope and character.get_interpolated_aim() >= ScopeOverlay.COVERED \
			and camera.is_current()


func _set_outside(value: bool) -> void:
	outside = value
	_fx.outside = value
	if character.visual != null:
		character.visual.set_first_person(not value or _shoulder.too_near)


## Where on a screen of this size the shots go: the middle, but in third person the point that a shot from the eye would hit.
func get_reticle_position(screen: Vector2) -> Vector2:
	if not outside or not camera.is_current():
		return screen * 0.5
	var local: Vector3 = camera.global_transform.affine_inverse() * aim_spot
	if local.z > -0.1:
		return screen * 0.5
	return screen * 0.5 + Vector2(local.x, -local.y) / -local.z / tan(deg_to_rad(camera.fov) * 0.5) * screen.y * 0.5


## Size on the screen of something at the aim spot, as a share of what it would be seen from the eye.
func get_reticle_scale() -> float:
	if not outside or not camera.is_current():
		return 1.0
	var depth: float = -(camera.global_transform.affine_inverse() * aim_spot).z
	return character.get_eye_position().distance_to(aim_spot) / maxf(depth, 0.1)


## Locks the pointer for play or frees it for menus.
func set_mouse_captured(captured: bool) -> void:
	MouseCapture.set_captured(captured and not CmdArgs.autotest)


func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		_crouch_toggled = false
		_aim_toggled = false
		_clear_latches()
		if pad != null:
			pad.reset()
		if selector != null:
			selector.close()
		if character != null and not spectate:
			character.intent.clear()


func _unhandled_input(event: InputEvent) -> void:
	if spectate or CmdArgs.autotest:
		return
	if not input_enabled and not look_while_disabled:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		if MouseCapture.is_captured():
			look(motion.screen_relative)
		return
	if event is InputEventMouseButton and event.is_pressed() and not MouseCapture.is_captured():
		# The desktop took the pointer back during play: this click only returns it.
		set_mouse_captured(true)
		_swallow_fire = true
		return
	if not input_enabled:
		return
	if event.is_action_pressed(&"toggle_third_person") and not event.is_echo():
		third_person = not third_person
		return
	if event.is_echo() or not character.alive:
		return
	if event.is_action_pressed(&"fire"):
		if selector.is_open:
			_select_id = selector.confirm()
			_swallow_fire = true
			Fx.play_flat(SELECTOR_CONFIRM_SOUND, -6.0, &"UI")
		else:
			_swallow_fire = false
			_fire_latch = true
	elif event.is_action_pressed(&"aim"):
		_aim_latch = true
		pad.press_aim()
	elif event.is_action_pressed(&"jump"):
		_jump_latch = true
		_crouch_toggled = false  # jumping stands you up
	elif event.is_action_pressed(&"crouch_toggle"):
		_crouch_toggled = not _crouch_toggled
		_toggle_latch = true
	elif event.is_action_pressed(&"dodge"):
		_dodge_latch = true
	elif event.is_action_pressed(&"reload"):
		_reload_latch = true
	elif event.is_action_pressed(&"use"):
		_use_latch = true
	elif event.is_action_pressed(&"last_weapon"):
		selector.close()
		_select_last = true
	elif event.is_action_pressed(&"weapon_next"):
		_move_selector(1)
	elif event.is_action_pressed(&"weapon_prev"):
		_move_selector(-1)
	elif event is InputEventJoypadButton or (event is InputEventAction and (event as InputEventAction).action.begins_with("pad_")): # A trigger.
		_press_pad(event)
	else:
		for i: int in SLOT_ACTIONS.size():
			if event.is_action_pressed(SLOT_ACTIONS[i]):
				selector.press_slot(i + 1)
				Fx.play_flat(SELECTOR_MOVE_SOUND, -8.0, &"UI")


## Buttons that do something else than any key.
func _press_pad(event: InputEvent) -> void:
	if event.is_action_pressed(&"pad_use_or_reload"):
		if WeaponPickup.find_usable(character) != null: # The same question the prompt on the HUD asks.
			_use_latch = true
		else:
			_reload_latch = true
	elif event.is_action_pressed(&"pad_sprint"):
		pad.press_sprint(_crouch_toggled)
		_crouch_toggled = false
	elif event.is_action_pressed(&"pad_next_weapon"):
		_draw_weapon(pad.get_next_weapon(_select_id))
	else:
		for i: int in PAD_SLOT_ACTIONS.size():
			if event.is_action_pressed(PAD_SLOT_ACTIONS[i]):
				_draw_weapon(pad.get_slot_weapon(i + 1, _select_id))


## At once, without the selector.
func _draw_weapon(id: StringName) -> void:
	selector.close()
	if id.is_empty():
		return
	_select_id = id
	_select_last = false
	Fx.play_flat(SELECTOR_CONFIRM_SOUND, -6.0, &"UI")


## Applies raw mouse counts to the view. In the iron sights the turn is divided by the magnification, so
## that the picture moves across the screen at the same rate as at the hip.
func look(counts: Vector2) -> void:
	if not character.alive:
		return
	var scale: float = deg_to_rad(tuning.mouse_sensitivity * tuning.degrees_per_count) / character.get_interpolated_zoom()
	var vertical: float = -counts.y if not tuning.invert_y else counts.y
	_turn(counts.x * scale, vertical * scale)


## Turns the view by the right stick: a speed, so it goes by real time, whatever the time scale of the sandbox.
func _look_with_stick(delta: float) -> void:
	if spectate or CmdArgs.autotest or not character.alive or not (input_enabled or look_while_disabled) or Engine.time_scale <= 0.0:
		return
	var turn: Vector2 = pad.get_turn(get_view(), minf(delta / Engine.time_scale, 0.1))
	if turn != Vector2.ZERO:
		_turn(turn.x, turn.y)


## Radians.
func _turn(right: float, up: float) -> void:
	_yaw = wrapf(_yaw - right, -PI, PI)
	_pitch = clampf(_pitch + up, -PI * 0.494, PI * 0.494)
	viewmodel.add_look_delta(Vector2(-right, up))


## Where the player is looking: x = yaw, y = pitch, radians.
func get_view() -> Vector2:
	return Vector2(_yaw, _pitch)


## Points the view (and the character) somewhere, e.g. to keep it across a respawn.
func set_view(view: Vector2) -> void:
	_yaw = wrapf(view.x, -PI, PI)
	_pitch = clampf(view.y, -PI * 0.494, PI * 0.494)
	character.intent.yaw = _yaw
	character.intent.pitch = _pitch


func _physics_process(delta: float) -> void:
	if perf_on: perf_core.enter(PerfZones.Id.INPUT)
	_read_keys(delta)
	if perf_on: perf_core.leave()


func _read_keys(delta: float) -> void:
	selector.tick(delta)
	if spectate:
		return
	var intent: CharacterIntent = character.intent
	intent.yaw = _yaw
	intent.pitch = _pitch
	if not input_enabled or CmdArgs.autotest or not character.alive:
		return
	intent.move = Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward")
	intent.jump = Input.is_action_pressed(&"jump") or _jump_latch
	var stick: Vector2 = pad.get_move()
	if intent.move == Vector2.ZERO:
		intent.move = stick
	intent.aim = _wants_aim()
	var gun: WeaponInstance = character.weapons.current
	var pad_sprint: bool = pad.wants_sprint(stick, intent.aim and gun != null and gun.def.can_aim, delta) # Every tick, it keeps count.
	intent.sprint = Input.is_action_pressed(&"sprint") or pad_sprint
	# Starting to sprint stands you up too. Sprint that was already held does not, so that C can
	# start a slide out of a sprint and leave you crouched after it.
	var sprinting: bool = intent.sprint and intent.move.y > 0.0
	if sprinting and not _was_sprinting and not _toggle_latch:
		_crouch_toggled = false
	_was_sprinting = sprinting
	intent.crouch = Input.is_action_pressed(&"crouch") or _crouch_toggled
	var fire_held: bool = Input.is_action_pressed(&"fire")
	if not fire_held:
		_swallow_fire = false
	intent.fire = fire_held and not _swallow_fire
	intent.fire_pressed = _fire_latch
	intent.reload = _reload_latch
	intent.dodge = _dodge_latch
	intent.use = _use_latch
	intent.select_weapon = _select_id
	intent.select_last = _select_last
	_clear_latches()


func _wants_aim() -> bool:
	if not UserSettings.aim_toggle:
		_aim_toggled = false
		return Input.is_action_pressed(&"aim") or _aim_latch
	if not character.weapons.aim.active:
		_aim_toggled = false # A sprint, roll, reload or switch lowered the sights: that ends the toggle.
	if _aim_latch:
		_aim_toggled = not _aim_toggled
	return _aim_toggled


func _process(delta: float) -> void:
	if perf_on: perf_core.enter(PerfZones.Id.CAMERA)
	_look_with_stick(delta)
	_update_camera(delta)
	if perf_on: perf_core.leave()


func _update_camera(delta: float) -> void:
	if spectate:
		_yaw = lerp_angle(_yaw, character.yaw, 1.0 - exp(-30.0 * delta))
		_pitch = lerp_angle(_pitch, character.pitch, 1.0 - exp(-30.0 * delta))
	_roll *= exp(-9.0 * delta)
	_slam *= exp(-tuning.slam_kick_return * delta)
	var wanted_roll: float = 0.0 if character.alive else deg_to_rad(tuning.death_roll_deg)
	_death_roll = lerpf(_death_roll, wanted_roll, 1.0 - exp(-7.0 * delta))
	var slide_roll: float = deg_to_rad(character.tuning.slide_camera_roll_deg) if character.sliding else 0.0
	_slide_roll = lerpf(_slide_roll, slide_roll, 1.0 - exp(-9.0 * delta))
	var recoil: Vector2 = character.get_interpolated_recoil()
	var feet: Vector3 = character.get_global_transform_interpolated().origin
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(tuning.camera_fov) * 0.5) / character.get_interpolated_zoom()))
	_dodge_tilt_age += delta
	_dodge_tilt = _get_dodge_tilt()
	camera.global_transform = Transform3D(
			Basis.from_euler(Vector3(_pitch + recoil.y + _dodge_tilt.y - _slam * deg_to_rad(tuning.slam_kick_deg), _yaw + recoil.x, _roll + _death_roll + _slide_roll + _dodge_tilt.x)),
			feet + Vector3.UP * character.get_interpolated_view_height())
	if third_person:
		viewmodel.visible = false # A respawn shows it again.
		if _is_scoped():
			_shoulder.reset()
			_set_outside(false)
		else:
			_watch_from_outside(delta)


## The body shows its rolls, slides and falls itself, so the camera does not lean with them as the first-person one does.
func _watch_from_outside(delta: float) -> void:
	var eye: Vector3 = camera.global_position
	var recoil: Vector2 = character.get_interpolated_recoil()
	var aim: Basis = Basis.from_euler(Vector3(_pitch + recoil.y, _yaw + recoil.x, 0.0))
	camera.global_transform = _shoulder.place(eye, aim, delta)
	camera.global_position.y = maxf(camera.global_position.y, KillZone.sea_level + SEA_CLEARANCE) # The water is no collider.
	camera.global_basis *= Basis.from_euler(Vector3(-_slam * deg_to_rad(tuning.slam_kick_deg), 0.0, _roll))
	aim_spot = Hitscan.shoot(character, eye, -aim.z, camera.far).end
	_set_outside(true)


## Lean towards the roll: x = about the view axis, y = pitch, radians. Exactly zero at the end of the
## roll, when shooting is possible again, and very soon after a jump out of it.
func _get_dodge_tilt() -> Vector2:
	var amount: float = sin(PI * character.get_interpolated_dodge_progress()) * deg_to_rad(character.tuning.dodge_camera_tilt_deg)
	var local: Vector3 = Basis(Vector3.UP, -_yaw) * character.dodge_direction
	var ease_sec: float = CANCEL_EASE_SEC if character.dodging else JUMP_EASE_SEC
	return Vector2(-local.x, local.z) * amount + _dodge_tilt_from * (1.0 - smoothstep(0.0, ease_sec, _dodge_tilt_age))


func _on_dodge_changed(dodging: bool) -> void:
	_dodge_tilt_from = _dodge_tilt if dodging or character.dodge_cut_short else Vector2.ZERO
	_dodge_tilt_age = 0.0


func _move_selector(direction: int) -> void:
	selector.cycle(direction)
	Fx.play_flat(SELECTOR_MOVE_SOUND, -8.0, &"UI")


func _clear_latches() -> void:
	_jump_latch = false
	_toggle_latch = false
	_fire_latch = false
	_reload_latch = false
	_dodge_latch = false
	_use_latch = false
	_aim_latch = false
	_select_id = &""
	_select_last = false


func _on_respawned() -> void:
	pad.reset()
	_shoulder.reset()
	_crouch_toggled = false
	_aim_toggled = false
	_was_sprinting = false
	_slide_roll = 0.0
	_dodge_tilt_from = Vector2.ZERO
	_yaw = character.yaw
	_pitch = 0.0
	_death_roll = 0.0
	_slam = 0.0
	_roll = 0.0
	_clear_latches()
	# A trigger held through the respawn must be released first.
	_swallow_fire = true


func _on_damaged(amount: float, _attacker: Character, _from: Vector3, _headshot: bool) -> void:
	_roll += deg_to_rad(tuning.hurt_roll_deg) * clampf(amount / 20.0, 0.5, 2.0) * (1.0 if randf() > 0.5 else -1.0)


func _on_died(_killer: Character, _weapon_id: StringName, _headshot: bool) -> void:
	selector.close()
	_aim_toggled = false
	_clear_latches()
