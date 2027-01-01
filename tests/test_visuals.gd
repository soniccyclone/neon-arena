extends TestBase

const EVENT_CLIPS: Array[String] = ["roll", "death_back", "death_forward"]
const UPPER_LEG_BONES: Array[String] = ["pelvis", "thigh", "calf", "foot", "ball"]


func _avatar(id: StringName, team: int, at: Vector3) -> Character:
	var c: Character = CHARACTER.instantiate() as Character
	c.team = team
	c.avatar_id = id
	add_child(c)
	c.set_physics_process(false)
	c.respawn(Transform3D(Basis.IDENTITY, at))
	step([c], 4)
	return c


func _glow_colors(root: Node) -> Array[Color]:
	var colors: Array[Color] = []
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		for i: int in mesh.mesh.get_surface_count():
			var material: BaseMaterial3D = mesh.get_active_material(i) as BaseMaterial3D
			if material != null and material.resource_name.begins_with("M_Glow"):
				colors.append(material.albedo_color)
	return colors


func test_models_and_animations() -> void:
	var clips: Array[PackedStringArray] = []
	for id: StringName in [&"male", &"female"]:
		var c: Character = _avatar(id, 0, Vector3.ZERO)
		var v: AvatarVisual = c.visual as AvatarVisual
		check(v != null, "character uses AvatarVisual")
		check(v.model.scene_file_path.ends_with("avatar_%s.glb" % id), "model for %s" % id)
		# Clips by name, not a number of them: every ticket that adds one would break it.
		for n: String in AvatarAnimTree.LOOPS + AvatarAnimTree.UPPER + EVENT_CLIPS:
			check(v.animation_player.has_animation(n), "%s has the clip %s" % [id, n])
		for n: String in AvatarAnimTree.UPPER:
			var animation: Animation = v.animation_player.get_animation(n)
			check(animation.get_track_count() > 0, n + " has tracks")
			for i: int in animation.get_track_count():
				var bone: String = animation.track_get_path(i).get_concatenated_subnames()
				check(not UPPER_LEG_BONES.any(func(p: String) -> bool: return bone.begins_with(p)), "%s keeps %s" % [n, bone])
		for n: String in AvatarAnimTree.LOOPS:
			check(v.animation_player.get_animation(n).loop_mode == Animation.LOOP_LINEAR, n + " loops")
		clips.append(v.animation_player.get_animation_list())
		check(-v.model.global_basis.z.z > 0.9, "model is turned to face the character's forward")
		c.free()
	check(clips[0] == clips[1], "the same clips on both: %s, %s" % clips)


func test_team_colour_is_per_instance() -> void:
	var a: Character = _avatar(&"male", 0, Vector3.ZERO)
	var b: Character = _avatar(&"male", 1, Vector3(3, 0, 0))
	check(not _glow_colors(a.visual).is_empty(), "has glow surfaces")
	for color: Color in _glow_colors(a.visual):
		check(color.is_equal_approx(CheapMaterials.glow_color(Game.team_color(0))), "a stays cyan")
	for color: Color in _glow_colors(b.visual):
		check(color.is_equal_approx(CheapMaterials.glow_color(Game.team_color(1))), "b is amber")
	b.team = 0
	for color: Color in _glow_colors(b.visual):
		check(color.is_equal_approx(CheapMaterials.glow_color(Game.team_color(0))), "b recolours on team change")
	var fresh: Node = (load("res://assets/avatars/avatar_male.glb") as PackedScene).instantiate()
	for color: Color in _glow_colors(fresh):
		check(not color.is_equal_approx(Game.team_color(1)), "imported material untouched")
	fresh.free()


