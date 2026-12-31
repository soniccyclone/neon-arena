#pragma once

#include "neon_mover.h"
#include "neon_metrics.h"
#include "neon_tuning.h"

#include <godot_cpp/classes/character_body3d.hpp>
#include <godot_cpp/classes/cylinder_shape3d.hpp>
#include <godot_cpp/classes/kinematic_collision3d.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <cmath>
#include <vector>

// The motor of one character: CharacterMotor with its CharacterDodge, CharacterSlide and CharacterStamina, rule for rule and sum for sum the same as
// those scripts, which take over where the library is missing. What a rule is for is written there. A change of a rule is made in both, and
// tests/test_native_motor.gd holds them against each other, to the last bit.
//
// A script's float is a double, the parts of a vector are single: so are they here.
//
// The state lives here while this one runs; what others read of it (Character.sprinting, stamina.value, dodge.progress ...) is written to the scripts
// when it changes, before any signal goes out.
class NeonMotor : public godot::RefCounted {
	GDCLASS(NeonMotor, godot::RefCounted)

protected:
	static void _bind_methods();

public:
	NeonMotor() {}
	~NeonMotor() override;

	void setup(godot::CharacterBody3D *p_body, godot::Object *p_weapons, godot::Object *p_dodge, godot::Object *p_stamina, godot::Object *p_tuning,
			const godot::Ref<godot::CylinderShape3D> &p_hull, double p_max_slope);
	// Out of the match: it stands in nobody's way any more.
	void leave();
	void set_side(int64_t p_team, bool p_alive);
	// The straight move of NeonMover first, or move_and_slide for everything. `turning`: PerfSwitches.rest_while_turning.
	void set_switches(bool p_own_mover, bool p_turning);

	// One tick of somebody alive. Returns the stamina left.
	double tick(const godot::Vector2 &p_move, double p_yaw, bool p_jump, bool p_crouch, bool p_sprint, bool p_dodge, double p_aim, double p_delta,
			double p_stamina, bool p_exhausted, bool p_crouching, bool p_sprinting);
	void tick_dead(double p_delta);
	// What `run` needs besides: CharacterIntent, WeaponAim, and the script KillZone for its static numbers.
	void setup_run(godot::Object *p_intent, godot::Object *p_sights, godot::Object *p_kill_zone);
	// Character._physics_process of somebody alive who is moved here, all of it. `timed`: returns the microseconds of the move << 32 | of the weapon.
	void run(double delta);
	void knock_back(const godot::Vector3 &impulse);
	// For so many moves the body goes this much faster than it would (CharacterMotor.lunge). 0 ends it.
	void lunge(const godot::Vector3 &p_surge, int64_t p_ticks);
	void reset();
	void wake() { still_moves = 0; }
	void set_refill_wait(double value) { refill_wait = value; }

	// Everything that lasts from tick to tick, for changing between this and the scripts in the middle of a match. The order is in character_motor.gd.
	godot::PackedFloat64Array get_state() const;
	void set_state(const godot::PackedFloat64Array &state);

	// Moves by way (NeonMover::Way), then sweeps, contacts and rays, since the last call.
	static godot::PackedInt64Array take_counts();

	// For NeonPickupWatch: how far the fastest of all has gone since the last call (somebody new: a kilometre), and how far the nearest was then.
	static double measure_everybody();
	static double get_nearest(const godot::Vector3 &here);
	// Now, not then.
	static bool is_anybody_at(const godot::Vector3 &here, double reach, double height);
	static int64_t get_count() { return int64_t(everybody.size()); }

private:
	static std::vector<NeonMotor *> everybody;

	godot::CharacterBody3D *body = nullptr;
	godot::Object *weapons = nullptr;
	godot::Object *dodge_script = nullptr;
	godot::Object *stamina_script = nullptr;
	godot::Object *tuning_script = nullptr;
	godot::Object *intent = nullptr;
	godot::Object *sights = nullptr;
	godot::Object *kill_zone = nullptr;
	godot::Ref<godot::CylinderShape3D> hull;
	godot::Ref<godot::KinematicCollision3D> hit;
	NeonTuning tuning;
	NeonMover mover;
	double max_slope = 0.0;
	int64_t refresh_in = 0;
	int64_t team = 0;
	bool alive = true;
	bool own_mover = false;
	bool turning = true;
	bool listed = false;
	godot::Vector3 measured_place = godot::Vector3(INFINITY, 0, 0);

