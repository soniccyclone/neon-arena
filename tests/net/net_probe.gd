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
##   --probe-weapon=ID      with --probe-fight and --autotest: fights with that weapon, in every life
##   --probe-bots           with --probe-fight, on the host: its bots are part of it, and also start close to each other. Everybody writes down the 16
##   --probe-grab           with --probe-fight and --autotest: Ann and Ben reach for every weapon on the map in the same moment, then she throws him with the
##                          hammer, once into the sea, and takes the rifle that he leaves (`Grabber`). Everybody writes down what lies on the map at the end
##   --probe-cost=SEC       time the scripts of every tick of a match, with or without friends, print it and end after so many seconds
##   --probe-browse         open JOIN and join the match of the host called Host from the list (with --scripted)
##   --probe-watch          stay on JOIN, write down the list, and end once Host's match has been on it and is gone (with --scripted)
##   --probe-tracks         write down on every tick where everybody is, those moved here and the puppets, and count claims and weapons taken back
##   --probe-menu           open the pause menu at once and leave it open (with --scripted instead of --autotest: nobody plays)

const GIVE_UP_SEC: float = 45.0
const LINGER_SEC: float = 0.5
## --probe-bots: nobody has more, so that friends and bots are sure to kill each other in a short match.
const LESS_HEALTH: float = 36.0
## And this often a bot appears right in front of every friend, safe for a moment, until a bot has killed one of them.
## Then they turn their backs and are almost dead, until a friend has killed one.
const VISIT_SEC: float = 1.0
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
## Hits claimed and not answered yet: victim, when (ms).
var _claimed: Array[Array] = []
## Physics ticks with another number of characters than 16, since all were there once.
var _was_full: bool = false
var _visit_left: float = VISIT_SEC
## --probe-bots, host: the friends who have picked up health. Until then some is laid under their feet with every visit.
var _healed_friends: Dictionary[Character, bool] = {}
var _bot_killed_friend: bool = false
var _friend_killed_bot: bool = false
var _tick_began: int = 0
var _ticks_usec: PackedInt32Array = []
## --probe-browse, --probe-watch: when JOIN was opened, and the list as it was last.
var _opened_at: float = -1.0
var _listed: String = ""
var _picked: bool = false


## Runs before everything else in a tick.
class TickStart extends Node:
	func _init() -> void:
		process_physics_priority = -1000

	func _physics_process(_delta: float) -> void:
		get_parent()._tick_began = Time.get_ticks_usec()


func _ready() -> void:
	process_physics_priority = 200
	add_child(TickStart.new())
	Net.player_joined.connect(func(p: PlayerInfo) -> void: _note("joined " + p.name))
	Net.player_left.connect(func(p: PlayerInfo) -> void: _note("left " + p.name))
	Net.closed.connect(func(reason: String) -> void: _note("closed " + reason))
	if CmdArgs.extra.has("probe-fight"):
		Game.character_registered.connect(_listen, CONNECT_DEFERRED)
		Game.kill_reported.connect(func(killer: Character, victim: Character, weapon: StringName, headshot: bool) -> void:
			if Game.state == Game.MatchState.ENDED: # Somebody can still fall while the host shows the results and the others have gone.
				return
			_report.kills.append([killer.display_name if killer != null else "", victim.display_name, weapon, headshot])
			if _app.session is NetSession and killer != null:
				var bots: Array = _bots(_app.session)
				_bot_killed_friend = _bot_killed_friend or (killer in bots and victim.puppet != null)
				_friend_killed_bot = _friend_killed_bot or (killer.puppet != null and victim in bots))
		Game.damage_claimed.connect(func(v: Character, _a: float, _by: Character, _w: StringName, _h: bool) -> void:
			if v.alive and not v.is_spawn_protected(): # Else there will be no answer.
				_claimed.append([v, Time.get_ticks_usec() / 1000.0]))
	if CmdArgs.extra.has("probe-tracks"):
		_count_words()
	Game.match_ended.connect(func(_w: int) -> void: _write_down_items())
	_app = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(_app)
	Engine.max_fps = int(_arg("fps", 60))
	Net.me.protocol = _arg("protocol", NetCodec.PROTOCOL)


