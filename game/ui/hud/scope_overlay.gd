class_name ScopeOverlay
extends Control
## The view through a telescopic sight (`WeaponDef.scope`): a round clear picture in a dark surround, and
## a thin reticle that leaves the point of aim itself free. A mesh and a few lines, no shader.
##
## Raising it, the rifle comes to the eye first; then the surround closes over it with a hole as small as
## that of the real scope, the rifle is no longer drawn, and the hole opens up to the full picture.

## From this much of the way up the surround is solid and the weapon behind it is not drawn.
const COVERED: float = 0.62
const FADE_FROM: float = 0.45
## Radius of the hole as a share of half the screen height: when it closes over the rifle, and fully up.
const RADIUS_FROM: float = 0.16
const RADIUS: float = 0.93
const SURROUND: Color = Color(0.012, 0.016, 0.022)
const SEGMENTS: int = 72
## Sizes in pixels of a screen 720 high.
const LINE_GAP: float = 16.0
const TICK_GAP: float = 7.0
const TICK_LENGTH: float = 5.0
const LINE: Color = Color(0.02, 0.03, 0.04, 0.85)

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _hud: Hud
var _mesh: ArrayMesh
var _progress: float = 0.0


func bind(hud: Hud) -> void:
	_hud = hud
	_mesh = _make_surround()


## How far up the scope is, 0..1, also in the third-person view, which goes to the eye for it. 0 with other weapons, for the dead
## and in a free camera.
func get_progress() -> float:
	if _hud == null or not _hud.controller.camera.is_current() or not _hud.character.alive:
		return 0.0
	var def: WeaponDef = _hud.character.weapons.aim.weapon
	return _hud.character.get_interpolated_aim() if def != null and def.scope else 0.0


func _process(_delta: float) -> void:
	var progress: float = get_progress()
	if progress > 0.0 or _progress > 0.0:
		queue_redraw()
	_progress = progress


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	if _progress <= FADE_FROM:
		return
	var centre: Vector2 = size * 0.5
	var open: float = smoothstep(COVERED, 1.0, _progress)
	var radius: float = centre.y * lerpf(RADIUS_FROM, RADIUS, open)
	draw_set_transform(centre, 0.0, Vector2.ONE * radius)
	draw_mesh(_mesh, null, Transform2D.IDENTITY, Color(1, 1, 1, smoothstep(FADE_FROM, COVERED, _progress)))
	draw_set_transform(Vector2.ZERO)
	if open > 0.0:
		_draw_reticle(centre, radius, open)


## Four lines that stop well short of the middle, heavy further out, and four bright ticks as far out as
## the shots can stray: close together when standing still, wide in motion.
func _draw_reticle(centre: Vector2, radius: float, alpha: float) -> void:
	var unit: float = size.y / 720.0
	var stray: float = tan(deg_to_rad(_hud.character.weapons.get_spread_deg())) \
			/ tan(deg_to_rad(_hud.controller.camera.fov) * 0.5) * centre.y
	var gap: float = maxf(TICK_GAP * unit, stray)
	var line: Color = Color(LINE, LINE.a * alpha)
	var bright: Color = Color(_hud.get_accent().lerp(Color.WHITE, 0.35), alpha)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var from: float = maxf(LINE_GAP * unit, gap + (TICK_LENGTH + 3.0) * unit)
		if from < radius:
			draw_line(centre + dir * from, centre + dir * radius, line, maxf(1.0, unit))
		if dir != Vector2.UP:
			draw_line(centre + dir * radius * 0.55, centre + dir * radius, line, 4.0 * unit)
		draw_line(centre + dir * gap, centre + dir * (gap + TICK_LENGTH * unit), line, 3.0 * unit)
		draw_line(centre + dir * gap, centre + dir * (gap + TICK_LENGTH * unit), bright, maxf(1.0, 1.4 * unit))


## Rings around a hole of radius 1: a soft edge, then solid out to beyond any screen corner even at RADIUS_FROM.
func _make_surround() -> ArrayMesh:
	var radii: Array[float] = [0.955, 1.0, 40.0]
	var alphas: Array[float] = [0.0, 1.0, 1.0]
	var points: PackedVector2Array = []
	var colors: PackedColorArray = []
	var index: PackedInt32Array = []
	for i: int in SEGMENTS:
		for ring: int in 3:
			points.append(Vector2.from_angle(TAU * i / SEGMENTS) * radii[ring])
			colors.append(Color(SURROUND, alphas[ring]))
		for ring: int in 2:
			var a: int = i * 3 + ring
			var b: int = (i + 1) % SEGMENTS * 3 + ring
			index.append_array([a, a + 1, b, b, a + 1, b + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
