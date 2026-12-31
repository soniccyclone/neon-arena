// Dodge roll, crouch slide and stamina of NeonMotor. The rules are explained in character_dodge.gd, character_slide.gd and character_stamina.gd.
#include "neon_motor.h"

using namespace godot;

namespace {
const double CHAIN_SEC = 0.2;
const Vector3 UP(0, 1, 0);
} // namespace

// --- Dodge ---

void NeonMotor::dodge_reset() {
	if (dodge_active) {
		const Vector3 now = body->get_velocity();
		const Vector2 flat = Vector2(now.x, now.z).limit_length(tuning.run_speed);
		body->set_velocity(Vector3(flat.x, now.y, flat.y));
	}
	cut_short = false;
	show("dodge_cut_short", false);
	dodge_set_active(false);
	show_progress(1.0);
	since_end = INFINITY;
	exit_speed = 0.0;
}

void NeonMotor::dodge_cancel(double limit) {
	if (dodge_active) {
		body->set_velocity(dodge_direction * MAX(entry_speed, limit) + UP * body->get_velocity().y);
		cut_short = true;
		show("dodge_cut_short", true);
		show_progress(1.0);
		dodge_set_active(false);
	}
	since_end = INFINITY;
	exit_speed = 0.0;
}

void NeonMotor::dodge_update(bool jump, double delta) {
	since_end += delta;
	flew = flew || !body->is_on_floor();
	if (body->is_on_wall()) {
		exit_speed = 0.0;
	}
	if (want_dodge && stamina_spend(tuning.dodge_stamina_cost)) {
		dodge_start(delta);
	} else if (dodge_active && (jump || roll_tick >= roll_ticks)) {
		cut_short = roll_tick < roll_ticks;
		show("dodge_cut_short", cut_short);
		show_progress(1.0);
		dodge_set_active(false);
	}
}

double NeonMotor::dodge_take_exit_speed(double limit) {
	exit_speed = MAX(entry_speed, limit);
	if (cut_short) {
		exit_speed = MAX(exit_speed, MIN(roll_speed, tuning.max_horizontal_speed));
	}
	since_end = 0.0;
	flew = false;
	return exit_speed;
}

void NeonMotor::dodge_start(double delta) {
	const Vector2 wish = double(want_move.length()) > 0.1 ? want_move : Vector2(0, -1);
	dodge_direction = Basis(UP, want_yaw).xform(Vector3(wish.x, 0.0, -wish.y)).normalized();
	show("dodge_direction", dodge_direction);
	if (dodge_active) {
		// Cancels a roll: what counts is still the speed that one brought in.
	} else if (since_end <= CHAIN_SEC && exit_speed > 0.0) {
		entry_speed = flew ? MAX(get_horizontal_speed(), exit_speed) : exit_speed;
	} else {
		entry_speed = get_horizontal_speed();
	}
	roll_ticks = MAX(int64_t(1), int64_t(Math::round(tuning.dodge_time / delta)));
	roll_tick = 0;
	show_progress(0.0);
	show_sprinting(false);
	dodge_set_active(true);
}

void NeonMotor::dodge_apply(double delta) {
	if (delta <= 0.0) {
		return;
	}
	const double before = dodge_share(dodge_progress);
	roll_tick += 1;
	show_progress(double(roll_tick) / double(roll_ticks));
	roll_speed = (dodge_share(dodge_progress) - before) * tuning.dodge_distance / delta;
	Vector3 velocity = body->get_velocity();
	velocity.x = dodge_direction.x * roll_speed;
	velocity.z = dodge_direction.z * roll_speed;
	body->set_velocity(velocity);
}

double NeonMotor::dodge_share(double at) const {
	return at * (1.0 + tuning.dodge_ease * (1.0 - at));
}

void NeonMotor::dodge_set_active(bool value) {
	if (!dodge_active && !value) {
		return;
	}
	dodge_active = value;
	dodge_script->set("active", value);
	show("dodging", value);
	body->emit_signal("dodge_changed", value);
}

