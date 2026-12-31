class_name NetSession
extends MatchSession
## A match with people on other machines. Every machine runs the whole level and moves its own character with the usual code; all others are
## puppets (`CharacterPuppet`). The host sends what everybody does to everybody, and owns health, deaths, respawns, the clock, the score and
## the end of the match (`Game.authority`; `NetCombat` has the messages about all that).
##
## Nobody but the host has bots. There they are ordinary characters with a seat, one in every seat that no human holds, so that it is always
## 8 against 8; the other machines see them as they see anybody. The weapons on the map are the host's too (`NetItems`).

## How far in the past other people are shown, seconds: on a client, whose news come every `SNAPSHOT_TICKS` by way of the host, and on the
## host, which hears of everybody 64 times a second. Lower is more up to date, too low stutters: see `get_stats`.
const CLIENT_DELAY: float = 0.08
const HOST_DELAY: float = 0.04
const SNAPSHOT_TICKS: int = 2
const STATS_SEC: float = 2.0
## Client: nothing from the host for so long, and the player is told. Else everybody else would just stand still.
const SILENCE_SEC: float = 1.5
## Where the host reads what to type, but under the FPS counter when that shows.
const ADDRESS_PLACE: Vector2 = Vector2(16, 12)

## Characters by seat, our own included.
var by_seat: Dictionary[int, Character] = {}

var combat: NetCombat
var items: NetItems
var health: NetHealth
## Client: the host has given our character its first life.
var called_in: bool = false

## Host: the newest state of every other player as it came in. None between the order to respawn and the first state of that life.
var _latest: Dictionary[int, NetState] = {}
## Host: what its bots do now, by seat. The records are used again and again.
var _bot_states: Dictionary[int, NetState] = {}
## Host: the last life of whoever sat there before, by seat. Whoever is next goes on counting, or late news would mix the two up.
var _last_lives: PackedInt32Array = []
var _own: NetState = NetState.new()
var _incoming: NetState = NetState.new()
var _header: NetCodec.Header = NetCodec.Header.new()
var _own_bytes: PackedByteArray = []
var _snapshot: PackedByteArray = []
var _last_tick: int = -1
var _stats_left: float = STATS_SEC
var _address_line: Label
## Client: says that nothing comes from the host any more.
var _silence_line: Label


func _init() -> void:
	process_physics_priority = 100 # Sends what the characters did in this tick.
	_own_bytes.resize(NetCodec.STATE_SIZE)
	_last_lives.resize(NetSeats.COUNT)


func _ready() -> void:
	Game.authority = Net.is_host()
	warmup_sec = 0.0 # People drop into a running match.
	combat = NetCombat.new(self)
	items = NetItems.new(self)
	WeaponPickup.net = items
	health = NetHealth.new(self)
	HealthDrop.net = health
	Net.player_joined.connect(_on_player_joined)
	Net.player_left.connect(_on_player_left)
	Net.player_updated.connect(_on_player_updated)
	super()
	if Net.is_host():
		for info: PlayerInfo in Net.roster.values():
			info.kills = 0
			info.deaths = 0
			info.headshots = 0
		Net.own_state_received.connect(_on_own_state)
		Net.seat_rank = _rank_seat
		_add_address_line()
		Net.open_match(Game.config)
	else:
		Net.snapshot_received.connect(_on_snapshot)
		_silence_line = _add_line("", 22, HudStyle.DANGER)
		Net.report_loaded()


func _exit_tree() -> void:
	Game.authority = true
	if WeaponPickup.net == items:
		WeaponPickup.net = null
	if HealthDrop.net == health:
		HealthDrop.net = null
	Net.seat_rank = Callable()


func _physics_process(delta: float) -> void:
	if _address_line != null: # Under the FPS counter, which has the corner.
		_address_line.position.y = maxf(ADDRESS_PLACE.y, HudStyle.corner_taken + 4.0)
	super(delta)
	_own.capture(player, player.life, Engine.get_physics_frames())
	if not Net.is_active():
		return
	Net.flush()
	if not Net.is_host():
		NetCodec.write_state(_own_bytes, 0, _own)
		Net.send_own_state(_own_bytes)
		_show_silence()
	elif Engine.get_physics_frames() % SNAPSHOT_TICKS == 0:
		_send_snapshot()
	if CmdArgs.extra.has("net-stats"):
		_stats_left -= delta
		if _stats_left <= 0.0:
			_stats_left = STATS_SEC
			print("Net: ", get_stats().replace("\n", " | "))


