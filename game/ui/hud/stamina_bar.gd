class_name StaminaBar
extends Control
## Bottom centre, between health and ammo. Shown only while stamina is not full; red and flashing
## while the player is out of breath, with a notch where sprinting becomes possible again.

const PANEL_SIZE: Vector2 = Vector2(240, 30)
const BAR: Rect2 = Rect2(82, 11, 144, 8)
const FADE_IN_SEC: float = 0.1
const FADE_OUT_SEC: float = 0.5
const FLASHES_PER_SEC: float = 3.0

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _hud: Hud
var _flash: float = 0.0


func bind(hud: Hud) -> void:
	_hud = hud
	modulate.a = 0.0
	hud.character.stamina.exhausted_changed.connect(func(_exhausted: bool) -> void: _flash = 0.0)


static func get_panel_rect(view: Vector2) -> Rect2:
	return Rect2(Vector2((view.x - PANEL_SIZE.x) * 0.5, view.y - Vitals.MARGIN - PANEL_SIZE.y), PANEL_SIZE)


func _process(delta: float) -> void:
	if _hud == null:
		return
	_flash = fposmod(_flash + delta * FLASHES_PER_SEC, 1.0)
	var character: Character = _hud.character
	if not character.alive:
		modulate.a = 0.0
	elif character.stamina.get_fraction() < 1.0:
		modulate.a = move_toward(modulate.a, 1.0, delta / FADE_IN_SEC)
	else:
		modulate.a = move_toward(modulate.a, 0.0, delta / FADE_OUT_SEC)
	if modulate.a > 0.0:
		queue_redraw()


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	if _hud == null or modulate.a <= 0.0:
		return
	var stamina: CharacterStamina = _hud.character.stamina
	var rect: Rect2 = get_panel_rect(size)
	var accent: Color = HudStyle.DANGER if stamina.exhausted else _hud.get_accent()
	HudStyle.draw_panel(self, rect, accent)
	# Starts bright, so the flash begins the moment the player runs dry.
	var bright: float = 0.5 + 0.5 * cos(_flash * TAU) if stamina.exhausted else 0.0
	HudStyle.text(self, rect.position + Vector2(14, 20), "STAMINA", 13,
			HudStyle.DIM.lerp(HudStyle.DANGER, 0.4 + 0.6 * bright) if stamina.exhausted else HudStyle.DIM)
	var bar: Rect2 = Rect2(rect.position + BAR.position, BAR.size)
	draw_rect(bar, Color(1, 1, 1, 0.1).lerp(Color(HudStyle.DANGER, 0.6), bright))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * stamina.get_fraction(), bar.size.y)), accent)
	if stamina.exhausted:
		var tuning: MovementTuning = _hud.character.tuning
		var notch: float = bar.position.x + bar.size.x * tuning.stamina_recover_min / tuning.stamina_max
		draw_rect(Rect2(notch - 1.0, bar.position.y - 3.0, 2.0, bar.size.y + 6.0), HudStyle.TEXT)
