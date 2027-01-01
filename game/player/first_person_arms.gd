class_name FirstPersonArms
extends Node3D
## The selected avatar's arms, holding the viewmodel weapon. Child of `Viewmodel`, which calls
## `pose()` once per frame after the weapon has its final transform, so sway, recoil, swings and
## reloads move the arms for free. Hands follow the weapon; two-bone IK fills in the arm behind them.
## Grips come from `WeaponDef` ("First-person hands").

const RIGHT: int = 0
const LEFT: int = 1
const SUFFIX: Array[String] = ["_r", "_l"]
## Shoulders in camera space (m), below the picture. One moves closer when its hand is out of reach.
const SHOULDERS: Array[Vector3] = [Vector3(0.27, -0.3, -0.06), Vector3(-0.2, -0.34, -0.1)]
## Where the elbows point, in camera space.
const ELBOWS: Array[Vector3] = [Vector3(0.6, -1.0, 0.1), Vector3(-0.7, -1.0, 0.1)]
## Hand bones (Y = fingers, -Z = palm) in weapon space for a grip rotation of zero:
## fingers forward, thumb up, palm against the side of the grip.
const NEUTRAL: Array[Basis] = [
	Basis(Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)),
	Basis(Vector3(0, 1, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)),
]
## Share of the hand's roll that the forearm takes; the wrist does the rest.
const FOREARM_ROLL: float = 0.5
## Joint angles below are degrees for a closed fist, from knuckle to fingertip.
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky", "thumb"]
const FINGER_CURL: Array[float] = [-66.0, -78.0, -48.0]
const THUMB_CURL: Array[float] = [-38.0, -28.0, -38.0]
## Extra index finger curl per unit of recoil kick.
const TRIGGER_PULL: float = 0.12
## Left hand while reloading: [progress, 0 = support grip / 1 = magazine, 0..1 of RELOAD_DROP].
## The magazine is seated at 0.55, with the sound (CharacterAudio.RELOAD_MID).
const RELOAD_KEYS: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.0), Vector3(0.16, 1.0, 0.0), Vector3(0.32, 1.0, 1.0),
	Vector3(0.38, 1.0, 1.0), Vector3(0.55, 1.0, 0.0), Vector3(0.64, 1.0, 0.0), Vector3(0.85, 0.0, 0.0),
	Vector3(1.0, 0.0, 0.0),
]
## A cut is one-handed: the left hand is off the hilt between these points of the swing, and has
## gone by RELEASE_DROP (camera space) in the middle.
const RELEASE: PackedFloat32Array = [0.0, 0.14, 0.66, 1.0]
const RELEASE_DROP: Vector3 = Vector3(-0.25, -0.4, 0.15)
## Camera space: out of the bottom of the picture, to fetch a magazine.
const RELOAD_DROP: Vector3 = Vector3(-0.1, -0.3, 0.12)
## Around the camera, so the arms are never culled. The Compatibility renderer can keep culling
## by the T-pose bounds, which are out of view, and then draws no arms at all.
const BOUNDS: AABB = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
## Weapon space: how far the hand draws the bolt back.
const BOLT_PULL: Vector3 = Vector3(0, 0, 0.07)
## Around a power cell, for a reload round by round.
const ROUND_CURL: Vector3 = Vector3(0.75, 0.75, 0.6)
const RELOAD_CURL: Vector3 = Vector3(0.6, 0.6, 0.5)

var skeleton: Skeleton3D
var avatar_id: StringName

var _model: Node3D
var _parent_inverse: Transform3D
var _def: WeaponDef
## Bones of each side's fingers: 3 per entry of FINGERS.
var _fingers: Array[PackedInt32Array] = [[], []]
var _clavicle: PackedInt32Array = [0, 0]
var _lower: PackedInt32Array = [0, 0]
var _hand: PackedInt32Array = [0, 0]
var _upper_length: PackedFloat32Array = [0.0, 0.0]
var _lower_length: PackedFloat32Array = [0.0, 0.0]
## Upper arm to clavicle at rest: the shoulder cap turns with the upper arm.
var _clavicle_from_upper: Array[Transform3D] = [Transform3D(), Transform3D()]
## Wrist to palm centre, in the hand bone.
var _palm: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


