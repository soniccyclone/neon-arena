#include "neon_motor.h"

#include <algorithm>

#include <godot_cpp/core/class_db.hpp>

using namespace godot;

namespace {
// As in character_motor.gd.
const double SPRINT_MARGIN = 0.1;
// Ticks between two looks at the tuning, which tests and the sandbox change in a running match. A throw and a new life look as well.
const int64_t REFRESH_TICKS = 64;
const Vector3 UP(0, 1, 0);
} // namespace

std::vector<NeonMotor *> NeonMotor::everybody;

void NeonMotor::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "body", "weapons", "dodge", "stamina", "tuning", "hull", "max_slope"), &NeonMotor::setup);
	ClassDB::bind_method(D_METHOD("leave"), &NeonMotor::leave);
	ClassDB::bind_method(D_METHOD("set_side", "team", "alive"), &NeonMotor::set_side);
	ClassDB::bind_method(D_METHOD("set_switches", "own_mover", "turning"), &NeonMotor::set_switches);
	ClassDB::bind_method(D_METHOD("tick", "move", "yaw", "jump", "crouch", "sprint", "dodge", "aim", "delta", "stamina", "exhausted", "crouching",
								 "sprinting"),
			&NeonMotor::tick);
	ClassDB::bind_method(D_METHOD("setup_run", "intent", "sights", "kill_zone"), &NeonMotor::setup_run);
	ClassDB::bind_method(D_METHOD("run", "delta"), &NeonMotor::run);
	ClassDB::bind_method(D_METHOD("tick_dead", "delta"), &NeonMotor::tick_dead);
	ClassDB::bind_method(D_METHOD("knock_back", "impulse"), &NeonMotor::knock_back);
	ClassDB::bind_method(D_METHOD("lunge", "surge", "ticks"), &NeonMotor::lunge);
	ClassDB::bind_method(D_METHOD("reset"), &NeonMotor::reset);
	ClassDB::bind_method(D_METHOD("wake"), &NeonMotor::wake);
	ClassDB::bind_method(D_METHOD("set_refill_wait", "value"), &NeonMotor::set_refill_wait);
	ClassDB::bind_method(D_METHOD("get_state"), &NeonMotor::get_state);
	ClassDB::bind_method(D_METHOD("set_state", "state"), &NeonMotor::set_state);
	ClassDB::bind_static_method("NeonMotor", D_METHOD("take_counts"), &NeonMotor::take_counts);
}

NeonMotor::~NeonMotor() {
	leave();
}

void NeonMotor::setup(CharacterBody3D *p_body, Object *p_weapons, Object *p_dodge, Object *p_stamina, Object *p_tuning,
		const Ref<CylinderShape3D> &p_hull, double p_max_slope) {
	body = p_body;
	weapons = p_weapons;
	dodge_script = p_dodge;
	stamina_script = p_stamina;
	tuning_script = p_tuning;
	hull = p_hull;
	max_slope = p_max_slope;
	hit.instantiate();
	refresh();
	mover.setup(body, hull->get_rid(), tuning.hull_radius, max_slope);
	if (!listed) {
		everybody.push_back(this);
		listed = true;
	}
}

void NeonMotor::leave() {
	if (listed) {
		everybody.erase(std::find(everybody.begin(), everybody.end(), this));
		listed = false;
	}
}

void NeonMotor::set_side(int64_t p_team, bool p_alive) {
	team = p_team;
	alive = p_alive;
}

void NeonMotor::set_switches(bool p_own_mover, bool p_turning) {
	if (own_mover == p_own_mover && turning == p_turning) {
		return; // What is known of the floor and of standing still goes on.
	}
	own_mover = p_own_mover;
	turning = p_turning;
	mover.note_floor(body->get_floor_normal());
	still_moves = 0;
}

void NeonMotor::refresh() {
	tuning.read(tuning_script);
	refresh_in = REFRESH_TICKS;
}

