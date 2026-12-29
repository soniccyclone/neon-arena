extends TestBase
## Every sound file is sane, every name resolves, and every gameplay trigger requests its sound.

const AUDIO_DIR: String = "res://assets/audio/"
const LOOPS: Array[String] = ["ambience_sea_wind.wav", "lamp_hum.wav"]

var _heard: Array[AudioStream] = []


func setup() -> void:
	await super()
	Fx.sounds.requested.connect(_record)


func _record(stream: AudioStream, _at: Vector3, _positional: bool) -> void:
	_heard.append(stream)


# --- Files ---------------------------------------------------------------------------------------

func test_audio_wav_files_are_sane() -> void:
	var count: int = 0
	for file: String in DirAccess.get_files_at(AUDIO_DIR):
		if not file.ends_with(".wav"):
			continue
		count += 1
		var stream: AudioStreamWAV = load(AUDIO_DIR + file) as AudioStreamWAV
		check(stream != null, file + " imports")
		if stream == null:
			continue
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(AUDIO_DIR + file)
		check(bytes.decode_u16(34) == 16 and bytes.decode_u32(24) == 44100, file + " is 16-bit 44.1 kHz")
		var channels: int = bytes.decode_u16(22)
		var frames: int = bytes.decode_u32(40) / (2 * channels)
		var length: float = frames / 44100.0
		check(absf(stream.get_length() - length) < 0.02, file + " imported length matches")
		var longest: float = 30.1 if LOOPS.has(file) else 4.1
		check(length >= 0.04 and length <= longest, "%s length %.2f s" % [file, length])
		var peak: int = 0
		var energy: float = 0.0
		for i: int in frames * channels:
			var s: int = bytes.decode_s16(44 + i * 2)
			peak = maxi(peak, absi(s))
			energy += float(s) * s
		var peak_db: float = linear_to_db(peak / 32767.0)
		var rms_db: float = linear_to_db(sqrt(energy / (frames * channels)) / 32767.0)
		check(peak_db >= -12.0 and peak_db <= -0.3, "%s peak %.1f dBFS" % [file, peak_db])
		# Loops are sustained; one-shots are mostly silence around a transient.
		var floor_db: float = -26.0 if LOOPS.has(file) else -32.0
		check(rms_db >= floor_db and rms_db <= -8.0, "%s RMS %.1f dBFS" % [file, rms_db])
		if LOOPS.has(file):
			check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, file + " imported as a loop")
			for c: int in channels:
				var first: int = bytes.decode_s16(44 + c * 2)
				var last: int = bytes.decode_s16(44 + ((frames - 1) * channels + c) * 2)
				var typical: int = 0
				for i: int in range(1, 4000):
					typical = maxi(typical, absi(bytes.decode_s16(44 + (i * channels + c) * 2) - bytes.decode_s16(44 + ((i - 1) * channels + c) * 2)))
				check(absi(first - last) <= typical, "%s seam step %d, neighbours up to %d" % [file, absi(first - last), typical])
	check(count >= 70, "found %d wav files" % count)


func test_audio_references_exist() -> void:
	var pattern: RegEx = RegEx.create_from_string("res://assets/audio/[\\w/]+\\.(wav|ogg|tres)")
	var found: int = 0
	var folders: Array[String] = ["res://game", "res://assets/audio/streams"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub: String in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
		for file: String in DirAccess.get_files_at(folder):
			if not file.get_extension() in ["gd", "tres", "tscn"]:
				continue
			for m: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(folder.path_join(file))):
				found += 1
				check(load(m.get_string()) is AudioStream, "%s -> %s" % [file, m.get_string()])
	check(found > 50, "found %d references" % found)


func test_audio_weapon_defs_are_complete() -> void:
	for id: String in ["katana", "pistol", "smg", "sniper", "hammer", "volt_rifle"]:
		var def: WeaponDef = load("res://game/weapons/defs/%s.tres" % id) as WeaponDef
		var fields: Array[StringName] = [&"fire_sound", &"draw_sound", &"holster_sound"]
		if def.kind == WeaponDef.Kind.MELEE:
			fields.append_array([&"hit_sound", &"shockwave_sound", &"discard_sound"] if def.shockwave_radius > 0.0 else [&"hit_sound", &"wall_sound"])
		else:
			fields.append_array([&"dry_sound", &"reload_start_sound", &"reload_end_sound"])
			fields.append_array([&"cycle_sound", &"eject_sound"] if def.reload_per_round else [&"reload_mid_sound"])
		for field: StringName in fields:
			check(def.get(field) != null, "%s has %s" % [id, field])


