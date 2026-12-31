#pragma once

#include <godot_cpp/classes/character_body3d.hpp>
#include <godot_cpp/classes/navigation_agent3d.hpp>
#include <godot_cpp/classes/physics_ray_query_parameters3d.hpp>
#include <godot_cpp/classes/random_number_generator.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <cstdint>

// What a bot does in every tick: BotBrain._physics_process from where it knows that it plays, with BotRoam.tick, BotNav.follow, adjust and keep_ashore,
// BotAim.tick and the rounds of BotSenses. The same sums in the same order and the same numbers drawn, so that a match goes the same way with it.
//
// Nothing is kept here but numbers of the tuning: the state stays in the scripts, which decide (a few times a second) and do whatever is rare. Each piece
// here first finds out whether this tick is an ordinary one, and calls the script for it if not, before anything has been changed.
class NeonBot : public godot::RefCounted {
	GDCLASS(NeonBot, godot::RefCounted)

protected:
	static void _bind_methods();

public:
	void setup(godot::Object *p_brain, godot::Object *p_game, godot::Object *p_kill_zone, int64_t p_blade_slot);
	// Reads the tuning, which tests and the sandbox change: at the start of a life, and now and then.
	void refresh();
	void set_switches(bool p_think_when_due) { think_when_due = p_think_when_due; }

	// `net`: a net match, where enemies are kept away from by BotNav.keep_apart.
	void tick(double p_now, double delta, bool net);
	// BotNav.follow.
	godot::Vector3 follow();
	// The enemies one by one, for BotSenses.tick.
	void look_round(const godot::Vector3 &eye, const godot::Vector3 &facing, double sight_range, double half_view, int64_t team);

private:
	godot::Object *brain = nullptr;
	godot::Object *game = nullptr;
	godot::Object *kill_zone = nullptr;
	godot::CharacterBody3D *body = nullptr;
	godot::Object *intent = nullptr;
	godot::Object *weapons = nullptr;
	godot::Object *stamina = nullptr;
	godot::Object *world = nullptr;
	godot::Object *ground = nullptr;
	godot::Object *senses = nullptr;
	godot::Object *aim = nullptr;
	godot::Object *gun = nullptr;
	godot::Object *nav = nullptr;
	godot::Object *vault = nullptr;
	godot::Object *roam = nullptr;
	godot::NavigationAgent3D *agent = nullptr;
	godot::Ref<godot::RandomNumberGenerator> rng;
	godot::Ref<godot::PhysicsRayQueryParameters3D> down;
	int64_t blade_slot = 0;
	bool think_when_due = false;
	int64_t refresh_in = 0;
	double now = 0.0;

	// BotSkill, BotTuning, BotPersonality, MovementTuning.
	double turn_rate_deg, turn_gain, tracking, recoil_control, first_error_scale, settle_sec, aim_error_deg, error_per_metre, error_per_angular_speed,
			scope_error_scale, rifle_error_scale, vault_use, hear_steps_range, hear_guns_range;
	double look_turn_rate_deg, stuck_sec, separation_radius, sprint_min_distance, role_sprint_distance, stamina_reserve, stamina_resume;
	double error_scale;
	double gravity, stand_height, crouch_height, stamina_max;

	// BotGround, once it is there.
	bool charted = false;
	int64_t from_x = 0;
	int64_t from_z = 0;
	int64_t width = 0;
	int64_t depth = 0;
	// Shared with it and with every bot: read them through ptr(), since [] makes a copy of one's own first.
	godot::PackedVector2Array floors;
	godot::PackedVector2Array wide;

	// What the behaviour wants of the body in this tick.
	godot::Vector3 move;
	bool sprint = false;
	bool crouch = false;

	godot::Vector3 get_eye() const;
	double get_distance_left() const;
	void act(double delta);
	void do_roam();
	bool keep_watch(double glance, bool flanking);
	void sprint_to_travel();
	void look_along(const godot::Vector3 &direction);

	void turn_view(double delta);
	void update_target_rate(const godot::Vector2 &want, double delta);
	void update_error(const godot::Object *contact, double distance, double delta);
	double get_error_size(double distance) const;

	godot::Vector3 adjust(const godot::Vector3 &wish);
	godot::Vector3 adjust_in_script(const godot::Vector3 &wish);
	void separate();
	godot::Vector3 keep_ashore(const godot::Vector3 &direction);
	bool is_drop(const godot::Vector3 &place, const godot::Vector3 &way, double floor, double drop_level);
	bool chart();
	bool find_square(const godot::Vector3 &place, int64_t &square) const;
};
