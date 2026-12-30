class_name InView
extends RefCounted
## Whether something can be in the picture of this frame, for work that only shows there. Ask from a `_process` with a priority of at
## least `AFTER_CAMERA`: the player's camera is placed in `_process` too, at priority 0.

const AFTER_CAMERA: int = 50

static var _frame: int = -1
static var _viewport: Viewport
static var _planes: Array[Plane] = []
static var _any_camera: bool = false


## True unless the ball lies wholly outside the picture. Without a camera everything counts as seen.
static func has_ball(viewport: Viewport, centre: Vector3, radius: float) -> bool:
	var frame: int = Engine.get_process_frames()
	if frame != _frame or viewport != _viewport:
		_frame = frame
		_viewport = viewport
		var camera: Camera3D = viewport.get_camera_3d()
		_any_camera = camera != null
		if _any_camera:
			_planes = camera.get_frustum()
	if not _any_camera:
		return true
	for plane: Plane in _planes: # They face outwards.
		if plane.distance_to(centre) > radius:
			return false
	return true
