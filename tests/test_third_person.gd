extends ControllerTestBase
## The third-person view: its key, where shots are drawn from and where they land, what is in front of the aim point, the camera at walls.

const GUNS: Array[String] = ["smg", "pistol", "heavy_pistol", "volt_rifle", "shotgun", "sniper"]


## A player in the sandbox, 7 m in front of the wall behind.
func _player(weapon: String = "smg") -> PlayerController:
	await _open({"player": {"at": [0, 0, 3], "yaw": 0, "weapons": GUNS + (["katana", "hammer"] as Array[String]), "hold": weapon},
			"bots": [{"name": "Dummy", "at": [0, 0, -12], "directives": {"dummy": true}}]})
	return app.session.controller


func _hold(me: Character, weapon: StringName) -> void:
	app.session.controller._select_id = weapon # Its latch, as a key would.
	await _ticks(seconds(1.2))


func test_key() -> void:
	var rig: PlayerController = await _player()
	_key(KEY_T, true)
	await _frames()
	_key(KEY_T, false)
	check(not rig.third_person, "T does nothing any more")
	_key(KEY_P, true)
	await _frames()
	_key(KEY_P, false)
	check(rig.third_person and rig.outside and app.session.player.visual.model.visible, "P shows the body")
	_key(KEY_P, true)
	await _frames()
	_key(KEY_P, false)
	check(not rig.third_person and not rig.outside and rig.viewmodel.visible, "and the arms again")
	var owner_of: Dictionary[Key, StringName] = {}
	for action: StringName in InputMap.get_actions():
		if action.begins_with("ui_"):
			continue
		for event: InputEvent in InputMap.action_get_events(action):
			if event is InputEventKey:
				var code: Key = (event as InputEventKey).physical_keycode
				check(not owner_of.has(code), "%s and %s share a key" % [action, owner_of.get(code, &"")])
				owner_of[code] = action
	_good("third_person 1")
	check(rig.third_person, "the console switches it too")
	_good("third_person")
	check(not rig.third_person, "and back without a value")
	await _done()


func test_shots_start_at_the_muzzle_and_land_in_the_same_place() -> void:
	var rig: PlayerController = await _player()
	var me: Character = app.session.player
	var shots: Array[ShotResult] = []
	var in_view: Array[Vector3] = [] # The first-person muzzle at each shot, before the kick.
	me.fired.connect(func(_w: WeaponInstance, shot: ShotResult) -> void:
		shots.append(shot)
		in_view.append(rig.viewmodel.get_muzzle_position()))
	rig.set_view(Vector2(0.21, 0.01))
	for weapon: String in GUNS:
		await _hold(me, weapon)
		for outside: bool in [false, true]:
			rig.third_person = outside
			await _frames(3)
			me.weapons.seed_spread(7)
			me.weapons._shot_spread = 0.0
			me.weapons.recoil = Vector2.ZERO
			rig._fire_latch = true
			await me.fired
			if outside:
				await me.visual.posed
			else:
				await _frames(1) # Nobody sees the own body then, so it has no pose either (`PerfSwitches.pose_only_seen`).
			var start: Vector3
			if me.weapons.current.def.lightning:
				start = Fx._bolts[posmod(Fx._next_bolt - 1, Fx.LIGHTNING_POOL)].from
			else:
				start = Fx._tracers[posmod(Fx._next_tracer - 1, Fx.TRACER_POOL)].from
			var body: float = start.distance_to(me.visual.get_drawn_muzzle_position())
			var arms: float = start.distance_to(in_view[-1])
			if outside:
				check(body < 0.02, "%s: from the muzzle of the body, %.3f m off" % [weapon, body])
			else:
				check(arms < 0.001 and body > 0.1, "%s: from the first-person gun, %.3f m off" % [weapon, arms])
			await _ticks(seconds(0.8))
		check(shots[-1].end.distance_to(shots[-2].end) < 0.001 and shots[-1].victim == shots[-2].victim,
				"%s hits the same spot in both views" % weapon)
	await _done()