# --- Audio autoload ------------------------------------------------------------------------------

func test_audio_names_resolve() -> void:
	var accepted: Array[String] = []
	var record: Callable = func(kind: StringName, sound: StringName) -> void: accepted.append("%s/%s" % [kind, sound])
	Audio.requested.connect(record)
	for sound: StringName in [&"hover", &"click", &"back", &"start"]:
		Audio.ui(sound)
		check(accepted.has("ui/%s" % sound), "ui %s" % sound)
	for sound: StringName in [&"match_start", &"countdown_tick", &"countdown_go", &"one_minute", &"victory", &"defeat", &"draw"]:
		Audio._last_sting_ms.clear()
		Audio.stinger(sound)
		check(accepted.has("stinger/%s" % sound), "stinger %s" % sound)
	for sound: StringName in [&"menu", &"match", &""]:
		Audio.music(sound)
		check(Audio.current_music == sound, "music '%s'" % sound)
	var before: int = accepted.size()
	Audio.ui(&"nope")
	Audio.ui(&"nope")
	Audio.stinger(&"nope")
	Audio.music(&"nope")
	check(accepted.size() == before, "unknown names are ignored")
	Audio.requested.disconnect(record)


func test_audio_match_end_and_one_minute_cues() -> void:
	var cues: Array[StringName] = []
	var record: Callable = func(kind: StringName, sound: StringName) -> void:
		if kind == &"stinger":
			cues.append(sound)
	Audio.requested.connect(record)
	Audio._last_sting_ms.clear()
	Game.config.time_limit_sec = 120.0
	Game.config.player_team = 0
	Game.start_match()
	Audio._previous_time_left = 60.01
	Game.time_left = 59.99
	Audio._process(DT)
	Audio.stinger(&"one_minute")
	Game.scores = [3, 1]
	Game.end_match()
	Audio.stinger(&"draw")
	check(cues == [&"one_minute", &"victory"], "cues were %s" % [cues])
	Audio.requested.disconnect(record)


func test_audio_buses() -> void:
	for bus: String in ["Master", "SFX", "UI", "Music", "World"]:
		check(AudioServer.get_bus_index(bus) >= 0, "bus " + bus)
	check(AudioServer.get_bus_effect(0, 0) is AudioEffectHardLimiter, "limiter on Master")


func test_audio_ambience_scene() -> void:
	var scene: Node3D = (load("res://game/audio/arena_ambience.tscn") as PackedScene).instantiate() as Node3D
	var marker: Marker3D = Marker3D.new()
	marker.name = "lighthouse_top"
	add_child(marker)
	marker.position = Vector3(1, 22, 3)
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	var hum: AudioStreamPlayer3D = scene.get_node("LampHum") as AudioStreamPlayer3D
	check((scene.get_node("Bed") as AudioStreamPlayer).playing and hum.playing, "both loops play")
	check(hum.global_position.is_equal_approx(marker.position), "hum sits at the lighthouse top")


# --- Gameplay triggers ---------------------------------------------------------------------------

## Steps characters together with their audio, which normally runs on real physics frames.
func _run(characters: Array[Character], ticks: int) -> void:
	for i: int in ticks:
		step(characters, 1)
		for c: Character in characters:
			_audio(c)._physics_process(DT)


func _audio(c: Character) -> CharacterAudio:
	for child: Node in c.get_node("CharacterFx").get_children():
		if child is CharacterAudio:
			return child as CharacterAudio
	return null


func _local(c: Character) -> void:
	(c.get_node("CharacterFx") as CharacterFx).is_local = true
	Game.local_player = c


func _expect(stream: AudioStream, what: String) -> void:
	check(stream != null and _heard.has(stream), what + " requested")


func test_audio_guns_and_reload() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	_local(a)
	for id: StringName in [&"pistol", &"smg"]:
		_heard.clear()
		var previous: WeaponDef = a.weapons.current.def
		a.intent.select_weapon = id
		_run([a], 40)
		var def: WeaponDef = a.weapons.current.def
		if previous != def:
			_expect(def.draw_sound, "%s draw" % id)
			_expect(previous.holster_sound, "%s holstering" % previous.id)
		a.intent.fire = true
		_run([a], 3)
		a.intent.fire = false
		_expect(def.fire_sound, "%s shot" % id)
		a.intent.reload = true
		_run([a], seconds(def.reload_time) + 6)
		_expect(def.reload_start_sound, "%s magazine out" % id)
		_expect(def.reload_mid_sound, "%s magazine in" % id)
		_expect(def.reload_end_sound, "%s reload finish" % id)
		check(_heard.count(def.reload_mid_sound) == 1, "magazine-in plays once")
		_heard.clear()
		a.dry_fired.emit(a.weapons.current)
		_expect(def.dry_sound, "%s dry fire" % id)


