extends Node
## The game as one of the machines of tools/net_test.py and tools/lan_test.py: the real App, played by a bot (--autotest), which writes down what it does and
## sees as JSON. Times count from the moment another player is seen. User args, besides those of the game:
##   --probe-out=PATH       the report
##   --probe-restart=SEC    the host starts another match
##   --probe-leave=SEC      back to the menu, as with QUIT TO MENU
##   --probe-quit=SEC       end the program
##   --probe-fps=N          draw at that rate (default 60)
##   --probe-protocol=N     pretend to be another build
##   --probe-fight          write down every hit, death and shot too, and stop on the results. The host lets both teams start close together
##                          and return after a second
##   --probe-browse         open JOIN and join the match of the host called Host from the list (with --scripted)
##   --probe-watch          stay on JOIN, write down the list, and end once Host's match has been on it and is gone (with --scripted)
##   --probe-menu           open the pause menu at once and leave it open (with --scripted instead of --autotest: nobody plays)

const GIVE_UP_SEC: float = 45.0
const LINGER_SEC: float = 0.5
## On the results. The host stays longer, or the others would be sent to the menu.
const RESULTS_SEC: Array[float] = [1.0, 2.5]

var _app: App
var _report: Dictionary = {"own": [], "seen": {}, "events": [], "seats": [], "ended": "",
		"hits": [], "kills": [], "own_deaths": [], "shots": {}, "confirmed_ms": []}
var _since_seen: float = -1.0
var _in_menu: float = 0.0
var _restarted: bool = false
var _last_screen: StringName = &""
var _last_session: int = 0
var _on_results: float = 0.0
var _claimed_at: float = -1.0
## --probe-browse, --probe-watch: when JOIN was opened, and the list as it was last.
var _opened_at: float = -1.0
var _listed: String = ""
var _picked: bool = false


func _ready() -> void:
	process_physics_priority = 200
	Net.player_joined.connect(func(p: PlayerInfo) -> void: _note("joined " + p.name))
	Net.player_left.connect(func(p: PlayerInfo) -> void: _note("left " + p.name))
	Net.closed.connect(func(reason: String) -> void: _note("closed " + reason))
	if CmdArgs.extra.has("probe-fight"):
		Game.character_registered.connect(_listen, CONNECT_DEFERRED)
		Game.kill_reported.connect(func(killer: Character, victim: Character, weapon: StringName, headshot: bool) -> void:
			_report.kills.append([killer.display_name if killer != null else "", victim.display_name, weapon, headshot]))
		Game.damage_claimed.connect(func(_v: Character, _a: float, _by: Character, _w: StringName, _h: bool) -> void:
			_claimed_at = Time.get_ticks_usec() / 1000.0)
	_app = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(_app)
	Engine.max_fps = int(_arg("fps", 60))
	Net.me.protocol = _arg("protocol", NetCodec.PROTOCOL)


func _arg(key: String, fallback: float) -> float:
	return CmdArgs.extra["probe-" + key].to_float() if CmdArgs.extra.has("probe-" + key) else fallback


func _listen(c: Character) -> void:
	if not is_instance_valid(c):
		return
	c.damaged.connect(func(amount: float, by: Character, _from: Vector3, headshot: bool) -> void:
		_report.hits.append([c.display_name, by.display_name if by != null else "", snappedf(amount, 0.01), snappedf(c.health, 0.01), headshot]))
	c.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void:
		_report.shots[c.display_name] = _report.shots.get(c.display_name, 0) + 1)
	c.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void:
		if c.puppet == null:
			_report.own_deaths.append([c.life, _app.screen]))
	c.hit_landed.connect(func(_v: Character, _a: float, _h: bool, _k: bool) -> void:
		if c.puppet == null and _claimed_at >= 0.0:
			_report.confirmed_ms.append(Time.get_ticks_usec() / 1000.0 - _claimed_at)
			_claimed_at = -1.0)


## Shoots at the nearest enemy it sees, always. The real bots would first have to find each other.
class Gladiator extends Node:
	var _age: float = 0.0

	func _init() -> void:
		process_physics_priority = -10

	func _physics_process(delta: float) -> void:
		_age += delta
		var c: Character = get_parent() as Character
		if not c.alive:
			return
		c.intent.clear()
		c.intent.yaw = c.yaw
		var nearest: Character = null
		for enemy: Character in Game.get_living_enemies(c.team):
			if c.has_line_of_sight(enemy.get_aim_point()) and (nearest == null
					or enemy.global_position.distance_to(c.global_position) < nearest.global_position.distance_to(c.global_position)):
				nearest = enemy
		if nearest == null or Game.state != Game.MatchState.PLAYING:
			return
		c.intent.look_at_point(c.get_eye_position(), nearest.get_aim_point())
		c.intent.move.x = 0.6 if fposmod(_age, 1.0) < 0.5 else -0.6
		c.intent.fire = fposmod(_age, 0.8) < 0.4


