class_name AvatarVisual
extends CharacterVisual
## The skinned avatar on a Character: model by `avatar_id`, team-coloured glow, layered animation,
## aim pitch and the held weapon.

const MODELS: Dictionary[StringName, PackedScene] = {
	&"male": preload("res://assets/avatars/avatar_male.glb"),
	&"female": preload("res://assets/avatars/avatar_female.glb"),
}
## Weapon grips in the `weapon_r` bone, for GLBs facing +Z (assets/weapons/README.md).
const ATTACH_GUN: Basis = Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))
const ATTACH_KATANA: Basis = Basis(Vector3(0, 0, -1), Vector3(-0.939693, 0.342020, 0), Vector3(0.342020, 0.939693, 0))
## Degrees the `slide` clip leans the body back from the hips (`SLIDE_LEAN` in avatar_anims.py). The
## spine makes up for it, so that the gun stays on the aim.
const SLIDE_LEAN: float = 14.0
## And the `sprint` clip forward (the same name in avatar_anims.py), made up for as far as the weapon is up.
const SPRINT_LEAN: float = 12.0
## A dodge roll that cuts another short tumbles on for at least this much of a turn.
const MIN_TUMBLE: float = 0.6
## Of the ball round the middle of the body that has to be in the picture.
const SEEN_RADIUS: float = 2.2

@export_group("Authored ground speeds (male), m/s")
## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

@export var run_anim_speed: float = 2.9
@export var sprint_anim_speed: float = 6.33
@export var back_anim_speed: float = 2.0
@export var strafe_anim_speed: float = 1.8
@export var crouch_anim_speed: float = 0.95
@export var female_speed_scale: float = 0.93
@export_group("Blending")
@export var max_playback_speed: float = 2.1
## Above this playback speed steps get longer (up to `max_stride`) before the legs get any faster.
@export var stride_from_rate: float = 1.5
## The same in a sprint, whose legs are stretched as far as they go already.
@export var sprint_stride_from_rate: float = 1.75
@export var max_stride: float = 1.45
@export var max_crouch_playback_speed: float = 2.6
@export var blend_rate: float = 12.0
## Into a dodge roll, which is too short for the normal rate.
@export var dodge_blend_rate: float = 35.0
## The death clip is frozen (tree off) after this long.
@export var death_settle_sec: float = 1.5

var model: Node3D
var animation_player: AnimationPlayer
var animation_tree: AnimationTree
var skeleton: Skeleton3D
var weapon_model: Node3D

var _model_id: StringName
## The rounds of the weapon in hand, if its model shows them, and how many it showed last.
var _rack: CellRack
var _rack_state: int = -1
var _attachment: BoneAttachment3D
var _muzzle: Node3D
var _aim: AimPitchModifier
var _stride: StrideModifier
var _first_person: bool = false
var _sprint: SprintPose = SprintPose.new()
## What of it the animation tree has been told.
var _shown_legs: float = 0.0
var _shown_arms: float = 0.0
var _shown_carry: String = ""
var _move: Vector2 = Vector2.ZERO
var _move_weight: float = 0.0
var _crouch_weight: float = 0.0
var _slide_weight: float = 0.0
var _dodge_weight: float = 0.0
var _roll_backwards: bool = false
## Where in the roll clip (0..1, going round) the body is, and where this roll began and will end.
var _roll_at: float = 0.0
var _roll_from: float = 0.0
var _roll_to: float = 1.0
## How far the body is turned towards the roll, and was when it began, radians.
var _roll_turn: float = 0.0
var _roll_turn_from: float = 0.0
var _air_weight: float = 0.0
var _air_time: float = 0.0
var _dead_time: float = 0.0
var _height_ease: float = 0.0
var _hit_from: Vector3 = Vector3.ZERO
## Out of the picture: not animated (`PerfSwitches.pose_only_seen`).
var _asleep: bool = false
## Seconds since the last pose, and what was asked of the animation tree since: path -> [when, value].
var _missed: float = 0.0
var _late: Dictionary[StringName, Array] = {}