# --- Everybody ----------------------------------------------------------------------------------

func _load_level() -> Node3D:
	var scene: Node3D = super()
	scene.ready.connect(items.adopt_pads)
	return scene


func _spawn_everyone() -> void:
	_spawn_player()
	player.seat = Net.seat
	_enlist(player)
	combat.announce(player)
	if CmdArgs.autotest:
		_add_brain(player)
	if Net.is_host() and Game.config.bot_count > 0:
		for seat: int in NetSeats.COUNT:
			if seat != Net.seat:
				_add_bot(seat)


func _get_player_name() -> String:
	var info: PlayerInfo = Net.roster.get(Net.seat)
	return info.name if info != null else super()


func _enlist(c: Character) -> void:
	by_seat[c.seat] = c
	if Net.is_host():
		combat.watch(c)


## Someone else's character enters. `first`: what its owner says of it, null if that is not known yet.
func _add_puppet(info: PlayerInfo, at: Transform3D, first: NetState = null) -> Character:
	var c: Character = spawn_at(info.name, info.get_team(), info.avatar, at)
	c.seat = info.seat
	c.follow(CharacterPuppet.new(c, first, HOST_DELAY if Net.is_host() else CLIENT_DELAY))
	c.puppet.on_host = Net.is_host()
	c.kills = info.kills
	c.deaths = info.deaths
	_headshots[c] = info.headshots
	if info.bot:
		_bots[c] = true
	_enlist(c)
	return c


## Everybody: a character starts a life that the host has ordered.
func begin_life(c: Character, life: int, at: Transform3D, protection_sec: float) -> void:
	c.life = life
	_respawns.erase(c)
	if c.puppet != null:
		c.puppet.restart()
	elif not Net.is_host():
		items.forget_wishes()
	c.respawn(at, protection_sec)


## The host calls the dead back; the others wait for its word.
func _respawn(c: Character, at: Transform3D, protection_sec: float) -> void:
	if not Net.is_host():
		return
	begin_life(c, (c.life + 1) & 0xff, at, protection_sec)
	_latest.erase(c.seat)
	combat.tell_respawn(c, protection_sec)


## The roster keeps the numbers of everybody, for those who join later.
func _on_kill_reported(killer: Character, victim: Character, weapon_id: StringName, headshot: bool) -> void:
	super(killer, victim, weapon_id, headshot)
	for c: Character in [killer, victim]:
		var info: PlayerInfo = Net.roster.get(c.seat) if c != null else null
		if info != null:
			info.kills = c.kills
			info.deaths = c.deaths
			info.headshots = _headshots.get(c, 0)


## A client only counts down for its own player.
func _on_died(killer: Character, weapon_id: StringName, headshot: bool, victim: Character) -> void:
	if Net.is_host() or victim == player:
		super(killer, weapon_id, headshot, victim)


func _on_match_ended(winning_team: int) -> void:
	super(winning_team)
	if Net.is_host():
		combat.tell_match()


func _on_player_joined(info: PlayerInfo) -> void:
	if info.seat == Net.seat:
		player.display_name = info.name # The host may have changed it.
	elif not info.bot and _address_line != null:
		_address_line.visible = false # From now on it is in the menu.
	if info.seat != Net.seat and not info.bot:
		_say("%s has joined" % info.name, info)
	if Net.is_host() and info.seat != Net.seat:
		_remove_character(info.seat) # The bot that has kept the seat.
		_admit(info.seat)


func _on_player_left(info: PlayerInfo) -> void:
	if not info.bot:
		_say("%s has left" % info.name, info)
	if by_seat.has(info.seat):
		if Net.is_host() and not _over:
			items.drop_held(by_seat[info.seat])
		_remove_character(info.seat)
		_on_seat_freed(info.seat)


func _on_player_updated(info: PlayerInfo) -> void:
	var c: Character = by_seat.get(info.seat)
	if c != null:
		c.kills = info.kills
		c.deaths = info.deaths
		_headshots[c] = info.headshots


func _remove_character(seat: int) -> void:
	_latest.erase(seat)
	_bot_states.erase(seat)
	var c: Character = by_seat.get(seat)
	if c == null:
		return
	_last_lives[seat] = c.life
	by_seat.erase(seat)
	forget_character(c)
	remove_child(c)
	c.queue_free()


