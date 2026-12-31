#pragma once

// The zones that C++ opens, by the numbers they have in game/perf/perf_zones.gd (`PerfZones.Id`). tests/test_perf_zones.gd compares the two lists.
// name in C++, number, name in the script
#define NEON_ZONES(X) \
	X(ZONE_RECORDER, 2, RECORDER) \
	X(ZONE_EFFECTS, 3, EFFECTS) \
	X(ZONE_SETTLE, 10, SETTLE) \
	X(ZONE_DRAW, 11, DRAW) \
	X(ZONE_OUTSIDE, 12, OUTSIDE) \
	X(ZONE_T_NET, 13, T_NET) \
	X(ZONE_T_PHYSICS, 18, T_PHYSICS) \
	X(ZONE_SETUP, 19, SETUP) \
	X(ZONE_DRIVER, 20, DRIVER) \
	X(ZONE_WAITING, 21, WAITING) \
	X(ZONE_MOVE, 30, MOVE) \
	X(ZONE_WEAPON, 31, WEAPON) \
	X(ZONE_WATER_EYE, 32, WATER_EYE) \
	X(ZONE_STEP, 33, STEP) \
	X(ZONE_STATE, 37, STATE) \
	X(ZONE_SENSE, 40, SENSE) \
	X(ZONE_DECIDE, 41, DECIDE) \
	X(ZONE_ACT, 42, ACT) \
	X(ZONE_AIM, 43, AIM) \
	X(ZONE_STEER, 44, STEER) \
	X(ZONE_BLADE, 45, BLADE) \
	X(ZONE_LOOK, 46, LOOK) \
	X(ZONE_FOLLOW, 47, FOLLOW) \
	X(ZONE_SEPARATE, 48, SEPARATE) \
	X(ZONE_ASHORE, 49, ASHORE) \
	X(ZONE_PICKUP, 60, PICKUP) \
	X(ZONE_LEGS, 72, LEGS) \
	X(ASK_SLIDE, 90, ASK_SLIDE) \
	X(ASK_SWEEP, 91, ASK_SWEEP) \
	X(ASK_FLOOR, 92, ASK_FLOOR) \
	X(ASK_FLOOR_RAY, 93, ASK_FLOOR_RAY) \
	X(ASK_STEP, 94, ASK_STEP) \
	X(ASK_STAND, 95, ASK_STAND) \
	X(ASK_EDGE, 96, ASK_EDGE) \
	X(ASK_PATH, 97, ASK_PATH)

enum NeonZoneId {
#define X(id, number, name) id = number,
	NEON_ZONES(X)
#undef X
};
