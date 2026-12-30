class_name ThirdPersonShots
extends RefCounted
## The third-person view for `viewer.gd` (`--viewer=third`), on the village street. Prints where the reticle and the muzzle are in each picture,
## to cut out and enlarge. Parts: `fire` (every weapon from the hip, the first pictures after the shot), `aim` (every gun aimed at 5, 15 and
## 40 m), `stance` (aimed crouched, in a slide and in the air at the same distances), `walls` (one behind, at the shoulder, both), `scope`.

const GUNS: Array[StringName] = [&"smg", &"pistol", &"heavy_pistol", &"volt_rifle"]
const START: Vector3 = Vector3(-20, 1.1, 4.3)

var _viewer: Node3D
var _player: Character
var _enemy: Character
var _rig: PlayerController


func _init(viewer: Node3D) -> void:
	_viewer = viewer


func take(id: StringName, part: String) -> void:
	_player = _viewer._spawn(id, 0 if id == &"male" else 1, START, -PI * 0.5)
	_rig = _viewer.PLAYER_RIG.instantiate() as PlayerController
	_rig.spectate = true
	_player.add_child(_rig)
	_enemy = _viewer._spawn(&"male", 1 - _player.team, START + Vector3(15, 0, 0), PI * 0.5)
	_enemy.invulnerable = true
	_rig.third_person = true
	if part in ["", "fire"]:
		await _fire()
	if part in ["", "aim"]:
		await _aim()
	if part in ["", "stance"]:
		await _stance()
	if part in ["", "scope"]:
		await _scope()
	if part in ["", "walls"]:
		await _walls()


func _fire() -> void:
	for weapon: StringName in GUNS + ([&"sniper", &"katana", &"hammer"] as Array[StringName]):
		if CmdArgs.extra.get("weapon", weapon) != weapon:
			continue
		await _hold(weapon)
		var melee: bool = _player.weapons.current.def.kind == WeaponDef.Kind.MELEE
		await _viewer._face(_player, _enemy, 2.0 if melee else 15.0)
		_player.intent.pitch -= 0.03 # The chest, not the head: a second shot should find somebody.
		await _viewer._wait(0.4)
		await _save("%s_hip" % weapon)
		await _viewer._swing(_player)
		if melee:
			for i: int in 4:
				await _viewer._wait(0.09)
				await _save("%s_swing_%d" % [weapon, i])
			await _viewer._wait(1.0)
			continue
		for i: int in 4:
			await _save("%s_fire_%d" % [weapon, i])
		await _viewer._wait(0.6)
		_player.intent.move = Vector2(-1, 0) # On the run the gun has moved on by the time the shot is drawn.
		await _viewer._wait(0.4)
		await _viewer._swing(_player)
		for i: int in 8:
			await _save("%s_run_%d" % [weapon, i])
		_player.intent.move = Vector2.ZERO
		await _back()


func _aim() -> void:
	for weapon: StringName in GUNS:
		if CmdArgs.extra.get("weapon", weapon) != weapon:
			continue
		await _hold(weapon)
		_player.intent.aim = true
		for metres: float in [5.0, 15.0, 40.0]:
			await _viewer._face(_player, _enemy, metres)
			await _viewer._wait(0.3)
			await _save("%s_aim_%dm" % [weapon, int(metres)])
			if metres == 15.0:
				await _viewer._swing(_player)
				for i: int in 3:
					await _save("%s_aim_fire_%d" % [weapon, i])
		_player.intent.aim = false


func _stance() -> void:
	for metres: float in [5.0, 15.0, 40.0]:
		for stance: String in ["crouch", "slide", "air"]:
			await _hold(&"smg")
			await _viewer._face(_player, _enemy, metres + (3.0 if stance == "slide" else 0.0))
			_player.intent.aim = true
			if stance == "slide":
				_player.intent.move = Vector2(0, 1)
				_player.intent.sprint = true
				await _viewer._wait(0.4)
				_player.intent.sprint = false
			_player.intent.crouch = stance != "air"
			_player.intent.jump = stance == "air"
			await _viewer._wait(0.3)
			_player.intent.look_at_point(_player.get_eye_position(), _enemy.get_head_position())
			for i: int in 6: # Follows it, on the move.
				await _viewer.get_tree().process_frame
				_player.intent.look_at_point(_player.get_eye_position() + _player.velocity / 64.0, _enemy.get_head_position())
			await _save("smg_%s_%dm" % [stance, int(metres)])
			_player.intent.clear()
			await _back()


func _scope() -> void:
	await _hold(&"sniper")
	await _viewer._face(_player, _enemy, 40.0)
	_player.intent.aim = true
	for moment: float in [0.3, 0.55, 0.64, 0.8, 1.0]:
		while _player.weapons.aim.progress < moment:
			await _viewer.get_tree().process_frame
		await _save("sniper_raise_%d" % roundi(moment * 100.0))
	await _viewer._wait(0.3)
	await _save("sniper_scope")
	_player.intent.aim = false
	await _viewer._wait(0.4)
	await _save("sniper_down")


## Against the house on the south side of the street, wherever its wall is.
func _walls() -> void:
	await _hold(&"smg")
	var wall: Dictionary = Hitscan.cast_world(_player, START + Vector3.UP, START + Vector3(0, 1, 40))
	var at: Vector3 = Vector3(wall.position.x, START.y, wall.position.z - 0.45)
	var yaws: Dictionary[String, float] = {"behind": 0.0, "right": PI * 0.5, "left": -PI * 0.5, "quarter": 0.7, "facing": PI}
	yaws["window"] = 0.0
	for name: String in yaws: # The window is at `at`, plain wall beside it.
		_player.respawn(Transform3D(Basis(Vector3.UP, yaws[name]), at + Vector3(0.0 if name == "window" else 2.2, 0, 0)))
		await _hold(&"smg")
		await _save("wall_" + name)
		_player.intent.aim = true
		await _viewer._wait(0.3)
		await _save("wall_%s_aim" % name)
		_player.intent.aim = false
		_player.intent.pitch = 0.8
		await _viewer._wait(0.4)
		await _save("wall_%s_up" % name)
		_player.intent.pitch = -0.9
		await _viewer._wait(0.4)
		await _save("wall_%s_down" % name)


func _hold(weapon: StringName) -> void:
	_viewer._provide(_player, weapon)
	_player.intent.select_weapon = weapon
	await _viewer._wait(0.9)


func _back() -> void:
	_player.respawn(Transform3D(Basis(Vector3.UP, -PI * 0.5), START))
	await _viewer._wait(0.3)


## The frame as it goes to the screen, not one drawn out of turn. Run with `--fixed-fps 60`, so that saving takes no time in the game.
func _save(shot: String) -> void:
	await RenderingServer.frame_post_draw
	var picture: Image = _viewer.get_viewport().get_texture().get_image()
	var screen: Vector2 = _viewer.get_viewport().get_visible_rect().size
	print("third_%s reticle %s muzzle %s" % [shot, _rig.get_reticle_position(screen).round(),
			_rig.camera.unproject_position(_player.visual.get_drawn_muzzle_position()).round()])
	_viewer._save_image(picture, "third_" + shot)
