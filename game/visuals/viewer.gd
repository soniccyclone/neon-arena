extends Node3D
## Visual check: stages shots in the arena, saves docs/shots/vis_*.png and quits.
##   godot --path . game/visuals/viewer.tscn --resolution 1280x720 -- --autotest --viewer=all
## `--viewer` = arena | avatars | fp | all, shadows (blob shadows: flat, slope, in the air), slide (a crouch slide from both views), roll (a dodge roll from both views), aim (iron sights), swing (katana cuts on the body, as strips), or arms: the first-person arms with every weapon at every
## moment, saved as arms_<avatar>_<weapon>_<moment>.png. For arms, `--avatar=male|female` and
## `--viewer=aim` saves aim_<weapon>.png (enemy at 15 m, head on the centre), _10m, _30m, _40m, _raise (half way up; _raise_25 and _raise_75 around it), _fire (and later moments of the shot), _reload (and _5 to _95 percent), _lower_*, _hip; the avatar, unless male, is added to the name.
## `--viewer=sniper` saves sniper_<moment>.png: at the hip, firing, bolt, raising the scope, the scope with an enemy at 40 m,
## reload, and on the body of both avatars (sniper_tp.png); `--viewer=pickup` the pickup on the lighthouse rock.
## `--viewer=hammer` saves hammer_fp.png and hammer_fp_swing.png (at rest, and a smash as a strip), hammer_tp.png (both avatars, standing,
## running, rolling, smashing), hammer_impact.png (the ring with enemies thrown), hammer_blast.png (the whole blast from above and through the wielder's eyes,
## with enemies 5, 7.4 and 8 m from the impact) and hammer_pad.png; `--part=fp|tp|impact|blast|pad` only one of them.
## `--viewer=volt` saves volt_<moment>.png of the volt rifle: at the hip, both shots from a cell, in the sights at 15 and 40 m with and without a
## shot, a reload from empty, the same seen by others, and its pad.
## `--viewer=third` saves third_<weapon>_<moment>.png of the third-person view, see `third_person_shots.gd`; `--part=fire|aim|stance|walls|scope`.
## `--weapon=ID` narrow it down, `--shot-dir=PATH` saves elsewhere, `--shot-tag=TEXT` is added to the names.

const CHARACTER: PackedScene = preload("res://game/character/character.tscn")
const PLAYER_RIG: PackedScene = preload("res://game/player/player_rig.tscn")
## [name, camera position, look target]
const ARENA_SHOTS: Array[Array] = [
	["overview", Vector3(-48, 40, 58), Vector3(0, 0, -2)],
	["spawn", Vector3(-44, 2.7, 8), Vector3(0, 4, -4)],
	["middle", Vector3(-12, 2.7, 10), Vector3(4, 7, -8)],
	["harbour", Vector3(-16, 3.5, 27), Vector3(16, 2, 29)],
]
## Seconds after the cut begins, for the strips of `--viewer=swing`; the first one is before it.
const SNIPER: WeaponDef = preload("res://game/weapons/defs/sniper.tres")
const VOLT: WeaponDef = preload("res://game/weapons/defs/volt_rifle.tres")
const HAMMER: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
## Seconds after the press, for the strip of the smash in first person.
const SMASH_MOMENTS: Array[float] = [0.12, 0.27, 0.35, 0.42, 0.55, 0.75]
const SWING_MOMENTS: Array[float] = [0.0, 0.03, 0.08, 0.13, 0.19, 0.27, 0.42]

var _camera: Camera3D = Camera3D.new()


