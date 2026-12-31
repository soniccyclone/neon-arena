extends Node
## Autoload `Game`: match configuration, live match state, scores and the character registry.
## Holds state and rules only. Spawning, menus and scene changes belong to the match flow.

enum MatchState { IDLE, PLAYING, ENDED }

## A character died. `killer` is null for world deaths and equals `victim` for suicides.
signal kill_reported(killer: Character, victim: Character, weapon_id: StringName, headshot: bool)
signal score_changed(team: int, score: int)
signal match_state_changed(state: MatchState)
## `winning_team` is -1 for a draw.
signal match_ended(winning_team: int)
signal character_registered(character: Character)
signal character_unregistered(character: Character)
## Only without `authority`: a hit landed on this machine, and the host is to say what it does.
signal damage_claimed(victim: Character, amount: float, attacker: Character, weapon_id: StringName, headshot: bool)
## Only without `authority`: a character that is moved here fell into the sea or a pit, and the host is to say so.
signal world_death_claimed(victim: Character, cause: StringName)
## Something here has thrown a character that another machine moves: that one is to be told.
signal knock_claimed(victim: Character, impulse: Vector3, by: Character, weapon_id: StringName)

const TEAM_COUNT: int = 2
const TEAM_NAMES: Array[String] = ["CYAN", "AMBER"]
const TEAM_COLORS: Array[Color] = [Color(0.1, 0.9, 1.0), Color(1.0, 0.46, 0.05)]

var config: MatchConfig = MatchConfig.new()
var state: MatchState = MatchState.IDLE
var scores: Array[int] = [0, 0]
## False on a client of a net match: health, deaths, the score and the end of the match are up to the host, and this machine shows what it is told.
var authority: bool = true
## Seconds left; meaningless when `config.time_limit_sec` is 0.
var time_left: float = 0.0
var time_elapsed: float = 0.0
## Every Character in the tree, alive or dead.
var characters: Array[Character] = []
## The human's character, or null.
var local_player: Character = null


func _physics_process(delta: float) -> void:
	if state != MatchState.PLAYING:
		return
	time_elapsed += delta
	if config.time_limit_sec > 0.0:
		time_left = maxf(0.0, time_left - delta)
		if time_left <= 0.0 and authority:
			end_match()


## Resets scores and per-character stats and starts the clock.
func start_match() -> void:
	scores = [0, 0]
	time_elapsed = 0.0
	time_left = config.time_limit_sec
	for c: Character in characters:
		c.kills = 0
		c.deaths = 0
	for team: int in TEAM_COUNT:
		score_changed.emit(team, 0)
	_set_state(MatchState.PLAYING)


func end_match() -> void:
	if state != MatchState.PLAYING:
		return
	_set_state(MatchState.ENDED)
	match_ended.emit(get_leading_team())


## Back to IDLE, e.g. when returning to the menu.
func reset_match() -> void:
	scores = [0, 0]
	_set_state(MatchState.IDLE)


func get_leading_team() -> int:
	if scores[0] == scores[1]:
		return -1
	return 0 if scores[0] > scores[1] else 1


## Called by Character when it dies. Enemy kills score only while a match is PLAYING. Without `authority` it only counts for the scoreboard and tells
## the kill feed.
func report_kill(killer: Character, victim: Character, weapon_id: StringName, headshot: bool) -> void:
	if state != MatchState.ENDED:
		victim.deaths += 1
		if killer != null and killer != victim and killer.team != victim.team:
			killer.kills += 1
			if state == MatchState.PLAYING and authority:
				scores[killer.team] += 1
				score_changed.emit(killer.team, scores[killer.team])
	kill_reported.emit(killer, victim, weapon_id, headshot)
	if authority and state == MatchState.PLAYING and config.kill_limit > 0 and scores.max() >= config.kill_limit:
		end_match()


func register_character(character: Character) -> void:
	if not characters.has(character):
		characters.append(character)
		character.number = characters.size()
		character_registered.emit(character)


func unregister_character(character: Character) -> void:
	if characters.has(character):
		characters.erase(character)
		if local_player == character:
			local_player = null
		character_unregistered.emit(character)


func get_team(team: int) -> Array[Character]:
	return characters.filter(func(c: Character) -> bool: return c.team == team)


func get_living_enemies(team: int) -> Array[Character]:
	return characters.filter(func(c: Character) -> bool: return c.alive and c.team != team)


func team_color(team: int) -> Color:
	return TEAM_COLORS[clampi(team, 0, TEAM_COUNT - 1)]


func _set_state(new_state: MatchState) -> void:
	if state != new_state:
		state = new_state
		match_state_changed.emit(state)