double NeonMotor::measure_everybody() {
	double most = 0.0;
	double added = 0.0;
	for (NeonMotor *one : everybody) {
		const Vector3 at = one->body->get_global_position();
		if (one->measured_place.x == INFINITY) {
			added = 1000.0;
		} else {
			most = MAX(most, double(at.distance_squared_to(one->measured_place)));
		}
		one->measured_place = at;
	}
	return Math::sqrt(most) + added;
}

double NeonMotor::get_nearest(const Vector3 &here) {
	double nearest = INFINITY;
	for (const NeonMotor *one : everybody) {
		nearest = MIN(nearest, double(Vector2(one->measured_place.x - here.x, one->measured_place.z - here.z).length_squared()));
	}
	return Math::sqrt(nearest);
}

bool NeonMotor::is_anybody_at(const Vector3 &here, double reach, double height) {
	for (const NeonMotor *one : everybody) {
		const Vector3 to = one->body->get_global_position() - here;
		if (Math::abs(double(to.y)) < height && Vector2(to.x, to.z).length() < reach) {
			return true;
		}
	}
	return false;
}

PackedInt64Array NeonMotor::take_counts() {
	PackedInt64Array counts;
	for (int64_t &way : NeonMover::ways) {
		counts.push_back(way);
		way = 0;
	}
	counts.push_back(NeonMover::sweeps);
	counts.push_back(NeonMover::contacts);
	counts.push_back(NeonMover::rays);
	NeonMover::sweeps = 0;
	NeonMover::contacts = 0;
	NeonMover::rays = 0;
	return counts;
}

PackedFloat64Array NeonMotor::get_state() const {
	return PackedFloat64Array({ double(jump_was_held), jump_buffer, step_distance, double(launched), thrown_limit, throw_dir.x, throw_dir.y, throw_dir.z,
			throw_speed, throw_left, double(still_moves), double(rested), //
			stamina, refill_wait, double(exhausted), //
			double(slide_active), slide_time, slide_cooldown, double(slide_requested), double(crouch_was_held), //
			double(dodge_active), dodge_progress, since_end, entry_speed, exit_speed, roll_speed, double(flew), double(roll_ticks), double(roll_tick),
			dodge_direction.x, dodge_direction.y, dodge_direction.z, double(cut_short), double(wants_sprint), //
			surge.x, surge.y, surge.z, double(surge_left) });
}

void NeonMotor::set_state(const PackedFloat64Array &state) {
	ERR_FAIL_COND(state.size() != 38);
	const double *at = state.ptr();
	jump_was_held = *at++ != 0.0;
	jump_buffer = *at++;
	step_distance = *at++;
	launched = *at++ != 0.0;
	thrown_limit = *at++;
	throw_dir = Vector3(at[0], at[1], at[2]);
	at += 3;
	throw_speed = *at++;
	throw_left = *at++;
	at += 2;
	still_moves = 0; // Where it stood still, and on what, is not told.
	rested = 0;
	stamina = *at++;
	refill_wait = *at++;
	exhausted = *at++ != 0.0;
	slide_active = *at++ != 0.0;
	slide_time = *at++;
	slide_cooldown = *at++;
	slide_requested = *at++ != 0.0;
	crouch_was_held = *at++ != 0.0;
	dodge_active = *at++ != 0.0;
	dodge_progress = *at++;
	since_end = *at++;
	entry_speed = *at++;
	exit_speed = *at++;
	roll_speed = *at++;
	flew = *at++ != 0.0;
	roll_ticks = int64_t(*at++);
	roll_tick = int64_t(*at++);
	dodge_direction = Vector3(at[0], at[1], at[2]);
	at += 3;
	cut_short = *at++ != 0.0;
	wants_sprint = *at++ != 0.0;
	surge = Vector3(at[0], at[1], at[2]);
	surge_left = int64_t(at[3]);
}

