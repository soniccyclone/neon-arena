// Moving the body of NeonMotor: the way of the straight move, steps, and bodies that stand still. See character_motor.gd.
#include "neon_motor.h"

using namespace godot;

namespace {
const double WALKABLE_SNAP_MARGIN = 0.05;
const double MIN_STEP_ADVANCE = 0.06;
const double STEP_NUDGE = 0.02;
const double ROOF_GAP = 0.005;
// Between where the engine says two bodies touch and where they do.
const double ROOF_SLACK = 0.005;
// So many places where the hull touches something are looked at, to tell a roof from a wall.
const int32_t ROOF_CONTACTS = 4;
// The engine's own default.
const double SAFE_MARGIN = 0.001;
// Speed that something in the way has taken, m/s: more than rounding makes.
const double LOST = 0.001;
const int64_t REST_AFTER = 2;
const double REST_ALONE = 1.6;
const int64_t REST_TICKS = 32;
// More than two of them can come closer in one tick.
const double HEAD_REACH = 0.7;
const Vector3 UP(0, 1, 0);
const Vector3 DOWN(0, -1, 0);

double flat_distance(const Vector3 &a, const Vector3 &b) {
	return Vector2(b.x - a.x, b.z - a.z).length();
}
} // namespace

// True if the straight move did it: the body is still on the ground, or still in the air, as it was, and has touched nothing.
bool NeonMotor::move_body(bool grounded, double delta) {
	if (own_mover) {
		const Transform3D at = body->get_global_transform();
		Vector3 to;
		if (mover.move(at.origin, body->get_velocity(), grounded, get_height(), delta, to)) {
			body->set_global_transform(Transform3D(at.basis, to));
			mover.note_place(to);
			return true;
		}
	}
	{
		NEON_ASK(ASK_SLIDE);
		body->move_and_slide();
	}
	if (own_mover && body->is_on_floor()) {
		mover.note_floor(body->get_floor_normal());
		mover.note_carried(is_over_somebody());
	}
	mover.note_place(body->get_global_position());
	return false;
}

void NeonMotor::step(bool grounded, double delta) {
	const Vector3 velocity_before = body->get_velocity();
	if (velocity_before == Vector3() && is_at_rest()) {
		return;
	}
	const Transform3D before = body->get_global_transform();
	const Vector3 start = before.origin;
	const bool straight = move_body(grounded, delta);
	note_rest(before, velocity_before);
	if (grounded) {
		if (!straight) {
			if (body->is_on_wall()) {
				try_step_up(start, velocity_before, delta);
			}
			if (!body->is_on_floor()) {
				try_step_down();
			}
		}
		if (body->is_on_floor()) {
			const Vector3 at = body->get_global_position();
			if (Math::abs((at - start).y) > 0.04) {
				smooth_step(at - start);
			}
			if (!crouching) {
				step_distance += double(Vector2(at.x - start.x, at.z - start.z).length());
				if (step_distance >= tuning.footstep_distance) {
					step_distance = 0.0;
					body->emit_signal("footstep");
				}
			}
		}
		return;
	}
	if (body->is_on_floor()) {
		body->emit_signal("landed", -velocity_before.y);
	} else {
		Vector3 velocity = body->get_velocity();
		velocity.y = double(velocity.y) - tuning.gravity * delta * 0.5;
		body->set_velocity(velocity);
	}
}

