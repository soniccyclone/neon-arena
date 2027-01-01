extends TestBase
## The sprint clip on the body (`SprintPose`, `AvatarAnimTree`), with frames of a fixed length, and that it is only a picture.

const FRAME: float = 1.0 / 60.0

## Where the bones were in the last frame, model turned as it is drawn, y up and -z ahead.
var _bones: Dictionary[StringName, Vector3] = {}
## The left hand and the helmet, seen from the hand that has the weapon.
var _off_hand: Transform3D
var _helmet: Vector3


func _body(id: StringName = &"male", weapon: StringName = &"smg") -> Character:
	var c: Character = CHARACTER.instantiate() as Character
	c.avatar_id = id
	add_child(c)
	c.set_physics_process(false)
	c.respawn(Transform3D.IDENTITY)
	step([c], 4)
	if c.weapons.get_weapon(weapon) == null:
		var def: WeaponDef = WeaponDef.find(weapon)
		c.weapons.take(def, def.magazine_size, 0)
	c.weapons.equip(weapon)
	var v: AvatarVisual = _visual(c)
	v.set_process(false)
	v.animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	v.skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	v.skeleton.skeleton_updated.connect(func() -> void:
		for bone: StringName in [&"ball_l", &"ball_r", &"head", &"hand_l", &"hand_r", &"weapon_r", &"spine_01", &"neck_01"]:
			_bones[bone] = v.model.transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(bone)).origin
		var weapon_hand: Transform3D = v.skeleton.get_bone_global_pose(v.skeleton.find_bone(&"weapon_r")).affine_inverse()
		_off_hand = weapon_hand * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(&"hand_l"))
		_helmet = weapon_hand * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(&"head")) * Vector3(0, 0.1, 0))
	return c


func _visual(c: Character) -> AvatarVisual:
	return c.visual as AvatarVisual


func _draw(c: Character, count: int, each: Callable = Callable()) -> void:
	var v: AvatarVisual = _visual(c)
	for i: int in count:
		v._update_state(FRAME)
		v.animation_tree.advance(FRAME)
		v.skeleton.advance(FRAME)
		await get_tree().process_frame
		if each.is_valid():
			each.call()


## On the ground at this speed, without a map: the state is put there, as it is for a puppet.
func _run_at(c: Character, speed: float, sprinting: bool, way: Vector3 = Vector3.FORWARD) -> void:
	if c.puppet == null:
		c.puppet = CharacterPuppet.new(c, null, 0.0)
	c.velocity = way.normalized() * speed
	c.sprinting = sprinting


func _shown(c: Character, node: String) -> float:
	return _visual(c).animation_tree["parameters/%s/blend_amount" % node]


func test_the_clips() -> void:
	for id: StringName in [&"male", &"female"]:
		var player: AnimationPlayer = _visual(_body(id)).animation_player
		for hold: String in AvatarAnimTree.HOLDS:
			var clip: String = AvatarAnimTree.SPRINTS[hold]
			check(player.has_animation(clip), "%s has %s" % [id, clip])
			var sprint: Animation = player.get_animation(clip)
			check(sprint.loop_mode == Animation.LOOP_LINEAR, "%s loops" % clip)
			check_near(sprint.length, player.get_animation("run").length, 0.001, "as long as the run cycle, to stay in step with it")
			for i: int in sprint.get_track_count():
				if sprint.track_get_type(i) == Animation.TYPE_ROTATION_3D:
					var last: Quaternion = sprint.rotation_track_interpolate(i, sprint.length)
					check(sprint.rotation_track_interpolate(i, 0.0).angle_to(last) < 0.02, "%s: %s ends where it begins" % [clip, sprint.track_get_path(i)])


## What takes two hands standing (pistols apart) keeps both in a sprint, at every frame of the cycle; with a pistol the arms pump.
func test_both_hands_stay_on_the_weapon() -> void:
	for avatar: StringName in [&"male", &"female"]:
		for id: StringName in [&"smg", &"sniper", &"volt_rifle", &"shotgun", &"hammer", &"katana", &"pistol", &"heavy_pistol"]:
			var c: Character = _body(avatar, id)
			await _draw(c, 40)
			var grip: Transform3D = _off_hand
			_run_at(c, c.tuning.sprint_speed, true)
			await _draw(c, 60)
			var most: Array[float] = [0.0, 0.0]
			var clear: Array[float] = [10.0]
			var weapon: AABB = _weapon_box(c)
			await _draw(c, 45, func() -> void:
				most[0] = maxf(most[0], _off_hand.origin.distance_to(grip.origin))
				most[1] = maxf(most[1], _off_hand.basis.get_rotation_quaternion().angle_to(grip.basis.get_rotation_quaternion()))
				var near: Vector3 = _helmet.clamp(weapon.position, weapon.end)
				clear[0] = minf(clear[0], near.distance_to(_helmet)))
			print("      %s, %s: left hand from its grip at most %.3f m, %.1f degrees; helmet's middle to the weapon's box at least %.3f m" % [avatar, id, most[0], rad_to_deg(most[1]), clear[0]])
			if c.weapons.current.def.get_hold_pose() == "pistol":
				check(most[0] > 0.4, "%s: the arms pump" % id)
			else:
				check(most[0] < 0.03, "%s, %s: the left hand is on its grip: %.3f m off" % [avatar, id, most[0]])
			check(clear[0] > 0.13, "%s, %s: clear of the helmet: %.3f m" % [avatar, id, clear[0]])
			c.free()