func _on_bound() -> void:
	process_priority = InView.AFTER_CAMERA
	character.identity_changed.connect(_on_identity_changed)
	character.weapon_changed.connect(_on_weapon_changed)
	character.fired.connect(_on_fired)
	character.melee_swung.connect(_on_melee_swung)
	character.reload_started.connect(_on_reload_started)
	character.round_ejected.connect(_on_round_ejected)
	character.round_loaded.connect(func(weapon: WeaponInstance, _slot: int) -> void:
		if character.weapons.is_reloading():
			_on_reload_started(weapon))
	character.damaged.connect(func(_a: float, _by: Character, from: Vector3, _h: bool) -> void: _hit_from = from)
	character.died.connect(_on_died)
	character.respawned.connect(_on_respawned)
	character.dodge_changed.connect(_on_dodge_changed)
	character.crouch_changed.connect(_on_crouch_changed)
	_build_model()
	add_child(BlobShadow.new(character))


func set_first_person(enabled: bool) -> void:
	_first_person = enabled
	model.visible = not enabled


func get_muzzle_position() -> Vector3:
	if _muzzle != null and not _asleep and _muzzle.is_inside_tree():
		return _muzzle.get_global_position()
	return super.get_muzzle_position()


func _process(delta: float) -> void:
	if perf_on: # Once more, as a zone.
		perf_on = false
		perf_core.enter(PerfZones.Id.AVATAR)
		_process(delta)
		if not _asleep:
			perf_core.count(PerfZones.Count.POSED, 1)
		perf_core.leave()
		perf_on = true
		return
	if model == null:
		return
	if PerfSwitches.pose_only_seen and not _is_seen():
		_missed += delta
		if not _asleep:
			_asleep = true
			model.process_mode = Node.PROCESS_MODE_DISABLED
		return
	if _asleep:
		_catch_up(delta)
	else:
		_update_state(delta)
	if not character.alive and _dead_time >= death_settle_sec and animation_tree.active:
		animation_tree.active = false
		skeleton.process_mode = Node.PROCESS_MODE_DISABLED # Nothing moves it any more.


## The ball holds the whole body with its gun, wherever it lies or rolls.
func _is_seen() -> bool:
	return not _first_person and InView.has_ball(get_viewport(), character.get_global_transform_interpolated().origin + Vector3.UP * 0.9, SEEN_RADIUS)


## Back in the picture: everything that happened meanwhile, at its time, so that this very frame shows the pose of now.
func _catch_up(delta: float) -> void:
	_asleep = false
	model.process_mode = Node.PROCESS_MODE_INHERIT
	var missed: float = _missed
	_missed = 0.0
	_update_state(missed + delta)
	var at: float = 0.0
	for path: StringName in _late:
		var late: Array = _late[path]
		animation_tree.advance(late[0] - at)
		at = late[0]
		animation_tree[path] = late[1]
		animation_tree.advance(0.0)
	_late.clear()
	animation_tree.advance(missed - at)
	animation_tree.advance(delta) # On its own: a long step over the end of a cross-fade overshoots, but only in what it shows itself.
	skeleton.advance(delta)


## For what starts something in the animation tree. While nobody sees the body it is kept, the newest of each kind.
func _request(path: StringName, value: Variant) -> void:
	if not _asleep:
		animation_tree[path] = value
		return
	_late.erase(path) # The order is that of the times.
	_late[path] = [_missed, value]


