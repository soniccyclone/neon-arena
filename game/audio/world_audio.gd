class_name WorldAudio
extends Node
## Voice pools behind Fx.play_at / Fx.play_flat. Each category has its own positional pool, so
## footsteps never steal gunfire. When a pool is full the farthest, then oldest, voice is taken.

## Emitted for every requested sound, audible or not (tests record it).
signal requested(stream: AudioStream, at: Vector3, positional: bool)

## Shots farther than this from the camera use the distant version.
const FAR_METRES: float = 38.0
const FLAT_VOICES: int = 16
## unit_size = distance of 0 dB; max_db caps close shots below the local player's own gun.
const POOLS: Dictionary = {
	&"gun": {"voices": 24, "unit_size": 14.0, "max_distance": 160.0, "max_db": -6.0, "cutoff": 3500.0, "filter_db": -18.0},
	&"step": {"voices": 14, "unit_size": 4.5, "max_distance": 22.0, "max_db": -3.0, "cutoff": 5000.0, "filter_db": -18.0},
	&"sfx": {"voices": 24, "unit_size": 8.0, "max_distance": 65.0, "max_db": 0.0, "cutoff": 4500.0, "filter_db": -20.0},
}


class Voice:
	var player: AudioStreamPlayer3D
	var distance: float = 0.0
	var started: int = 0


var _pools: Dictionary = {}
var _flat: Array[AudioStreamPlayer] = []
var _next_flat: int = 0
var _counter: int = 0


func _ready() -> void:
	for key: StringName in POOLS:
		var spec: Dictionary = POOLS[key]
		var voices: Array[Voice] = []
		for i: int in spec.voices:
			var voice: Voice = Voice.new()
			voice.player = AudioStreamPlayer3D.new()
			voice.player.bus = &"World"
			voice.player.unit_size = spec.unit_size
			voice.player.max_distance = spec.max_distance
			voice.player.max_db = spec.max_db
			voice.player.area_mask = 0 # Or it looks in every tick for areas that change its sound. There are none.
			voice.player.attenuation_filter_cutoff_hz = spec.cutoff
			voice.player.attenuation_filter_db = spec.filter_db
			add_child(voice.player)
			voices.append(voice)
		_pools[key] = voices
	for i: int in FLAT_VOICES:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(player)
		_flat.append(player)


func play_at(stream: AudioStream, at: Vector3, volume_db: float, pitch_jitter: float) -> void:
	if stream == null:
		return
	requested.emit(stream, at, true)
	var key: StringName = SoundBank.category(stream)
	var camera: Camera3D = get_viewport().get_camera_3d()
	var distance: float = camera.global_position.distance_to(at) if camera != null else 0.0
	if distance > float(POOLS[key].max_distance):
		return
	var voice: Voice = _pick(_pools[key], distance)
	if voice == null:
		return
	if distance > FAR_METRES and SoundBank.far_version(stream) != null:
		stream = SoundBank.far_version(stream)
	_counter += 1
	voice.distance = distance
	voice.started = _counter
	voice.player.stream = stream
	voice.player.volume_db = volume_db
	voice.player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	voice.player.global_position = at
	voice.player.play()
	if Perf.recording: Perf.core.count(PerfZones.Count.SOUNDS, 1)


func play_flat(stream: AudioStream, volume_db: float, bus: StringName, pitch_jitter: float) -> void:
	if stream == null:
		return
	requested.emit(stream, Vector3.ZERO, false)
	var player: AudioStreamPlayer = _flat[_next_flat]
	for i: int in FLAT_VOICES:
		var candidate: AudioStreamPlayer = _flat[(_next_flat + i) % FLAT_VOICES]
		if not candidate.playing:
			player = candidate
			break
	_next_flat = (_flat.find(player) + 1) % FLAT_VOICES
	player.stream = stream
	player.bus = bus
	player.volume_db = volume_db
	player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	player.play()
	if Perf.recording: Perf.core.count(PerfZones.Count.SOUNDS, 1)


## A free voice, else the farthest / oldest one; null when the new sound is farther than all.
func _pick(voices: Array, distance: float) -> Voice:
	var worst: Voice = null
	for voice: Voice in voices:
		if not voice.player.playing:
			return voice
		if worst == null or voice.distance > worst.distance + 2.0 \
				or (voice.distance > worst.distance - 2.0 and voice.started < worst.started):
			worst = voice
	return worst if distance <= worst.distance + 6.0 else null