## Round all of the weapon's meshes, in the space of the hand that has it.
func _weapon_box(c: Character) -> AABB:
	var v: AvatarVisual = _visual(c)
	var box: AABB = AABB()
	for node: Node in v.weapon_model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		if not mesh.is_visible_in_tree():
			continue
		var part: AABB = v.weapon_model.transform * (v.weapon_model.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb())
		box = part if box.size == Vector3.ZERO else box.merge(part)
	return box


func test_another_weapon_in_a_sprint() -> void:
	var c: Character = _body()
	_run_at(c, c.tuning.sprint_speed, true)
	await _draw(c, 41)
	var tree: AnimationTree = _visual(c).animation_tree
	check(tree[&"parameters/carry/current_state"] == "rifle", "the SMG in both hands")
	for id: StringName in [&"pistol", &"hammer", &"smg"]:
		if c.weapons.get_weapon(id) == null:
			c.weapons.take(WeaponDef.find(id), 5, 5)
		c.weapons.equip(id)
		await _draw(c, 37)
		var hold: String = WeaponDef.find(id).get_hold_pose()
		check(tree[&"parameters/carry/current_state"] == hold, "%s: carried as %s" % [id, tree[&"parameters/carry/current_state"]])
		var apart: float = absf(float(tree["parameters/clip_%s/current_position" % AvatarAnimTree.SPRINTS[hold]]) - float(tree[&"parameters/directions/run/current_position"]))
		check(minf(apart, 0.6667 - apart) < 0.02, "%s: still in step with the run cycle: %.3f s apart" % [id, apart])


func test_into_a_sprint_and_out_of_it() -> void:
	var c: Character = _body()
	_run_at(c, c.tuning.run_speed, false)
	await _draw(c, 30)
	check(_shown(c, "gait") == 0.0 and _shown(c, "upper") == 1.0, "a run is a run")
	var most: Array[float] = [0.0]
	var last: Array[Vector3] = [_bones[&"head"]]
	var watch: Callable = func() -> void:
		most[0] = maxf(most[0], last[0].distance_to(_bones[&"head"]))
		last[0] = _bones[&"head"]
	_run_at(c, c.tuning.sprint_speed, true)
	await _draw(c, 15, watch)
	check(_shown(c, "gait") > 0.9, "sprints within a quarter of a second: %.2f" % _shown(c, "gait"))
	await _draw(c, 20, watch)
	check(_shown(c, "upper") < 0.1, "the arms run too")
	var tree: AnimationTree = _visual(c).animation_tree
	var apart: float = absf(float(tree[&"parameters/clip_sprint_rifle/current_position"]) - float(tree[&"parameters/directions/run/current_position"]))
	check(minf(apart, 0.6667 - apart) < 0.02, "in step with the run cycle: %.3f s apart" % apart)
	check(_bones[&"neck_01"].z < _bones[&"spine_01"].z - 0.15, "leans into it: %s over %s" % [_bones[&"neck_01"], _bones[&"spine_01"]])
	_run_at(c, c.tuning.run_speed, false)
	await _draw(c, 40, watch)
	check(_shown(c, "gait") == 0.0 and _shown(c, "upper") == 1.0, "and is over completely")
	check(most[0] < 0.1, "no jump on the way: the head moved %.3f m in a frame at most" % most[0])