func _update_state(delta: float) -> void:
	_height_ease = move_toward(_height_ease, 0.0, 4.0 * delta)
	model.position.y = _height_ease
	if not character.alive:
		_dead_time += delta
		_stride.stride = 1.0
		return
	_update_rounds()
	var weight: float = 1.0 - exp(-blend_rate * delta)
	var local: Vector3 = character.get_global_basis().inverse() * character.get_velocity()
	var planar: Vector2 = Vector2(local.x, -local.z)
	var speed: float = planar.length()
	var scale_factor: float = female_speed_scale if _model_id == &"female" else 1.0
	_air_time = 0.0 if character.on_ground else _air_time + delta
	_move_weight = lerpf(_move_weight, clampf(speed / 1.0, 0.0, 1.0), weight)
	_crouch_weight = lerpf(_crouch_weight, 1.0 if character.crouching else 0.0, weight)
	_slide_weight = lerpf(_slide_weight, 1.0 if character.sliding else 0.0, weight)
	_dodge_weight = lerpf(_dodge_weight, 1.0 if character.dodging else 0.0,
			1.0 - exp(-(dodge_blend_rate if character.dodging else blend_rate) * delta))
	_sprint.update(character, planar, delta)
	planar = planar.rotated(-_sprint.turn)
	_pose_dodge(delta)
	# A short grace period keeps stairs and bumps from flickering into the jump pose.
	_air_weight = lerpf(_air_weight, 1.0 if _air_time > 0.1 else 0.0, weight)
	if speed > 0.1:
		# Keep the blend point on the diamond between the four clips.
		var direction: Vector2 = planar / (absf(planar.x) + absf(planar.y))
		_move = _move.lerp(direction, weight)
	var gait: float = _sprint.legs * clampf(_move.y, 0.0, 1.0)
	var authored: float = lerpf(absf(_move.x) * strafe_anim_speed \
			+ absf(_move.y) * (run_anim_speed if _move.y >= 0.0 else back_anim_speed), sprint_anim_speed, gait)
	var rate: float = speed / maxf(0.5, authored * scale_factor)
	var stride: float = clampf(rate / lerpf(stride_from_rate, sprint_stride_from_rate, gait), 1.0, max_stride)
	rate /= stride
	_stride.stride = lerpf(1.0, stride, _move_weight * (1.0 - _crouch_weight) * (1.0 - _air_weight) * (1.0 - _dodge_weight))
	if speed > 0.1:
		_stride.direction = Vector3(-planar.x, 0.0, planar.y) / speed
	var crouch_rate: float = minf(speed / (crouch_anim_speed * scale_factor), max_crouch_playback_speed)
	animation_tree[&"parameters/directions/blend_position"] = _move
	animation_tree[&"parameters/move_speed/scale"] = clampf(rate, 0.5, max_playback_speed)
	animation_tree[&"parameters/stand/blend_amount"] = _move_weight
	animation_tree[&"parameters/crouch/blend_amount"] = _move_weight
	animation_tree[&"parameters/crouch_speed/scale"] = -crouch_rate if planar.y < -0.3 else crouch_rate
	animation_tree[&"parameters/stance/blend_amount"] = _crouch_weight
	animation_tree[&"parameters/slide/blend_amount"] = _slide_weight
	animation_tree[&"parameters/air/blend_amount"] = _air_weight
	_aim.pitch = character.pitch - deg_to_rad(SLIDE_LEAN) * _slide_weight * (1.0 - _air_weight)
	if gait > 0.0:
		_aim.pitch += deg_to_rad(SPRINT_LEAN) * gait * (1.0 - _sprint.arms) \
				* (1.0 - _crouch_weight) * (1.0 - _slide_weight) * (1.0 - _air_weight)
	_aim.pitch *= 1.0 - _dodge_weight
	var hold: String = character.weapons.current.def.get_hold_pose() if gait > 0.0 else _shown_carry
	var starts: bool = gait > 0.0 and _shown_legs == 0.0
	var changes: bool = hold != _shown_carry
	if gait != _shown_legs: # Nothing to tell for those who do not sprint.
		_shown_legs = gait
		animation_tree[&"parameters/gait/blend_amount"] = gait
	if _sprint.arms != _shown_arms:
		_shown_arms = _sprint.arms
		animation_tree[&"parameters/upper/blend_amount"] = 1.0 - _sprint.arms
	if starts or changes:
		_shown_carry = hold
		AvatarAnimTree.start_sprint(animation_tree, hold, 0.0 if starts else AvatarAnimTree.CARRY_XFADE_SEC)


## There is one clip, a forward roll. The body turns to face the way it goes, or, for a roll to the
## rear, away from it with the clip running backwards. So it need not turn by more than 90 degrees.
func _pose_dodge(delta: float) -> void:
	if character.dodging:
		var progress: float = character.get_interpolated_dodge_progress()
		var local: Vector3 = character.get_global_basis().inverse() * character.dodge_direction
		if _roll_backwards:
			local = -local
		_roll_turn = lerpf(_roll_turn_from, atan2(-local.x, -local.z), smoothstep(0.0, 0.15, progress))
		_roll_turn *= 1.0 - smoothstep(0.75, 1.0, progress)
		_roll_at = lerpf(_roll_from, _roll_to, progress)
	else:
		# After a jump out of it the tumble goes on while it fades out.
		_roll_turn = move_toward(_roll_turn, 0.0, blend_rate * delta)
		_roll_at = move_toward(_roll_at, _roll_to, delta / character.tuning.dodge_time)
	model.rotation.y = PI + _roll_turn + _sprint.turn
	animation_tree[&"parameters/roll/blend_amount"] = _dodge_weight
	if _dodge_weight > 0.001:
		AvatarAnimTree.seek_roll(animation_tree, animation_player, fposmod(_roll_at, 1.0))


