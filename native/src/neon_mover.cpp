#include "neon_mover.h"
#include "neon_perf.h"

#include <godot_cpp/classes/physics_server3d.hpp>
#include <godot_cpp/classes/world3d.hpp>
#include <godot_cpp/variant/typed_array.hpp>

using namespace godot;

namespace {
// Layers.WORLD. The floor is looked for only there: nobody is at rest on somebody's head, who may walk off.
const uint32_t WORLD = 1;
// The gap that is kept between the hull and a floor, metres: the one move_and_slide leaves on level ground (its margin of 1 mm, less what four rounds of
// pushing out by 0.4 leave of it). On other ground it leaves anything from 0 to 2.5 mm.
const double GAP = 0.00087;
// The straight move is tried this much higher than the hull stands, so that the floor itself is not in the way ...
const double LIFT = 0.002;
// ... and once more this much higher, over the bumps of a meadow. Anything more is a step.
const double BUMP = 0.015;
// How far below the expected floor the next one may be. More is an edge.
const double DROP = 0.02;
// A floor counts as the same plane if a ray finds it within this of where it has to be.
const double SAME = 0.0015;
const double FLAT = 0.99999;
} // namespace

int64_t NeonMover::ways[WAYS] = {};
int64_t NeonMover::sweeps = 0;
int64_t NeonMover::contacts = 0;
int64_t NeonMover::rays = 0;

void NeonMover::setup(CharacterBody3D *p_body, const RID &p_shape, double p_radius, double p_max_slope) {
	body = p_body;
	radius = p_radius;
	min_up = Math::cos(p_max_slope);
	TypedArray<RID> own;
	own.push_back(body->get_rid());
	floor_query.instantiate();
	floor_query->set_shape_rid(p_shape);
	floor_query->set_exclude(own);
	floor_query->set_collision_mask(WORLD);
	motion_query.instantiate();
	motion_query->set_margin(0.0);
	motion_query->set_recovery_as_collision_enabled(false);
	motion_result.instantiate();
	ray_query.instantiate();
	ray_query->set_collision_mask(WORLD);
}

// Whether the hull gets from `at` along all of `motion` without touching anything. Not `cast_motion`, which costs half: that passes over whatever the hull
// is already in, and the maps are a few large bodies, so a hull that is a hair inside one wall would go through all of them.
bool NeonMover::is_free(const Vector3 &at, const Vector3 &motion) {
	// A cylinder: which way the body looks makes no difference.
	motion_query->set_from(Transform3D(Basis(), at));
	motion_query->set_motion(motion);
	sweeps++;
	NeonAsk ask(ASK_SWEEP);
	// Pushed out of something it was in, it travels another way than asked.
	return !PhysicsServer3D::get_singleton()->body_test_motion(body->get_rid(), motion_query, motion_result) && motion_result->get_travel() == motion;
}

// Whether the last question was answered by something that touches the hull above `height`.
bool NeonMover::is_higher_than(double height) const {
	return motion_result->get_collision_count() > 0 && motion_result->get_collision_point(0).y > height;
}

// The floor right below a hull at `at`, where it is free: how high it is and which way it looks. False if there is none within `reach`, or if
// something beside the hull is nearer.
bool NeonMover::find_floor(PhysicsDirectSpaceState3D *space, const Vector3 &at, double reach, double height, double &floor, Vector3 &normal) {
	floor_query->set_transform(Transform3D(Basis(), at + Vector3(0, height * 0.5, 0)));
	floor_query->set_margin(reach);
	contacts++;
	NeonAsk ask(ASK_FLOOR);
	const Dictionary contact = space->get_rest_info(floor_query);
	if (contact.is_empty()) {
		return false;
	}
	normal = contact[normal_key];
	floor = Vector3(contact[point_key]).y;
	return true;
}

bool NeonMover::give_up(Way why) {
	ways[why]++;
	return false;
}