func _arg(key: String, fallback: float) -> float:
	return CmdArgs.extra["probe-" + key].to_float() if CmdArgs.extra.has("probe-" + key) else fallback


## --probe-tracks: what goes over the wire and must arrive exactly once: hits claimed by this machine, and by whom on the host.
func _count_words() -> void:
	_report.merge({"tracks": {}, "views": {}, "claims_sent": 0, "claims_got": {}, "taken_back": 0, "overtaken": 0})
	Game.damage_claimed.connect(func(_v: Character, _a: float, _by: Character, _w: StringName, _h: bool) -> void: _report.claims_sent += 1)
	Net.match_message_received.connect(func(seat: int, bytes: PackedByteArray) -> void:
		if NetCodec.get_kind(bytes) == NetCodec.Kind.DEATH and _app.session is NetSession: # The session hears it after this.
			var dead: NetMessages.Death = NetMessages.Death.unpack(bytes)
			var c: Character = (_app.session as NetSession).by_seat.get(dead.victim)
			_report.overtaken += int(c != null and c.life == dead.life and not c.alive)
		if NetCodec.get_kind(bytes) == NetCodec.Kind.CLAIM and Net.roster.has(seat):
			var who: String = Net.roster[seat].name
			_report.claims_got[who] = _report.claims_got.get(who, 0) + 1)
	Game.character_registered.connect(func(c: Character) -> void: c.weapon_refused.connect(func(_w: WeaponInstance) -> void: _report.taken_back += 1))


## Tick, time, place, whether alive, life; of a puppet also how far back it is shown.
func _write_down_tracks(session: NetSession, now: float) -> void:
	for c: Character in session.by_seat.values():
		var at: Vector3 = c.global_position
		var row: Array = [Engine.get_physics_frames(), now, snappedf(at.x, 0.001), snappedf(at.y, 0.001), snappedf(at.z, 0.001), int(c.alive), c.life]
		if c.puppet != null:
			row.append(snappedf(c.puppet.buffer.delay, 0.0001))
		(_report.tracks if c.puppet == null else _report.views).get_or_add(c.display_name, []).append(row)


func _listen(c: Character) -> void:
	if not is_instance_valid(c):
		return
	c.damaged.connect(func(amount: float, by: Character, _from: Vector3, headshot: bool) -> void:
		if Game.state == Game.MatchState.ENDED:
			return
		_report.hits.append([c.display_name, by.display_name if by != null else "", snappedf(amount, 0.01), snappedf(c.health, 0.01), headshot]))
	if Net.is_host():
		c.healed.connect(func(_amount: float) -> void: _write_down_heal(c.seat, c.life, c.health))
	c.heal_refused.connect(func() -> void: _report.refused = _report.get("refused", 0) + 1)
	c.fired.connect(func(_w: WeaponInstance, _s: ShotResult) -> void:
		_report.shots[c.display_name] = _report.shots.get(c.display_name, 0) + 1)
	c.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void:
		if c.puppet == null:
			_report.own_deaths.append([c.life, _app.screen]))
	c.hit_landed.connect(func(v: Character, _a: float, _h: bool, _k: bool) -> void:
		if c.puppet == null:
			_confirm(v))


## The answers come in the order of the claims. Claims before this one about the same victim were refused, or this one is quicker than it was.
func _confirm(victim: Character) -> void:
	var now: float = Time.get_ticks_usec() / 1000.0
	_claimed = _claimed.filter(func(claim: Array) -> bool: return now - claim[1] < 1500.0)
	for i: int in _claimed.size():
		if is_same(_claimed[i][0], victim):
			_report.confirmed_ms.append(now - _claimed[i][1])
			_claimed.remove_at(i)
			return


