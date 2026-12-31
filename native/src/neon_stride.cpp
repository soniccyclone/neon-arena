#include "neon_stride.h"
#include "neon_perf.h"

#include <godot_cpp/core/class_db.hpp>

using namespace godot;

namespace {
const double MAX_REACH = 0.985;

void stretch_leg(Skeleton3D *skeleton, int32_t thigh, int32_t calf, int32_t foot, const Vector3 &rest, const Vector3 &direction, double stride) {
	Transform3D upper = skeleton->get_bone_global_pose(thigh);
	Transform3D lower = skeleton->get_bone_global_pose(calf);
	Transform3D end = skeleton->get_bone_global_pose(foot);
	const Vector3 hip = upper.origin;
	const double upper_length = hip.distance_to(lower.origin);
	const double lower_length = lower.origin.distance_to(end.origin);
	const double travel = (end.origin - rest).dot(direction);
	const Vector3 to_old = end.origin - hip;
	Vector3 to_new = to_old + direction * travel * (stride - 1.0);
	to_new = to_new.limit_length(MAX(double(to_old.length()), (upper_length + lower_length) * MAX_REACH));
	const double reach = to_new.length();
	const Quaternion swing = Quaternion(to_old.normalized(), to_new.normalized());
	const Vector3 along = to_new / reach;
	Vector3 bend = swing.xform(lower.origin - hip);
	bend -= along * double(bend.dot(along));
	if (double(bend.length()) < 0.001) {
		return;
	}
	const double near = (upper_length * upper_length - lower_length * lower_length + reach * reach) / (2.0 * reach);
	const Vector3 knee = hip + along * near + bend.normalized() * Math::sqrt(MAX(0.0, upper_length * upper_length - near * near));
	const Vector3 foot_at = hip + to_new;
	upper.basis = Basis(Quaternion((lower.origin - hip).normalized(), (knee - hip).normalized())) * upper.basis;
	lower.basis = Basis(Quaternion((end.origin - lower.origin).normalized(), (foot_at - knee).normalized())) * lower.basis;
	lower.origin = knee;
	end.origin = foot_at;
	skeleton->set_bone_global_pose(thigh, upper);
	skeleton->set_bone_global_pose(calf, lower);
	skeleton->set_bone_global_pose(foot, end);
}
} // namespace

void NeonStride::_bind_methods() {
	ClassDB::bind_method(D_METHOD("stretch", "skeleton", "bones", "rests", "direction", "stride"), &NeonStride::stretch);
}

void NeonStride::stretch(Skeleton3D *skeleton, const PackedInt32Array &bones, const PackedVector3Array &rests, const Vector3 &direction, double stride) {
	ERR_FAIL_COND(skeleton == nullptr || bones.size() < 6 || rests.size() < 2);
	NeonZone zone(ZONE_LEGS);
	for (int i = 0; i < 2; i++) {
		stretch_leg(skeleton, bones[i * 3], bones[i * 3 + 1], bones[i * 3 + 2], rests[i], direction, stride);
	}
}
