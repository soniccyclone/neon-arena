class_name SandboxFreecam
extends Camera3D
## A camera that flies about on its own while the player stays put (`SandboxTools.freecam`). It works in a frozen game and at any time
## scale, and only while the game has the mouse. The player's body is drawn meanwhile, and "crosshair" means what this camera looks at.

const SPEED: float = 6.0
const FAST_SPEED: float = 20.0

var session: MatchSession
var active: bool = false: set = set_active

var _yaw: float = 0.0
var _pitch: float = 0.0
var _was_third_person: bool = false


func _init(of: MatchSession) -> void:
	session = of
	name = "Freecam"
	top_level = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	set_process(false)
	set_process_unhandled_input(false)


func _exit_tree() -> void:
	active = false


func set_active(on: bool) -> void:
	if active == on:
		return
	active = on
	set_process(on)
	set_process_unhandled_input(on)
	var controller: PlayerController = session.controller
	if not is_instance_valid(controller) or not controller.is_inside_tree():
		return
	if on:
		var from: Camera3D = controller.camera
		fov = controller.tuning.camera_fov
		near = from.near
		far = from.far
		_yaw = controller.get_view().x
		_pitch = controller.get_view().y
		global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, 0.0)), session.player.get_eye_position())
		_was_third_person = controller.third_person
		controller.third_person = true # Draws the body in place of the arms.
		InputHold.hold(controller, &"freecam")
		make_current()
	else:
		controller.third_person = _was_third_person
		InputHold.release(controller, &"freecam")
		controller.camera.make_current()


func look(counts: Vector2) -> void:
	var view: ViewTuning = session.controller.tuning
	var scale_by: float = deg_to_rad(view.mouse_sensitivity * view.degrees_per_count)
	_yaw = wrapf(_yaw - counts.x * scale_by, -PI, PI)
	_pitch = clampf(_pitch + (counts.y if view.invert_y else -counts.y) * scale_by, -PI * 0.494, PI * 0.494)
	global_basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))


func _unhandled_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null and MouseCapture.is_captured():
		look(motion.screen_relative)
	elif event is InputEventMouseButton and event.is_pressed() and not MouseCapture.is_captured():
		session.controller.set_mouse_captured(true) # The controller sleeps in a frozen game.


func _process(delta: float) -> void:
	if not MouseCapture.is_captured():
		return
	var move: Vector2 = Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward")
	var wish: Vector3 = global_basis * Vector3(move.x, 0.0, -move.y)
	wish.y += Input.get_axis(&"crouch", &"jump")
	var speed: float = FAST_SPEED if Input.is_action_pressed(&"sprint") else SPEED
	global_position += wish.limit_length(1.0) * speed * delta / maxf(Engine.time_scale, 0.001)