## In the precision it is sent with, so that both sides write the same.
func _write_down_heal(seat: int, life: int, health: float) -> void:
	if Game.state != Game.MatchState.ENDED:
		_report.get_or_add("healed", []).append([seat, life, PackedFloat32Array([health])[0]])


## Client: every heal the host tells of, taken from the message itself. A character's own signal is not enough: somebody new can be healed in the
## moment they appear, before `_listen`. Runs after `NetHealth`, so whoever is healed must have that health now.
func _on_match_message(_from: int, bytes: PackedByteArray) -> void:
	if NetCodec.get_kind(bytes) != NetCodec.Kind.HEAL:
		return
	var h: NetHealth.Heal = NetHealth.Heal.unpack(bytes)
	if h.amount <= 0.0:
		return
	_write_down_heal(h.seat, h.life, h.health_now)
	var c: Character = (_app.session as NetSession).by_seat.get(h.seat)
	if c != null and c.alive and c.life == h.life and c.health != h.health_now:
		_report.get_or_add("not_healed", []).append([c.display_name, c.health, h.health_now])


## Shoots at the nearest enemy it sees, always. The real bots would first have to find each other.
class Gladiator extends Node:
	## In place of the machine gun (--probe-weapon).
	var weapon: WeaponDef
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
		if weapon != null and c.weapons.get_weapon(weapon.id) == null:
			c.weapons.take(weapon, weapon.magazine_size, weapon.reserve_ammo)
			c.weapons.equip(weapon.id)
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