func test_same_moves_in_both_views() -> void:
	var ends: Array[Vector3] = []
	var rig: PlayerController = await _player()
	var me: Character = app.session.player
	rig.set_physics_process(false)
	me.set_physics_process(false)
	for outside: bool in [false, true]:
		rig.third_person = outside
		me.respawn(Transform3D(Basis.IDENTITY, Vector3(5, 0, 3)))
		step([me], 4)
		for i: int in 160:
			me.intent.move = Vector2(0.3, 1).normalized()
			me.intent.sprint = true
			me.intent.crouch = i > 50 and i < 80
			me.intent.dodge = i == 100
			me.intent.jump = i > 105 and i < 110
			step([me], 1)
			rig._update_camera(DT)
		ends.append(me.global_position)
	check(ends[0] == ends[1], "sprint, slide, roll and jump end at %s and %s" % ends)
	await _done()


func test_reticle_stays_and_marks_the_hit() -> void:
	var rig: PlayerController = await _player()
	var me: Character = app.session.player
	rig.third_person = true
	var screen: Vector2 = get_viewport().get_visible_rect().size
	for pitch: float in [0.0, -0.2, 0.3]:
		rig.set_view(Vector2(0.0, pitch))
		await _frames(3)
		var shot: ShotResult = Hitscan.shoot(me, me.get_eye_position(), me.get_aim_direction(), rig.camera.far)
		check(rig.aim_spot.distance_to(shot.end) < 0.01, "the aim spot is where a shot lands")
		check(rig.get_reticle_position(screen).distance_to(rig.camera.unproject_position(shot.end)) < 0.5, "and the reticle is on it")
	rig.set_view(Vector2.ZERO)
	Input.action_press(&"aim")
	await _ticks(30)
	check(me.weapons.aim.progress == 1.0 and rig.outside, "aiming, still from outside")
	check(rig.hud.crosshair._get_strength() == 1.0, "with the reticle")
	check_near(tan(deg_to_rad(rig.tuning.camera_fov) * 0.5) / tan(deg_to_rad(rig.camera.fov) * 0.5), me.weapons.current.def.aim_zoom, 0.001, "and the zoom")
	rig.third_person = false
	await _frames()
	check(rig.hud.crosshair._get_strength() == 0.0 and rig.get_reticle_position(screen) == screen * 0.5, "first person as before")
	Input.action_release(&"aim")
	await _done()


func test_sniper_goes_to_its_scope() -> void:
	var rig: PlayerController = await _player("sniper")
	var me: Character = app.session.player
	rig.third_person = true
	await _hold(me, &"sniper")
	check(rig.outside and me.visual.model.visible, "outside at the hip")
	Input.action_press(&"aim")
	await _ticks(30)
	check(rig.third_person and not rig.outside and not me.visual.model.visible and rig.hud.scope_overlay.get_progress() == 1.0, "the scope, from the eye")
	check(rig.camera.global_position.distance_to(me.get_eye_position()) < 0.01, "exactly")
	Input.action_release(&"aim")
	await _ticks(30)
	check(rig.outside and me.visual.model.visible and not rig.viewmodel.visible, "and back outside")
	await _done()