func test_feet_keep_up_with_the_ground() -> void:
	for id: StringName in [&"male", &"female"]:
		var c: Character = _body(id)
		_run_at(c, c.tuning.sprint_speed, true)
		await _draw(c, 40)
		var speeds: Array[float] = []
		var last: Dictionary[StringName, Vector3] = {}
		var lowest: Array[float] = [1.0]
		await _draw(c, 60, func() -> void:
			for foot: StringName in [&"ball_l", &"ball_r"]:
				lowest[0] = minf(lowest[0], _bones[foot].y)
				if last.has(foot) and _bones[foot].y < 0.03 and last[foot].y < 0.03:
					speeds.append((_bones[foot].z - last[foot].z) / FRAME)
				last[foot] = _bones[foot])
		var mean: float = 0.0
		for speed: float in speeds:
			mean += speed / speeds.size()
		check(speeds.size() > 5, "%s: feet touch the ground" % id)
		check_near(mean, c.tuning.sprint_speed, 0.4, "%s: a foot on the ground goes back as fast as the body goes ahead" % id)
		check(lowest[0] > 0.0, "%s: not through the floor: %.3f" % [id, lowest[0]])


## Who aims at the helmet they see has to hit the head. The hitboxes stand upright on the feet, whatever the pose.
func test_the_drawn_head_is_at_its_hitbox() -> void:
	for body: Array in [[&"male", &"smg"], [&"female", &"smg"], [&"male", &"pistol"], [&"female", &"pistol"], [&"male", &"katana"],
			[&"female", &"katana"], [&"male", &"hammer"], [&"female", &"hammer"]]:
		var id: String = "%s, %s" % body
		var c: Character = _body(body[0], body[1])
		var v: AvatarVisual = _visual(c)
		var most: Array[Vector2] = [Vector2.ZERO]
		var watch: Callable = func() -> void:
			var off: Vector3 = _bones[&"helmet"] - c.head_hitbox.position
			most[0] = most[0].max(Vector2(Vector2(off.x, off.z).length(), absf(off.y)))
		v.skeleton.skeleton_updated.connect(func() -> void:
			_bones[&"helmet"] = v.model.transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(&"head")) * Vector3(0, 0.1, 0))
		_run_at(c, c.tuning.run_speed, false)
		await _draw(c, 30)
		await _draw(c, 30, watch)
		var run: Vector2 = most[0]
		most[0] = Vector2.ZERO
		_run_at(c, c.tuning.sprint_speed, true)
		await _draw(c, 60, watch)
		print("      %s: helmet from its hitbox at most, level and up: run %s, sprint %s" % [id, run, most[0]])
		check(most[0].x < 0.15, "%s: the helmet is over the feet: %.3f m off" % [id, most[0].x])
		check(most[0].y < run.y + 0.08, "%s: and hardly lower than in a run: %.3f m off, %.3f in a run" % [id, most[0].y, run.y])


func test_every_weapon_and_what_brings_it_up() -> void:
	for id: StringName in [&"smg", &"pistol", &"katana", &"hammer", &"sniper", &"heavy_pistol", &"volt_rifle", &"shotgun"]:
		var c: Character = _body(&"male", id)
		check(c.weapons.current.def.id == id, "holds %s" % id)
		_run_at(c, c.tuning.sprint_speed, true)
		await _draw(c, 35)
		check(_shown(c, "upper") < 0.1, "%s: carried as in a sprint" % id)
		var standing: Character = _body(&"male", id)
		await _draw(standing, 30)
		var level: Vector3 = _visual(standing).get_muzzle_position() - _visual(standing).weapon_model.global_position
		standing.free()
		var melee: bool = c.weapons.current.def.kind == WeaponDef.Kind.MELEE
		if melee:
			c.melee_swung.emit(c.weapons.current)
		else:
			_visual(c)._on_fired(c.weapons.current, null)
		await _draw(c, 8)
		check(_shown(c, "upper") > 0.9 and _shown(c, "gait") > 0.9, "%s is up when used, the legs sprint on" % id)
		if not melee:
			await _draw(c, 6)
			var barrel: Vector3 = _visual(c).get_muzzle_position() - _visual(c).weapon_model.global_position
			check(barrel.angle_to(level) < 0.15, "%s: on the aim in spite of the lean: %s, standing %s" % [id, barrel.normalized(), level.normalized()])
		await _draw(c, 100)
		check(_shown(c, "upper") < 0.1, "%s: down again" % id)