## A roll that cuts another short tumbles on from where the body is, forwards or backwards. The clip
## starts and ends in the same pose, so it can go round.
func _on_dodge_changed(dodging: bool) -> void:
	if not dodging:
		return
	_roll_backwards = (character.get_global_basis().inverse() * character.dodge_direction).z > 0.1
	_roll_to = 0.0 if _roll_backwards else 1.0
	_roll_from = fposmod(_roll_at, 1.0) if _dodge_weight > 0.1 else 1.0 - _roll_to
	if absf(_roll_to - _roll_from) < MIN_TUMBLE:
		_roll_to += -1.0 if _roll_backwards else 1.0
	_roll_at = _roll_from
	_roll_turn_from = _roll_turn


func _build_model() -> void:
	if model != null:
		remove_child(model)
		model.queue_free()
		_muzzle = null
		weapon_model = null
	_model_id = character.avatar_id if MODELS.has(character.avatar_id) else &"male"
	model = MODELS[_model_id].instantiate() as Node3D
	# Imported facing +Z; characters look along -Z. Poses change per frame, not per physics tick.
	model.rotation.y = PI
	model.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(model)
	animation_player = model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	AvatarAnimTree.prepare(animation_player)
	animation_tree = AvatarAnimTree.build(animation_player)
	animation_player.add_sibling(animation_tree)
	animation_tree.anim_player = animation_tree.get_path_to(animation_player)
	animation_tree.active = true
	# After this node, which tells them what to do.
	animation_tree.process_priority = process_priority + 1
	skeleton.process_priority = process_priority + 1
	_asleep = false
	_missed = 0.0
	_late.clear()
	_shown_legs = 0.0
	_shown_arms = 0.0
	_shown_carry = ""
	_aim = AimPitchModifier.new()
	skeleton.add_child(_aim)
	_stride = StrideModifier.new()
	skeleton.add_child(_stride)
	_attachment = BoneAttachment3D.new()
	_attachment.bone_name = "weapon_r"
	skeleton.add_child(_attachment)
	skeleton.skeleton_updated.connect(posed.emit) # After the attachment, which carries the gun along.
	CheapMaterials.apply_lit(model, Game.team_color(character.team), true)
	if character.weapons != null and character.weapons.current != null:
		_show_weapon(character.weapons.current.def)
	# In first person the player sees their own blob shadow, but not the body.
	model.visible = not _first_person


func _show_weapon(def: WeaponDef) -> void:
	if weapon_model != null:
		_attachment.remove_child(weapon_model)
		weapon_model.queue_free()
	weapon_model = def.instantiate_model()
	var grip: Basis = ATTACH_KATANA if def.kind == WeaponDef.Kind.MELEE else ATTACH_GUN
	# instantiate_model() turns the GLB to face -Z; undo that for the +Z grip transforms.
	weapon_model.basis = grip * Basis(Vector3.UP, PI)
	_attachment.add_child(weapon_model)
	CheapMaterials.apply_lit(weapon_model, Game.team_color(character.team), true)
	_muzzle = weapon_model.find_child(def.muzzle_node, true, false) as Node3D
	_find_rounds(def)
	_request(&"parameters/hold/transition_request", def.get_hold_pose())


func _find_rounds(def: WeaponDef) -> void:
	_rack = CellRack.of(weapon_model, def, CheapMaterials.glow_color(Game.team_color(character.team)))
	_rack_state = -1


func _update_rounds() -> void:
	if _rack == null or _first_person:
		return
	var weapon: WeaponInstance = character.weapons.current
	if weapon.magazine != _rack_state:
		_rack_state = weapon.magazine
		_rack.show_weapon(weapon)


func _on_round_ejected(_weapon: WeaponInstance, slot: int) -> void:
	if _rack == null or _first_person or not _rack.rounds[slot].is_inside_tree():
		return
	var right: Vector3 = character.get_global_basis().x
	Fx.eject_cell(_rack.rounds[slot], _rack.rounds[slot].get_global_transform(),
			character.get_velocity() * 0.5 - right * randf_range(1.2, 2.0) + Vector3.UP * randf_range(2.0, 2.8), Game.team_color(character.team))


