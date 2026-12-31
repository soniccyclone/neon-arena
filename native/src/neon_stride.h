#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/skeleton3d.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

// The sums of StrideModifier (game/visuals/stride_modifier.gd), per drawn frame and character. Change one, change the other.
class NeonStride : public godot::RefCounted {
	GDCLASS(NeonStride, godot::RefCounted)

protected:
	static void _bind_methods();

public:
	// `bones`: thigh, calf and foot, left then right; `rests`: where the feet are at rest.
	void stretch(godot::Skeleton3D *skeleton, const godot::PackedInt32Array &bones, const godot::PackedVector3Array &rests, const godot::Vector3 &direction, double stride);
};