## No triangle of the body or the gun between the camera and the aim point or its surroundings.
func test_nothing_covers_the_aim_point() -> void:
	var rig: PlayerController = await _player()
	var me: Character = app.session.player
	var dummy: Character = app.session.tools.bots.find("Dummy")
	rig.third_person = true
	Input.action_press(&"aim")
	for avatar: StringName in [&"male", &"female"]:
		me.avatar_id = avatar
		for weapon: StringName in [&"smg", &"pistol", &"heavy_pistol", &"volt_rifle", &"shotgun"]:
			await _hold(me, weapon)
			for stance: String in ["standing", "crouched", "sliding", "in the air"]:
				me.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 3)))
				me.weapons.equip(weapon)
				rig.set_view(Vector2.ZERO)
				await _ticks(4)
				if stance == "sliding":
					me.velocity = Vector3(0, 0, -9.0)
					me.sprinting = true
					Input.action_press(&"move_forward")
				if stance in ["crouched", "sliding"]:
					Input.action_press(&"crouch")
				if stance == "in the air":
					Input.action_press(&"jump")
				await _ticks(18)
				for metres: float in [5.0, 15.0, 40.0]:
					dummy.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, me.global_position.z - metres)))
					var to: Vector3 = dummy.get_aim_point() - me.get_eye_position()
					rig.set_view(Vector2(0.0, atan2(to.y, metres)))
					await _ticks(2)
					await me.visual.posed
					check(me.weapons.aim.progress == 1.0 and me.sliding == (stance == "sliding") and me.is_on_floor() == (stance != "in the air"), "%s at %d m" % [stance, metres])
					var cover: String = _find_cover(rig, me)
					check(cover.is_empty(), "%s, %s, %s, %d m: %s" % [avatar, weapon, stance, metres, cover])
				for action: StringName in [&"move_forward", &"crouch", &"jump"]:
					Input.action_release(action)
	rig.aim_spot = me.visual.skeleton.global_transform * me.visual.skeleton.get_bone_global_pose(me.visual.skeleton.find_bone("spine_02")).origin
	check(not _find_cover(rig, me).is_empty(), "the search would find the body")
	Input.action_release(&"aim")
	await _done()


func _find_cover(rig: PlayerController, me: Character) -> String:
	var from: Vector3 = rig.camera.global_position
	var visual: AvatarVisual = me.visual as AvatarVisual
	# Where the body is drawn between two ticks.
	var drawn: Transform3D = me.get_global_transform_interpolated() * me.global_transform.affine_inverse()
	for node: Node in visual.model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var skinned: bool = mesh.skin != null and mesh.get_parent() is Skeleton3D
		var faces: PackedVector3Array = _get_posed_faces(mesh) if skinned else mesh.mesh.get_faces()
		check(not faces.is_empty(), "%s has faces" % mesh.name)
		var root: Node3D = visual.skeleton if skinned else mesh
		var into: Transform3D = (drawn * root.global_transform).affine_inverse()
		for off: Vector2 in [Vector2.ZERO, Vector2(0.02, 0), Vector2(-0.02, 0), Vector2(0, 0.02), Vector2(0, -0.02)]:
			var way: Vector3 = rig.aim_spot - from
			way += (rig.camera.global_basis.x * off.x + rig.camera.global_basis.y * off.y) * way.length()
			var a: Vector3 = into * from
			var b: Vector3 = into * (from + way)
			for i: int in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i + 1], faces[i + 2]) != null:
					return "%s is in front of the reticle at %s" % [mesh.name, off]
	return ""


## The triangles of a skinned mesh in its present pose, in the space of the skeleton. Without a renderer the engine does not work them out.
func _get_posed_faces(mesh: MeshInstance3D) -> PackedVector3Array:
	var skeleton: Skeleton3D = mesh.get_parent() as Skeleton3D
	var bones: Array[Transform3D] = []
	for i: int in mesh.skin.get_bind_count():
		var bone: int = mesh.skin.get_bind_bone(i)
		if not mesh.skin.get_bind_name(i).is_empty():
			bone = skeleton.find_bone(mesh.skin.get_bind_name(i))
		bones.append(skeleton.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(i))
	var faces: PackedVector3Array = PackedVector3Array()
	for surface: int in mesh.mesh.get_surface_count():
		var arrays: Array = mesh.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var of: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var each: int = of.size() / points.size()
		var posed: PackedVector3Array = PackedVector3Array()
		for i: int in points.size():
			var at: Vector3 = Vector3.ZERO
			for k: int in range(i * each, i * each + each):
				if weights[k] > 0.0:
					at += bones[of[k]] * points[i] * weights[k]
			posed.append(at)
		for i: int in arrays[Mesh.ARRAY_INDEX]:
			faces.append(posed[i])
	return faces