// --- Slide ---

void NeonMotor::slide_update(bool grounded, bool jumping, double delta) {
	slide_cooldown = MAX(0.0, slide_cooldown - delta);
	if (!want_crouch) {
		slide_requested = false;
	} else if (!crouch_was_held) {
		slide_requested = true;
	}
	crouch_was_held = want_crouch;
	if (slide_active) {
		slide_time += delta;
		if (dodge_active) {
			slide_set_active(false);
		} else if (jumping || !grounded) {
			slide_set_active(false);
			show_sprinting(true);
		} else if (get_horizontal_speed() < tuning.slide_end_speed) {
			slide_set_active(false);
		} else if (!want_crouch && slide_time >= tuning.slide_min_time && can_stand()) {
			slide_set_active(false);
		}
	} else if (grounded && !jumping) {
		if (slide_requested && slide_can_start()) {
			slide_time = 0.0;
			slide_set_active(true);
		}
		slide_requested = false;
	}
}

void NeonMotor::slide_apply(double delta) {
	const Vector2 flat = Vector2(body->get_velocity().x, body->get_velocity().z);
	const double speed = flat.length();
	if (speed < 0.01) {
		return;
	}
	Vector2 travel = flat / speed;
	const Vector2 strafe = Vector2(Math::cos(want_yaw), -Math::sin(want_yaw)) * CLAMP(double(want_move.x), -1.0, 1.0);
	const double steer = strafe.dot(Vector2(-travel.y, travel.x));
	travel = travel.rotated(steer * Math::deg_to_rad(tuning.slide_steer_deg) * delta);
	const Vector3 normal = own_mover ? mover.get_floor_normal() : body->get_floor_normal();
	const double downhill = Vector2(normal.x, normal.z).dot(travel);
	double wanted = speed + (tuning.slide_slope_accel * downhill - tuning.slide_friction) * delta;
	wanted = CLAMP(wanted, 0.0, MAX(speed, tuning.slide_max_speed));
	body->set_velocity(Vector3(travel.x * wanted, 0.0, travel.y * wanted));
}

bool NeonMotor::slide_can_start() const {
	return slide_cooldown <= 0.0 && sprinting && double(want_move.length()) > 0.1 && get_horizontal_speed() >= tuning.slide_start_speed;
}

void NeonMotor::slide_set_active(bool value) {
	if (slide_active == value) {
		return;
	}
	slide_active = value;
	if (!value) {
		slide_cooldown = tuning.slide_cooldown;
	}
	show("sliding", value);
	body->emit_signal("slide_changed", value);
}

// --- Stamina ---

bool NeonMotor::stamina_spend(double amount) {
	if (exhausted || stamina < amount) {
		return false;
	}
	stamina_drain(amount);
	stamina_script->set("value", stamina);
	return true;
}

void NeonMotor::stamina_tick(bool draining, double delta) {
	if (draining) {
		stamina_drain(tuning.stamina_sprint_drain * delta);
	} else if (refill_wait > 0.0) {
		refill_wait -= delta;
	} else if (stamina < tuning.stamina_max || exhausted) {
		stamina = MIN(tuning.stamina_max, stamina + tuning.stamina_refill * delta);
		if (stamina >= MIN(tuning.stamina_recover_min, tuning.stamina_max)) {
			stamina_set_exhausted(false);
		}
	}
}

void NeonMotor::stamina_drain(double amount) {
	stamina = MAX(0.0, stamina - amount);
	refill_wait = tuning.stamina_refill_delay;
	if (stamina <= 0.0) {
		stamina_set_exhausted(true);
	}
}

void NeonMotor::stamina_set_exhausted(bool now) {
	if (exhausted != now) {
		exhausted = now;
		stamina_script->set("value", stamina);
		stamina_script->call("_set_exhausted", now); // Says so, too.
	}
}