func _ready() -> void:
	add_child((load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate())
	add_child(_camera)
	_camera.fov = 74.0
	_camera.far = 4000.0
	var what: String = CmdArgs.extra.get("viewer", "all")
	get_tree().create_timer({"arms": 60.0, "aim": 20.0, "third": 80.0}.get(what, 14.0)).timeout.connect(get_tree().quit)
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
	if what == "shadows":
		await _shadows()
	if what == "slide":
		await _slide()
	if what == "roll":
		await _roll()
	if what == "swing":
		for id: StringName in [&"male", &"female"]:
			if CmdArgs.extra.get("avatar", id) == id:
				await _swings(id)
	if what == "aim":
		await _aim(StringName(CmdArgs.extra.get("avatar", "male")))
	if what == "sniper":
		await _sniper(StringName(CmdArgs.extra.get("avatar", "male")))
	if what == "volt":
		await _volt(StringName(CmdArgs.extra.get("avatar", "male")))
	if what == "hammer":
		await _hammer(StringName(CmdArgs.extra.get("avatar", "male")), CmdArgs.extra.get("part", ""))
	if what == "third":
		await ThirdPersonShots.new(self).take(StringName(CmdArgs.extra.get("avatar", "male")), CmdArgs.extra.get("part", ""))
	if what == "pickup":
		await _pickup()
	if what == "sea":
		await _sea()
	if what == "arms":
		for id: StringName in [&"male", &"female"]:
			if CmdArgs.extra.get("avatar", id) == id:
				await _arms(id)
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


## One character standing on a slope, one on the flat and one in the air beside it.
func _shadows() -> void:
	var slope: Vector3 = Vector3.ZERO
	for i: int in 4000:
		var at: Vector2 = Vector2(-30.0 + (i % 80) * 0.75, -20.0 + (i / 80) * 0.75)
		if [Vector2.ZERO, Vector2(0.8, 0), Vector2(-0.8, 0), Vector2(0, 0.8), Vector2(0, -0.8)].all(
				func(o: Vector2) -> bool: return _slope_at(at + o) != Vector3.ZERO):
			slope = _slope_at(at)
			break
	var cast: Array[Character] = [_spawn(&"male", 0, slope + Vector3.UP * 0.1, 0.0)]
	await _wait(0.4)
	_look(slope + Vector3(2.5, 2.2, 3.0), slope + Vector3(0, 0.6, 0))
	await _wait(0.1)
	await _save("shadow_slope")
	var flat: Vector3 = Vector3(-12, 1.1, 9)
	cast.append(_spawn(&"female", 1, flat, PI))
	cast.append(_spawn(&"male", 0, flat + Vector3(1.6, 0, 0), PI))
	await _wait(0.4)
	_look(flat + Vector3(0.8, 2.4, 4.0), flat + Vector3(0.8, 0.9, 0))
	cast[2].intent.jump = true
	await _wait(0.3)
	await _save("shadow_jump")


## Two characters and then the player halfway through a crouch slide, saved as slide_tp.png and slide_fp.png.
func _slide() -> void:
	var street: Vector3 = Vector3(-13, 1.1, 9)
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # It moves and shoots at once.
	var cast: Array[Character] = [_spawn(&"male", 0, street, -PI * 0.5),
			_spawn(&"female", 1, street + Vector3(-0.5, 0, -1.9), -PI * 0.5)]
	await _wait(0.3)
	await _start_slide(cast)
	var middle: Vector3 = (cast[0].global_position + cast[1].global_position) * 0.5
	_look(middle + Vector3(2.3, 1.0, 2.5), middle + Vector3(0.1, 0.6, 0))
	await get_tree().process_frame
	await _save_frozen("slide_tp")
	for c: Character in cast:
		c.queue_free()
	var player: Character = _spawn(&"male", 1, street + Vector3(0, 0, 0.5), -PI * 0.5)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	player.add_child(rig)
	var enemy: Character = _spawn(&"female", 0, street + Vector3(16, 0, 0), PI * 0.5)
	enemy.intent.yaw = PI * 0.5
	await _wait(0.6)
	await _start_slide([player])
	await _save_frozen("slide_fp")


## Sprints, crouches and returns in the middle of the slide.
func _start_slide(cast: Array[Character]) -> void:
	for c: Character in cast:
		c.intent.move = Vector2(0, 1)
		c.intent.sprint = true
	await _wait(0.45)
	for c: Character in cast:
		c.intent.crouch = true
	await _wait(0.4)


## Three characters at different moments of a dodge roll to the right of the picture, the middle one
## sideways, and then the player halfway through a roll to the right, saved as roll_tp.png and roll_fp.png.
func _roll() -> void:
	var street: Vector3 = Vector3(-13, 1.1, 9)
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var cast: Array[Character] = []
	for i: int in 3:
		cast.append(_spawn([&"male", &"female"][i % 2], i % 2, street + Vector3(0, 0, -0.9 * i), 0.0 if i == 1 else -PI * 0.5))
	await _wait(0.4)
	for c: Character in cast:
		c.intent.move = Vector2(1, 0) if c == cast[1] else Vector2(0, 1)
		c.intent.dodge = true
		await _wait(0.09)
	var middle: Vector3 = cast[1].global_position
	_look(middle + Vector3(0.0, 1.1, 3.7), middle + Vector3(0, 0.5, 0))
	await get_tree().process_frame
	await _save_frozen("roll_tp")
	for c: Character in cast:
		c.queue_free()
	var player: Character = _spawn(&"male", 1, street + Vector3(0, 0, -1.5), -PI * 0.5)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	player.add_child(rig)
	var enemy: Character = _spawn(&"female", 0, street + Vector3(16, 0, 0), PI * 0.5)
	enemy.intent.yaw = PI * 0.5
	await _wait(0.8)
	player.intent.move = Vector2(1, 0)
	player.intent.dodge = true
	await _wait(0.18)
	await _save_frozen("roll_fp")


## One katana cut as others see it, as strips of moments from just before it to its end:
## swing_<avatar>_front.png from the eyes of a victim 3 m away, _behind.png through the debug third-person
## view, and from the front quarter _crouch.png, _run.png and _roll.png, the last during a dodge roll.
func _swings(id: StringName) -> void:
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.fov = 50.0
	for view: String in ["front", "behind", "crouch", "run", "roll"]:
		var c: Character = _spawn(id, 0 if id == &"male" else 1, Vector3(-9 if view == "behind" else -13, 1.1, 9), -PI * 0.5)
		c.intent.select_weapon = &"katana"
		c.intent.crouch = view == "crouch"
		if view == "behind":
			var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
			rig.spectate = true
			c.add_child(rig)
			rig.third_person = true
		await _wait(0.45)
		if view in ["run", "roll"]:
			c.intent.move = Vector2(0, 1)
			c.intent.dodge = view == "roll"
			await _wait(0.06 if view == "roll" else 0.15)
		var eye: Vector3 = Vector3(3, 1.6, 0) if view == "front" else Vector3(2.4, 1.4, -2.2)
		var target: Vector3 = Vector3(0, 1.15 if view in ["front", "run"] else 0.7, 0)
		var strip: Image = null
		var at: float = 0.0
		for i: int in SWING_MOMENTS.size():
			if i == 1:
				await _swing(c)
			if i > 0:
				await _wait(SWING_MOMENTS[i] - at)
				at = SWING_MOMENTS[i]
			if view != "behind":
				var feet: Vector3 = c.get_global_transform_interpolated().origin
				_look(feet + eye, feet + target)
			strip = await _add_to_strip(strip, i, SWING_MOMENTS.size(), view == "behind")
		var path: String = (CmdArgs.extra.get("shot-dir", "docs/shots") as String).path_join("swing_%s_%s.png" % [id, view])
		strip.save_png(ProjectSettings.globalize_path("res://").path_join(path) if path.is_relative_path() else path)
		c.queue_free()
		await _wait(0.05)


## Puts the middle of the picture, or with `low` a smaller part below that, into place `index` of a strip,
## with the game clock stopped.
func _add_to_strip(strip: Image, index: int, count: int, low: bool) -> Image:
	Engine.time_scale = 0.0
	await get_tree().process_frame # The camera may only just have moved here.
	RenderingServer.force_draw()
	var picture: Image = get_viewport().get_texture().get_image()
	var height: int = picture.get_height()
	var cell: Vector2i = Vector2i(height * 3 / 4, height) * (3 if low else 5) / 5
	picture = picture.get_region(Rect2i(Vector2i((picture.get_width() - cell.x) / 2, height - cell.y), cell))
	picture.resize(330, 440)
	if strip == null:
		strip = Image.create_empty(330 * count, 440, false, picture.get_format())
	strip.blit_rect(picture, Rect2i(0, 0, 330, 440), Vector2i(330 * index, 0))
	await get_tree().process_frame
	await get_tree().process_frame
	Engine.time_scale = 1.0
	return strip


func _save_frozen(shot: String) -> void:
	Engine.time_scale = 0.0
	CmdArgs.save_screenshot((CmdArgs.extra.get("shot-dir", "docs/shots") as String).path_join(shot + ".png"))
	await get_tree().process_frame
	await get_tree().process_frame
	Engine.time_scale = 1.0


## The ground at x, z if it is a slope on one of the ramps, else zero.
func _slope_at(at: Vector2) -> Vector3:
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(at.x, 6, at.y), Vector3(at.x, -1, at.y), Layers.WORLD))
	if hit.is_empty() or hit.normal.y < 0.86 or hit.normal.y > 0.97 or hit.position.y < 1.5:
		return Vector3.ZERO
	return hit.position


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