func test_weapon_swaps_and_muzzle() -> void:
	var c: Character = _avatar(&"female", 0, Vector3.ZERO)
	var v: AvatarVisual = c.visual as AvatarVisual
	for id: StringName in [&"katana", &"pistol", &"smg"]:
		equip(c, id)
		await get_tree().process_frame
		await get_tree().process_frame
		var meshes: Array[Node] = v.weapon_model.find_children("*", "MeshInstance3D", true, false)
		check(meshes.size() == 1 and String(meshes[0].name) == String(id), "holds " + id)
		var muzzle: Vector3 = v.get_muzzle_position()
		check(muzzle.z < -0.1, "%s muzzle is in front: %s" % [id, muzzle])
		check(muzzle.y > 0.8 and muzzle.y < 2.2, "%s muzzle height: %s" % [id, muzzle])


func test_animation_states() -> void:
	var c: Character = _avatar(&"male", 0, Vector3(0, 0, 5))
	var v: AvatarVisual = c.visual as AvatarVisual
	var thigh: int = v.skeleton.find_bone("thigh_l")
	var head: int = v.skeleton.find_bone("head")
	await _frames(10)
	var standing: float = v.skeleton.get_bone_global_pose(head).origin.y
	check(standing > 1.4, "stands upright: %.2f" % standing)
	c.intent.move = Vector2(0, 1)
	step([c], seconds(0.4))
	var first: Quaternion = v.skeleton.get_bone_pose_rotation(thigh)
	var moved: float = 0.0
	for i: int in 20:
		await get_tree().process_frame
		moved = maxf(moved, first.angle_to(v.skeleton.get_bone_pose_rotation(thigh)))
		await get_tree().create_timer(0.02).timeout
	check(moved > 0.2, "legs animate while running: %.2f" % moved)
	c.kill()
	await get_tree().create_timer(1.8).timeout
	check(v.skeleton.get_bone_global_pose(head).origin.y < 0.6, "lies down when dead")
	check(not v.animation_tree.active, "tree stops once the body has settled")
	c.respawn(Transform3D.IDENTITY)
	await _frames(20)
	check(v.animation_tree.active and v.skeleton.get_bone_global_pose(head).origin.y > 1.4, "stands again on respawn")


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().create_timer(0.02).timeout


func _barrel(v: AvatarVisual) -> Vector3:
	return (v.get_muzzle_position() - v.weapon_model.global_position).normalized()


func test_gun_points_forward_and_follows_pitch() -> void:
	var c: Character = _avatar(&"male", 0, Vector3.ZERO)
	var v: AvatarVisual = c.visual as AvatarVisual
	await _frames(20)
	var level_aim: Vector3 = _barrel(v)
	check(level_aim.z < -0.85, "barrel points forward: %s" % level_aim)
	c.intent.pitch = 0.7
	step([c], 2)
	await _frames(10)
	check(_barrel(v).y > level_aim.y + 0.4, "barrel rises with look pitch: %s -> %s" % [level_aim, _barrel(v)])


func test_viewmodel_sits_lower_right_in_team_colour() -> void:
	var c: Character = _avatar(&"male", 1, Vector3.ZERO)
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	rig.spectate = true
	c.add_child(rig)
	for id: StringName in [&"smg", &"pistol", &"katana"]:
		equip(c, id)
		await _frames(30)
		var muzzle: Vector3 = rig.camera.global_transform.affine_inverse() * rig.viewmodel.get_muzzle_position()
		check(muzzle.z < -0.3, "%s tip is in front of the camera: %s" % [id, muzzle])
		if id != &"katana":
			check(muzzle.x > 0.0 and muzzle.y < 0.0, "%s muzzle is lower right: %s" % [id, muzzle])
		for color: Color in _glow_colors(rig.viewmodel):
			check(color.is_equal_approx(CheapMaterials.glow_color(Game.team_color(1))), id + " viewmodel glow is amber")
	check(not (c.visual as AvatarVisual).model.visible, "own body is not drawn in first person")


func _head(v: AvatarVisual) -> Vector3:
	return v.skeleton.global_transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone("head")).origin