void NeonMotor::show_sprinting(bool value) {
	if (sprinting != value) {
		sprinting = value;
		show("sprinting", value);
	}
}

void NeonMotor::show_progress(double value) {
	if (dodge_progress != value) {
		dodge_progress = value;
		dodge_script->set("progress", value);
	}
}

double NeonMotor::get_horizontal_speed() const {
	const Vector3 now = body->get_velocity();
	return Vector2(now.x, now.z).length();
}

bool NeonMotor::can_stand() const {
	NEON_ASK(ASK_STAND);
	return !body->test_move(body->get_global_transform(), UP * (tuning.stand_height - tuning.crouch_height));
}

void NeonMotor::reset() {
	refresh();
	jump_buffer = 0.0;
	jump_was_held = false;
	step_distance = 0.0;
	launched = false;
	thrown_limit = 0.0;
	throw_left = 0.0;
	surge_left = 0;
	still_moves = 0;
	wants_sprint = false; // As a respawn leaves it. After this it is only told when it changes.
	show("wants_sprint", false);
	slide_set_active(false);
	slide_cooldown = 0.0;
	slide_requested = false;
	crouch_was_held = false;
	dodge_reset();
}

void NeonMotor::lunge(const Vector3 &p_surge, int64_t p_ticks) {
	surge = p_surge;
	surge_left = p_ticks;
}

void NeonMotor::knock_back(const Vector3 &impulse) {
	refresh();
	surge_left = 0;
	slide_set_active(false);
	slide_requested = false;
	dodge_cancel(tuning.run_speed);
	Vector3 flat = Vector3(body->get_velocity().x, 0.0, body->get_velocity().z);
	const Vector3 push = Vector3(impulse.x, 0.0, impulse.z);
	flat += push - push.normalized() * MIN(0.0, double(flat.dot(push.normalized())));
	flat = flat.limit_length(tuning.knockback_max_speed);
	body->set_velocity(flat + UP * MAX(body->get_velocity().y, impulse.y));
	thrown_limit = flat.length();
	launched = impulse.y > 0.0f;
	throw_dir = push.normalized();
	throw_speed = flat.dot(throw_dir);
	throw_left = tuning.knockback_hold_sec > 0.0 ? tuning.knockback_hold_sec + tuning.knockback_fade_sec : 0.0;
	jump_buffer = 0.0;
	sprinting = false;
	show("sprinting", false);
}

