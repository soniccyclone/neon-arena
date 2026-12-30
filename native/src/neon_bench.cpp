#include "neon_bench.h"

#include <godot_cpp/classes/physics_server3d.hpp>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

void NeonBench::_bind_methods() {
	ClassDB::bind_method(D_METHOD("nothing", "value"), &NeonBench::nothing);
	ClassDB::bind_static_method("NeonBench", D_METHOD("nothing_static", "value"), &NeonBench::nothing_static);
	ClassDB::bind_static_method("NeonBench", D_METHOD("drive", "velocities", "turns", "delta"), &NeonBench::drive);
	ClassDB::bind_static_method("NeonBench", D_METHOD("positions", "node", "calls"), &NeonBench::positions);
	ClassDB::bind_static_method("NeonBench", D_METHOD("rays", "space", "query", "calls"), &NeonBench::rays);
	ClassDB::bind_static_method("NeonBench", D_METHOD("ray_node", "ray", "calls"), &NeonBench::ray_node);
	ClassDB::bind_static_method("NeonBench", D_METHOD("motions", "body", "motion", "result", "calls"), &NeonBench::motions);
}

// Friction, acceleration along a turning wish direction, a speed limit. A script's float is a double and a vector's part a single: written the
// same way here, so that both come to the same result to the last bit.
PackedVector3Array NeonBench::drive(PackedVector3Array velocities, int64_t turns, double delta) {
	const int64_t count = velocities.size();
	Vector3 *at = velocities.ptrw();
	for (int64_t turn = 0; turn < turns; turn++) {
		const Vector3 wish = (turn & 64) ? Vector3(0.6, 0.0, 0.8) : Vector3(-0.8, 0.0, 0.6);
		for (int64_t i = 0; i < count; i++) {
			Vector3 v = at[i];
			const double speed = v.length();
			if (speed > 0.001) {
				const double drop = MAX(speed, 2.0) * 5.0 * delta;
				v *= MAX(speed - drop, 0.0) / speed;
			}
			const double missing = 7.0 + double(i) * 0.1 - double(v.dot(wish));
			if (missing > 0.0) {
				v += wish * MIN(60.0 * delta, missing);
			}
			at[i] = v.limit_length(6.5);
		}
	}
	return velocities;
}

double NeonBench::positions(const Node3D *node, int64_t calls) {
	ERR_FAIL_NULL_V(node, 0.0);
	double total = 0.0;
	for (int64_t i = 0; i < calls; i++) {
		total += node->get_position().x;
	}
	return total;
}

int64_t NeonBench::rays(PhysicsDirectSpaceState3D *space, const Ref<PhysicsRayQueryParameters3D> &query, int64_t calls) {
	ERR_FAIL_NULL_V(space, 0);
	int64_t hits = 0;
	for (int64_t i = 0; i < calls; i++) {
		if (!space->intersect_ray(query).is_empty()) {
			hits++;
		}
	}
	return hits;
}

int64_t NeonBench::ray_node(RayCast3D *ray, int64_t calls) {
	ERR_FAIL_NULL_V(ray, 0);
	int64_t hits = 0;
	for (int64_t i = 0; i < calls; i++) {
		ray->force_raycast_update();
		if (ray->is_colliding()) {
			hits++;
		}
	}
	return hits;
}

int64_t NeonBench::motions(const RID &body, const Ref<PhysicsTestMotionParameters3D> &motion, const Ref<PhysicsTestMotionResult3D> &result,
		int64_t calls) {
	PhysicsServer3D *server = PhysicsServer3D::get_singleton();
	int64_t hits = 0;
	for (int64_t i = 0; i < calls; i++) {
		if (server->body_test_motion(body, motion, result)) {
			hits++;
		}
	}
	return hits;
}