## Plays by the clock of the match, which is the same on all machines but for some milliseconds.
class Grabber extends Node:
	const FIRST_SEC: float = 8.0
	const EACH_SEC: float = 0.5
	## Before the weapons: the host hurts Ann and Ben and lays health down between them.
	const HEALTH_SEC: float = 6.0
	const SNIPER: WeaponDef = preload("res://game/weapons/defs/sniper.tres")
	const HAMMER: WeaponDef = preload("res://game/weapons/defs/hammer.tres")

	var report: Dictionary
	var session: NetSession
	var _me: Character
	var _pads: Array[WeaponPickup] = []
	var _done: Dictionary = {}
	var _asked_at: float = -1.0
	var _home: Transform3D
	var _thrown_from: Vector3 = Vector3.INF
	var _lunge_from: Vector3 = Vector3.INF
	var _lunge_at: Vector3 = Vector3.INF

	func _init() -> void:
		process_physics_priority = -10

	func _ready() -> void:
		_me = get_parent() as Character
		for id: int in session.items.by_id:
			if id < NetItems.FIRST_DROP:
				_pads.append(session.items.by_id[id])
		report.grabs = []
		report.answer_ms = []
		var places: Array[Node] = get_tree().get_nodes_in_group("spawn_team1")
		_home = (places[0] as Node3D).global_transform
		_me.lunged.connect(func(_target: Character, distance: float) -> void: report.lunges = report.get("lunges", []) + [snappedf(distance, 0.01)])
		_me.knocked_back.connect(func(_by: Character) -> void: _thrown_from = _me.global_position)

	## True once, when the clock gets there.
	func _at(sec: float) -> bool:
		if Game.time_elapsed < sec or Game.time_elapsed > sec + 0.3 or _done.has(sec):
			return false
		_done[sec] = true
		return true

	func _put(at: Vector3, look_at: Vector3) -> void:
		_me.global_position = at
		_me.velocity = Vector3.ZERO
		_me.intent.look_at_point(at + Vector3.UP * _me.get_view_height(), look_at)

	func _physics_process(_delta: float) -> void:
		_me.intent.clear_one_shots()
		if _asked_at >= 0.0 and not session.items.is_waiting():
			report.answer_ms.append(Time.get_ticks_usec() / 1000.0 - _asked_at)
			_asked_at = -1.0
		if Game.state != Game.MatchState.PLAYING:
			return
		_share_health()
		_watch_lunge(FIRST_SEC + EACH_SEC * _pads.size() + 0.5 + 4.0)
		if _me.display_name not in ["Ann", "Ben"]:
			return
		var ann: bool = _me.display_name == "Ann"
		for i: int in _pads.size():
			var pad: WeaponPickup = _pads[i]
			var now: float = FIRST_SEC + EACH_SEC * i
			if _at(now):
				_me.weapons.reset_loadout()
				_put(pad.global_position + Vector3(0.4 if ann else -0.4, 0.1, 0), pad.get_centre())
			if _at(now + (0.13 if ann and i % 2 == 0 else 0.15)): # Now the one is a tick ahead, now the other.
				_me.intent.use = true
				var before: bool = pad.available and _me.weapons.get_weapon(pad.def.id) == null
				report.grabs.append([pad.net_id, before, false])
				_asked_at = Time.get_ticks_usec() / 1000.0
			if _at(now + 0.4):
				report.grabs[-1][2] = _me.weapons.get_weapon(pad.def.id) != null
		_fight(ann, FIRST_SEC + EACH_SEC * _pads.size() + 0.5)

	## Both step onto the same health in the same moment.
	func _share_health() -> void:
		var spot: Vector3 = _pads[0].global_position + Vector3.UP * 0.1
		if Net.is_host():
			if _at(HEALTH_SEC):
				for c: Character in session.by_seat.values():
					c.end_spawn_protection()
					if c != _me:
						c.take_damage(60.0, null, &"world")
				HealthDrop.lay(session, HealthDrop.Tier.MEDIUM, spot, HealthDrop.tuning.life_sec)
				HealthDrop.lay(session, HealthDrop.Tier.LARGE, spot + Vector3.UP * 30.0, 60.0) # Stays, for whoever comes late.
			return
		if _me.display_name not in ["Ann", "Ben"]:
			return
		var side: float = 0.4 if _me.display_name == "Ann" else -0.4
		if _at(HEALTH_SEC + 0.3): # Well before they step onto it: the other one may be some milliseconds ahead.
			report.health_seen = HealthDrop.all.size()
		if _at(HEALTH_SEC + 0.65):
			_put(spot + Vector3(side, 0, 0), spot)
		if _at(HEALTH_SEC + 1.3):
			report.health_now = snappedf(_me.health, 0.01)

	## Ann's second blow is a lunge. How far she went as everybody sees it, and the longest step from one tick to the next.
	func _watch_lunge(start: float) -> void:
		if Game.time_elapsed < start + 0.6 or Game.time_elapsed > start + 1.4: # Later she goes to the rifle.
			return
		for c: Character in session.by_seat.values():
			if c.display_name == "Ann":
				if not _lunge_from.is_finite():
					_lunge_from = c.global_position
					_lunge_at = _lunge_from
				report.lunge = snappedf(maxf(report.get("lunge", 0.0), c.global_position.distance_to(_lunge_from)), 0.01)
				report.lunge_step = snappedf(maxf(report.get("lunge_step", 0.0), c.global_position.distance_to(_lunge_at)), 0.01)
				_lunge_at = c.global_position

	## Ann throws Ben with the hammer, from farther off than it lunges, then lunges at him and hits.
	func _fight(ann: bool, from: float) -> void:
		var ahead: Vector3 = -_home.basis.z
		_me.intent.fire = false
		for turn: int in 2:
			var start: float = from + 4.0 * turn
			if _at(start):
				_me.weapons.reset_loadout()
				if ann:
					_me.weapons.take(HAMMER, 5, 0)
					_me.weapons.equip(&"hammer")
				else:
					_me.weapons.take(SNIPER, 3, 1)
				var away: float = 0.0 if ann else 5.0 - 1.6 * turn
				_put(_home.origin + ahead * away + Vector3.UP * 0.1, _home.origin + ahead * 6.0 + Vector3.UP * 1.5)
			if ann:
				_me.intent.fire = _me.intent.fire or (Game.time_elapsed > start + 0.8 and Game.time_elapsed < start + 0.9)
		if not ann and _thrown_from.is_finite() and Game.time_elapsed > from + 1.4 and not report.has("thrown"):
			report.thrown = _me.global_position.distance_to(_thrown_from)
			_me.global_position = Vector3(300, KillZone.sea_level + 3.0, 0)
		if ann and _at(from + 5.5):
			for drop: WeaponPickup in WeaponPickup.get_drops():
				if drop.def == SNIPER and drop.magazine == 3:
					_put(drop.global_position + Vector3.UP * 0.1, drop.get_centre())
		if ann and _at(from + 5.7):
			_me.intent.use = true
		if ann and _at(from + 6.2):
			var rifle: WeaponInstance = _me.weapons.get_weapon(&"sniper")
			report.rifle = [rifle.magazine, rifle.reserve] if rifle != null else []


