#include "neon_pickup_watch.h"
#include "neon_motor.h"
#include "neon_names.h"
#include "neon_perf.h"

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

namespace {
// WeaponPickup.ALONE_MARGIN
const double ALONE_MARGIN = 1.0;
// The script has the last word on who is near enough.
const double SLACK = 0.01;
} // namespace

double NeonPickupWatch::travelled = 0.0;
int64_t NeonPickupWatch::measured_at = -1;
int64_t NeonPickupWatch::count = 0;

void NeonPickupWatch::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "reach", "height"), &NeonPickupWatch::setup);
}

void NeonPickupWatch::setup(double p_reach, double p_height) {
	pickup = get_parent();
	reach = p_reach;
	height = p_height;
}

void NeonPickupWatch::_physics_process(double delta) {
	if (pickup == nullptr) {
		return;
	}
	NeonZone zone(ZONE_PICKUP);
	const NeonNames &n = *NeonNames::all;
	const double left = pickup->get(n.time_left);
	if (double(pickup->get(n._retake_left)) > 0.0 || (left != 0.0 && left - delta <= 0.0)) {
		pickup->call(n._tick_clocks, delta);
	} else if (left != 0.0) {
		pickup->set(n.time_left, left - delta);
	}
	if (!bool(pickup->get(n.available))) {
		return;
	}
	measure_travel();
	if (count == 0 || travelled < alone_until) {
		return;
	}
	alone_until = travelled + get_nearest() - reach - ALONE_MARGIN;
	if (travelled >= alone_until && NeonMotor::is_anybody_at(Object::cast_to<Node3D>(pickup)->get_global_position(), reach + SLACK, height + SLACK)) {
		pickup->call(n._look_underfoot);
	}
}

// Once per tick, by whichever pickup comes first: how far the fastest character has moved since the last one, teleports included.
void NeonPickupWatch::measure_travel() {
	const int64_t now = Engine::get_singleton()->get_physics_frames();
	if (now == measured_at) {
		return;
	}
	measured_at = now;
	travelled += NeonMotor::measure_everybody();
	count = NeonMotor::get_count();
}

// Metres to the nearest character, dead or alive, across the ground.
double NeonPickupWatch::get_nearest() const {
	return NeonMotor::get_nearest(Object::cast_to<Node3D>(pickup)->get_global_position());
}
