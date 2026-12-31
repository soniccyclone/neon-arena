class_name KillFeed
extends Control
## Top-right list of recent kills, fed by `Game.kill_reported`, and in a net match of who came and went (`add_note`).

const LIFE_SEC: float = 6.0
const FADE_SEC: float = 0.6
const MAX_ROWS: int = 6
const ROW_HEIGHT: float = 30.0
const FONT_SIZE: int = 17
const ICON_WIDTH: float = 44.0

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var _hud: Hud
## Entries: {note, color, left} or {killer, killer_team, victim, victim_team, def, sea, headshot, mine, left}
var _rows: Array[Dictionary] = []


func _ready() -> void:
	Game.kill_reported.connect(_on_kill_reported)


func bind(hud: Hud) -> void:
	_hud = hud


func _process(delta: float) -> void:
	if _rows.is_empty():
		return
	var fading: bool = false
	for row: Dictionary in _rows:
		row.left -= delta
		fading = fading or row.left < FADE_SEC
	if fading: # Until then it looks the same in every frame.
		_rows = _rows.filter(func(row: Dictionary) -> bool: return row.left > 0.0)
		queue_redraw()


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DRAW_HUD)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	var y: float = 24.0
	for row: Dictionary in _rows:
		_draw_row(row, y, clampf(row.left / FADE_SEC, 0.0, 1.0))
		y += ROW_HEIGHT + 5.0


func _draw_row(row: Dictionary, y: float, alpha: float) -> void:
	if row.has("note"):
		var note: Rect2 = Rect2(size.x - 52.0 - HudStyle.text_width(row.note, FONT_SIZE), y, HudStyle.text_width(row.note, FONT_SIZE) + 24.0, ROW_HEIGHT)
		draw_rect(note, Color(HudStyle.PANEL, HudStyle.PANEL.a * alpha))
		HudStyle.text(self, note.position + Vector2(12.0, 21.0), row.note, FONT_SIZE, Color(row.color, alpha))
		return
	var killer_width: float = HudStyle.text_width(row.killer, FONT_SIZE)
	var victim_width: float = HudStyle.text_width(row.victim, FONT_SIZE)
	var middle: float = ICON_WIDTH + 24.0 + (20.0 if row.headshot else 0.0)
	var width: float = killer_width + victim_width + middle + 24.0
	var rect: Rect2 = Rect2(size.x - 28.0 - width, y, width, ROW_HEIGHT)
	draw_rect(rect, Color(HudStyle.PANEL, HudStyle.PANEL.a * alpha))
	if row.mine:
		draw_rect(rect, Color(Game.team_color(row.killer_team), 0.8 * alpha), false, 1.5)
	var baseline: float = y + 21.0
	var x: float = rect.position.x + 12.0
	HudStyle.text(self, Vector2(x, baseline), row.killer, FONT_SIZE, Color(Game.team_color(row.killer_team), alpha))
	x += killer_width + 12.0
	var icon_color: Color = Color(HudStyle.TEXT, alpha)
	var center: Vector2 = Vector2(x + ICON_WIDTH * 0.5, y + ROW_HEIGHT * 0.5)
	if row.def != null:
		HudStyle.draw_weapon(self, row.def, center, ICON_WIDTH, icon_color)
	elif row.sea:
		_draw_waves(center, icon_color)
	else:
		HudStyle.text_centered(self, Vector2(center.x, baseline), "×", FONT_SIZE + 4, icon_color)
	x += ICON_WIDTH
	if row.headshot:
		var mark: Vector2 = Vector2(x + 12.0, center.y)
		draw_arc(mark, 6.0, 0.0, TAU, 20, Color(HudStyle.HEADSHOT, alpha), 2.0, true)
		draw_circle(mark, 2.0, Color(HudStyle.HEADSHOT, alpha))
		x += 20.0
	x += 12.0
	HudStyle.text(self, Vector2(x, baseline), row.victim, FONT_SIZE, Color(Game.team_color(row.victim_team), alpha))


## The mark of those who fell into the sea by themselves.
func _draw_waves(center: Vector2, color: Color) -> void:
	for line: int in 2:
		var points: PackedVector2Array = []
		for i: int in 17:
			points.append(center + Vector2(-16.0 + i * 2.0, -4.0 + line * 8.0 + sin(i * PI / 4.0) * 2.5))
		draw_polyline(points, color, 2.0, true)


func _on_kill_reported(killer: Character, victim: Character, weapon_id: StringName, headshot: bool) -> void:
	var suicide: bool = killer == null or killer == victim
	_rows.append({
		"killer": "" if suicide else killer.display_name,
		"killer_team": victim.team if suicide else killer.team,
		"victim": victim.display_name,
		"victim_team": victim.team,
		"def": WeaponDef.find(weapon_id) if killer != null else null, # They may no longer carry it.
		"sea": killer == null and weapon_id == &"sea",
		"headshot": headshot,
		"mine": _hud != null and (killer == _hud.character or victim == _hud.character),
		"left": LIFE_SEC,
	})
	_trim()


## A line of its own that is no kill.
func add_note(text: String, color: Color) -> void:
	_rows.append({"note": text, "color": color, "left": LIFE_SEC})
	_trim()


func _trim() -> void:
	while _rows.size() > MAX_ROWS:
		_rows.pop_front()
	queue_redraw()