// The move of a tick with a lunge in it: CharacterMotor._move_lunging.
void NeonMotor::step_lunging(bool grounded, double delta) {
	surge_left -= 1;
	Vector3 own = body->get_velocity();
	Vector3 extra = surge;
	if (grounded) {
		extra.y = 0.0;
	}
	body->set_velocity(own + extra);
	step(grounded, delta);
	const Vector3 now = body->get_velocity();
	Vector3 free = own + extra;
	if (!grounded && !body->is_on_floor()) {
		const double fall = tuning.gravity * delta * 0.5;
		own.y = double(own.y) - fall;
		free.y = double(free.y) - fall;
	}
	const Vector2 lost = Vector2(now.x - free.x, now.z - free.z);
	if (double(lost.length()) > LOST) {
		const Vector2 wall = lost.normalized();
		const double into = Vector2(own.x, own.z).dot(wall);
		if (into < 0.0) {
			own.x = double(own.x) - double(wall.x) * into;
			own.z = double(own.z) - double(wall.y) * into;
		}
	}
	if (body->is_on_floor()) {
		own.y = now.y;
	} else {
		const double lift = double(now.y) - double(free.y);
		if (Math::abs(lift) > LOST && lift * double(own.y) < 0.0) {
			own.y = Math::move_toward(double(own.y), 0.0, Math::abs(lift));
		}
	}
	body->set_velocity(own);
}

bool NeonMotor::is_at_rest() {
	if (still_moves < REST_AFTER || rested >= REST_TICKS || body->get_velocity() != Vector3()) {
		rested = 0;
		return false;
	}
	const Transform3D at = body->get_global_transform();
	if (at.origin != still_at.origin || (at.basis != still_at.basis && !turning) || !is_alone()) {
		rested = 0;
		return false;
	}
	rested += 1;
	return true;
}

void NeonMotor::note_rest(const Transform3D &before, const Vector3 &velocity) {
	if (velocity != Vector3() || !body->is_on_floor()) {
		still_moves = 0;
		return;
	}
	const Transform3D at = body->get_global_transform();
	const Vector3 normal = body->get_floor_normal();
	const bool same = turning ? normal.is_equal_approx(still_normal) : normal == still_normal && at.basis == still_at.basis;
	if (at != before || !same || body->get_velocity() != Vector3() || !is_alone()) {
		still_moves = 0;
	}
	still_moves += 1;
	still_at = at;
	still_normal = normal;
}

bool NeonMotor::is_alone() const {
	if (!alive) {
		return true;
	}
	const Vector3 here = body->get_global_position();
	for (const NeonMotor *other : everybody) {
		if (other->team != team) {
			const Vector3 at = other->body->get_global_position();
			if (Math::abs(double(at.x - here.x)) < REST_ALONE && Math::abs(double(at.z - here.z)) < REST_ALONE) {
				return false;
			}
		}
	}
	return true;
}

// Near enough above an enemy to stand on their head.
bool NeonMotor::is_over_somebody() const {
	const Vector3 here = body->get_global_position();
	for (const NeonMotor *other : everybody) {
		if (other->team != team) {
			const Vector3 at = other->body->get_global_position();
			if (flat_distance(at, here) < tuning.hull_radius * 2.0 + HEAD_REACH && here.y > at.y + tuning.crouch_height * 0.5) {
				return true;
			}
		}
	}
	return false;
}

void NeonMotor::try_step_up(const Vector3 &start, const Vector3 &velocity_before, double delta) {
	NEON_ZONE_DEEP(ZONE_STEP);
	Vector3 motion = Vector3(velocity_before.x, 0.0, velocity_before.z) * delta;
	if (double(motion.length()) < 0.0005) {
		return;
	}
	motion = motion.normalized() * MAX(double(motion.length()), MIN_STEP_ADVANCE);
	Transform3D xf = Transform3D(body->get_global_basis(), start);
	Vector3 up = UP * tuning.step_height;
	if (test_step(xf, up, hit)) {
		up = hit->get_travel();
	}
	try_lower = false;
	if (!step_up_by(up, start, velocity_before, motion) && try_lower && up.y > ROOF_GAP) {
		// Raised to its full height the hull may just catch on a roof over the step, or not, by a tenth of a millimetre: once more, clear of it.
		// Not at a plain wall, with the old floor still below, which stops the lower hull just the same: that would double what a wall costs.
		step_up_by(up - UP * ROOF_GAP, start, velocity_before, motion);
	}
}

// What `hit` tells of touches the hull, whose feet are at `feet`, only at the very top.
void NeonMotor::note_roof(double feet) {
	const double top = feet + get_height() - ROOF_GAP - ROOF_SLACK;
	for (int32_t i = 0; own_mover && i < hit->get_collision_count(); i++) {
		if (hit->get_position(i).y < top) {
			return;
		}
	}
	try_lower = own_mover;
}