## Through the iron sights of every gun, at an enemy down the street.
func _aim(id: StringName) -> void:
	var player: Character = _spawn(id, 0 if id == &"male" else 1, Vector3(-13, 1.1, 9.5), -PI * 0.5)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	player.add_child(rig)
	var enemy: Character = _spawn(&"male", 1 - player.team, Vector3(3, 1.1, 9.5), PI * 0.5)
	for weapon: StringName in [&"smg", &"pistol", &"heavy_pistol"]:
		if CmdArgs.extra.get("weapon", weapon) != weapon:
			continue
		_provide(player, weapon)
		var shot: String = "aim_%s%s" % [weapon, "" if id == &"male" else "_" + id]
		player.intent.select_weapon = weapon
		await _wait(0.7)
		await _face(player, enemy, 15.0)
		player.intent.aim = true
		for moment: float in [0.25, 0.5, 0.75]:
			while player.weapons.aim.progress < moment:
				await get_tree().process_frame
			await _save_frozen(shot + ("_raise" if moment == 0.5 else "_raise_%d" % int(moment * 100.0)))
		await _wait(0.4)
		await _save_frozen(shot)
		for metres: float in [10.0, 30.0, 40.0]:
			await _face(player, enemy, metres)
			await _save_frozen("%s_%dm" % [shot, int(metres)])
		await _face(player, enemy, 15.0)
		await _swing(player)
		await get_tree().process_frame
		await get_tree().process_frame
		await _save_frozen(shot + "_fire")
		await _shoot_moments(shot + "_fire", [0.017, 0.05, 0.1], "")
		await _wait(0.4)
		enemy.health = Character.MAX_HEALTH
		player.intent.reload = true
		for moment: float in [0.05, 0.2, 0.5, 0.8, 0.95]:
			while player.weapons.get_reload_progress() < moment:
				await get_tree().process_frame
			await _save_frozen(shot + ("_reload" if moment == 0.5 else "_reload_%d" % int(moment * 100.0)))
		await player.reload_finished
		await _wait(0.4)
		player.intent.aim = false
		await _shoot_moments(shot + "_lower", [0.03, 0.06], "")
		await _wait(0.3)
		await _save_frozen(shot + "_hip")
	player.queue_free()
	await _wait(0.1)