func test_slide_pose_fits_the_hitboxes() -> void:
	for id: StringName in [&"male", &"female"]:
		var c: Character = _avatar(id, 0, Vector3(0, 0, 18))
		var v: AvatarVisual = c.visual as AvatarVisual
		c.intent.move = Vector2(0, 1)
		c.intent.sprint = true
		step([c], seconds(0.5))
		c.intent.crouch = true
		step([c], 10)
		await _frames(40)
		check(c.sliding, "sliding")
		var sliding_barrel: Vector3 = _barrel(v)
		var head: Vector3 = _head(v)
		var left: Vector3 = v.skeleton.global_transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone("foot_l")).origin
		var off: Vector3 = head - c.get_head_position()
		check(c.global_position.z - left.z > 0.5 and left.y < 0.3, "%s leading leg is out in front" % id)
		step([c], seconds(1.2))
		await _frames(40)
		check(c.crouching and not c.sliding, "crouched")
		var crouched: Vector3 = _head(v) - c.get_head_position()
		print("      %s: head bone to hitbox centre, sliding %s, crouched %s" % [id, off, crouched])
		# The crouch pose is the reference for the height: its helmet fills the crouched hull. It holds the gun more upright.
		check(absf(off.y - crouched.y) < 0.07, "%s head is as high as in a crouch" % id)
		check(Vector2(off.x, off.z).length() < 0.15, "%s head is above the feet" % id)
		c.intent.crouch = false
		c.intent.move = Vector2.ZERO
		step([c], seconds(0.5))
		await _frames(40)
		check(sliding_barrel.angle_to(_barrel(v)) < 0.05, "%s gun stays on the aim: %s, standing %s" % [id, sliding_barrel, _barrel(v)])
		c.free()


func test_roll_fits_the_hull_and_faces_the_way_it_goes() -> void:
	for id: StringName in [&"male", &"female"]:
		for spec: Array in [[Vector2(0, 1), 0.0], [Vector2(1, 0), -PI * 0.5], [Vector2(-1, 0), PI * 0.5], [Vector2(0, -1), 0.0]]:
			var c: Character = _avatar(id, 0, Vector3(0, 0, 11))
			var v: AvatarVisual = c.visual as AvatarVisual
			await _frames(10)
			c.intent.move = spec[0]
			c.intent.dodge = true
			step([c], 1)
			c.intent.move = Vector2.ZERO
			step([c], 12)
			await _frames(12)
			check(c.dodging, "rolling")
			var head: float = _head(v).y - c.global_position.y
			var hips: float = (v.skeleton.global_transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone("pelvis"))).origin.y
			check(head < 0.5, "%s %s: head tucked under at %.2f m" % [id, spec[0], head])
			check(hips < c.tuning.crouch_height and hips > 0.1, "%s %s: hips inside the hull at %.2f m" % [id, spec[0], hips])
			check(absf(angle_difference(v.model.rotation.y - PI, spec[1])) < 0.05, "%s %s: turned %.2f" % [id, spec[0], v.model.rotation.y - PI])
			step([c], seconds(1.0))
			await _frames(40)
			check(absf(angle_difference(v.model.rotation.y, PI)) < 0.001 and _head(v).y > 1.35 and _barrel(v).z < -0.85, "%s up again, gun forward" % id)
			c.free()


