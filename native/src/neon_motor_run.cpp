// The whole tick of a living character, Character._physics_process with what it calls: read what the controller wants, move, let the weapon rest, eye and
// sea. The state stays in the scripts, so that everybody else finds it where it always was; it is read and written by name. Whatever is not of every
// tick (a trigger, a reload, another weapon, sights, a throw to be credited) is left to the script that has always done it, before anything of it
// has been touched here.
#include "neon_motor.h"
#include "neon_names.h"

#include <godot_cpp/classes/time.hpp>

using namespace godot;

namespace {
// KillZone.SPLASH_HEIGHT
const double SPLASH_HEIGHT = 0.3;

double number(const Object *of, const StringName &name) { return double(of->get(name)); }
bool is(const Object *of, const StringName &name) { return bool(of->get(name)); }
} // namespace

void NeonMotor::setup_run(Object *p_intent, Object *p_sights, Object *p_kill_zone) {
	intent = p_intent;
	sights = p_sights;
	kill_zone = p_kill_zone;
}

int64_t NeonMotor::run(double delta, bool timed) {
	ERR_FAIL_NULL_V(intent, 0);
	const NeonNames &n = *NeonNames::all;
	body->set(n._previous_view_height, number(body, n.eye_height) + number(body, n.view_step_offset));
	body->set(n._previous_recoil, weapons->get(n.recoil));
	const Variant sights_up = sights->get(n.progress);
	body->set(n._previous_aim, sights_up);
	double previous_dodge = dodge_progress;
	const double protection = number(body, n._protection_left);
	if (protection > 0.0) {
		body->set(n._protection_left, MAX(0.0, protection - delta));
	}

	const double yaw = Math::wrapf(number(intent, n.yaw), -Math::PI, Math::PI);
	body->set(n.yaw, yaw);
	body->set(n.pitch, CLAMP(number(intent, n.pitch), -Math::PI * 0.494, Math::PI * 0.494));
	Vector3 turned = body->get_rotation();
	turned.y = yaw;
	body->set_rotation(turned);

	const uint64_t began = timed ? Time::get_singleton()->get_ticks_usec() : 0;
	const bool wants_dodge = is(intent, n.dodge);
	const double left = tick(intent->get(n.move), number(intent, n.yaw), is(intent, n.jump), is(intent, n.crouch), is(intent, n.sprint), wants_dodge, sights_up,
			delta, number(stamina_script, n.value), is(stamina_script, n.exhausted), is(body, n.crouching), is(body, n.sprinting));
	stamina_script->set(n.value, left);
	const uint64_t moved = timed ? Time::get_singleton()->get_ticks_usec() : 0;

	if (number(body, n._knock_left) > 0.0) {
		body->call(n._tick_knock_credit, delta);
	}
	if (dodge_progress < previous_dodge) {
		previous_dodge = 0.0; // A new roll.
	} else if (!dodge_active && is(body, n.dodge_cut_short)) {
		previous_dodge = 1.0; // The rest is skipped, not hurried through.
	}
	body->set(n._previous_dodge, previous_dodge);

	bool acted = wants_dodge;
	if (is(intent, n.use)) {
		body->call(n._take_from_ground);
		acted = true;
	}
	if (!rest_weapon(delta)) {
		weapons->call(n.tick, intent, delta);
		acted = true;
	}
	const uint64_t shot = timed ? Time::get_singleton()->get_ticks_usec() : 0;

	const bool was_in_sea = is(body, n.in_sea);
	if ((was_in_sea || !(body->get_velocity().y > 0.0f)) &&
			(was_in_sea || double(body->get_global_position().y) < number(kill_zone, n.sea_level) + SPLASH_HEIGHT)) {
		body->call(n._update_sea);
	}
	move_eye(delta);
	if (acted) {
		intent->call(n.clear_one_shots);
	}
	return int64_t(((moved - began) << 32) | (shot - moved));
}

// WeaponHandler.tick of a weapon that is only held. False if there is more to it: then nothing has been changed.
bool NeonMotor::rest_weapon(double delta) {
	const NeonNames &n = *NeonNames::all;
	const double time = number(weapons, n._time) + delta;
	if (is(intent, n.fire) || is(intent, n.fire_pressed) || is(intent, n.aim) || is(intent, n.reload) || is(intent, n.select_last) ||
			!StringName(intent->get(n.select_weapon)).is_empty()) {
		return false;
	}
	if (is(weapons, n._ran_dry) || number(weapons, n._reload_done) >= 0.0 || number(weapons, n._melee_hit_at) >= 0.0 ||
			time <= number(weapons, n._press_until) || is(sights, n.active) || number(sights, n.progress) > 0.0) {
		return false;
	}
	const Object *held = weapons->get(n.current);
	if (held == nullptr || int64_t(held->get(n.magazine)) <= 0) {
		return false;
	}
	weapons->set(n._time, time);
	Vector2 recoil = weapons->get(n.recoil);
	const double spread = number(weapons, n._shot_spread);
	if (recoil != Vector2() || spread > 0.0) {
		const Object *def = held->get(n.def);
		if (recoil != Vector2()) {
			recoil *= Math::exp(-number(def, n.recoil_recovery) * delta);
			weapons->set(n.recoil, recoil);
		}
		if (spread > 0.0) {
			weapons->set(n._shot_spread, MAX(0.0, spread - number(def, n.spread_recovery) * delta));
		}
	}
	weapons->set(n._was_firing, false);
	return true;
}

// Character._update_eye of somebody alive.
void NeonMotor::move_eye(double delta) {
	const NeonNames &n = *NeonNames::all;
	const double target = slide_active ? tuning.slide_eye_height :
			dodge_active			   ? tuning.dodge_eye_height :
			crouching				   ? tuning.crouch_eye_height :
										 tuning.stand_eye_height;
	const double eye = number(body, n.eye_height);
	if (eye != target) {
		const double rate = (tuning.stand_eye_height - tuning.crouch_eye_height) / tuning.crouch_time;
		body->set(n.eye_height, Math::move_toward(eye, target, rate * delta));
	}
	const double offset = number(body, n.view_step_offset);
	if (offset != 0.0) {
		body->set(n.view_step_offset, CLAMP(offset, -0.7, 0.7) * Math::exp(-tuning.step_smooth_rate * delta));
	}
}