## What lies on the map, by number: weapon, there now, dropped, rounds. Taken in the moment when the match ends: whatever the host has said until then has come.
## Of health only what and where: whether a client has just asked for one when the match ends is a matter of milliseconds.
func _write_down_items() -> void:
	var all: Dictionary = {}
	for id: int in (_app.session as NetSession).items.by_id:
		var p: WeaponPickup = (_app.session as NetSession).items.by_id[id]
		all[id] = [p.def.id, p.available, p.dropped, p.magazine, p.reserve, snapped(p.global_position, Vector3.ONE * 0.01)]
	_report.items = all
	var health: Dictionary = {}
	for id: int in (_app.session as NetSession).health.by_id:
		var drop: HealthDrop = (_app.session as NetSession).health.by_id[id]
		health[id] = [drop.tier, snapped(drop.global_position, Vector3.ONE * 0.01)]
	_report.health = health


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
	var gladiator: Gladiator = Gladiator.new()
	gladiator.weapon = WeaponDef.find(StringName(CmdArgs.extra.get("probe-weapon", "")))
	var next: Node = gladiator
	if CmdArgs.extra.has("probe-grab"):
		var grabber: Grabber = Grabber.new()
		grabber.report = _report
		grabber.session = _app.session as NetSession
		next = grabber
	for child: Node in c.get_children():
		if child is BotBrain:
			(_app.session as NetSession)._brains.erase(child)
			child.free()
	c.add_child(next)


func _bots(session: NetSession) -> Array:
	return session._bot_states.keys().map(func(seat: int) -> Character: return session.by_seat.get(seat))


func _send_visitor(session: NetSession) -> void:
	if _bot_killed_friend and _friend_killed_bot:
		return
	for c: Character in session.by_seat.values():
		if c.puppet == null or not c.alive:
			continue
		for seat: int in session._bot_states:
			var bot: Character = session.by_seat[seat]
			if bot.alive and bot.team != c.team:
				bot.respawn(Transform3D(Basis(Vector3.UP, c.yaw + (0.0 if _bot_killed_friend else PI)), c.global_position - c.global_basis.z * 1.5 + Vector3.UP * 0.1))
				bot.set_spawn_protection(0.0 if _bot_killed_friend else VISIT_SEC)
				if _bot_killed_friend:
					bot.health = 1.0
				break


## The host's order that nobody has more than `LESS_HEALTH` is not told to anybody, so a friend knows of no wound until a real one comes.
func _lay_health_under_friends(session: NetSession) -> void:
	for c: Character in session.by_seat.values():
		if _healed_friends.has(c) or c.puppet == null or not c.alive or c.is_spawn_protected() or c.health <= 2.0:
			continue
		var ground: Vector3 = WeaponPickup.find_ground(c, c.global_position)
		if not ground.is_finite():
			continue
		var note: Callable = _on_friend_healed.bind(c)
		if not c.healed.is_connected(note):
			c.healed.connect(note)
		c.take_damage(1.0, null, &"world")
		HealthDrop.lay(session, HealthDrop.Tier.SMALL, ground, HealthDrop.tuning.life_sec)


func _on_friend_healed(_amount: float, c: Character) -> void:
	_healed_friends[c] = true