func test_audio_sniper_and_pickups() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	_local(a)
	var def: WeaponDef = load("res://game/weapons/defs/sniper.tres") as WeaponDef
	a.weapons.take(def, 4, 8)
	_expect(SoundBank.PICKUP, "pickup")
	_run([a], 40)
	_heard.clear()
	a.intent.fire_pressed = true
	_run([a], 2)
	_expect(def.fire_sound, "shot")
	check(not _heard.has(def.cycle_sound), "the bolt comes later")
	_run([a], seconds(def.fire_interval))
	check(_heard.count(def.cycle_sound) == 1, "one bolt cycle")
	check(def.fire_sound == SoundBank.SNIPER_FIRE and SoundBank.far_version(def.fire_sound) == SoundBank.SNIPER_FAR, "distant version")
	check(SoundBank.category(def.fire_sound) == &"gun", "gun pool")
	var pickup: WeaponPickup = WeaponPickup.place(self, def)
	pickup._appear()
	_expect(SoundBank.PICKUP_RESPAWN, "pickup back")


func test_audio_volt_rifle_sounds_every_cell() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	_local(a)
	var def: WeaponDef = load("res://game/weapons/defs/volt_rifle.tres") as WeaponDef
	a.weapons.take(def, 6, 20)
	_run([a], 40)
	_heard.clear()
	a.intent.fire_pressed = true
	_run([a], 2)
	_expect(def.fire_sound, "shot")
	_run([a], seconds(def.fire_interval))
	var longest: float = maxf(def.cycle_at * def.fire_interval + def.cycle_sound.get_length(), def.eject_at * def.fire_interval + def.eject_sound.get_length())
	check(longest < def.fire_interval, "the bolt and the cell are quiet again before the next shot: %.2f s" % longest)
	check(_heard.count(def.cycle_sound) == 1 and not _heard.has(def.eject_sound), "the first shot from a cell: only the bolt")
	_heard.clear()
	a.intent.fire_pressed = true
	_run([a], seconds(def.fire_interval) + 2)
	check(_heard.count(def.cycle_sound) == 1 and _heard.count(def.eject_sound) == 1, "the second: the bolt, which throws the cell off")
	_heard.clear()
	a.intent.reload = true
	_run([a], seconds(def.reload_time * 3.0) + 4)
	check(_heard.count(def.reload_start_sound) == 1, "starts once")
	check(_heard.count(def.reload_end_sound) == 3 and not _heard.has(def.eject_sound), "three cells in, none out")
	check(SoundBank.far_version(def.fire_sound) == SoundBank.VOLT_FAR and SoundBank.category(def.fire_sound) == &"gun", "distant version, gun pool")


func test_audio_katana() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var b: Character = spawn(Vector3(0, 0, 10.8), 1)
	a.intent.select_weapon = &"katana"
	_run([a], 30)
	var def: WeaponDef = a.weapons.current.def
	_heard.clear()
	aim(a, b.get_aim_point())
	a.intent.fire = true
	_run([a], 12)
	a.intent.fire = false
	_expect(def.fire_sound, "swing")
	_expect(def.hit_sound, "flesh hit")
	_heard.clear()
	var c: Character = spawn(Vector3(-3, 0, -5.4), 0)
	c.intent.select_weapon = &"katana"
	_run([c], 30)
	c.intent.fire = true
	_run([c], 12)
	_expect(def.wall_sound, "wall clang")


func test_audio_hammer() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	spawn(Vector3(0, 0, 10.4), 1)
	var def: WeaponDef = load("res://game/weapons/defs/hammer.tres") as WeaponDef
	a.weapons.take(def, 1, 0)
	_run([a], 40)
	_heard.clear()
	a.intent.fire_pressed = true
	_run([a], 8)
	check(_heard == [def.fire_sound], "only the swing before the hit")
	_run([a], 18)
	_expect(def.shockwave_sound, "shockwave")
	_expect(def.hit_sound, "crushing hit")
	check(not _heard.has(def.discard_sound), "it lasts to the end of the swing")
	_run([a], 40)
	_expect(def.discard_sound, "burning out")
	check(def.shockwave_sound == SoundBank.HAMMER_SLAM and SoundBank.far_version(def.shockwave_sound) == SoundBank.HAMMER_FAR, "distant version")
	check(SoundBank.category(def.shockwave_sound) == &"gun", "gun pool")


