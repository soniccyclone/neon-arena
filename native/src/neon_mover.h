#pragma once

#include <godot_cpp/classes/character_body3d.hpp>
#include <godot_cpp/classes/physics_direct_space_state3d.hpp>
#include <godot_cpp/classes/physics_ray_query_parameters3d.hpp>
#include <godot_cpp/classes/physics_shape_query_parameters3d.hpp>
#include <godot_cpp/classes/physics_test_motion_parameters3d.hpp>
#include <godot_cpp/classes/physics_test_motion_result3d.hpp>
#include <godot_cpp/variant/rid.hpp>
#include <cmath>

// Moves a hull that meets nothing new, which is nearly every move, with one to three questions to the physics engine. CharacterBody3D.move_and_slide
// needs ten times the work for the same answer, because it does not know what we know: the hull stands a hair above the floor of the last tick, and that
// floor mostly goes on. The straight move is tried once; free, it is the move. On the ground one ray then asks whether the floor is still the same plane
// under the hull; if it is another one just as near, the hull is let down onto it.
// Whatever is not that simple (a wall, a step, an edge, a landing, a take-off, a ceiling) is left alone: `move` answers false, nothing has changed, and
// the caller does it with move_and_slide and the step-up, by the rules the game always had.
class NeonMover {
public:
	// The last four are left to move_and_slide: a take-off, a wall touched before or a body put somewhere; no speed; something in the way; an edge
	// or a steep place.
	enum Way { AIR, SAME_FLOOR, NEXT_FLOOR, OVER_BUMP, CHANGE, STANDING, BLOCKED, NO_FLOOR, WAYS };

	void setup(godot::CharacterBody3D *p_body, const godot::RID &p_shape, double p_radius, double p_max_slope);
	// After move_and_slide or a step: what floor that found.
	void note_floor(const godot::Vector3 &normal) { floor_normal = normal; }
	// It stands on somebody's head, or may: move_and_slide carries it along with them, and has to go on doing so until it stands on the map again.
	void note_carried(bool value) { carried = value; }
	// Where the body is after its tick.
	void note_place(const godot::Vector3 &at) { left_at = at; }
	const godot::Vector3 &get_floor_normal() const { return floor_normal; }
	// `velocity` for `delta` from `from`. True: `to` is where the hull is now; the body has not been put there yet.
	bool move(const godot::Vector3 &from, const godot::Vector3 &velocity, bool grounded, double height, double delta, godot::Vector3 &to);

	// How many moves went which way, and what they asked, for tools/move_bench.gd.
	static int64_t ways[WAYS];
	static int64_t sweeps;
	static int64_t contacts;
	static int64_t rays;

private:
	godot::CharacterBody3D *body = nullptr;
	godot::Ref<godot::PhysicsTestMotionParameters3D> motion_query;
	godot::Ref<godot::PhysicsTestMotionResult3D> motion_result;
	godot::Ref<godot::PhysicsShapeQueryParameters3D> floor_query;
	godot::Ref<godot::PhysicsRayQueryParameters3D> ray_query;
	godot::Vector3 floor_normal = godot::Vector3(0, 1, 0);
	godot::Vector3 left_at = godot::Vector3(INFINITY, 0, 0);
	double radius = 0.0;
	// The upward part of the normal of the steepest floor.
	double min_up = 0.0;
	// The last floor was another plane than the one before.
	bool rough = false;
	bool carried = false;
	// What the answers are filed under. Made once, because making them costs more than reading.
	godot::Variant normal_key = godot::String("normal");
	godot::Variant position_key = godot::String("position");
	godot::Variant point_key = godot::String("point");

	bool is_free(const godot::Vector3 &at, const godot::Vector3 &motion);
	bool is_higher_than(double height) const;
	bool find_floor(godot::PhysicsDirectSpaceState3D *space, const godot::Vector3 &at, double reach, double height, double &floor, godot::Vector3 &normal);
	bool land(godot::PhysicsDirectSpaceState3D *space, const godot::Vector3 &over, double predicted, double height, godot::Vector3 &to, bool &same);
	static bool give_up(Way why);
};