## Who is in the match on this machine, by seat, and which of them think here.
func _write_down_all(session: NetSession) -> void:
	var full: bool = session.by_seat.size() == 16 and Game.get_team(0).size() == 8 and Net.roster.size() == 16
	if not full and _was_full:
		_report.not_full = _report.get("not_full", 0) + 1
	_was_full = _was_full or full
	_report.was_full = _was_full
	var all: Dictionary = {}
	for seat: int in session.by_seat:
		var c: Character = session.by_seat[seat]
		var info: PlayerInfo = Net.roster.get(seat)
		all[seat] = [c.display_name, c.team, info != null and info.bot, info.name if info != null else ""]
		for child: Node in c.get_children():
			if child is BotBrain and not Net.is_host():
				_report.brains = _report.get("brains", 0) + 1
	_report.all = all


func _get_table(session: NetSession) -> Array:
	var table: Array = [Game.scores.duplicate(), Game.get_leading_team()]
	for team: int in 2:
		for row: Dictionary in session.get_rows(team):
			table.append([row.name, row.kills, row.deaths, row.headshots])
	return table


func _note(what: String) -> void:
	_report.events.append([Time.get_unix_time_from_system(), what])


func _time_tick() -> void:
	if Game.state != Game.MatchState.PLAYING:
		return
	_ticks_usec.append(Time.get_ticks_usec() - _tick_began)
	if _ticks_usec.size() < _arg("cost", 0.0) * 64.0:
		return
	var sorted: Array = Array(_ticks_usec.slice(64)) # The first second builds what the bots share.
	sorted.sort()
	print("COST %d characters, %d people: %.2f ms a tick in the middle, %.2f mean, 99 %% under %.2f" % [Game.characters.size(), maxi(1, Net.count_people()),
			sorted[sorted.size() / 2] / 1000.0, sorted.reduce(func(a: int, b: int) -> int: return a + b, 0) / 1000.0 / sorted.size(), sorted[int(sorted.size() * 0.99)] / 1000.0])
	_finish("cost")


func _physics_process(delta: float) -> void:
	if CmdArgs.extra.has("probe-cost"):
		_time_tick()
	if _app.screen != _last_screen:
		_last_screen = _app.screen
		_note("screen " + _app.screen)
	if Time.get_ticks_msec() > GIVE_UP_SEC * 1000.0:
		_finish("gave up")
	elif CmdArgs.extra.has("probe-watch") or (CmdArgs.extra.has("probe-browse") and not _picked):
		_browse()
	elif _app.screen in [&"main", &"join", &"disconnected"]:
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
		if Net.is_host(): # With --probe-grab only what it lays down itself, so that it is known who should have it.
			HealthDrop.mode = HealthDrop.Mode.OFF if CmdArgs.extra.has("probe-grab") else HealthDrop.Mode.ALWAYS
		elif CmdArgs.extra.has("probe-fight"):
			Net.match_message_received.connect(_on_match_message)
		if CmdArgs.extra.has("probe-grab"):
			Game.config.respawn_delay_sec = 1.0
		elif CmdArgs.extra.has("probe-fight") and Net.is_host():
			_prepare_fight()
		if CmdArgs.extra.has("probe-fight") and CmdArgs.autotest:
			_arm(session.player)
		if CmdArgs.extra.has("probe-bots") and Net.is_host():
			for seat: int in session._bot_states:
				var bot: Character = session.by_seat[seat]
				session._respawn(bot, session._spawn_transform(bot), 0.5)
		if CmdArgs.extra.has("probe-menu"):
			_app.do_action(&"back")
	if CmdArgs.extra.has("probe-bots"):
		_write_down_all(session)
	if CmdArgs.extra.has("probe-bots") and Net.is_host():
		for c: Character in session.by_seat.values():
			c.health = minf(c.health, LESS_HEALTH)
		_visit_left -= delta
		if _visit_left <= 0.0:
			_visit_left = VISIT_SEC
			_send_visitor(session)
			_lay_health_under_friends(session)
	if CmdArgs.extra.has("probe-tracks"):
		_write_down_tracks(session, now)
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