## Loads the arms of an avatar. `prepare` is applied to the mesh (viewmodel materials).
func build(id: StringName, prepare: Callable) -> void:
	if _model != null:
		remove_child(_model)
		_model.queue_free()
	avatar_id = id if AvatarVisual.MODELS.has(id) else &"male"
	_def = null
	_model = AvatarVisual.MODELS[avatar_id].instantiate() as Node3D
	for player: Node in _model.find_children("*", "AnimationPlayer", true, false):
		player.free()
	for mesh: Node in _model.find_children("*", "MeshInstance3D", true, false):
		if not mesh.name.ends_with("_Arms"):
			mesh.free()
		else:
			(mesh as MeshInstance3D).custom_aabb = BOUNDS
	add_child(_model)
	prepare.call(_model)
	skeleton = _model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for side: int in 2:
		var end: String = SUFFIX[side]
		var upper: int = skeleton.find_bone("upperarm" + end)
		_clavicle[side] = skeleton.find_bone("clavicle" + end)
		_lower[side] = skeleton.find_bone("lowerarm" + end)
		_hand[side] = skeleton.find_bone("hand" + end)
		_upper_length[side] = skeleton.get_bone_rest(_lower[side]).origin.length()
		_lower_length[side] = skeleton.get_bone_rest(_hand[side]).origin.length()
		_clavicle_from_upper[side] = skeleton.get_bone_rest(upper).affine_inverse()
		_fingers[side] = PackedInt32Array()
		for finger: String in FINGERS:
			for joint: int in 3:
				_fingers[side].append(skeleton.find_bone("%s_0%d%s" % [finger, joint + 1, end]))
		_palm[side] = skeleton.get_bone_rest(skeleton.find_bone("weapon" + end)).origin
	_parent_inverse = skeleton.get_bone_global_rest(skeleton.get_bone_parent(_clavicle[RIGHT])).affine_inverse()


## `weapon`: the weapon's transform in this node's space. `reload`: 0..1. `kick`: recoil, 1 per shot.
## `swing`: 0..1 during a cut, 1 = none. `bolt`: right hand 0 = on the grip, 1 = on the bolt, and the bolt drawn back, 0..1.
## `round_hand`: for a reload round by round, the left hand 0 = on the support grip, 1 = at the rounds, and 0..1 of RELOAD_DROP.
## `pumped`: how far the left hand has drawn the pump back, metres.
## `round_at`: from `magazine_hand_offset` to the round it is busy with, weapon space.
func pose(def: WeaponDef, weapon: Transform3D, reload: float, kick: float, swing: float, bolt: Vector2 = Vector2.ZERO,
		round_hand: Vector2 = Vector2.ZERO, round_at: Vector3 = Vector3.ZERO, pumped: float = 0.0) -> void:
	if def != _def:
		_def = def
		_curl_hand(RIGHT, def.right_hand_curl)
		_curl_hand(LEFT, def.left_hand_curl)
	_curl_finger(RIGHT, 0, def.right_hand_curl.x + TRIGGER_PULL * kick)
	var right: Transform3D = _get_palm(RIGHT, weapon, def.right_hand_offset, def.right_hand_rotation_deg)
	if bolt.x > 0.0:
		right = right.interpolate_with(_get_palm(RIGHT, weapon, def.bolt_hand_offset + BOLT_PULL * bolt.y, def.bolt_hand_rotation_deg), bolt.x)
		_curl_hand(RIGHT, def.right_hand_curl.lerp(def.bolt_hand_curl, bolt.x))
		_def = null
	_pose_arm(RIGHT, right)
	var left: Transform3D = _get_palm(LEFT, weapon, def.left_hand_offset + Vector3(0, 0, pumped), def.left_hand_rotation_deg)
	if reload > 0.0:
		var key: Vector2 = _sample_reload(reload)
		var magazine: Transform3D = _get_palm(LEFT, weapon, def.magazine_hand_offset, def.magazine_hand_rotation_deg)
		left = left.interpolate_with(magazine, key.x)
		left.origin += RELOAD_DROP * key.y
		_curl_hand(LEFT, def.left_hand_curl.lerp(RELOAD_CURL, key.x))
		_def = null # Restores the grip when the reload ends or is cut short.
	elif round_hand.x > 0.0:
		var place: Transform3D = _get_palm(LEFT, weapon, def.magazine_hand_offset + round_at, def.magazine_hand_rotation_deg)
		left = left.interpolate_with(place, round_hand.x)
		left.origin += RELOAD_DROP * round_hand.y
		_curl_hand(LEFT, def.left_hand_curl.lerp(ROUND_CURL, round_hand.x))
		_def = null
	if swing < 1.0:
		left.origin += RELEASE_DROP * (smoothstep(RELEASE[0], RELEASE[1], swing) - smoothstep(RELEASE[2], RELEASE[3], swing))
	_pose_arm(LEFT, left)


