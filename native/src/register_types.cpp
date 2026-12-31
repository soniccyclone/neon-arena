#include "neon_bench.h"
#include "neon_bot.h"
#include "neon_motor.h"
#include "neon_names.h"
#include "neon_pickup_watch.h"
#include "neon_stride.h"
#include "neon_native.h"
#ifdef NEON_METRICS
#include "neon_perf.h"
#endif

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

using namespace godot;

const NeonNames *NeonNames::all = nullptr;

// Every class of the extension gets a line here.
static void initialize(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE) {
		return;
	}
	NeonNames::make();
	GDREGISTER_CLASS(NeonNative);
	GDREGISTER_CLASS(NeonBench);
	GDREGISTER_CLASS(NeonMotor);
	GDREGISTER_CLASS(NeonPickupWatch);
	GDREGISTER_CLASS(NeonBot);
	GDREGISTER_CLASS(NeonStride);
#ifdef NEON_METRICS
	GDREGISTER_CLASS(NeonPerf);
	GDREGISTER_CLASS(NeonPerfPump);
	GDREGISTER_CLASS(NeonPerfMark);
#endif
}

static void terminate(ModuleInitializationLevel level) {
	if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
#ifdef NEON_METRICS
		NeonPerf::shut_down();
#endif
		NeonNames::drop();
	}
}

extern "C" GDExtensionBool GDE_EXPORT neon_native_init(GDExtensionInterfaceGetProcAddress get_proc_address, GDExtensionClassLibraryPtr library,
		GDExtensionInitialization *initialization) {
	GDExtensionBinding::InitObject init(get_proc_address, library, initialization);
	init.register_initializer(initialize);
	init.register_terminator(terminate);
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
