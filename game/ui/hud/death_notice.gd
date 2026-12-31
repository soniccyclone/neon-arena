class_name DeathNotice
extends Control
## "Eliminated by ..." line with a respawn countdown while the player is dead.

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _hud: Hud
var _message: String = ""
var _color: Color = Color.WHITE
var _respawn_in: float = 0.0


func bind(hud: Hud) -> void:
	_hud = hud
	hud.character.died.connect(_on_died)
	hud.character.respawned.connect(queue_redraw)


func _process(delta: float) -> void:
	if _hud != null and not _hud.character.alive:
		_respawn_in = maxf(0.0, _respawn_in - delta)
		queue_redraw()


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	if _hud == null or _hud.character.alive:
		return
	var at: Vector2 = Vector2(size.x * 0.5, size.y * 0.7)
	HudStyle.draw_panel(self, Rect2(at - Vector2(210, 34), Vector2(420, 72)), _color)
	HudStyle.text_centered(self, at, _message, 22, HudStyle.TEXT)
	if Game.state != Game.MatchState.ENDED:
		HudStyle.text_centered(self, at + Vector2(0, 26), "Respawn in %.1f" % _respawn_in, 15, HudStyle.DIM)


func _on_died(killer: Character, weapon_id: StringName, headshot: bool) -> void:
	_respawn_in = Game.config.respawn_delay_sec
	if killer == null or killer == _hud.character:
		_message = "You fell into the sea" if weapon_id == &"sea" else "You died"
		_color = HudStyle.DANGER
	else:
		_message = "Eliminated by %s%s" % [killer.display_name, " (headshot)" if headshot else ""]
		_color = Game.team_color(killer.team)
