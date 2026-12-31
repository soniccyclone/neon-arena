class_name PerfPanel
extends Control
## The budget bars and the strip of recent frames of `PerfOverlay`, levels 2 and 3. Ours, after the idea of the budget panel of the Source engine: a bar for
## each group against what there is to spend, and one for what nobody has a name for.

const WIDTH: float = 300.0
const ROW: float = 15.0
const FONT_SIZE: int = 12
const NAME_WIDTH: float = 122.0
const NUMBER_WIDTH: float = 34.0
const GRAPH_HEIGHT: float = 60.0
## Frames in the strip, one pixel each. The newest is where the gap is, which runs round.
const FRAMES: int = 288
const GAP: int = 6
## The strip ends here, ms; longer frames reach the top in the colour of danger.
const GRAPH_MS: float = 50.0
const PAD: float = 6.0

const BAR: Color = Color(0.25, 0.75, 1.0, 0.85)
const NO_NAME: Color = Color(1.0, 0.72, 0.2, 0.9)
const IDLE: Color = Color(1.0, 1.0, 1.0, 0.18)
const GOOD: Color = Color(0.35, 0.9, 0.55, 0.9)
const TICKS: Color = Color(0.25, 0.55, 1.0, 1.0)

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

var live: PerfLive
## 2: bars, 3: and the strip.
var level: int = 0
var frame_budget: float = 1000.0 / 60.0
var gpu_ms: float = 0.0

var _at: int = 0
var _points: PackedVector2Array = []
var _colors: PackedColorArray = []
var _tick_points: PackedVector2Array = []


func _init(of: PerfLive) -> void:
	live = of
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_points.resize(FRAMES * 2)
	_tick_points.resize(FRAMES * 2)
	_colors.resize(FRAMES)
	clear()


func clear() -> void:
	_at = 0
	_points.fill(Vector2.ZERO)
	_tick_points.fill(Vector2.ZERO)
	_colors.fill(GOOD)


## The size for `level`.
func get_wanted_size() -> Vector2:
	var rows: int = PerfLive.TICK_GROUPS.size() + PerfLive.FRAME_GROUPS.size() + 6
	return Vector2(WIDTH, rows * ROW + 2.0 * PAD + (GRAPH_HEIGHT + ROW + PAD if level >= 3 else 0.0))


## One frame more in the strip.
func add_frame(ms: float, ticks_ms: float) -> void:
	var x: float = _at + 0.5
	var height: float = GRAPH_HEIGHT / GRAPH_MS
	_points[_at * 2] = Vector2(x, 0.0)
	_points[_at * 2 + 1] = Vector2(x, -minf(ms, GRAPH_MS) * height)
	_tick_points[_at * 2] = Vector2(x, 0.0)
	_tick_points[_at * 2 + 1] = Vector2(x, -minf(ticks_ms, GRAPH_MS) * height)
	_colors[_at] = HudStyle.DANGER if ms > 2.0 * frame_budget else (NO_NAME if ms > 1.2 * frame_budget else GOOD)
	_at = (_at + 1) % FRAMES
	for i: int in GAP: # What is gone from here is older than all the rest.
		var gone: int = (_at + i) % FRAMES
		_points[gone * 2 + 1] = _points[gone * 2]
		_tick_points[gone * 2 + 1] = _tick_points[gone * 2]


func _draw() -> void:
	if perf_on: perf_core.enter(PerfZones.Id.DISPLAY)
	_paint()
	if perf_on: perf_core.leave()


func _paint() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.01, 0.02, 0.45))
	var y: float = PAD
	y = _paint_bars(y, "TICK", live.tick_ms, 1000.0 / Engine.physics_ticks_per_second, live.tick_bars)
	y = _paint_bars(y, "FRAME", live.frame_ms, frame_budget, live.frame_bars)
	if gpu_ms > 0.0:
		_paint_bar(y, "graphics card", gpu_ms, 0.0, frame_budget, BAR)
	y += ROW
	if level >= 3:
		_paint_strip(y + PAD)


## What it takes of its budget, then the parts.
func _paint_bars(y: float, title: String, ms: float, budget: float, bars: Array[PerfLive.Bar]) -> float:
	_write(Vector2(PAD, y + 11.0), "%s  %.2f of %.1f ms" % [title, ms, budget], HudStyle.DANGER if ms > budget * 1.05 else HudStyle.TEXT)
	y += ROW
	for bar: PerfLive.Bar in bars:
		_paint_bar(y, bar.name, bar.ms, bar.peak, budget, IDLE if bar.idle else (NO_NAME if bar.name == PerfTree.NO_NAME else BAR))
		y += ROW
	return y


func _paint_bar(y: float, title: String, ms: float, peak: float, budget: float, color: Color) -> void:
	_write(Vector2(PAD, y + 11.0), title, HudStyle.DIM)
	var from: float = PAD + NAME_WIDTH
	var width: float = WIDTH - from - NUMBER_WIDTH - PAD
	draw_rect(Rect2(from, y + 3.0, width, ROW - 6.0), Color(1.0, 1.0, 1.0, 0.07))
	draw_rect(Rect2(from, y + 3.0, width * clampf(ms / budget, 0.0, 1.0), ROW - 6.0), color)
	if peak > 0.0:
		draw_rect(Rect2(from + width * clampf(peak / budget, 0.0, 1.0) - 1.0, y + 1.0, 2.0, ROW - 2.0), HudStyle.TEXT)
	_write(Vector2(WIDTH - NUMBER_WIDTH, y + 11.0), "%.2f" % ms, HudStyle.TEXT)


func _paint_strip(y: float) -> void:
	_write(Vector2(PAD, y + 11.0), "LAST %d FRAMES, to %.0f ms; blue: ticks" % [FRAMES, GRAPH_MS], HudStyle.DIM)
	var ground: float = y + ROW + GRAPH_HEIGHT
	for lines: int in [1, 2]:
		var line: float = ground - lines * frame_budget * GRAPH_HEIGHT / GRAPH_MS
		if line > y + ROW:
			draw_line(Vector2(PAD, line), Vector2(PAD + FRAMES, line), Color(1.0, 1.0, 1.0, 0.25))
	draw_set_transform(Vector2(PAD, ground))
	draw_multiline_colors(_points, _colors, 1.0)
	draw_multiline(_tick_points, TICKS, 1.0)
	draw_set_transform(Vector2.ZERO)


func _write(at: Vector2, value: String, color: Color) -> void:
	draw_string(HudStyle.FONT, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