func _one_shot(clip: String, speed: float = 1.0) -> void:
	animation_tree["parameters/speed_%s/scale" % clip] = speed
	_request("parameters/%s/request" % clip, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## Also for a body that nobody sees now: the time that it misses is taken off when it is seen again.
func _keep_weapon_up(sec: float) -> void:
	_sprint.keep_weapon_up(sec + _missed)


func _abort_one_shots() -> void:
	var clips: Array[String] = AvatarAnimTree.ONE_SHOTS.duplicate()
	for clip: String in AvatarAnimTree.SWINGS:
		clips.append(clip + AvatarAnimTree.OVER_ROLL)
	for clip: String in clips:
		_request("parameters/%s/request" % clip, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)


func _on_fired(weapon: WeaponInstance, _shot: ShotResult) -> void:
	if weapon.def.reload_per_round:
		_request(&"parameters/reload/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	_keep_weapon_up(SprintPose.SHOT_SEC)
	_one_shot("fire_pistol" if weapon.def.slot == 2 else "fire_rifle")


func _on_melee_swung(weapon: WeaponInstance) -> void:
	_keep_weapon_up(animation_player.get_animation(weapon.def.swing_clip).length / weapon.def.swing_clip_speed)
	_one_shot(weapon.def.swing_clip, weapon.def.swing_clip_speed)
	_one_shot(weapon.def.swing_clip + AvatarAnimTree.OVER_ROLL, weapon.def.swing_clip_speed)


func _on_reload_started(weapon: WeaponInstance) -> void:
	var length: float = animation_player.get_animation("reload").length
	_keep_weapon_up(weapon.def.reload_time)
	_one_shot("reload", length / maxf(0.1, weapon.def.reload_time))


func _on_weapon_changed(weapon: WeaponInstance, _previous: WeaponInstance) -> void:
	_abort_one_shots()
	_sprint.free_hands()
	_show_weapon(weapon.def)


func _on_identity_changed() -> void:
	var wanted: StringName = character.avatar_id if MODELS.has(character.avatar_id) else &"male"
	if wanted != _model_id:
		_build_model()
		return
	CheapMaterials.apply_lit(model, Game.team_color(character.team), true)
	if weapon_model != null and character.weapons.current != null:
		_find_rounds(character.weapons.current.def)


func _on_died(_killer: Character, _weapon_id: StringName, _headshot: bool) -> void:
	# Shot from the front: fall backwards. Shot from behind: fall forwards.
	var to_source: Vector3 = _hit_from - character.get_global_position()
	var from_behind: bool = _hit_from != Vector3.ZERO and to_source.dot(-character.get_global_basis().z) < 0.0
	_dead_time = -_missed # That is added when the body is seen again.
	_aim.pitch = 0.0
	model.rotation.y = PI
	_abort_one_shots()
	# It lies on the ground now (`WeaponPickup.drop_all`).
	weapon_model.visible = not character.weapons.death_drops.has(character.weapons.current)
	animation_tree.active = true
	skeleton.process_mode = Node.PROCESS_MODE_INHERIT
	_request(&"parameters/life/transition_request", "death_forward" if from_behind else "death_back")


func _on_respawned() -> void:
	_dead_time = 0.0
	_missed = 0.0
	_late.clear()
	_hit_from = Vector3.ZERO
	_sprint.reset()
	_move = Vector2.ZERO
	_move_weight = 0.0
	_crouch_weight = 0.0
	_slide_weight = 0.0
	_dodge_weight = 0.0
	_roll_turn = 0.0
	_air_weight = 0.0
	_air_time = 0.0
	_height_ease = 0.0
	# Restarting the tree drops any leftover death pose or one-shot.
	animation_tree.active = false
	animation_tree.active = true
	skeleton.process_mode = Node.PROCESS_MODE_INHERIT
	_request(&"parameters/life/transition_request", "alive")
	if character.weapons.current != null:
		_show_weapon(character.weapons.current.def)


## Crouching in mid-air shifts the origin by the hull difference; ease the model across it.
func _on_crouch_changed(crouching: bool) -> void:
	if character.alive and not character.on_ground:
		var shift: float = character.tuning.stand_height - character.tuning.crouch_height
		_height_ease = -shift if crouching else shift
