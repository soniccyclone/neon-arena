class_name NetSession
extends MatchSession
## A match with people on other machines. Every machine runs the whole level and moves its own character with the usual code; all others are
## puppets (`CharacterPuppet`). The host sends what everybody does to everybody, and owns the clock, the score and the end of the match.
##
## So far without bots, damage and weapons on the map: people run about together. Dying in the sea and respawning is up to each player's own
## machine for now; the life counter and the health in `NetState` are there for the host to take that over.

## How far in the past other people are shown, seconds: on a client, whose news come every `SNAPSHOT_TICKS` by way of the host, and on the
## host, which hears of everybody 64 times a second. Lower is more up to date, too low stutters: see `get_stats`.
const CLIENT_DELAY: float = 0.08
const HOST_DELAY: float = 0.04
const SNAPSHOT_TICKS: int = 2
const STATS_SEC: float = 2.0

## Characters by seat, our own included.
var by_seat: Dictionary[int, Character] = {}

## Host: the newest state of every other player as it came in.
var _latest: Dictionary[int, NetState] = {}
var _own: NetState = NetState.new()
var _incoming: NetState = NetState.new()
var _header: NetCodec.Header = NetCodec.Header.new()
var _own_bytes: PackedByteArray = []
var _snapshot: PackedByteArray = []
var _life: int = 0
var _last_tick: int = -1
var _stats_left: float = STATS_SEC
var _address_line: Label


func _init() -> void:
	process_physics_priority = 100 # Sends what the characters did in this tick.
	_own_bytes.resize(NetCodec.STATE_SIZE)


func _ready() -> void:
	warmup_sec = 0.0 # People drop into a running match.
	Net.player_joined.connect(_on_player_joined)
	Net.player_left.connect(_on_player_left)
	super()
	if Net.is_host():
		for info: PlayerInfo in Net.roster.values():
			info.kills = 0
			info.deaths = 0
		Net.own_state_received.connect(_on_own_state)
		_add_address_line()
		Net.open_match(Game.config)
	else:
		Net.snapshot_received.connect(_on_snapshot)
		Net.report_loaded()


func _physics_process(delta: float) -> void:
	super(delta)
	_own.capture(player, _life, Engine.get_physics_frames())
	if not Net.is_active():
		return
	if not Net.is_host():
		NetCodec.write_state(_own_bytes, 0, _own)
		Net.send_own_state(_own_bytes)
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
	# No weapons on the map yet. Before anything can take one.
	scene.ready.connect(func() -> void:
		for pickup: WeaponPickup in WeaponPickup.all.duplicate():
			pickup.queue_free())
	return scene


func _spawn_everyone() -> void:
	_spawn_player()
	player.seat = Net.seat
	by_seat[Net.seat] = player
	player.respawned.connect(func() -> void: _life = (_life + 1) & 0xff)
	if CmdArgs.autotest:
		_add_brain(player)


func _get_player_name() -> String:
	var info: PlayerInfo = Net.roster.get(Net.seat)
	return info.name if info != null else super()


## Someone else's character enters with the first news of where it is.
func _add_puppet(state: NetState) -> void:
	var info: PlayerInfo = Net.roster[state.seat]
	var c: Character = spawn_at(info.name, info.get_team(), info.avatar, Transform3D(Basis(Vector3.UP, state.yaw), state.position))
	c.seat = state.seat
	c.follow(CharacterPuppet.new(c, state, HOST_DELAY if Net.is_host() else CLIENT_DELAY))
	c.kills = info.kills
	c.deaths = info.deaths
	by_seat[state.seat] = c


## The roster keeps the numbers of everybody, for those who join later.
func _on_kill_reported(killer: Character, victim: Character, weapon_id: StringName, headshot: bool) -> void:
	super(killer, victim, weapon_id, headshot)
	for c: Character in [killer, victim]:
		var info: PlayerInfo = Net.roster.get(c.seat) if c != null else null
		if info != null:
			info.kills = c.kills
			info.deaths = c.deaths


func _show(state: NetState) -> void:
	if state.seat == Net.seat or not Net.roster.has(state.seat):
		return
	if by_seat.has(state.seat):
		by_seat[state.seat].puppet.push(state)
	else:
		_add_puppet(state)