## Both teams start within sight of each other, at places of the first one.
func _prepare_fight() -> void:
	Game.config.respawn_delay_sec = 1.0
	var places: Array[Node] = get_tree().get_nodes_in_group("spawn_team0")
	for marker: Node in get_tree().get_nodes_in_group("spawn_team1"):
		marker.remove_from_group("spawn_team1")
	var home: Node3D = places[0]
	var eyes: Vector3 = Vector3.UP * 1.3
	places.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(home.global_position) < b.global_position.distance_to(home.global_position))
	var seen: int = 0
	for place: Node3D in places:
		var open: bool = Hitscan.is_open((_app.session as NetSession).player, home.global_position + eyes, place.global_position + eyes)
		seen += int(open)
		if place == home or (open and seen == 2):
			continue
		place.remove_from_group("spawn_team0")
		if open and seen <= 5:
			place.add_to_group("spawn_team1")


func _arm(c: Character) -> void:
	for child: Node in c.get_children():
		if child is BotBrain:
			child.free()
	c.add_child(Gladiator.new())


func _get_table(session: NetSession) -> Array:
	var table: Array = [Game.scores.duplicate(), Game.get_leading_team()]
	for team: int in 2:
		for row: Dictionary in session.get_rows(team):
			table.append([row.name, row.kills, row.deaths, row.headshots])
	return table


func _note(what: String) -> void:
	_report.events.append([Time.get_unix_time_from_system(), what])


func _physics_process(delta: float) -> void:
	if _app.screen != _last_screen:
		_last_screen = _app.screen
		_note("screen " + _app.screen)
	if Time.get_ticks_msec() > GIVE_UP_SEC * 1000.0:
		_finish("gave up")
	elif CmdArgs.extra.has("probe-watch") or (CmdArgs.extra.has("probe-browse") and not _picked):
		_browse()
	elif _app.screen in [&"main", &"join"]:
		_in_menu += delta
		if _in_menu > LINGER_SEC:
			_finish(String(_app.screen))
	elif _app.screen == &"results" and CmdArgs.extra.has("probe-fight"):
		if _on_results == 0.0: # Later some have left.
			_report.table = _get_table(_app.session as NetSession)
			_report.seats = Net.roster.keys()
		_on_results += delta
		if _on_results > RESULTS_SEC[int(Net.is_host())]:
			_finish("results")
	elif _app.session is NetSession:
		_watch(_app.session, delta)


func _watch(session: NetSession, delta: float) -> void:
	var now: float = Time.get_unix_time_from_system()
	if session.get_instance_id() != _last_session: # The loading screen between two matches can be shorter than a tick.
		_last_session = session.get_instance_id()
		_note("new match")
		if CmdArgs.extra.has("probe-fight") and Net.is_host():
			_prepare_fight()
		if CmdArgs.extra.has("probe-fight") and CmdArgs.autotest:
			session._brains.clear()
			_arm(session.player)
		if CmdArgs.extra.has("probe-menu"):
			_app.do_action(&"back")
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
	if Net.beacon != null:
		Net.beacon.protocol = int(_arg("protocol", NetCodec.PROTOCOL))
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


## The JOIN screen, as a player sees it.
func _browse() -> void:
	if _opened_at < 0.0:
		_app.do_action(&"join")
		_opened_at = Time.get_ticks_msec()
		return
	var menu: JoinMenu = _app._menu as JoinMenu
	var rows: Array = []
	var host: String = ""
	for key: String in menu.found:
		var entry: LanBeacon.Entry = menu.finder.entries[key]
		rows.append({"name": entry.name, "map": String(entry.map), "humans": entry.humans, "seats": entry.seats,
				"joinable": not menu.found[key].disabled, "line": menu.found[key].text})
		if entry.name == "Host":
			host = key
	var listed: String = str(rows.map(func(row: Dictionary) -> Array: return [row.name, row.joinable, row.humans]))
	if listed != _listed:
		_listed = listed
		_report.get_or_add("lists", []).append({"at": Time.get_unix_time_from_system(), "after_ms": Time.get_ticks_msec() - _opened_at, "rows": rows})
		if not host.is_empty():
			_report.had_host = true
	if CmdArgs.extra.has("probe-watch"):
		if _report.has("had_host") and host.is_empty():
			_finish("gone")
	elif not host.is_empty():
		_picked = true
		menu.found[host].pressed.emit()
		_app.do_action(&"deploy")


## time, x, y, z, yaw, stance flags, life
func _row(now: float, c: Character) -> Array:
	var flags: int = int(c.alive) | int(c.crouching) << 1 | int(c.sliding) << 2 | int(c.dodging) << 3 | int(c.on_ground) << 4
	return [now, c.global_position.x, c.global_position.y, c.global_position.z, c.yaw, flags]


func _finish(how: String) -> void:
	set_physics_process(false)
	_report.ended = how
	_note("end " + how)
	if _report.seats.is_empty():
		_report.seats = Net.roster.keys()
	var file: FileAccess = FileAccess.open(CmdArgs.extra["probe-out"], FileAccess.WRITE)
	file.store_string(JSON.stringify(_report))
	file.close()
	get_tree().quit()
