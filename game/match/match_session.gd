class_name MatchSession
extends Node3D
## One team deathmatch: level, 16 characters, the player rig, warm-up, respawns and stats.
## Add it to the tree to start; remove and free it to tear everything down. Reads `Game.config`.

## `Game.end_match()` happened while this session was live.
signal finished(winning_team: int)

const CHARACTER: PackedScene = preload("res://game/character/character.tscn")
const PLAYER_RIG: PackedScene = preload("res://game/player/player_rig.tscn")
const ARENA_PATH: String = "res://game/maps/arena/arena.tscn"
const FALLBACK_LEVEL_PATH: String = "res://game/levels/greybox.tscn"
const BOT_PATH: String = "res://game/bots/bot_brain.gd"
const AVATARS: Array[StringName] = [&"male", &"female"]
const WARMUP_SEC: float = 3.0
const AMBIENCE_PATH: String = "res://game/audio/arena_ambience.tscn"
const PLAYER_NAME: String = "You"

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

## Set before adding to the tree.
var warmup_sec: float = WARMUP_SEC
var warmup_left: float = 0.0
## Not 0: the bots play the same match every time (`MatchDice`). It then begins once the ground is charted, not in the middle of that.
var seed_value: int = 0
var player: Character
var controller: PlayerController
var level: Node3D

var _brains: Array[Node] = []
var _bots: Dictionary[Character, bool] = {}
var _headshots: Dictionary[Character, int] = {}
## Dead characters and the seconds until they return.
var _respawns: Dictionary[Character, float] = {}
var _over: bool = false
## What the bots know about the map, made before they need it.
var _world: BotWorld
## How long a seeded match may still wait for that.
var _patience: float = 20.0
## Held for the bots, who ask for it when they start. Null on a client and without bots.
var _ground: BotGround


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Game.reset_match()
	if seed_value != 0:
		MatchDice.throw(seed_value)
	level = _load_level()
	add_child(level)
	if Game.authority and Game.config.bot_count > 0:
		_ground = BotGround.begin(level)
	_add_ambience()
	_spawn_everyone()
	Game.kill_reported.connect(_on_kill_reported)
	Game.match_ended.connect(_on_match_ended)
	warmup_left = warmup_sec
	controller.input_enabled = false
	controller.look_while_disabled = true  # look around during the countdown; nothing else
	_set_brains_enabled(false)
	if warmup_left <= 0.0:
		_begin()
	else:
		AudioHook.stinger(&"countdown_tick")


## The last thing behind the loading screen, with everything in the tree. What is done here costs nothing while playing.
func finish_loading() -> void:
	WarmUp.draw_all(self)
	# A seeded match does not begin without the chart (`_is_ready`). In the others the bots do without until it is there, so nobody waits for it.
	if seed_value != 0 and _ground != null:
		_ground.is_ready(true)


func _exit_tree() -> void:
	if seed_value != 0:
		MatchDice.forget()


func _physics_process(delta: float) -> void:
	if perf_on: perf_core.enter(PerfZones.Id.RULES)
	_run_rules(delta)
	if perf_on: perf_core.leave()


func _run_rules(delta: float) -> void:
	if warmup_left > 0.0:
		_prepare_bots()
		var second: int = ceili(warmup_left)
		warmup_left -= delta
		if warmup_left > 0.0 and ceili(warmup_left) != second:
			AudioHook.stinger(&"countdown_tick")
		if warmup_left <= 0.0 and not _is_ready(delta):
			warmup_left = delta * 0.5
		if warmup_left <= 0.0:
			_begin()
		return
	if _over:
		return
	for c: Character in _respawns.keys():
		_respawns[c] -= delta
		if _respawns[c] <= 0.0:
			_respawns.erase(c)
			_respawn(c, _spawn_transform(c), Game.config.spawn_protection_sec)


## The navigation map and the chart of the ground come from other threads. Bots play without them for a moment, which never takes equally long.
func _is_ready(delta: float) -> bool:
	_patience -= delta
	if seed_value == 0 or _patience <= 0.0:
		return true
	return _brains.is_empty() or (_prepare_bots() and _world.ground.is_ready(true))


## What bots know about the map takes a few milliseconds to gather, once the navigation map is there: in the countdown, not as they start.
func _prepare_bots() -> bool:
	if _brains.is_empty():
		return true
	if _world == null:
		_world = BotWorld.acquire()
	return _world.prepare(get_tree(), get_world_3d().navigation_map)


## Brings a dead character back.
func _respawn(c: Character, at: Transform3D, protection_sec: float) -> void:
	c.respawn(at, protection_sec)


func _spawn_transform(c: Character) -> Transform3D:
	return SpawnSelector.pick(get_tree(), c.team, c)


func is_over() -> bool:
	return _over


func get_respawn_left(c: Character) -> float:
	return maxf(0.0, _respawns.get(c, 0.0))


## Scoreboard rows of one team, best first:
## {character, name, kills, deaths, headshots, bot, you, alive}
func get_rows(team: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for c: Character in Game.get_team(team):
		rows.append({"character": c, "name": c.display_name, "kills": c.kills, "deaths": c.deaths,
				"headshots": _headshots.get(c, 0), "bot": _bots.has(c), "you": c == player, "alive": c.alive})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.kills != b.kills:
			return a.kills > b.kills
		if a.deaths != b.deaths:
			return a.deaths < b.deaths
		return a.name < b.name)
	return rows


