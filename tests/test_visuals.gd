extends TestBase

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
				colors.append(material.emission)
	return colors


func test_models_and_animations() -> void:
	for id: StringName in [&"male", &"female"]:
		var c: Character = _avatar(id, 0, Vector3.ZERO)
		var v: AvatarVisual = c.visual as AvatarVisual
		check(v != null, "character uses AvatarVisual")
		check(v.model.scene_file_path.ends_with("avatar_%s.glb" % id), "model for %s" % id)
		check(v.animation_player.get_animation_list().size() == 17, "17 animations")
		for n: String in AvatarAnimTree.UPPER:
			var animation: Animation = v.animation_player.get_animation(n)
			check(animation.get_track_count() > 0, n + " has tracks")
			for i: int in animation.get_track_count():
				var bone: String = animation.track_get_path(i).get_concatenated_subnames()
				check(not UPPER_LEG_BONES.any(func(p: String) -> bool: return bone.begins_with(p)), "%s keeps %s" % [n, bone])
		for n: String in AvatarAnimTree.LOOPS:
			check(v.animation_player.get_animation(n).loop_mode == Animation.LOOP_LINEAR, n + " loops")
		check(-v.model.global_basis.z.z > 0.9, "model is turned to face the character's forward")
		c.free()


func test_team_colour_is_per_instance() -> void:
	var a: Character = _avatar(&"male", 0, Vector3.ZERO)
	var b: Character = _avatar(&"male", 1, Vector3(3, 0, 0))
	check(not _glow_colors(a.visual).is_empty(), "has glow surfaces")
	for color: Color in _glow_colors(a.visual):
		check(color.is_equal_approx(Game.team_color(0)), "a stays cyan")
	for color: Color in _glow_colors(b.visual):
		check(color.is_equal_approx(Game.team_color(1)), "b is amber")
	b.team = 0
	for color: Color in _glow_colors(b.visual):
		check(color.is_equal_approx(Game.team_color(0)), "b recolours on team change")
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
			check(color.is_equal_approx(Game.team_color(1)), id + " viewmodel glow is amber")
	for mesh: Node in (c.visual as AvatarVisual).model.find_children("*", "MeshInstance3D", true, false):
		check((mesh as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
				"own body is shadow only in first person")
