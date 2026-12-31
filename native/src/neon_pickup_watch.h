#pragma once

#include <godot_cpp/classes/node.hpp>
#include <cstdint>

// What a WeaponPickup does in every tick, of which there are some twenty: its clock, and whether anybody can have come near enough to take its rounds. A child
// of the pickup, so that its turn comes when that of the pickup would. The script is only called when there is something to do; the rules are those
// of WeaponPickup._physics_process. The characters are those that have a NeonMotor, which with the switch `native_motor` is everybody.
class NeonPickupWatch : public godot::Node {
	GDCLASS(NeonPickupWatch, godot::Node)

protected:
	static void _bind_methods();

public:
	void setup(double p_reach, double p_height);
	void _physics_process(double delta) override;

private:
	// The longest way that anybody can have gone since the start, as of the last tick measured, and in how many characters that was.
	static double travelled;
	static int64_t measured_at;
	static int64_t count;

	godot::Object *pickup = nullptr;
	double reach = 0.0;
	double height = 0.0;
	double alone_until = 0.0;

	static void measure_travel();
	double get_nearest() const;
};