func _load_level() -> Node3D:
	var path: String = MapList.get_path_of(Game.config.map)
	var scene: PackedScene = load(path) as PackedScene
	if scene == null or not scene.can_instantiate():
		push_warning("MatchSession: cannot load %s, using the greybox" % path)
		scene = load(FALLBACK_LEVEL_PATH) as PackedScene
	return scene.instantiate() as Node3D


## Sea, wind and lamp hum on the lighthouse arena, unless its scene already has them. Other maps bring their own.
func _add_ambience() -> void:
	if level.scene_file_path == ARENA_PATH and level.find_child("ArenaAmbience", true, false) == null \
			and ResourceLoader.exists(AMBIENCE_PATH):
		add_child((load(AMBIENCE_PATH) as PackedScene).instantiate())


func _spawn_everyone() -> void:
	var config: MatchConfig = Game.config
	var total: int = config.bot_count + 1
	var names: Array[String] = Callsigns.pick(config.bot_count, PLAYER_NAME)
	_spawn_player()
	if CmdArgs.autotest:
		_add_brain(player)
	@warning_ignore("integer_division")
	var own_size: int = (total + 1) / 2
	# Each bot's avatar is drawn at match start: an even mix in a random order, so both always appear.
	var bot_avatars: Array[StringName] = []
	for i: int in config.bot_count:
		bot_avatars.append(AVATARS[i % AVATARS.size()])
	bot_avatars.shuffle()
	for i: int in config.bot_count:
		var team: int = config.player_team if i < own_size - 1 else 1 - config.player_team
		var bot: Character = _spawn(names[i], team, bot_avatars[i])
		_bots[bot] = true
		_add_brain(bot)


func _spawn_player() -> void:
	player = _spawn(_get_player_name(), Game.config.player_team, Game.config.player_avatar)
	controller = PLAYER_RIG.instantiate() as PlayerController
	controller.spectate = CmdArgs.autotest
	player.add_child(controller)
	# This overlay names the weapon too; see DeathOverlay.
	controller.hud.death_notice.visible = false


func _get_player_name() -> String:
	return PLAYER_NAME


func _spawn(character_name: String, team: int, avatar: StringName) -> Character:
	return spawn_at(character_name, team, avatar, SpawnSelector.pick(get_tree(), team))


## A character of this session at a given place, without a controller. It respawns by the session's rules.
func spawn_at(character_name: String, team: int, avatar: StringName, at: Transform3D) -> Character:
	var c: Character = CHARACTER.instantiate() as Character
	c.display_name = character_name
	c.team = team
	c.avatar_id = avatar
	# Placed before entering the tree: at the origin the arena's sea KillZone would claim it.
	c.transform = at
	add_child(c)
	c.respawn(at)
	c.died.connect(_on_died.bind(c))
	return c


## Debug tools only: takes in a bot that was added while the session runs, or lets go of a character about to be removed.
func adopt_bot(c: Character, brain: Node) -> void:
	_bots[c] = true
	_brains.append(brain)


func forget_character(c: Character) -> void:
	_bots.erase(c)
	_headshots.erase(c)
	_respawns.erase(c)
	_brains = _brains.filter(func(brain: Node) -> bool: return brain.get_parent() != c)


## The real bot AI when it exists and compiles, else a stationary shooter.
func _add_brain(c: Character) -> void:
	var brain: Node = null
	if ResourceLoader.exists(BOT_PATH):
		var script: GDScript = load(BOT_PATH) as GDScript
		if script != null and script.can_instantiate():
			brain = script.new() as Node
			brain.set(&"difficulty", Game.config.difficulty)
	if brain == null:
		var dummy: DummyBrain = DummyBrain.new()
		dummy.mode = DummyBrain.Mode.SHOOTER
		brain = dummy
	if seed_value != 0:
		MatchDice.give(seed_value, _brains.size(), c, brain)
	c.add_child(brain)
	_brains.append(brain)


func _set_brains_enabled(enabled: bool) -> void:
	for brain: Node in _brains:
		brain.process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED


func _begin() -> void:
	warmup_left = 0.0
	Game.start_match()
	_set_brains_enabled(true)
	controller.input_enabled = true
	controller.look_while_disabled = false
	var view: Vector2 = controller.get_view()
	for c: Character in Game.characters:
		c.respawn(c.global_transform, Game.config.spawn_protection_sec)
	# The respawn resets the view to the spawn's facing; keep where the player was looking.
	controller.set_view(view)
	AudioHook.stinger(&"countdown_go")
	AudioHook.stinger(&"match_start")


func _on_died(_killer: Character, _weapon_id: StringName, _headshot: bool, victim: Character) -> void:
	_respawns[victim] = Game.config.respawn_delay_sec


func _on_kill_reported(killer: Character, victim: Character, _weapon_id: StringName, headshot: bool) -> void:
	if headshot and killer != null and killer.team != victim.team:
		_headshots[killer] = _headshots.get(killer, 0) + 1


func _on_match_ended(winning_team: int) -> void:
	_over = true
	_respawns.clear()
	_set_brains_enabled(false)
	for c: Character in Game.characters:
		c.intent.clear()
	controller.input_enabled = false
	controller.hud.visible = false
	finished.emit(winning_team)