func test_a_roll_cut_short_tumbles_on() -> void:
	for spec: Array in [[Vector2(0, 1), Vector2(1, 0)], [Vector2(1, 0), Vector2(-1, 0)], [Vector2(0, 1), Vector2(0, -1)],
			[Vector2(0, -1), Vector2(1, 0)], [Vector2(1, 0), null]]: # null: by a jump.
		var c: Character = _avatar(&"male", 0, Vector3(0, 0, 11))
		var v: AvatarVisual = c.visual as AvatarVisual
		await _frames(5)
		c.intent.move = spec[0]
		c.intent.dodge = true
		step([c], 12)
		await _frames(12)
		var at: float = v._roll_at
		var turn: float = v._roll_turn
		check(at > 0.2 and at < 0.8, "halfway: %.2f" % at)
		if spec[1] == null:
			c.intent.jump = true
		else:
			c.intent.move = spec[1]
			c.intent.dodge = true
		step([c], 1)
		v._process(0.001)
		check(absf(angle_difference(v._roll_at * TAU, at * TAU)) < 0.09 * TAU, "%s: goes on in the clip: %.2f -> %.2f" % [spec, at, v._roll_at])
		check(absf(v._roll_turn - turn) < 0.6, "%s: does not snap round: %.2f -> %.2f" % [spec, turn, v._roll_turn])
		c.intent.move = Vector2.ZERO
		step([c], seconds(1.0))
		await _frames(40)
		check(not c.dodging and absf(angle_difference(v.model.rotation.y, PI)) < 0.001 and _head(v).y > 1.35, "%s: stands at the end" % [spec])
		c.free()


## While a foot is on the ground it must travel backwards about as fast as the body moves forwards.
func test_feet_do_not_slide() -> void:
	var c: Character = _avatar(&"male", 0, Vector3.ZERO)
	var v: AvatarVisual = c.visual as AvatarVisual
	var foot: int = v.skeleton.find_bone("foot_l")
	var samples: Array[Vector3] = []
	v._stride.modification_processed.connect(func() -> void:
		samples.append(v.skeleton.get_bone_global_pose(foot).origin))
	var tuning: MovementTuning = c.tuning
	for gait: Array in [["run", Vector3(0, 0, -1), tuning.run_speed], ["sprint", Vector3(0, 0, -1), tuning.sprint_speed],
			["strafe", Vector3(1, 0, 0), tuning.run_speed], ["back", Vector3(0, 0, 1), tuning.run_speed]]:
		var travel: Vector3 = gait[1]
		c.velocity = travel * (gait[2] as float)
		for i: int in 40:
			await get_tree().process_frame
		samples.clear()
		for i: int in 90:
			await get_tree().process_frame
		var dt: float = get_process_delta_time()
		var lowest: float = INF
		for p: Vector3 in samples:
			lowest = minf(lowest, p.y)
		var speeds: Array[float] = []
		for i: int in range(1, samples.size()):
			if samples[i].y < lowest + 0.03 and samples[i - 1].y < lowest + 0.03:
				# Skeleton space is turned half round from character space.
				speeds.append((samples[i] - samples[i - 1]).dot(travel) / dt)
		speeds.sort()
		var planted: float = speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
		print("      %s: body %.1f m/s, planted foot %.1f m/s" % [gait[0], gait[2], planted])
		check(absf(planted - gait[2]) < 0.2 * gait[2], "%s: planted foot %.2f for body %.2f" % [gait[0], planted, gait[2]])


func test_fire_and_reload_show_on_others() -> void:
	var c: Character = _avatar(&"female", 1, Vector3.ZERO)
	var v: AvatarVisual = c.visual as AvatarVisual
	await _frames(3)
	step([c], seconds(1.0))
	c.intent.fire = true
	step([c], 4)
	await _frames(1)
	check(v.animation_tree["parameters/fire_rifle/active"], "fire one-shot plays")
	c.intent.fire = false
	step([c], 10)
	c.intent.reload = true
	step([c], 2)
	await _frames(2)
	check(v.animation_tree["parameters/reload/active"], "reload one-shot plays")


