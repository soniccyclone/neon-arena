#include "neon_metrics.h"
#include "neon_perf.h"
#include "neon_zones.h"

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/performance.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/classes/scene_tree.hpp>
#include <godot_cpp/core/class_db.hpp>

using namespace godot;

namespace {
void invoke(const Callable &who) {
	if (who.is_valid()) {
		who.call();
	}
}
} // namespace

void NeonPerfPump::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_up", "viewport", "sampled", "second", "look", "ended"), &NeonPerfPump::set_up);
	ClassDB::bind_method(D_METHOD("set_run", "ticks", "sec"), &NeonPerfPump::set_run);
	ClassDB::bind_method(D_METHOD("set_switches", "switches"), &NeonPerfPump::set_switches);
	ClassDB::bind_method(D_METHOD("set_playing", "playing"), &NeonPerfPump::set_playing);
	ClassDB::bind_method(D_METHOD("set_after_scripts", "after"), &NeonPerfPump::set_after_scripts);
	ClassDB::bind_method(D_METHOD("get_ticks"), &NeonPerfPump::get_ticks);
	ClassDB::bind_method(D_METHOD("get_recorded_frames"), &NeonPerfPump::get_recorded_frames);
	ClassDB::bind_method(D_METHOD("get_recorded_sec"), &NeonPerfPump::get_recorded_sec);
	ClassDB::bind_method(D_METHOD("end_deferred"), &NeonPerfPump::end_deferred);
	ClassDB::bind_method(D_METHOD("end_navigation"), &NeonPerfPump::end_navigation);
	ClassDB::bind_method(D_METHOD("on_draw_began"), &NeonPerfPump::on_draw_began);
	ClassDB::bind_method(D_METHOD("on_draw_ended"), &NeonPerfPump::on_draw_ended);
}

void NeonPerfPump::set_up(const RID &p_viewport, const Callable &p_sampled, const Callable &p_second, const Callable &p_look, const Callable &p_ended) {
	viewport = p_viewport;
	sampled = p_sampled;
	second = p_second;
	look = p_look;
	ended = p_ended;
}

void NeonPerfPump::set_run(int64_t p_ticks, double p_sec) {
	run_ticks = p_ticks;
	run_sec = p_sec;
}

void NeonPerfPump::set_switches(int64_t p_switches) {
	switches = p_switches;
}

void NeonPerfPump::set_playing(bool p_playing) {
	playing = p_playing;
}

void NeonPerfPump::set_after_scripts(const Callable &p_after) {
	after = p_after;
}

void NeonPerfPump::_ready() {
	set_process(true);
	set_physics_process(true);
}

// Whether zones are timed in this tick or frame.
void NeonPerfPump::choose(int64_t number) {
	const bool on = switches != 0 || number % EVERY == 0;
	const bool deep = switches & 1; // As in perf.gd: DETAIL, QUERIES.
	const bool asks = switches & 2;
	if (on != NeonPerfFeed::on || deep != NeonPerfFeed::deep || asks != NeonPerfFeed::asks) {
		sampled.call(on, deep, asks); // The scripts have flags of their own.
	}
	NeonPerfFeed::set_sampled(on, deep, asks);
}

void NeonPerfPump::_physics_process(double delta) {
	if (!NeonPerfFeed::running || get_tree()->is_paused()) {
		return;
	}
	if (steps == 0) {
		NeonPerfFeed::waited(ZONE_OUTSIDE, ZONE_WAITING);
	}
	const int64_t number = Engine::get_singleton()->get_physics_frames();
	NeonPerfFeed::begin_tick(ZONE_T_NET, uint32_t(number));
	steps++;
	NeonPerfFeed::in_tick = true;
	choose(number);
	call_deferred("end_navigation");
	if (playing) {
		ticks++;
		if (ticks % LOOK_TICKS == 0) {
			invoke(look);
		}
	}
}

// What was put off in the tick runs before the physics engine's step, and this with it.
void NeonPerfPump::end_navigation() {
	if (NeonPerfFeed::in_tick) {
		NeonPerfFeed::mark(2, ZONE_T_PHYSICS);
		NeonPerfFeed::in_tick = false;
	}
}

void NeonPerfPump::after_scripts() {
	call_deferred("end_deferred");
	invoke(after);
}

// The same as in a tick: skeletons and the drawing of the HUD have been put off before this.
void NeonPerfPump::end_deferred() {
	NeonPerfFeed::mark(1, draws ? ZONE_SETTLE : ZONE_OUTSIDE);
	if (!draws) {
		NeonPerfFeed::work_from_here();
	}
}