## The rifle found on the map, in first person with one avatar and in third person with both.
func _sniper(id: StringName) -> void:
	var tag: String = "" if id == &"male" else "_" + id
	var player: Character = _spawn(id, 0 if id == &"male" else 1, Vector3(-20, 1.1, 4.3), -PI * 0.5)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	player.add_child(rig)
	var enemy: Character = _spawn(&"male", 1 - player.team, Vector3(20, 1.1, 4.3), PI * 0.5)
	player.weapons.take(SNIPER, SNIPER.magazine_size, SNIPER.reserve_ammo)
	await _wait(1.0)
	await _face(player, enemy, 40.0)
	await _save_frozen("sniper_hip" + tag)
	player.intent.aim = true
	for moment: float in [0.3, 0.5, 0.58, 0.7, 0.85]:
		while player.weapons.aim.progress < moment:
			await get_tree().process_frame
		await _save_frozen("sniper_raise_%d%s" % [roundi(moment * 100.0), tag])
	await _wait(0.4)
	await _save_frozen("sniper_scope" + tag)
	player.intent.fire = true
	for i: int in 3:
		await _wait([0.03, 0.1, 0.25][i])
		await _save_frozen("sniper_trail_%d%s" % [i, tag])
	player.intent.fire = false
	player.weapons.current.magazine = 4
	await _face(player, enemy, 40.0)
	player.intent.move = Vector2(1, 0)
	await _wait(0.3)
	await _save_frozen("sniper_scope_moving" + tag)
	player.intent.move = Vector2.ZERO
	player.intent.aim = false
	await _wait(0.5)
	player.intent.pitch = 0.05
	await _swing(player)
	for moment: float in [0.02, 0.36, 0.2, 0.3]:
		await _wait(moment)
		await _save_frozen("sniper_fire_%d%s" % [roundi(moment * 100.0), tag])
	await _wait(0.6)
	player.intent.reload = true
	for progress: float in [0.2, 0.5, 0.62, 0.8]:
		while player.weapons.get_reload_progress() < progress:
			await get_tree().process_frame
		await _save_frozen("sniper_reload%s%s" % ["" if progress == 0.62 else "_%d" % int(progress * 100.0), tag])
	player.queue_free()
	enemy.queue_free()
	if id != &"male":
		return
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.fov = 45.0
	var cast: Array[Character] = [_spawn(&"male", 0, Vector3(-13, 1.1, 8.3), -PI * 0.5), _spawn(&"female", 1, Vector3(-11.3, 1.1, 9.6), -PI * 0.5)]
	for c: Character in cast:
		c.weapons.take(SNIPER, 3, 8)
	await _wait(0.8)
	_look(Vector3(-10.3, 2.6, 12.6), Vector3(-11.9, 2.05, 9.0))
	await get_tree().process_frame
	await _save_frozen("sniper_tp")
	cast[0].intent.fire = true
	cast[1].intent.reload = true
	await _wait(0.06)
	await _save_frozen("sniper_tp_fire")
	await _wait(0.9)
	await _save_frozen("sniper_tp_reload")