## Runs a character and its twin side by side; only the first one does `act`. Returns the furthest that the hands
## and the weapon tip get from the twin's, in metres, whether the one-shots were active, and the path of the tip.
## The trees are advanced by hand, so frame times do not matter.
func _compare_with_twin(id: StringName, weapon: StringName, state: String, clips: Array[String], act: Callable, sec: float) -> Dictionary:
	var pair: Array[Character] = []
	for x: float in [0.0, 2.5]:
		var c: Character = _avatar(id, 0, Vector3(x, 0, 11))
		(c.visual as AvatarVisual).animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if weapon == &"hammer":
			c.weapons.take(preload("res://game/weapons/defs/hammer.tres"), 5, 0)
		equip(c, weapon)
		c.intent.crouch = state == "crouch"
		c.intent.move = Vector2(0, 1) if state in ["run", "sprint", "roll"] else Vector2.ZERO
		c.intent.sprint = state == "sprint"
		pair.append(c)
	_animate(pair, seconds(0.4))
	for c: Character in pair:
		c.intent.dodge = state == "roll"
	_animate(pair, 6)
	act.call(pair[0])
	var result: Dictionary = {"hand_r": 0.0, "hand_l": 0.0, "tip": 0.0, "active": false}
	var path: PackedVector3Array = []
	for i: int in seconds(sec):
		_animate(pair, 1)
		pair[0].intent.fire = false
		var tree: AnimationTree = (pair[0].visual as AvatarVisual).animation_tree
		result.active = result.active or clips.all(func(n: String) -> bool: return tree["parameters/%s/active" % n])
		for part: String in ["hand_r", "hand_l", "tip"]:
			result[part] = maxf(result[part], _part_at(pair[0], part).distance_to(_part_at(pair[1], part)))
		path.append(_part_at(pair[0], "tip"))
	result["path"] = path
	for n: String in clips:
		check(not (pair[0].visual as AvatarVisual).animation_tree["parameters/%s/active" % n], n + " ends")
	for c: Character in pair:
		c.free()
	return result


func _animate(characters: Array[Character], ticks: int) -> void:
	for i: int in ticks:
		step(characters, 1)
		for c: Character in characters:
			(c.visual as AvatarVisual)._process(DT)
			(c.visual as AvatarVisual).animation_tree.advance(DT)


## Where a hand or the weapon tip is, seen from the character (x = right, -z = forward).
func _part_at(c: Character, part: String) -> Vector3:
	var v: AvatarVisual = c.visual as AvatarVisual
	var bone: String = "weapon_r" if part == "tip" else part
	var pose: Transform3D = v.skeleton.global_transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone(bone))
	var at: Vector3 = pose.origin
	if part == "tip":
		at = pose * v.weapon_model.transform * (v.weapon_model.global_transform.affine_inverse() * v._muzzle.global_position)
	return c.global_transform.affine_inverse() * at


func test_katana_cut_shows_on_the_body() -> void:
	for id: StringName in [&"male", &"female"]:
		for state: String in ["stand", "run", "crouch", "roll"]:
			var clips: Array[String] = ["melee_swing", "melee_swing" + AvatarAnimTree.OVER_ROLL]
			var cut: Dictionary = _compare_with_twin(id, &"katana", state, clips, func(c: Character) -> void: c.intent.fire = true, 0.6)
			print("      %s %s: hand %.2f m, tip %.2f m" % [id, state, cut.hand_r, cut.tip])
			check(cut.active, "%s %s: swing one-shots play" % [id, state])
			check(cut.hand_r > 0.3 and cut.tip > 1.0, "%s %s: hand moves %.2f m, tip %.2f m" % [id, state, cut.hand_r, cut.tip])
			if state == "roll":
				continue
			# From the right to the left, through the middle as the hit lands.
			var path: PackedVector3Array = cut.path
			var right: int = 0
			var left: int = 0
			for i: int in path.size():
				right = i if path[i].x > path[right].x else right
				left = i if path[i].x < path[left].x else left
			var middle: int = right
			while middle < left and path[middle].x > 0.0:
				middle += 1
			check(path[right].x > 0.6 and path[left].x < -0.6 and right < left, "%s %s: wide cut, %.2f to %.2f" % [id, state, path[right].x, path[left].x])
			check_near(middle * DT, load("res://game/weapons/defs/katana.tres").melee_hit_delay, 0.035, "%s %s: crosses the front" % [id, state])


