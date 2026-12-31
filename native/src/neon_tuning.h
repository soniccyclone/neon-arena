#pragma once

#include <godot_cpp/classes/resource.hpp>

// The numbers of MovementTuning that a tick needs, read from the script's resource (by name, which is slow) now and then: see NeonMotor::refresh.
struct NeonTuning {
	double run_speed, sprint_speed, crouch_speed, ground_accelerate, friction, stop_speed;
	double stamina_max, stamina_sprint_drain, stamina_refill_delay, stamina_refill, stamina_recover_min;
	double slide_start_speed, slide_end_speed, slide_friction, slide_slope_accel, slide_max_speed, slide_steer_deg, slide_cooldown, slide_min_time;
	double dodge_distance, dodge_time, dodge_ease, dodge_stamina_cost;
	double air_accelerate, air_wish_speed_cap, gravity, jump_height, jump_buffer_sec, max_horizontal_speed, max_fall_speed;
	double knockback_max_speed, knockback_hold_sec, knockback_fade_sec;
	double hull_radius, stand_height, crouch_height, step_height, footstep_distance;
	double stand_eye_height, crouch_eye_height, slide_eye_height, dodge_eye_height, crouch_time, step_smooth_rate;
	bool knockback_dodge_escapes;

	void read(const godot::Object *from);
};