func _volt(id: StringName) -> void:
	var tag: String = "" if id == &"male" else "_" + id
	var player: Character = _spawn(id, 0 if id == &"male" else 1, Vector3(-20, 1.1, 4.3), -PI * 0.5)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	player.add_child(rig)
	var enemy: Character = _spawn(&"male", 1 - player.team, Vector3(20, 1.1, 4.3), PI * 0.5)
	player.weapons.take(VOLT, VOLT.magazine_size, VOLT.reserve_ammo)
	await _wait(0.8)
	await _face(player, enemy, 15.0)
	await _save_frozen("volt_hip" + tag)
	await _swing(player)
	await _shoot_moments("volt_fire", [0.017, 0.034, 0.06, 0.1, 0.15, 0.18, 0.2, 0.23, 0.3, 0.4], tag)
	await _wait(0.4)
	await _swing(player)
	await _shoot_moments("volt_fire2", [0.017, 0.034, 0.06, 0.1, 0.15, 0.18, 0.2, 0.23, 0.3, 0.4], tag)
	await _wait(0.4)
	player.intent.aim = true
	await _shoot_moments("volt_raise", [0.034, 0.067, 0.1, 0.134], tag)
	for metres: float in [40.0, 15.0]:
		enemy.health = Character.MAX_HEALTH
		await _face(player, enemy, metres)
		await _wait(0.5)
		await _save_frozen("volt_sights_%dm%s" % [int(metres), tag])
		await _swing(player)
		await _shoot_moments("volt_sights_%dm_fire" % int(metres), [0.017, 0.034, 0.07, 0.12, 0.17, 0.2, 0.25, 0.32, 0.44], tag)
	player.intent.aim = false
	await _shoot_moments("volt_lower", [0.034, 0.067], tag)
	enemy.queue_free()
	await _wait(0.6)
	player.weapons.current.magazine = 9
	await _wait(0.4)
	await _save_frozen("volt_rack_dim" + tag)
	player.weapons.current.magazine = 8
	await _wait(0.1)
	await _save_frozen("volt_rack_gone" + tag)
	player.weapons.current.magazine = 5
	player.intent.reload = true
	await _shoot_moments("volt_reload_odd", [0.05, 0.2, 0.3, 0.38, 0.43, 0.48, 0.53, 0.75], tag)
	await player.reload_finished
	await _wait(0.5)
	player.weapons.current.magazine = 1
	await _swing(player)
	while not player.weapons.is_reloading():
		await get_tree().process_frame
	await _wait(0.03)
	await _shoot_moments("volt_reload", [0.05, 0.13, 0.17, 0.27, 0.36, 0.42, 0.47, 0.6, 1.1, 1.4], tag)
	player.queue_free()
	if id != &"male":
		return
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.fov = 45.0
	var cast: Array[Character] = [_spawn(&"male", 0, Vector3(-13, 1.1, 8.3), -PI * 0.5), _spawn(&"female", 1, Vector3(-11.3, 1.1, 9.6), -PI * 0.5)]
	for c: Character in cast:
		c.weapons.take(VOLT, 3, 8)
	await _wait(0.8)
	_look(Vector3(-10.3, 2.6, 12.6), Vector3(-11.9, 2.05, 9.0))
	await _swing(cast[0])
	cast[1].intent.reload = true
	await _shoot_moments("volt_tp", [0.017, 0.1, 0.15, 0.18, 0.23, 0.35], tag)
	_look(Vector3(-36.5, 2.9, 1.2), Vector3(-41, 1.8, 0))
	await _wait(0.3)
	await _save_frozen("volt_pad")


## Pictures of the time after now, each at a number of seconds.
func _shoot_moments(shot: String, moments: Array[float], tag: String) -> void:
	var at: float = 0.0
	for moment: float in moments:
		await _wait(moment - at)
		at = moment
		await _save_frozen("%s_%02d%s" % [shot, roundi(moment * 100.0), tag])