## The palm centre of a side as posed, in this node's space.
func get_palm(side: int) -> Vector3:
	return skeleton.get_bone_global_pose(_hand[side]) * _palm[side]


## Degrees between forearm and hand, to judge a grip.
func get_wrist_bend_deg(side: int) -> float:
	var arm: Vector3 = skeleton.get_bone_global_pose(_lower[side]).basis.y
	return rad_to_deg(arm.angle_to(skeleton.get_bone_global_pose(_hand[side]).basis.y))


func _get_palm(side: int, weapon: Transform3D, offset: Vector3, rotation_deg: Vector3) -> Transform3D:
	var grip: Basis = Basis.from_euler(rotation_deg * (PI / 180.0)) * NEUTRAL[side]
	return weapon * Transform3D(grip, offset)


func _pose_arm(side: int, palm: Transform3D) -> void:
	var a: float = _upper_length[side]
	var b: float = _lower_length[side]
	var wrist: Vector3 = palm * -_palm[side]
	var shoulder: Vector3 = TwoBoneIK.reach(SHOULDERS[side], wrist, a, b)
	var elbow: Vector3 = TwoBoneIK.solve(shoulder, wrist, a, b, ELBOWS[side])
	# On both arms the bones' X axis lies in the bend plane: towards the elbow point on the right
	# arm, away from it on the left.
	var out: Vector3 = TwoBoneIK.bend_direction((wrist - shoulder).normalized(), ELBOWS[side])
	if side == LEFT:
		out = -out
	var upper: Transform3D = Transform3D(_along(elbow - shoulder, out), shoulder)
	var lower_basis: Basis = _along(wrist - elbow, out)
	var roll: float = lower_basis.x.signed_angle_to(palm.basis.x.slide(lower_basis.y), lower_basis.y)
	lower_basis = lower_basis.rotated(lower_basis.y, roll * FOREARM_ROLL)
	var lower: Transform3D = Transform3D(lower_basis, elbow)
	var clavicle: Transform3D = upper * _clavicle_from_upper[side]
	skeleton.set_bone_pose(_clavicle[side], _parent_inverse * clavicle)
	skeleton.set_bone_pose(_lower[side], upper.affine_inverse() * lower)
	skeleton.set_bone_pose(_hand[side], lower.affine_inverse() * Transform3D(palm.basis, wrist))


static func _along(direction: Vector3, x_hint: Vector3) -> Basis:
	var y: Vector3 = direction.normalized()
	var x: Vector3 = x_hint.slide(y).normalized()
	return Basis(x, y, x.cross(y))


## `curl`: index, other fingers, thumb. 0 = straight, 1 = fist.
func _curl_hand(side: int, curl: Vector3) -> void:
	_curl_finger(side, 0, curl.x)
	for finger: int in [1, 2, 3]:
		_curl_finger(side, finger, curl.y)
	_curl_finger(side, 4, curl.z)


func _curl_finger(side: int, finger: int, amount: float) -> void:
	var angles: Array[float] = THUMB_CURL if FINGERS[finger] == "thumb" else FINGER_CURL
	for joint: int in 3:
		var bone: int = _fingers[side][finger * 3 + joint]
		var turn: Quaternion = Quaternion(Vector3.RIGHT, deg_to_rad(angles[joint] * amount))
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion() * turn)


static func _sample_reload(t: float) -> Vector2:
	for i: int in range(1, RELOAD_KEYS.size()):
		if t <= RELOAD_KEYS[i].x:
			var a: Vector3 = RELOAD_KEYS[i - 1]
			var b: Vector3 = RELOAD_KEYS[i]
			var w: float = smoothstep(0.0, 1.0, inverse_lerp(a.x, b.x, t))
			return Vector2(lerpf(a.y, b.y, w), lerpf(a.z, b.z, w))
	return Vector2.ZERO