// The step-up with the hull raised by `up`. False: it leads nowhere, and nothing has changed.
bool NeonMotor::step_up_by(const Vector3 &up, const Vector3 &start, const Vector3 &velocity_before, Vector3 motion) {
	Transform3D xf = Transform3D(body->get_global_basis(), start + up);
	Vector3 velocity = Vector3(velocity_before.x, 0.0, velocity_before.z);
	const int32_t wanted = own_mover ? ROOF_CONTACTS : 1;
	if (test_step(xf, motion, hit, SAFE_MARGIN, false, wanted)) {
		note_roof(start.y + up.y);
		const Vector3 wall = Vector3(hit->get_normal().x, 0.0, hit->get_normal().z).normalized();
		velocity = velocity.slide(wall);
		const Vector3 rest = hit->get_remainder().slide(wall);
		const Vector3 first = hit->get_travel();
		xf.origin += first;
		const bool stopped = test_step(xf, rest, hit, SAFE_MARGIN, false, wanted);
		if (stopped) {
			note_roof(start.y + up.y);
		}
		motion = first + (stopped ? hit->get_travel() : rest);
		xf.origin = start + up + motion;
	} else {
		xf.origin += motion;
	}
	const Vector3 deep = DOWN * (double(up.y) + WALKABLE_SNAP_MARGIN);
	bool found = test_step(xf, deep, hit) && hit->get_normal().angle_to(UP) <= max_slope;
	if (!found && own_mover) {
		// With only a few millimetres of the hull over the step the engine may overlook its edge or call it steep, and a runner loses their speed for a
		// tick. A little farther along it is plain to see: the height is asked there, and the hull stays where it is. (With the engine's mover it is
		// as it always was.)
		Transform3D ahead = xf;
		ahead.origin += motion.normalized() * STEP_NUDGE;
		found = !test_step(xf, motion.normalized() * STEP_NUDGE) && test_step(ahead, deep, hit) &&
				hit->get_normal().angle_to(UP) <= max_slope;
	}
	if (!found) {
		try_lower = own_mover; // Nothing to stand on: at the round edge of a rock 5 mm lower may be told otherwise.
		return false;
	}
	xf.origin += hit->get_travel();
	const double gained = flat_distance(start, xf.origin) - flat_distance(start, body->get_global_position());
	if (gained < 0.0001 || double(xf.origin.y - start.y) < 0.01) {
		return false;
	}
	body->set_global_position(xf.origin);
	body->set_velocity(velocity);
	mover.note_floor(hit->get_normal());
	mover.note_place(body->get_global_position());
	return true;
}

void NeonMotor::try_step_down() {
	NEON_ZONE_DEEP(ZONE_STEP);
	const Vector3 ahead = Vector3(body->get_velocity().x, 0.0, body->get_velocity().z).normalized() * STEP_NUDGE;
	const Transform3D xf = body->get_global_transform().translated(ahead);
	if (!test_step(xf, DOWN * tuning.step_height, hit)) {
		return;
	}
	if (hit->get_normal().angle_to(UP) > max_slope) {
		return;
	}
	body->set_global_position(xf.origin + hit->get_travel());
	Vector3 velocity = body->get_velocity();
	velocity.y = 0.0;
	body->set_velocity(velocity);
	body->apply_floor_snap();
	mover.note_floor(hit->get_normal());
	mover.note_place(body->get_global_position());
}

void NeonMotor::smooth_step(const Vector3 &moved) {
	const Vector3 normal = own_mover ? mover.get_floor_normal() : body->get_floor_normal();
	const double slope = Math::tan(own_mover ? double(normal.angle_to(UP)) : double(body->get_floor_angle()));
	const double expected = double(Vector2(moved.x, moved.z).length()) * slope + 0.04;
	if (Math::abs(double(moved.y)) > expected) {
		show("view_step_offset", double(body->get("view_step_offset")) - double(moved.y));
	}
}
