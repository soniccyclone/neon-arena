class_name ScoreBar
extends Control
## Team scores and clock at the top centre (the weapon selector sits below it), the "n remaining"
## notices and the warm-up countdown.

const TOP: float = 8.0
const HEIGHT: float = 46.0
const SIDE: float = 132.0
const MIDDLE: float = 124.0
const NOTICE_Y: float = 196.0
const NOTICE_SEC: float = 3.0
const KILL_MARKS: Array[int] = [10, 5, 1]

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var notice: String = ""
var _notice_left: float = 0.0
var _notice_color: Color = HudStyle.TEXT
var _session: MatchSession
var _last_time: float = -1.0
## Everything the picture depends on, as it was drawn last.
var _drawn: Array = []


func _init(session: MatchSession) -> void:
	_session = session


func _ready() -> void:
	Game.score_changed.connect(_on_score_changed)


static func format_time(seconds: float) -> String:
	var total: int = maxi(0, ceili(seconds))
	@warning_ignore("integer_division")
	return "%d:%02d" % [total / 60, total % 60]


func show_notice(value: String, color: Color = HudStyle.TEXT) -> void:
	notice = value
	_notice_color = color
	_notice_left = NOTICE_SEC


func _process(delta: float) -> void:
	_notice_left = maxf(0.0, _notice_left - delta)
	if Game.state == Game.MatchState.PLAYING and Game.config.time_limit_sec > 0.0:
		if _crossed(60.0):
			show_notice("1 MINUTE REMAINING", HudStyle.HEADSHOT)
			AudioHook.stinger(&"one_minute")
		elif _crossed(10.0):
			show_notice("10 SECONDS", HudStyle.DANGER)
		_last_time = Game.time_left
	var now: Array = [ceili(_get_clock()), _is_low(), Game.scores[0], Game.scores[1], Game.config.kill_limit,
			_session.player.team if _session.player != null else -1, notice, _notice_color, _get_notice_alpha(), ceili(_session.warmup_left)]
	if now != _drawn:
		_drawn = now
		queue_redraw()


func _crossed(mark: float) -> bool:
	return Game.config.time_limit_sec > mark and _last_time > mark and Game.time_left <= mark


## Counts down, or up in a match without a time limit.
func _get_clock() -> float:
	if Game.config.time_limit_sec <= 0.0:
		return Game.time_elapsed
	return Game.time_left if Game.state != Game.MatchState.IDLE else Game.config.time_limit_sec


func _is_low() -> bool:
	return Game.config.time_limit_sec > 0.0 and _get_clock() <= 60.0


func _get_notice_alpha() -> float:
	return clampf(_notice_left * 2.0, 0.0, 1.0)


func _on_score_changed(team: int, score: int) -> void:
	var left: int = Game.config.kill_limit - score
	# Announce each mark once, for whichever team gets there first.
	if score > 0 and KILL_MARKS.has(left) and Game.scores[1 - team] < score:
		show_notice("%s: %d KILL%s REMAINING" % [Game.TEAM_NAMES[team], left, "" if left == 1 else "S"],
				Game.team_color(team))


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	var middle: Rect2 = Rect2(size.x * 0.5 - MIDDLE * 0.5, TOP, MIDDLE, HEIGHT)
	_draw_team(0, Rect2(middle.position.x - SIDE - 4.0, TOP, SIDE, HEIGHT))
	_draw_team(1, Rect2(middle.end.x + 4.0, TOP, SIDE, HEIGHT))
	HudStyle.draw_panel(self, middle, HudStyle.TEXT)
	HudStyle.text_centered(self, Vector2(size.x * 0.5, TOP + 25), format_time(_get_clock()), 24, HudStyle.DANGER if _is_low() else HudStyle.TEXT)
	HudStyle.text_centered(self, Vector2(size.x * 0.5, TOP + 41), "FIRST TO %d" % Game.config.kill_limit, 12, HudStyle.DIM)
	if _notice_left > 0.0:
		HudStyle.text_centered(self, Vector2(size.x * 0.5, NOTICE_Y), notice, 28, Color(_notice_color, _get_notice_alpha()))
	if _session.warmup_left > 0.0:
		HudStyle.text_centered(self, Vector2(size.x * 0.5, size.y * 0.36), "GET READY", 26, HudStyle.DIM)
		HudStyle.text_centered(self, Vector2(size.x * 0.5, size.y * 0.36 + 90),
				str(ceili(_session.warmup_left)), 96, Game.team_color(_session.player.team))


func _draw_team(team: int, rect: Rect2) -> void:
	var color: Color = Game.team_color(team)
	var own: bool = _session.player != null and _session.player.team == team
	HudStyle.draw_panel(self, rect, color, own)
	var name_x: float = rect.position.x + 12.0 if team == 0 else rect.end.x - 12.0 - HudStyle.text_width(Game.TEAM_NAMES[team], 15)
	HudStyle.text(self, Vector2(name_x, rect.position.y + 29), Game.TEAM_NAMES[team], 15, color)
	if team == 0:
		HudStyle.text_right(self, Vector2(rect.end.x - 12.0, rect.position.y + 34), str(Game.scores[team]), 32, HudStyle.TEXT)
	else:
		HudStyle.text(self, Vector2(rect.position.x + 12.0, rect.position.y + 34), str(Game.scores[team]), 32, HudStyle.TEXT)
