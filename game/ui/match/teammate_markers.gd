class_name TeammateMarkers
extends Control
## Chevrons over teammates, with names when they are near or under the crosshair. Dimmed when a wall
## is in the way. Enemies never get a marker.

const HEAD_ROOM: float = 0.42
const NAME_RANGE: float = 14.0
## Names appear farther out for a teammate this close to the crosshair (pixels).
const AIM_RADIUS: float = 70.0
const HIDDEN_RANGE: float = 45.0
const LOOK_INTERVAL: float = 0.2
const FONT_SIZE: int = 14

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _session: MatchSession
var _in_view: Dictionary[Character, bool] = {}
var _next_look: float = 0.0


func _init(session: MatchSession) -> void:
	_session = session


func _process(delta: float) -> void:
	_next_look -= delta
	if _next_look <= 0.0 and _session.player.is_inside_tree():
		_next_look = LOOK_INTERVAL
		_in_view.clear()
		for c: Character in Game.characters:
			if _is_marked(c):
				_in_view[c] = _session.player.has_line_of_sight(c.get_head_position())
	queue_redraw()


func _is_marked(c: Character) -> bool:
	return c != _session.player and c.alive and c.team == _session.player.team


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var color: Color = Game.team_color(_session.player.team)
	for c: Character in Game.characters:
		if not _is_marked(c):
			continue
		var head: Vector3 = c.get_global_transform_interpolated().origin + Vector3.UP * (c.get_hull_height() + HEAD_ROOM)
		var distance: float = camera.global_position.distance_to(head)
		if camera.is_position_behind(head) or distance < 1.0:
			continue
		var seen: bool = _in_view.get(c, false)
		if not seen and distance > HIDDEN_RANGE:
			continue
		var at: Vector2 = camera.unproject_position(head)
		if not get_rect().grow(20.0).has_point(at):
			continue
		var half: float = lerpf(8.0, 5.0, clampf(distance / 50.0, 0.0, 1.0))
		var alpha: float = 0.95 if seen else 0.3
		_chevron(at, half + 1.5, Color(0, 0, 0, alpha * 0.6))
		_chevron(at, half, Color(color, alpha))
		if seen and (distance < NAME_RANGE or at.distance_to(size * 0.5) < AIM_RADIUS):
			HudStyle.text_centered(self, at - Vector2(0, half + 7.0), c.display_name, FONT_SIZE, Color(color.lerp(Color.WHITE, 0.5), alpha))


## A downward triangle whose tip is at `at`.
func _chevron(at: Vector2, half: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(-half, -half), at + Vector2(half, -half), at + Vector2(0, half * 0.4)]), color)
