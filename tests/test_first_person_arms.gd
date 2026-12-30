extends TestBase
## First-person arms: two-bone IK, grip data of every weapon, and hands that stay on the weapon.

const LOADOUT: LoadoutDef = preload("res://game/weapons/default_loadout.tres")
const SNIPER: WeaponDef = preload("res://game/weapons/defs/sniper.tres")
const HAMMER: WeaponDef = preload("res://game/weapons/defs/hammer.tres")
const HEAVY_PISTOL: WeaponDef = preload("res://game/weapons/defs/heavy_pistol.tres")
const VOLT: WeaponDef = preload("res://game/weapons/defs/volt_rifle.tres")
const AVATARS: Array[StringName] = [&"male", &"female"]
const RIGHT: int = FirstPersonArms.RIGHT
const LEFT: int = FirstPersonArms.LEFT

var weapon_defs: Array[WeaponDef] = LOADOUT.weapons + ([SNIPER, HAMMER, HEAVY_PISTOL, VOLT] as Array[WeaponDef])


func test_ik_keeps_bone_lengths_and_bends_to_the_pole() -> void:
	var root: Vector3 = Vector3(0.2, -0.3, 0.0)
	for target: Vector3 in [Vector3(0.1, -0.2, -0.5), Vector3(0.2, -0.3, -0.1), Vector3(-0.2, 0.1, -0.2), Vector3(3, 1, -4)]:
		var shoulder: Vector3 = TwoBoneIK.reach(root, target, 0.29, 0.26)
		var elbow: Vector3 = TwoBoneIK.solve(shoulder, target, 0.29, 0.26, Vector3.DOWN)
		check_near(shoulder.distance_to(elbow), 0.29, 0.001, "upper arm length for %s" % target)
		check_near(elbow.distance_to(target), 0.26, 0.001, "forearm length for %s" % target)
		check(elbow.y < (shoulder.y + target.y) * 0.5 + 0.15, "elbow hangs down for %s" % target)
	check(TwoBoneIK.reach(root, Vector3(0.1, -0.2, -0.4), 0.29, 0.26).is_equal_approx(root), "a shoulder in reach stays put")


func test_every_weapon_has_hands_on_its_model() -> void:
	for def: WeaponDef in weapon_defs:
		var model: Node3D = def.instantiate_model()
		add_child(model)
		var box: AABB = AABB()
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var mesh: MeshInstance3D = node as MeshInstance3D
			box = box.merge(model.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb())
		box = box.grow(0.03)
		check(box.has_point(def.right_hand_offset), "%s: right hand is on the weapon" % def.id)
		check(box.has_point(def.left_hand_offset), "%s: left hand is on the weapon" % def.id)
		check(not def.left_hand_offset.is_equal_approx(def.right_hand_offset), "%s: hands are apart" % def.id)
		if def.has_reserve():
			check(box.has_point(def.magazine_hand_offset), "%s: reload reaches the magazine" % def.id)
		model.free()


func test_hands_follow_the_weapon_and_shoulders_stay_out_of_view() -> void:
	for id: StringName in AVATARS:
		var arms: FirstPersonArms = _arms(id)
		for def: WeaponDef in weapon_defs:
			var what: String = "%s %s" % [id, def.id]
			for shift: Vector3 in [Vector3.ZERO, Vector3(0.03, -0.05, 0.05), Vector3(0, -0.32, 0)]:
				var weapon: Transform3D = _held(def)
				weapon.origin += shift
				arms.pose(def, weapon, 0.0, 0.0, 1.0)
				check(arms.get_palm(RIGHT).distance_to(weapon * def.right_hand_offset) < 0.001, what + ": right palm on the grip")
				check(arms.get_palm(LEFT).distance_to(weapon * def.left_hand_offset) < 0.001, what + ": left palm on the grip")
			arms.pose(def, _held(def), 0.0, 0.0, 1.0)
			for side: int in 2:
				check(arms.get_wrist_bend_deg(side) < 60.0, "%s: wrist %d bends %.0f deg" % [what, side, arms.get_wrist_bend_deg(side)])
				var end: String = FirstPersonArms.SUFFIX[side]
				var shoulder: Vector3 = arms.skeleton.get_bone_global_pose(arms.skeleton.find_bone("upperarm" + end)).origin
				var bottom: float = shoulder.z * tan(deg_to_rad(preload("res://game/tuning/view.tres").viewmodel_fov) * 0.5)
				check(shoulder.y + 0.07 < bottom, "%s: shoulder %d is below the picture: %s" % [what, side, shoulder])
		arms.free()