double NeonMotor::tick(const Vector2 &p_move, double p_yaw, bool p_jump, bool p_crouch, bool p_sprint, bool p_dodge, double p_aim, double p_delta,
		double p_stamina, bool p_exhausted, bool p_crouching, bool p_sprinting) {
	ERR_FAIL_NULL_V(body, p_stamina);
	if (--refresh_in <= 0) {
		refresh();
	}
	want_move = p_move;
	want_yaw = p_yaw;
	want_jump = p_jump;
	want_crouch = p_crouch;
	want_sprint = p_sprint;
	want_dodge = p_dodge;
	aim = p_aim;
	stamina = p_stamina;
	exhausted = p_exhausted;
	crouching = p_crouching;
	sprinting = p_sprinting;
	const double delta = p_delta;

	bool grounded = body->is_on_floor() && !launched;
	launched = false;
	if (grounded) {
		thrown_limit = 0.0;
	}
	jump_buffer = MAX(0.0, jump_buffer - delta);
	const bool jump_pressed = want_jump && !jump_was_held;
	if (jump_pressed) {
		jump_buffer = tuning.jump_buffer_sec + delta;
	}
	jump_was_held = want_jump;
	const bool was_dodging = dodge_active;
	dodge_update(grounded && jump_pressed, delta);
	const bool jumping = grounded && jump_buffer > 0.0 && (!dodge_active || !was_dodging || jump_pressed);
	slide_update(grounded, jumping, delta);
	const bool crouch = want_crouch || slide_active || dodge_active;
	if (crouch != crouching) {
		update_crouch(crouch);
	}
	const bool fast = may_sprint();
	const double max_speed = crouching ? tuning.crouch_speed : fast ? tuning.sprint_speed : tuning.run_speed;
	if (was_dodging && !dodge_active) {
		const double speed = dodge_take_exit_speed(max_speed);
		const Vector3 rolled = body->get_velocity();
		body->set_velocity(dodge_direction * speed + UP * rolled.y);
		if (!tuning.knockback_dodge_escapes) {
			body->set_velocity(keep_throw(rolled, body->get_velocity()));
		}
		show_sprinting(true);
	}
	if (jumping) {
		jump_buffer = 0.0;
		grounded = false;
		Vector3 up = body->get_velocity();
		up.y = Math::sqrt(2.0 * tuning.gravity * tuning.jump_height);
		body->set_velocity(up);
		body->emit_signal("jumped");
	}

	const bool wants = grounded && fast && !dodge_active && !slide_active;
	if (wants != wants_sprint) {
		wants_sprint = wants;
		show("wants_sprint", wants);
	}
	if (dodge_active) {
		const Vector3 before = body->get_velocity();
		dodge_apply(delta);
		if (!tuning.knockback_dodge_escapes) {
			body->set_velocity(keep_throw(before, body->get_velocity()));
		}
		Vector3 now = body->get_velocity();
		now.y = grounded ? 0.0 : double(now.y) - tuning.gravity * delta * 0.5;
		body->set_velocity(now);
	} else if (slide_active) {
		slide_apply(delta);
	} else {
		Vector3 velocity = body->get_velocity();
		if (grounded) {
			velocity.y = 0.0;
			velocity = get_slowed(velocity, delta);
		} else {
			velocity.y = double(velocity.y) - tuning.gravity * delta * 0.5;
		}
		if (want_move != Vector2()) {
			velocity = get_walked(velocity, grounded, max_speed, delta);
		}
		body->set_velocity(velocity);
	}
	if (throw_left > 0.0) {
		throw_left = MAX(0.0, throw_left - delta);
	}
	clamp_velocity();
	if (surge_left > 0) {
		step_lunging(grounded, delta);
	} else {
		step(grounded, delta);
	}
	show_sprinting((grounded ? fast : sprinting) && get_horizontal_speed() > tuning.run_speed + SPRINT_MARGIN);
	stamina_tick(sprinting && grounded, delta);
	return stamina;
}

void NeonMotor::tick_dead(double delta) {
	ERR_FAIL_NULL(body);
	crouching = bool(body->get("crouching"));
	Vector3 velocity = body->get_velocity();
	const bool grounded = body->is_on_floor();
	if (grounded) {
		velocity.y = 0.0;
		velocity = get_slowed(velocity, delta);
	} else {
		velocity.y = double(velocity.y) - tuning.gravity * delta;
	}
	body->set_velocity(velocity);
	clamp_velocity();
	if (is_at_rest()) {
		return;
	}
	const Transform3D before = body->get_global_transform();
	move_body(grounded, delta);
	note_rest(before, velocity);
}

bool NeonMotor::may_sprint() const {
	return want_sprint && double(want_move.y) > 0.1 && !crouching && !exhausted;
}

Vector3 NeonMotor::get_walked(const Vector3 &velocity, bool grounded, double max_speed, double delta) {
	const Vector2 input = want_move.limit_length(1.0);
	const Vector3 wish = Basis(UP, want_yaw).xform(Vector3(input.x, 0.0, -input.y));
	const double amount = wish.length();
	double wish_speed = amount * max_speed;
	if (!grounded) {
		return get_accelerated(velocity, wish.normalized(), MIN(wish_speed, tuning.air_wish_speed_cap), wish_speed, tuning.air_accelerate, delta);
	}
	if (!wants_sprint && aim > 0.0) { // With the sights down the limit stays as it is.
		wish_speed = amount * double(weapons->call("get_aimed_speed", max_speed));
	}
	const double full_speed = amount > 0.0 ? wish_speed / amount : 0.0;
	return get_accelerated(velocity, wish.normalized(), wish_speed, full_speed, tuning.ground_accelerate, delta);
}

