class_name DeathOverlay
extends Control
## Who eliminated the player, with what, and when they return. Replaces the HUD's plain notice.

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var message: String = ""
var detail: String = ""
var _color: Color = HudStyle.DANGER
var _session: MatchSession


func _init(session: MatchSession) -> void:
	_session = session


func _ready() -> void:
	_session.player.died.connect(_on_died)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	if _session.player.alive:
		return
	var at: Vector2 = Vector2(size.x * 0.5, size.y * 0.68)
	var width: float = maxf(440.0, HudStyle.text_width(message, 24) + 60.0)
	HudStyle.draw_panel(self, Rect2(at - Vector2(width * 0.5, 36), Vector2(width, 108)), _color, true)
	HudStyle.text_centered(self, at, message, 24, HudStyle.TEXT)
	HudStyle.text_centered(self, at + Vector2(0, 28), detail, 17, _color)
	HudStyle.text_centered(self, at + Vector2(0, 56),
			"Respawn in %.1f" % _session.get_respawn_left(_session.player), 15, HudStyle.DIM)


func _on_died(killer: Character, weapon_id: StringName, headshot: bool) -> void:
	if killer == null or killer == _session.player:
		message = "You fell into the sea" if weapon_id == &"sea" else "You died"
		detail = ""
		_color = HudStyle.DANGER
		return
	var weapon: WeaponDef = WeaponDef.find(weapon_id)
	message = "Eliminated by %s" % killer.display_name
	detail = "%s%s" % [weapon.display_name if weapon != null else String(weapon_id),
			"  -  HEADSHOT" if headshot else ""]
	_color = Game.team_color(killer.team)