## The open edges, somebody falling off the quay, and what the fallen see.
func _sea() -> void:
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for shot: Array in [["edge_pier", Vector3(-20, 6, 50), Vector3(0, 1, 36)], ["edge_quay", Vector3(14, 2.7, 33), Vector3(32, 0.4, 38)],
			["edge_cliff", Vector3(27, 7, -50), Vector3(-2, 1.6, -33)], ["edge_yard", Vector3(-50, 2.7, 6), Vector3(-54, 0.6, 22)],
			["edge_island", Vector3(-60, 34, 70), Vector3(0, 0, 4)]]:
		_look(shot[1], shot[2])
		await _wait(0.2)
		await _save_frozen("sea_" + shot[0])
	var faller: Character = _spawn(&"male", 1, Vector3(20, 1.1, 35), PI)
	_look(Vector3(14.5, 2.4, 38.5), Vector3(20, 0.6, 37.5))
	await _wait(0.4)
	faller.intent.move = Vector2(0, 1)
	while faller.alive:
		await get_tree().physics_frame
	for moment: int in 4:
		await _wait(0.12)
		await _save_frozen("sea_splash_%d" % moment)
	faller.free()
	var player: Character = _spawn(&"male", 0, Vector3(20, 1.1, 35), PI)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	player.add_child(rig)
	await _wait(0.6)
	player.intent.move = Vector2(0, 1)
	while player.alive:
		await get_tree().physics_frame
	for moment: int in 3:
		await _wait([0.1, 0.3, 1.0][moment])
		await _save_frozen("sea_fp_%d" % moment)


func _hammer(id: StringName, part: String) -> void:
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var tag: String = "" if id == &"male" else "_" + id
	var street: Vector3 = Vector3(-13, 1.1, 9.5)
	if part in ["", "fp"]:
		var player: Character = _spawn(id, 0 if id == &"male" else 1, street, -PI * 0.5)
		var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
		rig.spectate = true
		player.add_child(rig)
		player.weapons.take(HAMMER, 5, 0)
		var enemy: Character = _spawn(&"male", 1 - player.team, street + Vector3(6, 0, 0), PI * 0.5)
		enemy.health = 1000.0
		await _wait(1.0)
		await _save_frozen("hammer_fp" + tag)
		enemy.respawn(Transform3D(Basis(Vector3.UP, PI * 0.5), street + Vector3(3.6, 0, 0)))
		await _swing(player)
		var strip: Image = null
		var at: float = 0.0
		for i: int in SMASH_MOMENTS.size():
			await _wait(SMASH_MOMENTS[i] - at)
			at = SMASH_MOMENTS[i]
			strip = await _add_to_grid(strip, i, 3, SMASH_MOMENTS.size())
		_save_image(strip, "hammer_fp_swing" + tag)
		player.queue_free()
		enemy.queue_free()
		await _wait(0.1)
	if part in ["", "tp"]:
		await _hammer_on_the_body(street)
	if part in ["", "impact"]:
		await _hammer_impact(street + Vector3(1.0, 0, -4.0))
	if part in ["", "blast"]:
		await _hammer_blast(street)
	if part in ["", "pad"]:
		var visitor: Character = _spawn(&"male", 0, Vector3(1.6, 1.1, 34.4), 0.6)
		var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
		rig.spectate = true
		visitor.add_child(rig)
		visitor.intent.look_at_point(visitor.get_eye_position(), Vector3(0, 1.9, 32.0))
		await _wait(0.6)
		await _save_frozen("hammer_pad")


## Each avatar standing, running, at the moment of impact and in the middle of a roll.
func _hammer_on_the_body(street: Vector3) -> void:
	_camera.fov = 45.0
	var grid: Image = null
	for row: int in 2:
		var cast: Array[Character] = []
		for i: int in 4:
			var c: Character = _spawn([&"male", &"female"][row], row, street + Vector3([-0.8, 0.8, 1.2, 1.7][i], 0, -1.5 if i != 1 else -2.6), -PI * 0.5 - 0.5)
			c.weapons.take(HAMMER, 5, 0)
			cast.append(c)
		await _wait(0.6)
		cast[1].intent.move = Vector2(0, 1)
		cast[2].intent.fire_pressed = true
		await _wait(0.2)
		cast[3].intent.fire_pressed = true
		cast[3].intent.move = Vector2(0, 1)
		cast[3].intent.dodge = true
		await _wait(0.21)
		var middle: Vector3 = street + Vector3(2.4, 0, -0.9)
		_look(middle + Vector3(0.2, 1.1, 6.6), middle + Vector3(0.0, 0.9, 0))
		grid = await _add_to_grid(grid, row, 1, 2, 2)
		for c: Character in cast:
			c.queue_free()
		await _wait(0.1)
	_save_image(grid, "hammer_tp")