## All over the arena, in every direction: the camera is never in or behind a wall, and turning never throws it about.
func test_camera_stays_out_of_walls() -> void:
	var arena: Node3D = (load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(arena)
	await _ticks(3)
	var c: Character = spawn(Vector3(0, 40, 0))
	var place: ThirdPersonCamera = ThirdPersonCamera.new(c, load("res://game/tuning/view.tres") as ViewTuning)
	var ball: SphereShape3D = SphereShape3D.new()
	ball.radius = ThirdPersonCamera.RADIUS * 0.8
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = Layers.WORLD
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 24
	var spots: Array[Node] = get_tree().get_nodes_in_group("cover_point") + get_tree().get_nodes_in_group("spawn_team0")
	check(spots.size() > 10, "the arena has places to stand")
	var inside: int = 0
	var behind: int = 0
	var near: int = 0
	var looks: int = 0
	for spot: Node3D in spots:
		for height: float in [1.62, 1.06]:
			var eye: Vector3 = spot.global_position + Vector3.UP * height
			query.transform.origin = eye
			if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				continue
			place.reset()
			var yaw: float = rng.randf() * TAU
			for i: int in 90:
				yaw += 0.09
				var pitch: float = sin(i * 0.21) * 1.2
				var at: Vector3 = place.place(eye, Basis.from_euler(Vector3(pitch, yaw, 0)), 1.0 / 60.0).origin
				query.transform.origin = at
				looks += 1
				inside += get_world_3d().direct_space_state.intersect_shape(query, 1).size()
				near += int(place.too_near)
				# By way of the shoulder, as the camera went.
				var turned: Basis = Basis.from_euler(Vector3(pitch, yaw, 0))
				var shoulder: Vector3 = eye + turned.x * place._side + turned.y * place._rise
				behind += int(not Hitscan.cast_world(c, shoulder, at).is_empty() or not Hitscan.cast_world(c, eye, eye + turned.x * place._side).is_empty())
	print("      %d looks from %d places, %d of them so close that the body is not drawn" % [looks, spots.size(), near])
	check(looks > 1000 and inside == 0 and behind == 0, "%d of %d in a wall, %d behind one" % [inside, looks, behind])
	arena.queue_free()
	c.queue_free()
	await _ticks(2)


func test_camera_backs_into_a_wall_without_a_jump() -> void:
	var rig: PlayerController = await _player()
	var me: Character = app.session.player
	rig.third_person = true
	await _frames(3)
	Input.action_press(&"move_back")
	var before: Vector3 = rig.camera.global_position
	var most: float = 0.0
	for i: int in 130:
		await get_tree().physics_frame
		await get_tree().process_frame
		var speed: float = rig.camera.global_position.distance_to(before)
		before = rig.camera.global_position
		most = maxf(most, speed)
	Input.action_release(&"move_back")
	check(me.global_position.z > 9.0, "back against the wall")
	check(rig.camera.global_position.z < 10.0 - 0.1, "the camera in front of it, at %.2f" % rig.camera.global_position.z)
	check(most < 0.35, "at most %.2f m from one picture to the next" % most)
	await _done()


func test_gamepad_in_third_person() -> void:
	var rig: PlayerController = await _player()
	var me: Character = app.session.player
	rig.third_person = true
	await _frames(3)
	rig.set_view(Vector2.ZERO)
	var on_it: float = rig.pad.get_closeness(rig.get_view())
	check(on_it == 1.0 and rig.aim_spot.z < -11.0, "the reticle and the aim assist agree on the dummy: %.2f" % on_it)
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _ticks(20)
	check(me.weapons.aim.progress == 1.0 and rig.outside and rig.hud.crosshair._get_strength() == 1.0, "LT aims, with the reticle")
	_right(1.0, 0.0)
	await _ticks(20)
	check(rig.get_view().x < -0.05 and rig.outside, "the right stick turns the view")
	await _done()
