#include "neon_native.h"

#include <godot_cpp/core/class_db.hpp>

using namespace godot;

void NeonNative::_bind_methods() {
	ClassDB::bind_static_method("NeonNative", D_METHOD("get_interface"), &NeonNative::get_interface);
	ClassDB::bind_static_method("NeonNative", D_METHOD("get_build"), &NeonNative::get_build);
	ClassDB::bind_static_method("NeonNative", D_METHOD("sum", "points"), &NeonNative::sum);
}

String NeonNative::get_build() {
#if defined(WINDOWS_ENABLED)
	const char *platform = "windows";
#elif defined(MACOS_ENABLED)
	const char *platform = "macos";
#else
	const char *platform = "linux";
#endif
#ifdef DEBUG_ENABLED
	return String(platform) + " debug";
#else
	return String(platform) + " release";
#endif
}

Vector3 NeonNative::sum(const PackedVector3Array &points) {
	Vector3 total;
	const Vector3 *at = points.ptr();
	for (int64_t i = 0; i < points.size(); i++) {
		total += at[i];
	}
	return total;
}