Vector3 NeonMotor::get_slowed(const Vector3 &velocity, double delta) const {
	const double speed = Vector2(velocity.x, velocity.z).length();
	if (speed < 0.01) {
		return Vector3(0.0, velocity.y, 0.0);
	}
	const double drop = MAX(speed, tuning.stop_speed) * tuning.friction * delta;
	const double scale = MAX(0.0, speed - drop) / speed;
	return Vector3(velocity.x * scale, velocity.y, velocity.z * scale);
}

Vector3 NeonMotor::get_accelerated(const Vector3 &before, const Vector3 &dir, double target_speed, double wish_speed, double accel, double delta) {
	const double missing = target_speed - double(before.dot(dir));
	if (missing <= 0.0) {
		return before;
	}
	const Vector3 velocity = before + dir * MIN(missing, accel * wish_speed * delta);
	return throw_left > 0.0 ? keep_throw(before, velocity) : velocity;
}

Vector3 NeonMotor::keep_throw(const Vector3 &before, const Vector3 &velocity) {
	if (throw_left <= 0.0) {
		return velocity;
	}
	throw_speed = MIN(throw_speed, double(before.dot(throw_dir)));
	const double now = velocity.dot(throw_dir);
	if (throw_speed <= 0.0 || now >= throw_speed) {
		return velocity;
	}
	const double kept = Math::lerp(now, throw_speed, MIN(1.0, throw_left / MAX(tuning.knockback_fade_sec, 0.001)));
	const Vector3 flat = Vector3(velocity.x, 0.0, velocity.z);
	const double fastest = MAX(double(flat.length()), double(Vector2(before.x, before.z).length()));
	const Vector3 across = (flat - throw_dir * now).limit_length(Math::sqrt(MAX(0.0, fastest * fastest - kept * kept)));
	return throw_dir * kept + across + UP * velocity.y;
}

void NeonMotor::clamp_velocity() {
	Vector3 velocity = body->get_velocity();
	if (double(velocity.y) < -tuning.max_fall_speed) {
		velocity.y = -tuning.max_fall_speed;
		body->set_velocity(velocity);
	}
	if (dodge_active) {
		thrown_limit = 0.0;
		return;
	}
	Vector2 flat = Vector2(velocity.x, velocity.z);
	const double speed = flat.length();
	if (thrown_limit > 0.0) {
		thrown_limit = MIN(thrown_limit, speed);
	}
	const double limit = MAX(tuning.max_horizontal_speed, thrown_limit);
	if (speed > limit) {
		flat = flat.limit_length(limit);
		body->set_velocity(Vector3(flat.x, velocity.y, flat.y));
	}
}

void NeonMotor::update_crouch(bool wanted) {
	still_moves = 0;
	const double shift = tuning.stand_height - tuning.crouch_height;
	const bool airborne = !body->is_on_floor();
	if (wanted) {
		crouching = true;
		body->call("set_crouching", true);
		if (airborne) {
			shift_feet(shift);
		}
		return;
	}
	if (airborne && !test_step(body->get_global_transform(), Vector3(0, -1, 0) * shift)) {
		shift_feet(-shift);
		crouching = false;
		body->call("set_crouching", false);
	} else if (can_stand()) {
		crouching = false;
		body->call("set_crouching", false);
	}
}

void NeonMotor::shift_feet(double amount) {
	Vector3 at = body->get_global_position();
	at.y = double(at.y) + amount;
	body->set_global_position(at);
	show("eye_height", double(body->get("eye_height")) - amount);
}
