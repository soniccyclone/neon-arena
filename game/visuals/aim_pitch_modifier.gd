class_name AimPitchModifier
extends SkeletonModifier3D
## Bends the spine after animation so the upper body and weapon follow the look pitch.

const BONES: Array[StringName] = [&"spine_02", &"spine_03"]

## Radians, positive looks up.
var pitch: float = 0.0


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or is_zero_approx(pitch):
		return
	# The model faces +Z in skeleton space, so looking up is a negative turn about +X.
	var turn: Basis = Basis(Vector3.RIGHT, -pitch / BONES.size())
	for bone_name: StringName in BONES:
		var bone: int = skeleton.find_bone(bone_name)
		var pose: Transform3D = skeleton.get_bone_global_pose(bone)
		pose.basis = turn * pose.basis
		skeleton.set_bone_global_pose(bone, pose)
