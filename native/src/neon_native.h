#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

// What the game asks to find out whether the library is there and works. Its script side is game/core/native.gd.
class NeonNative : public godot::RefCounted {
	GDCLASS(NeonNative, godot::RefCounted)

protected:
	static void _bind_methods();

public:
	// Goes up when a script would get on badly with an older library: a method added, removed or changed. The same number is in native.gd.
	static constexpr int INTERFACE = 2;

	static int get_interface() { return INTERFACE; }
	static godot::String get_build();
	static godot::Vector3 sum(const godot::PackedVector3Array &points);
};
