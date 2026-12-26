extends Node
## Autoload `Audio`: menu one-shots (UI bus), match stingers (UI bus) and cross-faded music.
## Unknown names warn once and do nothing. In-world sounds go through `Fx.play_at` / `play_flat`.

## Every accepted request, for tests. `kind` is &"ui", &"stinger" or &"music".
signal requested(kind: StringName, sound: StringName)

## name -> [stream, volume dB]
const UI_SOUNDS: Dictionary = {
	&"hover": [preload("res://assets/audio/ui_hover.wav"), -8.0],
	&"click": [preload("res://assets/audio/ui_click.wav"), -5.0],
	&"back": [preload("res://assets/audio/ui_back.wav"), -5.0],
	&"start": [preload("res://assets/audio/ui_start.wav"), -3.0],
}
const STINGERS: Dictionary = {
	&"match_start": [preload("res://assets/audio/match_start.wav"), -4.0],
	&"countdown_tick": [preload("res://assets/audio/countdown_tick.wav"), -5.0],
	&"countdown_go": [preload("res://assets/audio/countdown_go.wav"), -4.0],
	&"one_minute": [preload("res://assets/audio/one_minute.wav"), -5.0],
	&"victory": [preload("res://assets/audio/victory.wav"), -3.0],
	&"defeat": [preload("res://assets/audio/defeat.wav"), -3.0],
	&"draw": [preload("res://assets/audio/draw.wav"), -3.0],
}
const MUSIC: Dictionary = {
	&"menu": [preload("res://assets/audio/music/menu.ogg"), -5.0],
	&"match": [preload("res://assets/audio/music/match.ogg"), -10.0],
}
## Seconds after the result stinger before menu music returns on the results screen.
const RESULTS_MUSIC_DELAY: float = 4.5
const FADE_SEC: float = 1.5
const SILENT_DB: float = -60.0

## The music track currently requested, &"" for none.
var current_music: StringName = &""

var _ui: Array[AudioStreamPlayer] = []
var _stings: Array[AudioStreamPlayer] = []
var _music: Array[AudioStreamPlayer] = []
var _active: int = 0
var _next_ui: int = 0
var _next_sting: int = 0
var _fade: Tween
var _warned: Dictionary = {}
var _last_sting_ms: Dictionary = {}
var _previous_time_left: float = 0.0
## Seconds of running time, also while the game is paused.
var _clock: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i: int in 4:
		_ui.append(_make_player(&"UI"))
	for i: int in 3:
		_stings.append(_make_player(&"UI"))
	for i: int in 2:
		_music.append(_make_player(&"Music"))
	for entry: Array in MUSIC.values():
		(entry[0] as AudioStreamOggVorbis).loop = true
	Game.match_ended.connect(_on_match_ended)


func _process(delta: float) -> void:
	_clock += delta
	var left: float = Game.time_left
	if Game.state == Game.MatchState.PLAYING and Game.config.time_limit_sec > 60.0 \
			and _previous_time_left > 60.0 and left <= 60.0:
		stinger(&"one_minute")
	_previous_time_left = left


## &"hover", &"click", &"back", &"start".
func ui(sound: StringName) -> void:
	if not UI_SOUNDS.has(sound):
		_warn("ui", sound)
		return
	requested.emit(&"ui", sound)
	_next_ui = (_next_ui + 1) % _ui.size()
	_start(_ui[_next_ui], UI_SOUNDS[sound])


## &"match_start", &"countdown_tick", &"countdown_go", &"one_minute", &"victory", &"defeat", &"draw".
## A repeat of the same cue within a moment is ignored, so two systems may both ask for it.
func stinger(sound: StringName) -> void:
	if not STINGERS.has(sound):
		_warn("stinger", sound)
		return
	var now: int = int(_clock * 1000.0)
	var window_ms: int = 500 if sound in [&"countdown_tick", &"countdown_go"] else 2500
	# Only one result per match, whichever of the three is asked for first.
	var key: StringName = &"result" if sound in [&"victory", &"defeat", &"draw"] else sound
	if now - int(_last_sting_ms.get(key, -100000)) < window_ms:
		return
	_last_sting_ms[key] = now
	requested.emit(&"stinger", sound)
	_next_sting = (_next_sting + 1) % _stings.size()
	_start(_stings[_next_sting], STINGERS[sound])


## &"menu", &"match" or &"" (stop). Cross-fades; asking for the current track does nothing.
func music(sound: StringName) -> void:
	if sound != &"" and not MUSIC.has(sound):
		_warn("music", sound)
		return
	requested.emit(&"music", sound)
	if sound == current_music:
		return
	current_music = sound
	if _fade != null:
		_fade.kill()
	_fade = create_tween().set_parallel()
	var old: AudioStreamPlayer = _music[_active]
	_active = 1 - _active
	var new: AudioStreamPlayer = _music[_active]
	if old.playing:
		_fade.tween_property(old, "volume_db", SILENT_DB, FADE_SEC)
		_fade.tween_callback(old.stop).set_delay(FADE_SEC)
	new.stop()
	if sound != &"":
		new.stream = MUSIC[sound][0]
		new.volume_db = SILENT_DB
		new.play()
		_fade.tween_property(new, "volume_db", float(MUSIC[sound][1]), FADE_SEC).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	elif not old.playing:
		_fade.kill()


func _on_match_ended(winning_team: int) -> void:
	music(&"")
	var player: Character = Game.local_player
	var team: int = player.team if is_instance_valid(player) else Game.config.player_team
	if winning_team < 0:
		stinger(&"draw")
	else:
		stinger(&"victory" if winning_team == team else &"defeat")
	get_tree().create_timer(RESULTS_MUSIC_DELAY).timeout.connect(_resume_menu_music)


## Unless a rematch or a menu has already chosen a track.
func _resume_menu_music() -> void:
	if current_music == &"" and Game.state != Game.MatchState.PLAYING:
		music(&"menu")


func _make_player(bus: StringName) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


func _start(player: AudioStreamPlayer, entry: Array) -> void:
	player.stream = entry[0]
	player.volume_db = entry[1]
	player.play()


func _warn(kind: String, sound: StringName) -> void:
	var key: String = "%s/%s" % [kind, sound]
	if not _warned.has(key):
		_warned[key] = true
		push_warning("Audio.%s: unknown sound '%s'" % [kind, sound])
