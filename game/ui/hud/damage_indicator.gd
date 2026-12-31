class_name DamageIndicator
extends Control
## Red wedges around the crosshair pointing at whoever hurt the player, plus an edge flash.

const LIFE_SEC: float = 1.1
const RADIUS: float = 150.0

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _hud: Hud
## Entries: {from: Vector3, left: float, strength: float}
var _hits: Array[Dictionary] = []
var _flash: float = 0.0


func bind(hud: Hud) -> void:
	_hud = hud
	hud.character.damaged.connect(_on_damaged)
	hud.character.respawned.connect(func() -> void: _hits.clear())


func _process(delta: float) -> void:
	if _hits.is_empty() and _flash <= 0.0:
		return
	_flash = maxf(0.0, _flash - delta * 2.6)
	for hit: Dictionary in _hits:
		hit.left -= delta
	_hits = _hits.filter(func(hit: Dictionary) -> bool: return hit.left > 0.0)
	queue_redraw()


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	if _hud == null:
		return
	if _flash > 0.0:
		_draw_edges(Color(HudStyle.DANGER, _flash * 0.35))
	var camera: Transform3D = _hud.controller.camera.global_transform
	for hit: Dictionary in _hits:
		var local: Vector3 = camera.affine_inverse() * (hit.from as Vector3)
		_draw_wedge(atan2(local.x, -local.z), hit.strength, minf(1.0, hit.left / LIFE_SEC * 1.6))


## `angle`: 0 = ahead (top of the ring), clockwise.
func _draw_wedge(angle: float, strength: float, alpha: float) -> void:
	var center: Vector2 = size * 0.5
	var half: float = deg_to_rad(lerpf(11.0, 24.0, strength))
	var points: PackedVector2Array = PackedVector2Array()
	for i: int in 13:
		var w: float = float(i) / 12.0
		points.append(center + Vector2.UP.rotated(angle + lerpf(-half, half, w)) * RADIUS)
	for i: int in 13:
		var w: float = float(12 - i) / 12.0
		var thickness: float = 2.0 + lerpf(8.0, 16.0, strength) * sin(PI * w)
		points.append(center + Vector2.UP.rotated(angle + lerpf(-half, half, w)) * (RADIUS + thickness))
	draw_colored_polygon(points, Color(HudStyle.DANGER, alpha * 0.85))


func _draw_edges(color: Color) -> void:
	var clear: Color = Color(color, 0.0)
	var depth: float = size.y * 0.16
	var inner: Rect2 = Rect2(Vector2.ZERO, size).grow(-depth)
	var o: Array[Vector2] = [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	var n: Array[Vector2] = [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	for i: int in 4:
		var j: int = (i + 1) % 4
		draw_polygon(PackedVector2Array([o[i], o[j], n[j], n[i]]), PackedColorArray([color, color, clear, clear]))


func _on_damaged(amount: float, attacker: Character, from_position: Vector3, _headshot: bool) -> void:
	_flash = 1.0
	if attacker != null:
		_hits.append({"from": from_position, "left": LIFE_SEC, "strength": clampf(amount / 50.0, 0.0, 1.0)})
		if _hits.size() > 8:
			_hits.pop_front()
	queue_redraw()