## The head goes up, then down to the ground in front as the hit lands, and the hold is not that of the katana.
func test_hammer_smash_shows_on_the_body() -> void:
	var hammer: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
	for id: StringName in [&"male", &"female"]:
		for state: String in ["stand", "run", "sprint", "roll"]:
			var clips: Array[String] = ["hammer_swing", "hammer_swing" + AvatarAnimTree.OVER_ROLL]
			var smash: Dictionary = _compare_with_twin(id, &"hammer", state, clips, func(c: Character) -> void: c.intent.fire_pressed = true, 1.1)
			print("      %s %s: hand %.2f m, head %.2f m" % [id, state, smash.hand_r, smash.tip])
			check(smash.active, "%s %s: swing one-shots play" % [id, state])
			check(smash.hand_r > 0.3 and smash.tip > 1.0, "%s %s: hand moves %.2f m, head %.2f m" % [id, state, smash.hand_r, smash.tip])
			if state == "roll":
				continue
			var path: PackedVector3Array = smash.path
			var lowest: float = INF
			for at: Vector3 in path:
				lowest = minf(lowest, at.y)
			var low: int = 0
			while path[low].y > lowest + 0.06: # Down is down: in a run it bobs a little while it lies there.
				low += 1
			check(path[low].y < 0.3 and path[low].z < -0.5, "%s %s: down in front: %s" % [id, state, path[low]])
			check_near(low * DT, hammer.melee_hit_delay, 0.02, "%s %s: as the hit lands" % [id, state])
	check(hammer.get_hold_pose() == "hammer" and (load("res://game/weapons/defs/katana.tres") as WeaponDef).get_hold_pose() == "melee", "holds")


func test_gun_one_shots_move_the_hands() -> void:
	for spec: Array in [[&"smg", "fire_rifle", 0.02], [&"pistol", "fire_pistol", 0.02], [&"smg", "reload", 0.15], [&"pistol", "reload", 0.15]]:
		var reload: bool = spec[1] == "reload"
		var act: Callable = func(c: Character) -> void:
			if reload:
				c.weapons.current.magazine = 1
				c.intent.reload = true
			else:
				c.intent.fire = true
		var clips: Array[String] = [spec[1]]
		var moved: Dictionary = _compare_with_twin(&"male", spec[0], "stand", clips, act, 2.5 if reload else 0.4)
		print("      %s %s: hands %.3f and %.3f m" % [spec[0], spec[1], moved.hand_r, moved.hand_l])
		check(moved.active, "%s %s one-shot plays" % [spec[0], spec[1]])
		check(maxf(moved.hand_r, moved.hand_l) > spec[2], "%s %s moves the hands" % [spec[0], spec[1]])


func test_hold_pose_follows_the_weapon() -> void:
	var c: Character = _avatar(&"male", 0, Vector3(0, 0, 11))
	var v: AvatarVisual = c.visual as AvatarVisual
	v.animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var arm: int = v.skeleton.find_bone("upperarm_l")
	for spec: Array in [[&"smg", "hold_rifle"], [&"pistol", "hold_pistol"], [&"katana", "hold_melee"], [&"hammer", "hold_hammer"]]:
		if spec[0] == &"hammer":
			c.weapons.take(preload("res://game/weapons/defs/hammer.tres"), 5, 0)
		equip(c, spec[0])
		_animate([c], seconds(0.5))
		var clip: Animation = v.animation_player.get_animation(spec[1])
		var track: int = clip.find_track(NodePath("SK_Male/Skeleton3D:upperarm_l"), Animation.TYPE_ROTATION_3D)
		check(v.skeleton.get_bone_pose_rotation(arm).angle_to(clip.rotation_track_interpolate(track, 0.0)) < 0.06, "%s is held with %s" % spec)
