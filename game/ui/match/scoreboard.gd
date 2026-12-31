class_name Scoreboard
extends Control
## Both teams side by side. Used for hold-Tab and on the results screen (`compact`).

const WIDTH: float = 560.0
const GAP: float = 16.0
const ROW: float = 28.0
const HEADER: float = 66.0
## Right edges of the K, D and HS columns, from the panel's right edge.
const COLUMNS: Array[float] = [132.0, 80.0, 20.0]

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

## Draw from the top of the control and without the dimmed backdrop.
var embedded: bool = false
var _session: MatchSession


func _init(session: MatchSession, is_embedded: bool = false) -> void:
	_session = session
	embedded = is_embedded
	if embedded:
		custom_minimum_size = Vector2(WIDTH * 2.0 + GAP, HEADER + ROW * 8 + 10)


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	var rows: Array[Array] = [_session.get_rows(0), _session.get_rows(1)]
	var height: float = HEADER + ROW * maxi(rows[0].size(), rows[1].size()) + 10.0
	var left: float = (size.x - WIDTH * 2.0 - GAP) * 0.5
	var top: float = 0.0 if embedded else maxf(70.0, (size.y - height) * 0.5)
	if not embedded:
		draw_rect(Rect2(left - 12, top - 12, WIDTH * 2.0 + GAP + 24, height + 24), Color(0.01, 0.015, 0.03, 0.82))
	for team: int in 2:
		_draw_team(team, rows[team], Rect2(left + team * (WIDTH + GAP), top, WIDTH, height))


func _draw_team(team: int, rows: Array, rect: Rect2) -> void:
	var color: Color = Game.team_color(team)
	HudStyle.draw_panel(self, rect, color)
	var at: Vector2 = rect.position
	var right: float = rect.end.x
	HudStyle.text(self, at + Vector2(16, 34), Game.TEAM_NAMES[team], 26, color)
	HudStyle.text_right(self, Vector2(right - 16, at.y + 34), str(Game.scores[team]), 30, HudStyle.TEXT)
	HudStyle.text(self, at + Vector2(16, 58), "PLAYER", 12, HudStyle.DIM)
	var titles: Array[String] = ["K", "D", "HS"]
	for i: int in 3:
		HudStyle.text_right(self, Vector2(right - COLUMNS[i], at.y + 58), titles[i], 12, HudStyle.DIM)
	var y: float = at.y + HEADER
	for row: Dictionary in rows:
		if row.you:
			draw_rect(Rect2(at.x + 6, y, rect.size.x - 12, ROW - 2), Color(color, 0.24))
			draw_rect(Rect2(at.x + 6, y, rect.size.x - 12, ROW - 2), Color(color, 0.9), false, 1.0)
		var text_color: Color = HudStyle.TEXT if row.alive else HudStyle.DIM
		var baseline: float = y + 19
		HudStyle.text(self, Vector2(at.x + 16, baseline), row.name, 17, text_color)
		if row.bot:
			HudStyle.text(self, Vector2(at.x + 24 + HudStyle.text_width(row.name, 17), baseline), "BOT", 11, HudStyle.DIM)
		if not row.alive:
			HudStyle.text_right(self, Vector2(right - 180, baseline), "DOWN", 11, HudStyle.DANGER)
		var values: Array[int] = [row.kills, row.deaths, row.headshots]
		for i: int in 3:
			HudStyle.text_right(self, Vector2(right - COLUMNS[i], baseline), str(values[i]), 17, text_color)
		y += ROW