void NeonPerfPump::on_draw_began() {
	NeonPerfFeed::mark(1, ZONE_DRAW);
	NeonPerfFeed::work_from_here();
	drawn = true;
}

void NeonPerfPump::on_draw_ended() {
	NeonPerfFeed::waited(ZONE_DRAW, ZONE_WAITING);
	tell_drawing();
	NeonPerfFeed::mark(1, ZONE_OUTSIDE);
	NeonPerfFeed::work_from_here();
}

// What the engine says about drawing. The times are about a frame or two ago.
void NeonPerfPump::tell_drawing() {
	const RenderingServer *server = RenderingServer::get_singleton();
	const Performance *monitors = Performance::get_singleton();
	const double setup = server->get_frame_setup_time_cpu();
	const double driver = server->viewport_get_measured_render_time_cpu(viewport);
	NeonPerfFeed::put(ZONE_DRAW, ZONE_SETUP, int64_t(setup * 1e6));
	NeonPerfFeed::put(ZONE_DRAW, ZONE_DRIVER, int64_t(driver * 1e6));
	NeonPerfFeed::tell(NeonPerfFeed::SETUP_MS, setup);
	NeonPerfFeed::tell(NeonPerfFeed::DRIVER_MS, driver);
	NeonPerfFeed::tell(NeonPerfFeed::GPU_MS, server->viewport_get_measured_render_time_gpu(viewport));
	NeonPerfFeed::tell(NeonPerfFeed::DRAW_CALLS, monitors->get_monitor(Performance::RENDER_TOTAL_DRAW_CALLS_IN_FRAME));
	NeonPerfFeed::tell(NeonPerfFeed::PRIMITIVES, monitors->get_monitor(Performance::RENDER_TOTAL_PRIMITIVES_IN_FRAME));
	NeonPerfFeed::tell(NeonPerfFeed::OBJECTS, monitors->get_monitor(Performance::RENDER_TOTAL_OBJECTS_IN_FRAME));
}

void NeonPerfPump::_process(double delta) {
	if (!NeonPerfFeed::running) {
		return;
	}
	if (steps == 0) {
		NeonPerfFeed::waited(ZONE_OUTSIDE, ZONE_WAITING);
	}
	const bool paused = get_tree()->is_paused();
	const bool counts = frame_open && !paused;
	const int64_t lasted = NeonPerfFeed::end_frame((counts ? 0 : NeonPerfFeed::DROP) | (drawn ? NeonPerfFeed::DRAWN : 0) | (paused ? NeonPerfFeed::PAUSED : 0));
	NeonPerfFeed::mark(1, ZONE_RECORDER);
	NeonPerfFeed::in_tick = false;
	draws = drawn;
	drawn = false;
	frame_open = !paused;
	steps = 0;
	if (counts) {
		recorded_frames++;
		if (recorded_sec >= next_second) {
			next_second = recorded_sec + 1.0;
			invoke(second);
		}
		recorded_sec += double(lasted) * 1e-9;
	}
	choose(Engine::get_singleton()->get_process_frames());
	if ((run_ticks > 0 && ticks >= run_ticks) || (run_sec > 0.0 && recorded_sec >= run_sec)) {
		set_run(0, 0.0);
		if (ended.is_valid()) {
			ended.call_deferred();
		}
	}
	NeonPerfFeed::mark(1, ZONE_EFFECTS);
}

// --- Marks ----------------------------------------------------------------------------------------

void NeonPerfMark::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_up", "zone", "in_ticks", "pump"), &NeonPerfMark::set_up);
}

void NeonPerfMark::set_up(int64_t p_zone, bool p_in_ticks, Object *p_pump) {
	zone = int(p_zone);
	in_ticks = p_in_ticks;
	pump = Object::cast_to<NeonPerfPump>(p_pump);
}

void NeonPerfMark::_ready() {
	set_process(!in_ticks);
	set_physics_process(in_ticks);
}

void NeonPerfMark::_process(double delta) {
	if (NeonPerfFeed::running) {
		NeonPerfFeed::mark(1, zone);
		if (pump != nullptr) {
			pump->after_scripts();
		}
	}
}

void NeonPerfMark::_physics_process(double delta) {
	if (NeonPerfFeed::in_tick) {
		NeonPerfFeed::mark(2, zone);
	}
}
