extends Node3D
## Visual check: stages shots in the arena, saves docs/shots/vis_*.png and quits.
##   godot --path . game/visuals/viewer.tscn --resolution 1280x720 -- --autotest --viewer=all
## `--viewer` = arena | avatars | fp | all.

const CHARACTER: PackedScene = preload("res://game/character/character.tscn")
const PLAYER_RIG: PackedScene = preload("res://game/player/player_rig.tscn")
## [name, camera position, look target]
const ARENA_SHOTS: Array[Array] = [
	["overview", Vector3(-48, 40, 58), Vector3(0, 0, -2)],
	["spawn", Vector3(-44, 2.7, 8), Vector3(0, 4, -4)],
	["middle", Vector3(-12, 2.7, 10), Vector3(4, 7, -8)],
	["harbour", Vector3(-16, 3.5, 27), Vector3(16, 2, 29)],
]

var _camera: Camera3D = Camera3D.new()


func _ready() -> void:
	add_child((load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate())
	add_child(_camera)
	_camera.fov = 74.0
	_camera.far = 4000.0
	get_tree().create_timer(14.0).timeout.connect(get_tree().quit)
	var what: String = CmdArgs.extra.get("viewer", "all")
	await _wait(0.6)
	if what in ["arena", "all"]:
		for shot: Array in ARENA_SHOTS:
			_look(shot[1], shot[2])
			await _wait(0.3)
			await _save(shot[0])
	if what in ["avatars", "all"]:
		await _avatars()
	if what in ["fp", "all"]:
		await _first_person()
	get_tree().quit()


func _avatars() -> void:
	# An open stretch of the village street.
	var base: Vector3 = Vector3(-12, 1.1, 9)
	var specs: Array[Dictionary] = [
		{"id": &"male", "team": 0, "weapon": &"smg", "move": Vector2.ZERO},
		{"id": &"female", "team": 1, "weapon": &"smg", "move": Vector2(0, 1)},
		{"id": &"male", "team": 1, "weapon": &"pistol", "move": Vector2.ZERO, "crouch": true},
		{"id": &"female", "team": 0, "weapon": &"katana", "move": Vector2.ZERO},
		{"id": &"male", "team": 0, "weapon": &"pistol", "move": Vector2(1, 0), "pitch": 0.6},
		{"id": &"female", "team": 1, "weapon": &"smg", "move": Vector2.ZERO, "die": true},
	]
	var cast: Array[Character] = []
	for i: int in specs.size():
		var spec: Dictionary = specs[i]
		var c: Character = _spawn(spec.id, spec.team, base + Vector3((i - 2.5) * 1.35, 0, 0), PI)
		c.intent.select_weapon = spec.weapon
		c.intent.crouch = spec.get("crouch", false)
		cast.append(c)
	await _wait(0.6)
	for i: int in specs.size():
		cast[i].intent.move = specs[i].move
		cast[i].intent.pitch = specs[i].get("pitch", 0.0)
	await _wait(0.25)
	# Freeze the bodies where they are; velocity is kept, so the legs keep running.
	for c: Character in cast:
		c.set_physics_process(false)
		c.intent.clear()
	cast[5].kill()
	await _wait(1.2)
	_look(base + Vector3(0, 1.7, 5.2), base + Vector3(0, 0.8, 0))
	await _wait(0.1)
	await _save("avatars_front")
	_look(base + Vector3(6.5, 1.8, 1.2), base + Vector3(0, 0.9, 0))
	await _wait(0.1)
	await _save("avatars_side")
	for c: Character in cast:
		c.queue_free()
	var far: Array[Character] = [_spawn(&"male", 0, Vector3(20, 1.1, 3.6), PI * 0.5),
			_spawn(&"female", 1, Vector3(20, 1.1, 5), PI * 0.5)]
	await _wait(0.4)
	_look(Vector3(-20, 2.7, 4.3), Vector3(20, 2.0, 4.3))
	await _wait(0.1)
	await _save("range_40m")
	for c: Character in far:
		c.queue_free()


func _first_person() -> void:
	var player: Character = _spawn(&"male", 1, Vector3(-13, 1.1, 9.5), -PI * 0.5)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	player.add_child(rig)
	var enemy: Character = _spawn(&"female", 0, Vector3(-7, 1.1, 9), PI * 0.5)
	enemy.intent.yaw = PI * 0.5
	for weapon: StringName in [&"smg", &"pistol", &"katana"]:
		player.intent.select_weapon = weapon
		await _wait(0.8)
		await _save("fp_%s" % weapon)
		if weapon != &"katana":
			enemy.health = Character.MAX_HEALTH
			await _wait(0.2) # Saving a file makes one very long frame, which would skip the flash.
			player.intent.fire = true
			await player.fired
			await get_tree().process_frame
			await get_tree().process_frame
			await _save("fp_%s_fire" % weapon)
			player.intent.fire = false
	# Both cuts of the katana, in steps.
	enemy.kill()
	player.intent.fire = true
	for i: int in 8:
		await _wait(0.07)
		await _save("swing_%d" % i)


func _spawn(id: StringName, team: int, at: Vector3, yaw: float) -> Character:
	var c: Character = CHARACTER.instantiate() as Character
	c.avatar_id = id
	c.team = team
	add_child(c)
	c.respawn(Transform3D(Basis(Vector3.UP, yaw), at))
	return c


func _look(from: Vector3, at: Vector3) -> void:
	_camera.look_at_from_position(from, at)
	_camera.make_current()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _save(shot: String) -> void:
	CmdArgs.save_screenshot("docs/shots/vis_%s.png" % shot)