	// What the controller wants in this tick.
	godot::Vector2 want_move;
	double want_yaw = 0.0;
	bool want_jump = false;
	bool want_crouch = false;
	bool want_sprint = false;
	bool want_dodge = false;
	double aim = 0.0;

	// Shown to others by the scripts.
	bool crouching = false;
	bool sprinting = false;
	bool wants_sprint = false;

	// CharacterMotor.
	bool jump_was_held = false;
	double jump_buffer = 0.0;
	double step_distance = 0.0;
	bool launched = false;
	double thrown_limit = 0.0;
	godot::Vector3 throw_dir;
	double throw_speed = 0.0;
	double throw_left = 0.0;
	godot::Vector3 surge;
	int64_t surge_left = 0;
	int64_t still_moves = 0;
	int64_t rested = 0;
	godot::Transform3D still_at;
	godot::Vector3 still_normal;
	// The step-up that has just been tried failed in a way that a hull 5 mm lower may not: under a roof, or with no floor to stand on.
	bool try_lower = false;

	// CharacterStamina.
	double stamina = 0.0;
	double refill_wait = 0.0;
	bool exhausted = false;

	// CharacterSlide.
	bool slide_active = false;
	double slide_time = 0.0;
	double slide_cooldown = 0.0;
	bool slide_requested = false;
	bool crouch_was_held = false;

	// CharacterDodge.
	bool dodge_active = false;
	double dodge_progress = 1.0;
	double since_end = INFINITY;
	double entry_speed = 0.0;
	double exit_speed = 0.0;
	double roll_speed = 0.0;
	bool flew = false;
	int64_t roll_ticks = 1;
	int64_t roll_tick = 0;
	godot::Vector3 dodge_direction = godot::Vector3(0, 0, 1);
	bool cut_short = false;

	void refresh();
	void show(const godot::StringName &name, const godot::Variant &value) { body->set(name, value); }
	void show_sprinting(bool value);
	void show_progress(double value);
	double get_horizontal_speed() const;
	double get_height() const { return crouching ? tuning.crouch_height : tuning.stand_height; }
	bool can_stand() const;

	// neon_motor.cpp
	bool may_sprint() const;
	godot::Vector3 get_walked(const godot::Vector3 &velocity, bool grounded, double max_speed, double delta);
	godot::Vector3 get_slowed(const godot::Vector3 &velocity, double delta) const;
	godot::Vector3 get_accelerated(const godot::Vector3 &before, const godot::Vector3 &dir, double target_speed, double wish_speed, double accel, double delta);
	godot::Vector3 keep_throw(const godot::Vector3 &before, const godot::Vector3 &velocity);
	void clamp_velocity();
	void update_crouch(bool wanted);
	void shift_feet(double amount);

	// neon_motor_moves.cpp: moving the body, steps, rest.
	void step(bool grounded, double delta);
	void step_lunging(bool grounded, double delta);
	bool move_body(bool grounded, double delta);
	bool is_at_rest();
	void note_rest(const godot::Transform3D &before, const godot::Vector3 &velocity);
	bool is_alone() const;
	bool is_over_somebody() const;
	// A question to the engine about a step.
	template <typename... Args>
	bool test_step(const Args &...args) const {
		NEON_ASK(ASK_STEP);
		return body->test_move(args...);
	}
	void try_step_up(const godot::Vector3 &start, const godot::Vector3 &velocity_before, double delta);
	bool step_up_by(const godot::Vector3 &up, const godot::Vector3 &start, const godot::Vector3 &velocity_before, godot::Vector3 motion);
	void try_step_down();
	void note_roof(double feet);
	void smooth_step(const godot::Vector3 &moved);

	// neon_motor_run.cpp
	bool rest_weapon(double delta);
	void move_eye(double delta);

	// neon_motor_acts.cpp: dodge, slide, stamina.
	void dodge_update(bool jump, double delta);
	void dodge_start(double delta);
	void dodge_apply(double delta);
	double dodge_take_exit_speed(double limit);
	double dodge_share(double at) const;
	void dodge_set_active(bool value);
	void dodge_cancel(double limit);
	void dodge_reset();
	void slide_update(bool grounded, bool jumping, double delta);
	void slide_apply(double delta);
	bool slide_can_start() const;
	void slide_set_active(bool value);
	bool stamina_spend(double amount);
	void stamina_tick(bool draining, double delta);
	void stamina_drain(double amount);
	void stamina_set_exhausted(bool now);
};
