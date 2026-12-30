#pragma once

#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/classes/physics_direct_space_state3d.hpp>
#include <godot_cpp/classes/physics_ray_query_parameters3d.hpp>
#include <godot_cpp/classes/physics_test_motion_parameters3d.hpp>
#include <godot_cpp/classes/physics_test_motion_result3d.hpp>
#include <godot_cpp/classes/ray_cast3d.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

// The native half of tools/native_bench.gd: the same loops as there. Nothing of the game uses it.
class NeonBench : public godot::RefCounted {
	GDCLASS(NeonBench, godot::RefCounted)

protected:
	static void _bind_methods();

public:
	// One call from a script, with nothing in it.
	int64_t nothing(int64_t value) const { return value; }
	static int64_t nothing_static(int64_t value) { return value; }

	static godot::PackedVector3Array drive(godot::PackedVector3Array velocities, int64_t turns, double delta);
	// The smallest question there is, for what the way to the engine costs.
	static double positions(const godot::Node3D *node, int64_t calls);
	// These return how many of the calls hit something.
	static int64_t rays(godot::PhysicsDirectSpaceState3D *space, const godot::Ref<godot::PhysicsRayQueryParameters3D> &query, int64_t calls);
	static int64_t ray_node(godot::RayCast3D *ray, int64_t calls);
	static int64_t motions(const godot::RID &body, const godot::Ref<godot::PhysicsTestMotionParameters3D> &motion,
			const godot::Ref<godot::PhysicsTestMotionResult3D> &result, int64_t calls);
};
