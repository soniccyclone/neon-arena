class_name PickupNotice
extends Control
## Panel above the ammo for a moment after taking a weapon ("SNIPER RIFLE") or rounds ("+24") from the ground.

const SHOW_SEC: float = 2.5
const FADE_SEC: float = 0.4
const PANEL: Vector2 = Vector2(230, 58)
## Above the ammo panel of `Vitals`.
const BOTTOM: float = 102.0

var text: String = ""
var detail: String = ""

var _hud: Hud
var _def: WeaponDef
var _left: float = 0.0


func bind(hud: Hud) -> void:
	_hud = hud
	hud.character.weapon_picked_up.connect(func(w: WeaponInstance) -> void:
		_show(w.def, w.def.display_name, "%d %s" % [w.get_rounds(), "ROUNDS" if w.def.kind == WeaponDef.Kind.HITSCAN else "CHARGES"] if w.def.uses_ammo() else ""))
	hud.character.ammo_picked_up.connect(func(w: WeaponInstance, rounds: int) -> void:
		_show(w.def, "+%d" % rounds, w.def.display_name))
	hud.character.weapon_refused.connect(func(_w: WeaponInstance) -> void: _left = minf(_left, 0.01))
	hud.character.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: _left = minf(_left, 0.01))


func is_showing() -> bool:
	return _left > 0.0


func _process(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		queue_redraw()


func _draw() -> void:
	if _left <= 0.0:
		return
	modulate.a = clampf(_left / FADE_SEC, 0.0, 1.0)
	var rect: Rect2 = Rect2(size.x - Vitals.MARGIN - PANEL.x, size.y - BOTTOM - PANEL.y, PANEL.x, PANEL.y)
	HudStyle.draw_panel(self, rect, _hud.get_accent(), true)
	HudStyle.draw_weapon(self, _def, rect.position + Vector2(48, 28), 68, _hud.get_accent().lerp(Color.WHITE, 0.35))
	HudStyle.text(self, rect.position + Vector2(94, 26), text, 16, HudStyle.TEXT)
	HudStyle.text(self, rect.position + Vector2(94, 45), detail, 13, HudStyle.DIM)


func _show(def: WeaponDef, headline: String, below: String) -> void:
	_def = def
	text = headline
	detail = below
	_left = SHOW_SEC
