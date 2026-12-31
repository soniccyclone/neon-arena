extends ControllerTestBase
## The levels of the timing display: what each shows, that the bars add up, and that nothing of the HUD is under it.

const VIEW: Vector2 = Vector2(1280, 720)


func _overlay() -> PerfOverlay:
	return app.find_children("*", "PerfOverlay", true, false)[0]


func _play(level: int, sec: float) -> void:
	UserSettings.fps_counter = true
	UserSettings.perf_overlay = level
	await _open_app()
	app.start_match()
	app.session.warmup_left = 0.001
	var until: int = Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame


func _finish() -> void:
	UserSettings.fps_counter = false
	UserSettings.perf_overlay = 0
	await _done()


func _sum(bars: Array[PerfLive.Bar]) -> float:
	var sum: float = 0.0
	for bar: PerfLive.Bar in bars:
		sum += bar.ms
	return sum


func test_levels() -> void:
	if not Perf.is_available():
		check(true, "this build can not")
		return
	await _play(1, 1.5)
	var overlay: PerfOverlay = _overlay()
	var text: String = (overlay.get_node("LiveNumbers") as Label).text
	check(text.contains("bots/bot") and text.contains("this display "), "1: the dearest zones and its own cost: %s" % text)
	check(not overlay._panel.visible, "1: no bars")
	UserSettings.set_value(&"perf_overlay", 2)
	await _frames(3)
	check(overlay._panel.visible and overlay._panel.level == 2, "2: bars")
	var short: float = overlay._panel.get_wanted_size().y
	UserSettings.set_value(&"perf_overlay", 3)
	await _frames(3)
	check(overlay._panel.level == 3 and overlay._panel.get_wanted_size().y > short, "3: and the strip under them")
	await _finish()


## Bars add up to the whole, with one for what has no name.
func test_bars_add_up() -> void:
	if not Perf.is_available():
		check(true, "this build can not")
		return
	await _play(2, 2.5)
	var live: PerfLive = _overlay()._live
	check(live.tick_ms > 0.0 and live.frame_ms > 0.0, "a tick and a frame: %.2f, %.2f" % [live.tick_ms, live.frame_ms])
	check_near(_sum(live.tick_bars), live.tick_ms, live.tick_ms * 0.1, "parts of a tick")
	check_near(_sum(live.frame_bars), live.frame_ms, live.frame_ms * 0.1, "parts of a frame")
	var names: Array = live.tick_bars.map(func(bar: PerfLive.Bar) -> String: return bar.name)
	check(names.has(PerfTree.NO_NAME) and names.has("bots") and names.has("physics engine"), "by name: %s" % [names])
	for bar: PerfLive.Bar in live.tick_bars:
		check(bar.ms > 0.0 or not bar.name in ["bots", "physics engine", "characters, pickups"], "%s takes something" % bar.name)
	await _finish()


## Everything at once at the smallest layout there is: clear of the aim point, the score, the health panel, and readable.
func test_place() -> void:
	if not Perf.is_available():
		check(true, "this build can not")
		return
	await _play(3, 1.5)
	await _frames(3)
	var overlay: PerfOverlay = _overlay()
	var panel: Rect2 = overlay._panel.get_global_rect()
	var label: Rect2 = (overlay.get_node("LiveNumbers") as Label).get_global_rect()
	var counter: Rect2 = (overlay.get_node("FpsCounter") as Label).get_global_rect()
	print("      counter %s, numbers %s, bars %s" % [counter, label, panel])
	check(panel.position.y >= label.end.y and label.position.y >= counter.end.y, "under each other")
	check(panel.end.y < 620.0, "above the health panel: %s" % panel)
	check(maxf(panel.end.x, label.end.x) < VIEW.x * 0.3, "far from the aim point: %s, %s" % [panel, label])
	UserSettings.set_value(&"fps_counter", false)
	var until: int = Time.get_ticks_msec() + 600
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
	panel = overlay._panel.get_global_rect()
	print("      without the counter, bars %s" % panel)
	check(panel.end.y < 620.0, "above the health panel without the counter too, which starts lower: %s" % panel)
	check(PerfPanel.FONT_SIZE >= 12, "letters of 12 at least")
	check(overlay._panel.mouse_filter == Control.MOUSE_FILTER_IGNORE, "takes no clicks")
	await _finish()


func test_strip() -> void:
	var panel: PerfPanel = PerfPanel.new(PerfLive.new())
	panel.frame_budget = 10.0
	for i: int in PerfPanel.FRAMES + 20: # Round the end.
		panel.add_frame(10.0, 2.0)
	panel.add_frame(80.0, 60.0)
	check(panel._at == 21, "runs round: %d" % panel._at)
	check(panel._points[20 * 2 + 1].y == -PerfPanel.GRAPH_HEIGHT, "a long frame reaches the top and no further")
	check(panel._colors[20] == HudStyle.DANGER and panel._colors[19] == PerfPanel.GOOD, "in another colour")
	check(panel._points[22 * 2 + 1].y == 0.0, "a gap before the oldest")
	panel.free()
