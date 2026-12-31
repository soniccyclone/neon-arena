class_name Crosshair
extends Control
## Crosshair whose gap equals the real spread cone, plus the hit marker. The weapon's own sights replace it, but not in third person,
## where it is drawn on the spot that a shot from the eye would hit.

const MARKER_SEC: float = 0.28
const HIT_SOUND: AudioStream = preload("res://assets/audio/hit_marker.wav")
const HEADSHOT_SOUND: AudioStream = preload("res://assets/audio/hit_headshot.wav")
const KILL_SOUND: AudioStream = preload("res://assets/audio/kill.wav")

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _hud: Hud
var _gap: float = 6.0
var _marker_left: float = 0.0
var _marker_color: Color = Color.WHITE
var _marker_kill: bool = false


func bind(hud: Hud) -> void:
	_hud = hud
	hud.character.hit_landed.connect(_on_hit_landed)


func _process(delta: float) -> void:
	if _hud == null:
		return
	var fov: float = _hud.controller.camera.fov
	var spread: float = _hud.character.weapons.get_spread_deg()
	var wanted: float = tan(deg_to_rad(spread)) / tan(deg_to_rad(fov) * 0.5) * size.y * 0.5 * _hud.controller.get_reticle_scale()
	_gap = lerpf(_gap, maxf(3.0, wanted), 1.0 - exp(-30.0 * delta))
	_marker_left = maxf(0.0, _marker_left - delta)
	queue_redraw()


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	if _hud == null or not _hud.character.alive:
		return
	var c: Vector2 = _hud.controller.get_reticle_position(size)
	var color: Color = Color(_hud.get_accent().lerp(Color.WHITE, 0.55), 0.95 * _get_strength())
	if color.a > 0.0:
		_dot(c, 1.5, color)
	if color.a > 0.0 and _hud.character.weapons.current.def.kind != WeaponDef.Kind.MELEE:
		for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			_tick(c + dir * _gap, c + dir * (_gap + 8.0), color, 2.0)
	if _marker_left > 0.0:
		var t: float = _marker_left / MARKER_SEC
		var inner: float = 6.0 + (1.0 - t) * 4.0
		var reach: float = 9.0 if not _marker_kill else 13.0
		for dir: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var n: Vector2 = dir.normalized()
			_tick(c + n * inner, c + n * (inner + reach), Color(_marker_color, minf(1.0, t * 1.8)), 2.0)


## The sights of the gun or the picture of the scope replace it. From outside there are no sights to see, so there it stays.
func _get_strength() -> float:
	var aimed: WeaponDef = _hud.character.weapons.aim.weapon
	if _hud.controller.outside and not (aimed != null and aimed.scope):
		return 1.0
	return 1.0 - _hud.character.get_interpolated_aim()


func _tick(from: Vector2, to: Vector2, color: Color, width: float) -> void:
	var pad: Vector2 = (to - from).normalized()
	draw_line(from - pad, to + pad, Color(0, 0, 0, color.a * 0.55), width + 2.0)
	draw_line(from, to, color, width)


func _dot(at: Vector2, radius: float, color: Color) -> void:
	draw_circle(at, radius + 1.0, Color(0, 0, 0, color.a * 0.55))
	draw_circle(at, radius, color)


func _on_hit_landed(_victim: Character, _amount: float, headshot: bool, killed: bool) -> void:
	_marker_left = MARKER_SEC
	_marker_kill = killed
	_marker_color = HudStyle.DANGER if killed else (HudStyle.HEADSHOT if headshot else Color.WHITE)
	Fx.play_flat(HEADSHOT_SOUND if headshot else HIT_SOUND, -7.0, &"UI")
	if killed:
		Fx.play_flat(KILL_SOUND, -5.0, &"UI")