## Seen from the side: one enemy hit by the swing itself and three in the shockwave, 0.1 and 0.3 s after the impact.
func _hammer_impact(at: Vector3) -> void:
	var c: Character = _spawn(&"male", 0, at, -PI * 0.5)
	c.weapons.take(HAMMER, 5, 0)
	for off: Vector3 in [Vector3(1.7, 0, 0.1), Vector3(3.2, 0, -1.6), Vector3(-1.4, 0, -1.8), Vector3(4.2, 0, 1.0)]:
		_spawn(&"female", 1, at + off, PI * 0.5)
	await _wait(0.7)
	_camera.fov = 55.0
	_look(at + Vector3(1.0, 2.6, 8.0), at + Vector3(1.0, 0.5, 0))
	c.intent.fire_pressed = true
	await c.shockwave_released
	var strip: Image = null
	for i: int in 4:
		await _wait([0.03, 0.09, 0.13, 0.15][i])
		strip = await _add_to_grid(strip, i, 2, 4)
	_save_image(strip, "hammer_impact")
	for other: Character in Game.characters.duplicate():
		other.queue_free()
	await _wait(0.1)


## Three enemies at the old edge of the blast, inside the new one and beyond it, seen from above and then by the wielder.
func _hammer_blast(at: Vector3) -> void:
	var grid: Image = null
	var facing: float = deg_to_rad(35.0)
	var ahead: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, facing)
	for view: int in 2:
		var c: Character = _spawn(&"male", 0, at, facing - PI * 0.5)
		c.weapons.take(HAMMER, 5, 0)
		if view == 1:
			var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
			rig.spectate = true
			c.add_child(rig)
		var centre: Vector3 = at + ahead * HAMMER.shockwave_ahead
		for spot: Vector2 in [Vector2(5.0, -25.0), Vector2(7.4, 0.0), Vector2(8.0, 25.0)]:
			_spawn(&"female", 1, centre + ahead.rotated(Vector3.UP, deg_to_rad(spot.y)) * spot.x, facing + PI * 0.5)
		await _wait(0.8)
		if view == 0:
			_camera.fov = 60.0
			_look(centre + Vector3(1.5, 13.0, 9.0), centre + Vector3(1.5, 0, -0.5))
		c.intent.fire_pressed = true
		await c.shockwave_released
		var at_sec: float = 0.0
		for i: int in 2:
			var moment: float = [0.05, 0.27][i]
			await _wait(moment - at_sec)
			at_sec = moment
			grid = await _add_to_grid(grid, view * 2 + i, 2, 4)
		for other: Character in Game.characters.duplicate():
			other.queue_free()
		await _wait(0.1)
	_save_image(grid, "hammer_blast")


## The whole picture, 640 pixels wide times `size`, into place `index` of a grid, with the game clock stopped.
func _add_to_grid(grid: Image, index: int, columns: int, count: int, size: int = 1) -> Image:
	Engine.time_scale = 0.0
	await get_tree().process_frame
	RenderingServer.force_draw()
	var picture: Image = get_viewport().get_texture().get_image()
	var cell: Vector2i = Vector2i(640, 360) * size
	picture.resize(cell.x, cell.y, Image.INTERPOLATE_BILINEAR)
	if grid == null:
		grid = Image.create_empty(cell.x * columns, cell.y * ceili(float(count) / columns), false, picture.get_format())
	grid.blit_rect(picture, Rect2i(Vector2i.ZERO, cell), cell * Vector2i(index % columns, index / columns))
	await get_tree().process_frame
	await get_tree().process_frame
	Engine.time_scale = 1.0
	return grid


func _save_image(image: Image, shot: String) -> void:
	var path: String = (CmdArgs.extra.get("shot-dir", "docs/shots") as String).path_join(shot + ".png")
	image.save_png(ProjectSettings.globalize_path("res://").path_join(path) if path.is_relative_path() else path)


