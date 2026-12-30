extends Node
## The game as one of the machines of tools/net_test.py: the real App, played by a bot (--autotest), which writes down what it does and
## sees as JSON. Times count from the moment another player is seen. User args, besides those of the game:
##   --probe-out=PATH       the report
##   --probe-restart=SEC    the host starts another match
##   --probe-leave=SEC      back to the menu, as with QUIT TO MENU
##   --probe-quit=SEC       end the program
##   --probe-fps=N          draw at that rate (default 60)
##   --probe-protocol=N     pretend to be another build

const GIVE_UP_SEC: float = 45.0
const LINGER_SEC: float = 0.5

var _app: App
var _report: Dictionary = {"own": [], "seen": {}, "events": [], "seats": [], "ended": ""}
var _since_seen: float = -1.0
var _in_menu: float = 0.0
var _restarted: bool = false
var _last_screen: StringName = &""
var _last_session: int = 0


func _ready() -> void:
	process_physics_priority = 200
	Net.player_joined.connect(func(p: PlayerInfo) -> void: _note("joined " + p.name))
	Net.player_left.connect(func(p: PlayerInfo) -> void: _note("left " + p.name))
	Net.closed.connect(func(reason: String) -> void: _note("closed " + reason))
	_app = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(_app)
	Engine.max_fps = int(_arg("fps", 60))
	Net.me.protocol = _arg("protocol", NetCodec.PROTOCOL)


func _arg(key: String, fallback: float) -> float:
	return CmdArgs.extra["probe-" + key].to_float() if CmdArgs.extra.has("probe-" + key) else fallback


func _note(what: String) -> void:
	_report.events.append([Time.get_unix_time_from_system(), what])


func _physics_process(delta: float) -> void:
	if _app.screen != _last_screen:
		_last_screen = _app.screen
		_note("screen " + _app.screen)
	if Time.get_ticks_msec() > GIVE_UP_SEC * 1000.0:
		_finish("gave up")
	elif _app.screen in [&"main", &"join"]:
		_in_menu += delta
		if _in_menu > LINGER_SEC:
			_finish(String(_app.screen))
	elif _app.session is NetSession:
		_watch(_app.session, delta)


func _watch(session: NetSession, delta: float) -> void:
	var now: float = Time.get_unix_time_from_system()
	if session.get_instance_id() != _last_session: # The loading screen between two matches can be shorter than a tick.
		_last_session = session.get_instance_id()
		_note("new match")
	_report.own.append(_row(now, session.player))
	for c: Character in session.by_seat.values():
		if c.puppet == null:
			continue
		if not _report.seen.has(c.display_name):
			_report.seen[c.display_name] = []
			_note("sees " + c.display_name)
		_report.seen[c.display_name].append(_row(now, c))
		_since_seen = maxf(_since_seen, 0.0)
	_report.name = session.player.display_name
	_report.fps = Engine.get_frames_per_second()
	_report.team = session.player.team
	_report.stats = session.get_stats()
	_report.paused = _report.get("paused", false) or get_tree().paused
	if _since_seen < 0.0:
		return
	_since_seen += delta
	if not _restarted and _since_seen > _arg("restart", INF):
		_restarted = true
		_note("restart")
		_app.do_action(&"restart")
	elif _since_seen > _arg("leave", INF):
		_app.do_action(&"menu")
	elif _since_seen > _arg("quit", INF):
		_finish("quit")


## time, x, y, z, yaw, stance flags, life
func _row(now: float, c: Character) -> Array:
	var flags: int = int(c.alive) | int(c.crouching) << 1 | int(c.sliding) << 2 | int(c.dodging) << 3 | int(c.on_ground) << 4
	return [now, c.global_position.x, c.global_position.y, c.global_position.z, c.yaw, flags]


func _finish(how: String) -> void:
	set_physics_process(false)
	_report.ended = how
	_report.seats = Net.roster.keys()
	var file: FileAccess = FileAccess.open(CmdArgs.extra["probe-out"], FileAccess.WRITE)
	file.store_string(JSON.stringify(_report))
	file.close()
	get_tree().quit()
