class_name SelectorView
extends Control
## Draws the weapon selector row at the top of the screen while `WeaponSelector.is_open`.
## Slots without the highlight are small numbered boxes; the active slot widens and lists its weapons.

const SLOT_COUNT: int = 3
const SMALL: Vector2 = Vector2(74, 48)
const LARGE: Vector2 = Vector2(216, 92)
const GAP: float = 8.0
## Below the match score bar.
const TOP: float = 62.0
const FADE_RATE: float = 14.0

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _hud: Hud
var _alpha: float = 0.0
## Last highlight, kept so the row can fade out after closing.
var _shown: WeaponInstance = null


func bind(hud: Hud) -> void:
	_hud = hud


func _process(delta: float) -> void:
	if _hud == null:
		return
	var selector: WeaponSelector = _hud.controller.selector
	if selector.is_open:
		_shown = selector.highlighted
		_alpha = 1.0
	elif _alpha > 0.0:
		_alpha = maxf(0.0, _alpha - delta * FADE_RATE)
	else:
		return
	modulate.a = _alpha
	queue_redraw()


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	if _hud == null or _shown == null or _alpha <= 0.0:
		return
	var total: float = SMALL.x * (SLOT_COUNT - 1) + LARGE.x + GAP * (SLOT_COUNT - 1)
	var x: float = (size.x - total) * 0.5
	for slot: int in range(1, SLOT_COUNT + 1):
		if slot == _shown.def.slot:
			_draw_active_slot(slot, Vector2(x, TOP))
			x += LARGE.x + GAP
		else:
			_draw_small_slot(slot, Vector2(x, TOP))
			x += SMALL.x + GAP


func _draw_small_slot(slot: int, at: Vector2) -> void:
	var weapons: Array[WeaponInstance] = _hud.character.weapons.get_slot(slot)
	var accent: Color = _hud.get_accent() if not weapons.is_empty() else HudStyle.DIM
	HudStyle.draw_panel(self, Rect2(at, SMALL), accent)
	HudStyle.text(self, at + Vector2(9, 20), str(slot), 15, HudStyle.TEXT)
	if not weapons.is_empty():
		HudStyle.draw_weapon(self, weapons[0].def, at + Vector2(43, 27), 46, _weapon_color(weapons[0], false))


func _draw_active_slot(slot: int, at: Vector2) -> void:
	for weapon: WeaponInstance in _hud.character.weapons.get_slot(slot):
		var active: bool = weapon == _shown
		var box: Vector2 = LARGE if active else Vector2(LARGE.x, SMALL.y)
		HudStyle.draw_panel(self, Rect2(at, box), _hud.get_accent(), active)
		if active:
			HudStyle.draw_weapon(self, weapon.def, at + Vector2(LARGE.x * 0.5 + 6, 38), 118, _weapon_color(weapon, true))
			HudStyle.text_centered(self, at + Vector2(LARGE.x * 0.5, 82), weapon.def.display_name, 16, HudStyle.TEXT)
		else:
			HudStyle.text(self, at + Vector2(30, 30), weapon.def.display_name, 15, _weapon_color(weapon, false))
		HudStyle.text(self, at + Vector2(10, 21), str(slot), 16, HudStyle.TEXT)
		at.y += box.y + 5.0


func _weapon_color(weapon: WeaponInstance, active: bool) -> Color:
	if weapon.is_depleted():
		return Color(HudStyle.DANGER, 0.8)
	return _hud.get_accent().lerp(Color.WHITE, 0.35) if active else Color(_hud.get_accent(), 0.7)