bool NeonMover::move(const Vector3 &from, const Vector3 &velocity, bool grounded, double height, double delta, Vector3 &to) {
	// `grounded` is what the motor goes by, the body's own word what the last move_and_slide found. They differ on a take-off, which has to go
	// through move_and_slide, or the body would go on saying that it stands. The same goes for leaving a wall: whoever is at one goes through
	// move_and_slide until that says it is behind them. And nothing is known of the floor where somebody was put.
	if (body->is_on_floor() != grounded || body->is_on_wall() || (grounded && (from != left_at || carried))) {
		return give_up(CHANGE);
	}
	const Vector3 motion = velocity * delta;
	if (!grounded) {
		if (!is_free(from, motion)) {
			return give_up(BLOCKED);
		}
		to = from + motion;
		ways[AIR]++;
		return true;
	}
	if (velocity.y != 0.0f || motion.length_squared() < 1e-10f) {
		return give_up(STANDING);
	}
	PhysicsDirectSpaceState3D *space = body->get_world_3d()->get_direct_space_state();
	const Vector3 n = floor_normal;
	Vector3 along = motion;
	if (n.y < FLAT) {
		const Vector3 climb = motion.slide(n);
		if (climb.y > 0.0f) {
			// Uphill move_and_slide goes on with what the slope leaves of the speed, straight on as seen from above. The same here, so that a climb
			// takes as long as ever.
			const Vector3 way = Vector3(0, 1, 0).cross(motion).cross(n).normalized() * climb.length();
			along = Vector3(way.x, 0, way.z);
		}
		along.y = -(n.x * along.x + n.z * along.z) / n.y;
	}
	bool same = false;
	const Vector3 raised = from + Vector3(0, LIFT, 0);
	if (is_free(raised, along)) {
		if (!land(space, raised + along, LIFT, height, to, same)) {
			return give_up(NO_FLOOR);
		}
		ways[same ? SAME_FLOOR : NEXT_FLOOR]++;
		return true;
	}
	// Touched higher up than that already: the hull is as wide there, so it would be stopped again. Uphill it has climbed by then.
	const Vector3 higher = from + Vector3(0, BUMP, 0);
	if (is_higher_than(from.y + MAX(0.0, double(along.y)) + BUMP + 0.001) || !is_free(higher, along)) {
		return give_up(BLOCKED);
	}
	if (!land(space, higher + along, BUMP, height, to, same)) {
		return give_up(NO_FLOOR);
	}
	ways[OVER_BUMP]++;
	return true;
}

// From `over`, which is `above` higher than the known floor would have it, down onto the floor.
bool NeonMover::land(PhysicsDirectSpaceState3D *space, const Vector3 &over, double above, double height, Vector3 &to, bool &same) {
	const double expected = double(over.y) - above;
	double floor = 0.0;
	Vector3 normal;
	// In a meadow the next triangle is another plane, and the ray would be for nothing. Over a bump the known floor may go on under the middle of the
	// hull, but it is the bump that carries it.
	if (!rough && above == LIFT) {
		// On level ground any point under the hull tells whether it is carried; on a slope the hull rests on the uphill side of its rim.
		const Vector3 n = floor_normal;
		Vector3 under = over;
		if (n.y < FLAT) {
			under -= Vector3(n.x, 0, n.z).normalized() * radius;
		}
		ray_query->set_from(under + Vector3(0, 0.1, 0));
		ray_query->set_to(under - Vector3(0, above + SAME + GAP, 0));
		rays++;
		Dictionary hit;
		{
			NeonAsk ask(ASK_FLOOR_RAY);
			hit = space->intersect_ray(ray_query);
		}
		if (!hit.is_empty()) {
			normal = hit[normal_key];
			floor = Vector3(hit[position_key]).y;
			same = normal.distance_squared_to(n) < 1e-6f && Math::abs(floor - expected) < SAME + GAP && floor < over.y;
		}
	}
	if (!same) {
		// `!(>=)`: where hull and floor just touch, the engine may have no direction to give, and says NaN.
		if (!find_floor(space, over, above + DROP, height, floor, normal) || !(normal.y >= min_up)) {
			return false;
		}
		rough = normal.distance_squared_to(floor_normal) > 1e-6f || Math::abs(floor - expected) > SAME + GAP;
	}
	floor_normal = normal;
	to = Vector3(over.x, MIN(double(over.y), floor + GAP), over.z);
	return true;
}