## The one at the top of the front ramp, from the eyes of someone who comes up to it.
func _pickup() -> void:
	var player: Character = _spawn(&"male", 0, Vector3(2.4, 2.9, -2.6), 0.0)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	player.add_child(rig)
	player.intent.look_at_point(player.get_eye_position(), Vector3(0, 3.55, -3.1))
	await _wait(3.4)
	await _save_frozen("pickup_pad")
	player.intent.move = Vector2(0, 1)
	await _wait(0.33)
	player.intent.move = Vector2.ZERO
	await _wait(0.5)
	await _save_frozen("pickup_prompt")
	player.intent.use = true
	await _wait(0.6)
	player.intent.move = Vector2(0, -1)
	await _wait(0.35)
	player.intent.move = Vector2.ZERO
	player.intent.look_at_point(player.get_eye_position(), Vector3(0, 3.2, -3.1))
	await _wait(0.6)
	await _save_frozen("pickup_taken")
	var victim: Character = _spawn(&"female", 1, Vector3(-1.5, 2.9, -4.5), 0.0)
	await _wait(0.3)
	victim.kill()
	player.intent.look_at_point(player.get_eye_position(), victim.global_position)
	await _wait(1.6)
	await _save_frozen("death_drops")


## Puts the enemy that far down the street and the middle of its head on the centre of the screen.
func _face(player: Character, enemy: Character, metres: float) -> void:
	enemy.respawn(Transform3D(Basis(Vector3.UP, PI * 0.5), player.global_position + Vector3(metres, 0.1, 0)))
	await _wait(0.25)
	player.intent.look_at_point(player.get_eye_position(), enemy.get_head_position())
	await _wait(0.1)


## Idle, firing, reloading, swinging and switching, seen by a player using avatar `id`.
func _arms(id: StringName) -> void:
	var player: Character = _spawn(id, 0 if id == &"male" else 1, Vector3(-13, 1.1, 9.5), -PI * 0.5)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	player.add_child(rig)
	player.intent.select_weapon = &"katana"
	await _wait(0.4)
	for weapon: StringName in [&"smg", &"pistol", &"katana", &"heavy_pistol"]:
		if CmdArgs.extra.get("weapon", weapon) != weapon:
			continue
		_provide(player, weapon)
		var shot: String = "%s_%s_" % [id, weapon]
		if player.weapons.current.def.id != weapon:
			player.intent.select_weapon = weapon
			await player.weapon_changed
		await _wait(0.12)
		await _save_arms(shot + "switch")
		await _wait(0.6)
		await _save_arms(shot + "idle")
		if weapon == &"katana":
			for cut: int in 2:
				for moment: float in [0.05, 0.12, 0.18, 0.24]:
					# The direction alternates; an extra cut brings it back.
					if moment > 0.05:
						await _swing(player)
						await _wait(0.45)
					await _swing(player)
					await _wait(moment)
					await _save_arms(shot + "swing%d_%d" % [cut, int(moment * 100.0)])
					await _wait(0.45)
			continue
		await _swing(player)
		await get_tree().process_frame
		await _save_arms(shot + "fire")
		await _wait(0.4)
		player.intent.reload = true
		for progress: float in [0.16, 0.26, 0.5, 0.65, 0.8]:
			while player.weapons.get_reload_progress() < progress:
				await get_tree().process_frame
			await _save_arms(shot + "reload_%d" % int(progress * 100.0))
		await player.reload_finished
		await _wait(0.05) # Past the current tick, which ends by clearing the intent.
	player.queue_free()
	await _wait(0.1)


## A weapon from the map goes into its slot; the default ones are there already.
func _provide(player: Character, id: StringName) -> void:
	if player.weapons.get_weapon(id) != null:
		return
	var def: WeaponDef = WeaponDef.find(id)
	player.weapons.take(def, def.magazine_size, def.reserve_ammo)


## One shot or cut.
func _swing(player: Character) -> void:
	player.intent.fire = true
	await (player.melee_swung if player.weapons.current.def.kind == WeaponDef.Kind.MELEE else player.fired)
	player.intent.fire = false


## Saves with the game clock stopped, so that the slow save does not skip the next moments.
func _save_arms(shot: String) -> void:
	Engine.time_scale = 0.0
	var dir: String = CmdArgs.extra.get("shot-dir", "docs/shots")
	CmdArgs.save_screenshot(dir.path_join("arms_%s%s.png" % [shot, CmdArgs.extra.get("shot-tag", "")]))
	await get_tree().process_frame
	await get_tree().process_frame
	Engine.time_scale = 1.0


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
	CmdArgs.save_screenshot((CmdArgs.extra.get("shot-dir", "docs/shots") as String).path_join("vis_%s.png" % shot))