func test_right_hand_works_the_bolt() -> void:
	for id: StringName in AVATARS:
		var arms: FirstPersonArms = _arms(id)
		var weapon: Transform3D = _held(SNIPER)
		arms.pose(SNIPER, weapon, 0.0, 0.0, 1.0, Vector2(1, 0))
		check(arms.get_palm(RIGHT).distance_to(weapon * SNIPER.bolt_hand_offset) < 0.001, "%s: on the bolt" % id)
		check(arms.get_palm(LEFT).distance_to(weapon * SNIPER.left_hand_offset) < 0.001, "%s: the left hand holds the rifle" % id)
		arms.pose(SNIPER, weapon, 0.0, 0.0, 1.0)
		check(arms.get_palm(RIGHT).distance_to(weapon * SNIPER.right_hand_offset) < 0.001, "%s: and back on the grip" % id)
		arms.free()


func test_left_hand_leaves_and_returns_in_a_reload() -> void:
	var arms: FirstPersonArms = _arms(&"male")
	for def: WeaponDef in weapon_defs:
		if not def.has_reserve():
			continue
		var weapon: Transform3D = _held(def)
		var grip: Vector3 = weapon * def.left_hand_offset
		arms.pose(def, weapon, 0.35, 0.0, 1.0)
		check(arms.get_palm(LEFT).distance_to(grip) > 0.2, "%s: left hand is away" % def.id)
		check(arms.get_palm(RIGHT).distance_to(weapon * def.right_hand_offset) < 0.001, "%s: right hand stays" % def.id)
		arms.pose(def, weapon, 0.6, 0.0, 1.0)
		check(arms.get_palm(LEFT).distance_to(weapon * def.magazine_hand_offset) < 0.001, "%s: left hand is at the magazine" % def.id)
		arms.pose(def, weapon, 0.95, 0.0, 1.0)
		check(arms.get_palm(LEFT).distance_to(grip) < 0.001, "%s: left hand is back" % def.id)


func test_rig_shows_only_the_arms_of_the_chosen_avatar() -> void:
	for id: StringName in AVATARS:
		var c: Character = CHARACTER.instantiate() as Character
		c.avatar_id = id
		c.team = 1
		add_child(c)
		c.set_physics_process(false)
		var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
		rig.spectate = true
		c.add_child(rig)
		await get_tree().process_frame
		var arms: FirstPersonArms = rig.viewmodel.find_children("*", "FirstPersonArms", true, false)[0] as FirstPersonArms
		var meshes: Array[Node] = arms.find_children("*", "MeshInstance3D", true, false)
		check(arms.avatar_id == id and meshes.size() == 1, "%s: one mesh, the arms" % id)
		var mesh: MeshInstance3D = meshes[0] as MeshInstance3D
		check(mesh.name.ends_with("_Arms"), "%s: %s is the arms" % [id, mesh.name])
		check(mesh.custom_aabb.has_point(Vector3.ZERO), "bounds surround the camera, or the Compatibility renderer culls the arms")
		check(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "arms cast no shadow")
		for i: int in mesh.mesh.get_surface_count():
			var material: Material = mesh.get_active_material(i)
			var glow: BaseMaterial3D = material as BaseMaterial3D
			if glow != null:
				check(glow.use_z_clip_scale and glow.use_fov_override, "surface %d renders as a viewmodel" % i)
				check(glow.albedo_color.is_equal_approx(CheapMaterials.glow_color(Game.team_color(1))), "arm glow is in the team colour")
			else:
				check((material as ShaderMaterial).shader == CheapMaterials.LIT_VIEWMODEL, "surface %d renders as a viewmodel" % i)
		c.free()


func _arms(id: StringName) -> FirstPersonArms:
	var arms: FirstPersonArms = FirstPersonArms.new()
	add_child(arms)
	arms.build(id, func(_model: Node) -> void: pass)
	return arms


func _held(def: WeaponDef) -> Transform3D:
	return Transform3D(Basis.from_euler(def.viewmodel_rotation_deg * (PI / 180.0)), def.viewmodel_offset)