## The place of somebody who has left, on every machine. On the host a bot takes over, a new one with nothing on its account. On the results
## the seat stays empty: the next match fills it.
func _on_seat_freed(seat: int) -> void:
	if not Net.is_host() or _over or Game.config.bot_count <= 0:
		return
	var bot: Character = _add_bot(seat)
	_respawn(bot, bot.global_transform, Game.config.spawn_protection_sec)


# --- Host ---------------------------------------------------------------------------------------

## An ordinary character of this machine with the usual brain, which the others get to see.
func _add_bot(seat: int) -> Character:
	var taken: Array = Net.roster.values().map(func(p: PlayerInfo) -> String: return p.name)
	var names: Array[String] = Callsigns.pick(Callsigns.NAMES.size()).filter(func(n: String) -> bool: return not taken.has(n))
	var male: int = 0
	for info: PlayerInfo in Net.roster.values():
		male += (1 if info.avatar == AVATARS[0] else -1) if info.bot else 0
	var bot: PlayerInfo = PlayerInfo.new(seat, names[0], AVATARS[randi() % 2 if male == 0 else int(male > 0)]) # As many of each.
	bot.bot = true
	Net.add_bot(bot)
	var c: Character = _spawn(bot.name, bot.get_team(), bot.avatar)
	c.seat = seat
	c.life = _last_lives[seat]
	_bots[c] = true
	_bot_states[seat] = NetState.new()
	_enlist(c)
	combat.announce(c)
	_add_brain(c)
	return c


## Which bot goes first when a human joins: the one with the fewest kills, of those the one with the most deaths, of those one that is dead.
func _rank_seat(seat: int) -> float:
	var c: Character = by_seat.get(seat)
	return c.kills * 1000.0 - c.deaths - 0.5 * float(not c.alive) if c != null else -INF


func _on_own_state(from_seat: int, state: NetState) -> void:
	if not Net.roster.has(from_seat):
		return
	if not by_seat.has(from_seat):
		_admit(from_seat)
	var c: Character = by_seat[from_seat]
	if c.puppet == null or state.life != c.life:
		return # From before a respawn.
	if not _latest.has(from_seat):
		_latest[from_seat] = NetState.new()
	elif state.stamp <= _latest[from_seat].stamp:
		return
	_latest[from_seat].copy_from(state)
	c.puppet.push(state)


## Somebody has loaded the match: they get a place, a life of their own, and hear how things stand.
func _admit(seat: int) -> void:
	var info: PlayerInfo = Net.roster[seat]
	var c: Character = _add_puppet(info, SpawnSelector.pick(get_tree(), info.get_team()))
	c.life = _last_lives[seat]
	_respawn(c, c.global_transform, Game.config.spawn_protection_sec)
	combat.tell_match(seat)
	items.tell_all(seat)
	health.tell_all(seat)


## The states of the others go out as they came in, with the clock of their owners. Passing on what this machine shows would add its delay.
## Only what the host decides is put in. Its own character and its bots go out as they are now.
func _send_snapshot() -> void:
	_fill_header(_header)
	_header.count = 1 + _latest.size() + _bot_states.size()
	var size: int = NetCodec.get_snapshot_size(_header.count)
	if _snapshot.size() != size:
		_snapshot.resize(size)
	NetCodec.write_header(_snapshot, _header)
	NetCodec.write_state(_snapshot, NetCodec.get_snapshot_size(0), _own)
	var i: int = 1
	for seat: int in _latest:
		var state: NetState = _latest[seat]
		var c: Character = by_seat[seat]
		state.health = c.health
		state.set_flag(NetState.ALIVE, c.alive)
		state.set_flag(NetState.PROTECTED, c.is_spawn_protected())
		NetCodec.write_state(_snapshot, NetCodec.get_snapshot_size(i), state)
		i += 1
	for seat: int in _bot_states:
		var bot: Character = by_seat[seat]
		_bot_states[seat].capture(bot, bot.life, _header.tick)
		NetCodec.write_state(_snapshot, NetCodec.get_snapshot_size(i), _bot_states[seat])
		i += 1
	Net.broadcast_snapshot(_snapshot)


func _fill_header(h: NetCodec.Header) -> void:
	h.tick = Engine.get_physics_frames()
	h.phase = Game.state
	h.time_left = Game.time_left
	h.time_elapsed = Game.time_elapsed


# --- Client -------------------------------------------------------------------------------------

