class_name Vitals
extends Control
## Health bottom-left, ammo bottom-right.

const MARGIN: float = 28.0
const PANEL_HEIGHT: float = 62.0
const HEALTH_WIDTH: float = 190.0
const AMMO_WIDTH: float = 230.0

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _hud: Hud
var _pulse: float = 0.0
## Everything the picture depends on, as it was drawn last.
var _drawn: Array = []


func bind(hud: Hud) -> void:
	_hud = hud
	hud.character.damaged.connect(func(_a: float, _b: Character, _c: Vector3, _d: bool) -> void: _pulse = 1.0)


func _process(delta: float) -> void:
	_pulse = maxf(0.0, _pulse - delta * 3.0)
	if _hud == null:
		return
	var character: Character = _hud.character
	var weapon: WeaponInstance = character.weapons.current
	var now: Array = [character.alive, character.health, character.team, _pulse]
	if weapon != null:
		now.append_array([weapon.def, weapon.def.magazine_size, weapon.def.infinite_reserve, weapon.magazine, weapon.reserve,
				character.weapons.get_reload_progress() if character.weapons.is_reloading() else -1.0])
	if now != _drawn:
		_drawn = now
		queue_redraw()


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	if _hud == null or not _hud.character.alive:
		return
	_draw_health()
	_draw_ammo()


func _draw_health() -> void:
	var health: float = _hud.character.health
	var low: bool = health <= 25.0
	var accent: Color = HudStyle.DANGER if low else _hud.get_accent()
	var rect: Rect2 = Rect2(MARGIN, size.y - MARGIN - PANEL_HEIGHT, HEALTH_WIDTH, PANEL_HEIGHT)
	HudStyle.draw_panel(self, rect, accent)
	var origin: Vector2 = rect.position
	HudStyle.text(self, origin + Vector2(16, 24), "HEALTH", 13, HudStyle.DIM)
	var color: Color = (HudStyle.DANGER if low else HudStyle.TEXT).lerp(HudStyle.DANGER, _pulse)
	HudStyle.text_right(self, origin + Vector2(176, 44), str(ceili(health)), 42, color)
	var bar: Rect2 = Rect2(origin + Vector2(16, 34), Vector2(72, 8))
	draw_rect(bar, Color(1, 1, 1, 0.1))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * health / Character.MAX_HEALTH, bar.size.y)), accent)


func _draw_ammo() -> void:
	var handler: WeaponHandler = _hud.character.weapons
	var weapon: WeaponInstance = handler.current
	var accent: Color = _hud.get_accent()
	var rect: Rect2 = Rect2(size.x - MARGIN - AMMO_WIDTH, size.y - MARGIN - PANEL_HEIGHT, AMMO_WIDTH, PANEL_HEIGHT)
	if not weapon.def.uses_ammo():
		return
	var low: bool = weapon.magazine <= weapon.def.magazine_size / 5
	HudStyle.draw_panel(self, rect, HudStyle.DANGER if low else accent)
	HudStyle.draw_weapon(self, weapon.def, rect.position + Vector2(48, 34), 64, Color(accent, 0.8))
	HudStyle.text_right(self, rect.position + Vector2(146, 44), str(weapon.magazine), 42, HudStyle.DANGER if low else HudStyle.TEXT)
	var reserve: String = "∞" if weapon.def.infinite_reserve else str(weapon.reserve)
	if not weapon.def.has_reserve():
		reserve = "/ %d" % weapon.def.magazine_size
	HudStyle.text(self, rect.position + Vector2(160, 44), reserve, 22, HudStyle.DIM)
	if handler.is_reloading():
		var width: float = 130.0
		var at: Vector2 = Vector2(size.x * 0.5 - width * 0.5, size.y * 0.5 + 46.0)
		draw_rect(Rect2(at, Vector2(width, 4)), Color(0, 0, 0, 0.5))
		var progress: float = handler.get_reload_progress()
		if weapon.def.reload_per_round:
			progress = (weapon.magazine + progress * weapon.get_next_rounds()) / weapon.def.magazine_size
		draw_rect(Rect2(at, Vector2(width * progress, 4)), Color(accent, 0.9))