func _on_player_joined(info: PlayerInfo) -> void:
	if info.seat != Net.seat and _address_line != null:
		_address_line.visible = false # From now on it is in the menu.


func _on_player_left(info: PlayerInfo) -> void:
	_latest.erase(info.seat)
	var c: Character = by_seat.get(info.seat)
	if c == null:
		return
	by_seat.erase(info.seat)
	forget_character(c)
	remove_child(c)
	c.queue_free()
	_on_seat_freed(info.seat)


## The place of somebody who has left, on every machine. Later the host lets a bot play there.
func _on_seat_freed(_seat: int) -> void:
	pass


## Nothing is dropped, and only the own character comes back by this machine's clock.
func _on_died(killer: Character, weapon_id: StringName, headshot: bool, victim: Character) -> void:
	victim.weapons.death_drops.clear()
	if victim.puppet == null:
		super(killer, weapon_id, headshot, victim)


# --- Host ---------------------------------------------------------------------------------------

func _on_own_state(from_seat: int, state: NetState) -> void:
	if not Net.roster.has(from_seat):
		return
	if not _latest.has(from_seat):
		_latest[from_seat] = NetState.new()
	elif state.stamp <= _latest[from_seat].stamp:
		return
	_latest[from_seat].copy_from(state)
	_show(state)


## The states of the others go out as they came in, with the clock of their owners. Passing on what this machine shows would add its delay.
func _send_snapshot() -> void:
	_fill_header(_header)
	_header.count = 1 + _latest.size()
	var size: int = NetCodec.get_snapshot_size(_header.count)
	if _snapshot.size() != size:
		_snapshot.resize(size)
	NetCodec.write_header(_snapshot, _header)
	NetCodec.write_state(_snapshot, NetCodec.get_snapshot_size(0), _own)
	var i: int = 1
	for state: NetState in _latest.values():
		NetCodec.write_state(_snapshot, NetCodec.get_snapshot_size(i), state)
		i += 1
	Net.broadcast_snapshot(_snapshot)


func _fill_header(h: NetCodec.Header) -> void:
	h.tick = Engine.get_physics_frames()
	h.phase = Game.state
	h.time_left = Game.time_left
	h.time_elapsed = Game.time_elapsed
	h.scores[0] = Game.scores[0]
	h.scores[1] = Game.scores[1]


# --- Client -------------------------------------------------------------------------------------

func _on_snapshot(bytes: PackedByteArray) -> void:
	if not NetCodec.read_header(bytes, _header) or _header.tick <= _last_tick:
		return
	_last_tick = _header.tick
	_follow_match(_header)
	for i: int in _header.count:
		if NetCodec.read_state(bytes, NetCodec.get_snapshot_size(i), _incoming):
			_show(_incoming)


func _follow_match(h: NetCodec.Header) -> void:
	if _over:
		return
	for team: int in Game.TEAM_COUNT:
		if Game.scores[team] != h.scores[team]:
			Game.scores[team] = h.scores[team]
			Game.score_changed.emit(team, h.scores[team])
	Game.time_elapsed = h.time_elapsed
	if h.phase == Game.MatchState.ENDED:
		Game.time_left = h.time_left
		Game.end_match()
	else:
		# Never quite zero: the match is over when the host says so.
		Game.time_left = maxf(h.time_left, 0.1)


# --- On the screen ------------------------------------------------------------------------------

## Until the first friend is here the host sees what to type.
func _add_address_line() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_address_line = MenuStyle.label("FRIENDS JOIN AT  %s" % get_address_text(), 18, HudStyle.TEXT)
	_address_line.add_theme_font_override("font", HudStyle.FONT)
	_address_line.position = Vector2(16, 12)
	_address_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_address_line)


static func get_address_text() -> String:
	var all: PackedStringArray = Net.get_addresses()
	return "   or   ".join(all.slice(0, 3)) if not all.is_empty() else "(this machine has no network)"


## Ping, and per puppet how often the next state had not arrived when it was needed (`missed`, share of all ticks) and how many came too late.
func get_stats() -> String:
	var lines: PackedStringArray = []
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
	return "\n".join(lines) if not lines.is_empty() else "nobody else is here"