func test_audio_impact_and_near_miss() -> void:
	var player: Character = spawn(Vector3(0, 0, 4), 0)
	_local(player)
	var enemy: Character = spawn(Vector3(0, 0, 14), 1)
	equip(enemy, &"pistol")
	make_precise(enemy)
	CharacterAudio._last_whiz_ms = -1000
	_heard.clear()
	aim(enemy, player.get_eye_position() + Vector3(0.9, 0, 0))
	enemy.intent.fire_pressed = true
	step([enemy], 1)
	_expect(SoundBank.WHIZ, "near miss")
	_expect(SoundBank.IMPACT, "bullet impact")


func test_audio_damage_death_respawn_heartbeat() -> void:
	var a: Character = spawn(Vector3(0, 0, 12), 0)
	var b: Character = spawn(Vector3(0, 0, 4), 1)
	_local(a)
	_heard.clear()
	a.take_damage(80.0, b, &"smg")
	_expect(SoundBank.HURT, "own damage thud")
	_run([a], 2)
	_expect(SoundBank.HEARTBEAT, "low health heartbeat")
	b.take_damage(10.0, a, &"smg")
	_expect(SoundBank.SUIT_ZAP, "enemy suit zap")
	a.take_damage(80.0, b, &"smg")
	_expect(SoundBank.DEATH, "death")
	_heard.clear()
	_run([a], seconds(2.0))
	check(not _heard.has(SoundBank.HEARTBEAT), "no heartbeat when dead")
	a.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 12)))
	_expect(SoundBank.RESPAWN, "respawn")


func test_audio_jump_land_and_steps() -> void:
	var a: Character = spawn(Vector3(0, 0, 14), 0)
	_run([a], 10)
	_heard.clear()
	a.intent.jump = true
	_run([a], 2)
	a.intent.jump = false
	_run([a], seconds(1.2))
	_expect(SoundBank.JUMP, "jump")
	_expect(SoundBank.LAND_SOFT, "soft landing")
	a.landed.emit(12.0)
	_expect(SoundBank.LAND_HARD, "hard landing")
	_heard.clear()
	a.intent.move = Vector2(0, 1)
	_run([a], seconds(1.0))
	_expect(SoundBank.STEP_HARD, "walking steps")
	_heard.clear()
	a.intent.crouch = true
	a.intent.yaw = PI
	_run([a], seconds(2.0))
	_expect(SoundBank.STEP_HARD, "crouched steps")


func test_audio_slide() -> void:
	var a: Character = spawn(Vector3(0, 0, 18), 0)
	a.intent.move = Vector2(0, 1)
	a.intent.sprint = true
	_run([a], seconds(0.5))
	_heard.clear()
	a.intent.crouch = true
	_run([a], seconds(0.7))
	check(a.sliding and _heard == [SoundBank.SLIDE], "one scrape and no steps while sliding: %s" % [_heard])


func test_audio_dodge() -> void:
	var a: Character = spawn(Vector3(0, 0, 18), 0)
	_heard.clear()
	a.intent.move = Vector2(0, 1)
	a.intent.dodge = true
	_run([a], seconds(0.3))
	check(a.dodging and _heard == [SoundBank.ROLL], "one whoosh and no steps in a roll: %s" % [_heard])


func test_audio_soft_ground() -> void:
	var ground: StaticBody3D = StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(4, 0.2, 4)
	ground.add_child(shape)
	add_child(ground)
	ground.position = Vector3(0, 5, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var a: Character = spawn(Vector3(0, 5.12, 0), 0)
	_run([a], 10)
	_heard.clear()
	a.footstep.emit()
	_expect(SoundBank.STEP_SOFT, "grass step")


func test_audio_gunfire_category_and_distance() -> void:
	check(SoundBank.category(SoundBank.SMG_FIRE) == &"gun", "smg uses the gun pool")
	check(SoundBank.category(SoundBank.STEP_HARD) == &"step", "steps have their own pool")
	check(SoundBank.far_version(SoundBank.PISTOL_FIRE) == SoundBank.PISTOL_FAR, "distant pistol")
	var camera: Camera3D = Camera3D.new()
	add_child(camera)
	camera.make_current()
	for i: int in 60:
		Fx.play_at(SoundBank.SMG_FIRE, Vector3(0, 0, -80))
	var far: int = 0
	for child: Node in Fx.sounds.get_children():
		var voice: AudioStreamPlayer3D = child as AudioStreamPlayer3D
		if voice != null and voice.playing and voice.stream == SoundBank.SMG_FAR:
			far += 1
	check(far > 0 and far <= 24, "far shots use the filtered set within the pool (%d)" % far)