func _on_snapshot(bytes: PackedByteArray) -> void:
	if not NetCodec.read_header(bytes, _header) or _header.tick <= _last_tick:
		return
	_last_tick = _header.tick
	_follow_match(_header)
	for i: int in _header.count:
		if NetCodec.read_state(bytes, NetCodec.get_snapshot_size(i), _incoming):
			_show(_incoming)


func _show(state: NetState) -> void:
	if state.seat == Net.seat or not Net.roster.has(state.seat):
		return
	if by_seat.has(state.seat):
		by_seat[state.seat].puppet.push(state)
		return
	var c: Character = _add_puppet(Net.roster[state.seat], Transform3D(Basis(Vector3.UP, state.yaw), state.position), state)
	c.health = state.health


## Client: a life of somebody whom no snapshot has shown yet.
func call_in(r: NetMessages.Respawn) -> Character:
	var c: Character = _add_puppet(Net.roster[r.seat], Transform3D(Basis(Vector3.UP, r.yaw), r.position))
	c.life = (r.life - 1) & 0xff
	return c


## The clock. That the match is over is a message of its own, which comes after the kill that decided it.
func _follow_match(h: NetCodec.Header) -> void:
	if _over or h.phase != Game.MatchState.PLAYING:
		return
	Game.time_elapsed = h.time_elapsed
	Game.time_left = h.time_left


func show_scores(scores: Array[int]) -> void:
	for team: int in Game.TEAM_COUNT:
		if Game.scores[team] != scores[team]:
			Game.scores[team] = scores[team]
			Game.score_changed.emit(team, scores[team])


## A kill that this machine cannot show whole, because it has not seen one of the two yet. Those with a character are counted with it.
func count_unseen(d: NetMessages.Death) -> void:
	if Net.roster.has(d.victim) and not by_seat.has(d.victim):
		Net.roster[d.victim].deaths += 1
	if Net.roster.has(d.killer) and not by_seat.has(d.killer):
		Net.roster[d.killer].kills += 1
		Net.roster[d.killer].headshots += int(d.headshot)


# --- On the screen ------------------------------------------------------------------------------

## Until the first friend is here the host sees what to type.
func _add_address_line() -> void:
	_address_line = _add_line("FRIENDS JOIN AT  %s" % get_address_text(), 18, HudStyle.TEXT)


func _add_line(text: String, size: int, color: Color) -> Label:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	var line: Label = MenuStyle.label(text, size, color)
	line.add_theme_font_override("font", HudStyle.FONT)
	line.position = ADDRESS_PLACE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(line)
	return line


## Between the kills, for everybody who is in the match.
func _say(text: String, about: PlayerInfo) -> void:
	controller.hud.kill_feed.add_note(text, Game.team_color(about.get_team()))


func _show_silence() -> void:
	var silent: float = Net.get_silence_sec()
	_silence_line.visible = silent > SILENCE_SEC and not _over
	if _silence_line.visible:
		_silence_line.position.y = maxf(ADDRESS_PLACE.y, HudStyle.corner_taken + 4.0)
		_silence_line.text = "NOTHING HEARD FROM THE HOST FOR %d s" % floori(silent)


static func get_address_text() -> String:
	var all: PackedStringArray = Net.get_addresses()
	return "   or   ".join(all.slice(0, 3)) if not all.is_empty() else "(this machine has no network)"


## Ping, and per puppet how often the next state had not arrived when it was needed (`missed`, share of all ticks) and how many came too late.
func get_stats() -> String:
	var lines: PackedStringArray = []
	var traffic: Vector2 = Net.get_traffic()
	lines.append("sending %.1f kB/s, getting %.1f kB/s" % [traffic.x, traffic.y])
	if not Net.is_host():
		lines.append("ping to the host %d ms" % Net.get_ping_ms())
	for seat: int in by_seat:
		var c: Character = by_seat[seat]
		if c.puppet == null:
			continue
		var b: SnapshotBuffer = c.puppet.buffer
		var line: String = "%s: shown %d ms back, missed %.1f %%, late %d of %d" % [c.display_name, roundi(b.delay * 1000.0),
				100.0 * b.missed / maxi(1, b.sampled), b.late, b.received]
		if Net.is_host():
			line = "%s, ping %d ms" % [line, Net.get_ping_ms(seat)]
		lines.append(line)
	return "\n".join(lines) if by_seat.size() > 1 else "nobody else is here"
