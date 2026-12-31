extends TestBase
## `PerfSwitches.pose_only_seen`: a body out of the picture is not animated, and has the right pose in the first frame that shows it. Its twin,
## who does the same in view of the camera all the time, tells what is right.

var _camera: Camera3D
var _twin: Character
var _hidden: Character


func setup() -> void:
	super()
	PerfSwitches.turn("pose_only_seen", true)
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.make_current()
	_twin = _body(Vector3(0, 0, -5))
	_hidden = _body(Vector3(0, 0, 5))
	_camera.position = Vector3(0, 1, 14)


func _body(at: Vector3) -> Character:
	var c: Character = CHARACTER.instantiate() as Character
	add_child(c)
	c.set_physics_process(false)
	c.respawn(Transform3D(Basis.IDENTITY, at))
	step([c], 4)
	return c


func _both() -> Array[Character]:
	return [_twin, _hidden]


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## Both in the picture, or only the twin.
func _look(at_both: bool) -> void:
	_camera.position = Vector3(0, 1, 14 if at_both else 0)
	await get_tree().process_frame # Begins a frame ...
	await get_tree().process_frame # ... and here it is over.


## The furthest that a bone, or the gun, is from where the twin has it, metres.
func _get_difference() -> float:
	var a: AvatarVisual = _twin.visual as AvatarVisual
	var b: AvatarVisual = _hidden.visual as AvatarVisual
	var most: float = 0.0
	for bone: int in a.skeleton.get_bone_count():
		most = maxf(most, a.skeleton.get_bone_global_pose(bone).origin.distance_to(b.skeleton.get_bone_global_pose(bone).origin))
	return maxf(most, (a._muzzle.global_position - _twin.global_position).distance_to(b._muzzle.global_position - _hidden.global_position))


## Does something with both while one is out of the picture; compares the first frame that shows it.
func _try(what: String, act: Callable, sec: float, most: float = 0.01) -> void:
	await _look(false)
	await _wait(0.1)
	check((_hidden.visual as AvatarVisual)._asleep and not (_twin.visual as AvatarVisual)._asleep, what + ": only the one out of the picture sleeps")
	var before: Transform3D = _hidden.visual.skeleton.get_bone_global_pose(_hidden.visual.skeleton.find_bone("head"))
	act.call()
	await _wait(sec)
	check(_hidden.visual.skeleton.get_bone_global_pose(_hidden.visual.skeleton.find_bone("head")) == before, what + ": it is not animated")
	await _look(true)
	check(not (_hidden.visual as AvatarVisual)._asleep, what + ": awake when seen")
	var off: float = _get_difference()
	check(off < most, "%s: first seen %.4f m off its twin" % [what, off])
	await _wait(0.1)
	check(_get_difference() < most, "%s: %.4f m off a little later" % [what, _get_difference()])


func _each(act: Callable) -> Callable:
	return func() -> void:
		for c: Character in _both():
			act.call(c)


func test_the_first_frame_in_view_is_right() -> void:
	await _wait(0.2)
	await _try("standing", _each(func(_c: Character) -> void: pass), 0.7)
	await _try("looking up", _each(func(c: Character) -> void: c.pitch = 0.7), 0.6)
	await _try("another gun", _each(func(c: Character) -> void: equip(c, &"pistol")), 0.7)
	await _try("a shot just now", _each(func(c: Character) -> void:
		c.visual._on_fired(c.weapons.current, null)), 0.06, 0.03)
	await _try("a reload under way", _each(func(c: Character) -> void: c.visual._on_reload_started(c.weapons.current)), 0.5, 0.03)
	await _try("crouching", _each(func(c: Character) -> void:
		c.intent.crouch = true
		step([c], 10)), 0.8)
	await _try("up again", _each(func(c: Character) -> void:
		c.intent.crouch = false
		step([c], 10)), 0.8)
	await _try("falling", _each(func(c: Character) -> void: c.kill()), 0.5, 0.25) # Two frames apart, in a fast fall.
	await _try("lying", _each(func(_c: Character) -> void: pass), 1.7)
	check(not (_hidden.visual as AvatarVisual).animation_tree.active, "settled")
	await _try("back alive", _each(func(c: Character) -> void: c.respawn(Transform3D(Basis.IDENTITY, c.global_position))), 0.5, 0.03)


## Nobody can tell which leg is ahead, but it must be a step, not a pose out of nowhere.
func test_runs_when_it_comes_into_view() -> void:
	await _look(false)
	for c: Character in _both():
		c.velocity = Vector3(0, 0, -c.tuning.run_speed)
	await _wait(0.6)
	await _look(true)
	check((_hidden.visual as AvatarVisual)._move_weight > 0.95, "in the middle of a run")
	check(absf(_hidden.visual.skeleton.get_bone_global_pose(_hidden.visual.skeleton.find_bone("head")).origin.y
			- _twin.visual.skeleton.get_bone_global_pose(_twin.visual.skeleton.find_bone("head")).origin.y) < 0.12, "head at the height of a runner")


func test_first_person_body_wakes_with_the_key() -> void:
	await _look(true)
	_hidden.visual.set_first_person(true)
	await _look(true)
	check((_hidden.visual as AvatarVisual)._asleep, "nobody sees the own body")
	for c: Character in _both():
		c.pitch = -0.6
	await _wait(0.5)
	_hidden.visual.set_first_person(false)
	await _look(true)
	check(_get_difference() < 0.01, "third person: %.4f m off in the first frame" % _get_difference())


func test_the_switch() -> void:
	PerfSwitches.turn("pose_only_seen", false)
	await _look(false)
	check(not (_hidden.visual as AvatarVisual)._asleep, "off: everybody is animated")
	PerfSwitches.turn("pose_only_seen", true)
	await _look(false)
	check((_hidden.visual as AvatarVisual)._asleep, "on again")
	_camera.clear_current()
	_camera.current = false
	await _look(false)
	check(not (_hidden.visual as AvatarVisual)._asleep, "without a camera everybody counts as seen")