func test_other_moves_come_first() -> void:
	var c: Character = _body()
	_run_at(c, c.tuning.sprint_speed, true)
	await _draw(c, 35)
	c.puppet.on_ground = false
	await _draw(c, 30)
	check(_shown(c, "upper") > 0.95 and _shown(c, "air") > 0.95, "in the air the weapon is held as ever")
	for i: int in 6: # A bunny hop: a frame on the ground now and then.
		c.puppet.on_ground = true
		await _draw(c, 2)
		c.puppet.on_ground = false
		await _draw(c, 20)
		check(_shown(c, "upper") == 1.0, "a hop does not bring the arms down")
	c.puppet.on_ground = true
	await _draw(c, 35)
	check(_shown(c, "upper") < 0.1, "sprints on after landing")
	c.sliding = true
	await _draw(c, 30)
	check(_shown(c, "gait") == 0.0 and _shown(c, "upper") == 1.0, "a slide is a slide")
	c.sliding = false
	await _draw(c, 35)
	check(_shown(c, "gait") > 0.9 and _shown(c, "upper") < 0.1, "out of the slide into the sprint")
	c.weapons.aim.active = true
	await _draw(c, 15)
	check(_shown(c, "upper") > 0.95, "in the sights the weapon is up")


func test_diagonal_turns_the_body() -> void:
	var c: Character = _body()
	_run_at(c, c.tuning.sprint_speed, true, Vector3(1, 0, -1))
	await _draw(c, 40)
	var ahead: Vector3 = _visual(c).model.basis.z # The model faces +Z.
	check(ahead.dot(Vector3(1, 0, -1).normalized()) > 0.99, "runs where it faces: %s" % ahead)
	_visual(c)._on_fired(c.weapons.current, null)
	await _draw(c, 15)
	check(_visual(c).model.basis.z.dot(Vector3.FORWARD) > 0.98, "but shoots where it looks")


## The motor itself, with sprint held: the body moves the same whether it is drawn or not, and what can be hit stays where it was.
func test_only_a_picture() -> void:
	var ways: Array[PackedVector3Array] = [[], []]
	for drawn: int in 2:
		var c: Character = _body()
		var head: Vector3 = c.head_hitbox.position
		var body: Vector3 = c.body_hitbox.position
		c.intent.move = Vector2(0, 1)
		c.intent.sprint = true
		for i: int in 40:
			# `move_and_slide` goes by the frame it is called in, so both are stepped in physics frames and differ in the drawing only.
			await get_tree().physics_frame
			step([c], 1)
			if drawn == 1:
				var v: AvatarVisual = _visual(c)
				v._update_state(DT)
				v.animation_tree.advance(DT)
				v.skeleton.advance(DT)
			ways[drawn].append(c.position)
			ways[drawn].append(c.velocity)
		check(c.sprinting, "sprints")
		if drawn == 1:
			check(_shown(c, "gait") > 0.8, "and shows it: by the motor of a player or a bot")
			check(c.head_hitbox.position == head and c.body_hitbox.position == body, "the hitboxes have not moved")
			check(c.head_hitbox.rotation == Vector3.ZERO, "nor turned")
			check_near(c.get_eye_position().y - c.position.y, c.tuning.stand_eye_height, 0.001, "shots start at the eye")
		c.free()
	check(ways[0] == ways[1], "the same way to the last bit")


## Somebody on another machine: `sprinting` comes with every state.
func test_remote_player() -> void:
	var c: Character = _body()
	var first: NetState = NetState.new()
	first.seat = c.seat
	first.life = c.life
	first.flags = NetState.ALIVE | NetState.ON_GROUND | NetState.SPRINTING
	first.weapon = &"smg"
	first.velocity = Vector3(0, 0, -c.tuning.sprint_speed)
	c.puppet = CharacterPuppet.new(c, first, 0.0)
	for i: int in 40:
		var state: NetState = NetState.new()
		state.copy_from(first)
		state.stamp = i + 1
		state.position = first.velocity * DT * (i + 1)
		c.puppet.push(state)
		c.puppet.tick(DT)
		await _draw(c, 1)
	check(c.sprinting and _shown(c, "gait") > 0.9 and _shown(c, "upper") < 0.1, "a remote player sprints too")


func test_viewmodel_dips_and_comes_up_with_the_shot() -> void:
	var c: Character = _body()
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	c.add_child(rig)
	var view: Viewmodel = rig.viewmodel
	view.set_process(false)
	for id: StringName in [&"smg", &"pistol", &"katana"]:
		equip(c, id)
		view._show_pending() if view._pending != null else null
		view._switch_time = 10.0
		c.sprinting = false
		for i: int in 40:
			view._apply_pose(FRAME)
		var up: Vector3 = view.to_local(view._muzzles[id].global_position)
		c.sprinting = true
		for i: int in 60:
			view._apply_pose(FRAME)
		var down: Vector3 = view.to_local(view._muzzles[id].global_position)
		check(down.y / -down.z < up.y / -up.z - 0.02, "%s: further from the aim point: %s, was %s" % [id, down, up])
	equip(c, &"smg")
	view._on_fired(c.weapons.current, null)
	check(view._sprint.arms == 0.0, "a shot has it up at once")
