class_name StrideModifier
extends SkeletonModifier3D
## Lengthens the steps of the locomotion clips, which were made for a jog, so that feet keep up with
## game speeds without the legs whirring. Moves each foot along the travel direction and re-solves
## the knee; the foot keeps its own rotation.

const LEGS: Array[Array] = [[&"thigh_l", &"calf_l", &"foot_l"], [&"thigh_r", &"calf_r", &"foot_r"]]
## Share of the full leg length a step may use; a locked knee pops.
const MAX_REACH: float = 0.985

## 1 leaves the clip alone.
var stride: float = 1.0
## Travel direction in skeleton space (the model faces +Z).
var direction: Vector3 = Vector3.BACK


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or stride < 1.01:
		return
	for leg: Array in LEGS:
		_stretch(skeleton, skeleton.find_bone(leg[0]), skeleton.find_bone(leg[1]), skeleton.find_bone(leg[2]))


func _stretch(skeleton: Skeleton3D, thigh: int, calf: int, foot: int) -> void:
	var upper: Transform3D = skeleton.get_bone_global_pose(thigh)
	var lower: Transform3D = skeleton.get_bone_global_pose(calf)
	var end: Transform3D = skeleton.get_bone_global_pose(foot)
	var hip: Vector3 = upper.origin
	var upper_length: float = hip.distance_to(lower.origin)
	var lower_length: float = lower.origin.distance_to(end.origin)
	var travel: float = (end.origin - skeleton.get_bone_global_rest(foot).origin).dot(direction)
	var to_old: Vector3 = end.origin - hip
	var to_new: Vector3 = to_old + direction * travel * (stride - 1.0)
	to_new = to_new.limit_length(maxf(to_old.length(), (upper_length + lower_length) * MAX_REACH))
	var reach: float = to_new.length()
	# Knee: same bending plane as in the clip, turned along with the hip-to-foot line.
	var swing: Quaternion = Quaternion(to_old.normalized(), to_new.normalized())
	var along: Vector3 = to_new / reach
	var bend: Vector3 = swing * (lower.origin - hip)
	bend -= along * bend.dot(along)
	if bend.length() < 0.001:
		return
	var near: float = (upper_length * upper_length - lower_length * lower_length + reach * reach) / (2.0 * reach)
	var knee: Vector3 = hip + along * near \
			+ bend.normalized() * sqrt(maxf(0.0, upper_length * upper_length - near * near))
	var foot_at: Vector3 = hip + to_new
	upper.basis = Basis(Quaternion((lower.origin - hip).normalized(), (knee - hip).normalized())) * upper.basis
	lower.basis = Basis(Quaternion((end.origin - lower.origin).normalized(), (foot_at - knee).normalized())) * lower.basis
	lower.origin = knee
	end.origin = foot_at
	skeleton.set_bone_global_pose(thigh, upper)
	skeleton.set_bone_global_pose(calf, lower)
	skeleton.set_bone_global_pose(foot, end)
