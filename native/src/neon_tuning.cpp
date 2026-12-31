#include "neon_tuning.h"

using namespace godot;

void NeonTuning::read(const Object *from) {
#define NUMBER(name) name = double(from->get(StringName(#name)))
	NUMBER(run_speed);
	NUMBER(sprint_speed);
	NUMBER(crouch_speed);
	NUMBER(ground_accelerate);
	NUMBER(friction);
	NUMBER(stop_speed);
	NUMBER(stamina_max);
	NUMBER(stamina_sprint_drain);
	NUMBER(stamina_refill_delay);
	NUMBER(stamina_refill);
	NUMBER(stamina_recover_min);
	NUMBER(slide_start_speed);
	NUMBER(slide_end_speed);
	NUMBER(slide_friction);
	NUMBER(slide_slope_accel);
	NUMBER(slide_max_speed);
	NUMBER(slide_steer_deg);
	NUMBER(slide_cooldown);
	NUMBER(slide_min_time);
	NUMBER(dodge_distance);
	NUMBER(dodge_time);
	NUMBER(dodge_ease);
	NUMBER(dodge_stamina_cost);
	NUMBER(air_accelerate);
	NUMBER(air_wish_speed_cap);
	NUMBER(gravity);
	NUMBER(jump_height);
	NUMBER(jump_buffer_sec);
	NUMBER(max_horizontal_speed);
	NUMBER(max_fall_speed);
	NUMBER(knockback_max_speed);
	NUMBER(knockback_hold_sec);
	NUMBER(knockback_fade_sec);
	NUMBER(hull_radius);
	NUMBER(stand_height);
	NUMBER(crouch_height);
	NUMBER(step_height);
	NUMBER(footstep_distance);
	NUMBER(stand_eye_height);
	NUMBER(crouch_eye_height);
	NUMBER(slide_eye_height);
	NUMBER(dodge_eye_height);
	NUMBER(crouch_time);
	NUMBER(step_smooth_rate);
#undef NUMBER
	knockback_dodge_escapes = bool(from->get(StringName("knockback_dodge_escapes")));
}
