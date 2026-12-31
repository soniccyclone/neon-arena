#pragma once

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/callable.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/typed_array.hpp>

// Where the time goes, as the scripts reach it (`Perf.core`): named zones that nest, and counts of work. Only in the dev build.
//
// The game's thread writes records (`NeonPerfFeed`) and does nothing else. From `start` to `stop` a thread of its own, the helper, takes them out every few
// milliseconds and adds them up (`NeonPerfTally`), looks once a second how fast the processor runs, and lays out what the display on the screen shows, which the
// game's thread picks up without waiting. Only who makes a report (`get_nodes` and all below it) takes the lock that the helper has while it works, for less than
// a millisecond, and takes out itself what is left: what it reads is complete to this moment.
//
// Nothing in the game may ask it for anything.
class NeonPerf : public godot::RefCounted {
	GDCLASS(NeonPerf, godot::RefCounted)

protected:
	static void _bind_methods();

public:
	static void shut_down(); // The library goes: no thread may be left.

	static godot::PackedStringArray get_own_zones();
	void setup(const godot::PackedStringArray &p_names, const godot::PackedInt32Array &p_levels, const godot::PackedInt32Array &p_kinds,
			const godot::PackedInt32Array &p_channels, const godot::PackedInt32Array &p_counter_is_tick);
	void start();
	void stop();
	bool is_helping() const; // There is a helper thread.

	// The game's thread, while it plays.
	void enter(int64_t zone);
	void enter_for(int64_t zone, int64_t who);
	void leave();
	void ask(int64_t zone);
	void count(int64_t counter, int64_t amount);
	void cut(int64_t p_depth, int64_t zone);
	void begin_tick(int64_t zone, int64_t number);
	void end_frame(bool drop);
	void put(int64_t parent_zone, int64_t zone, double usec);
	void set_sampled(bool p_on, bool p_deep, bool p_asks);
	void tell(int64_t what, double value);
	void note(int64_t event);
	void clear_stats();
	double get_now() const; // Microseconds since `start`.
	int64_t get_clock_reads() const;
	int64_t get_dropped() const;
	// For the display on the screen, while `set_shown`.
	void set_shown(bool shown);
	godot::PackedFloat64Array take_frames(); // The frames since the last call: milliseconds by channel, one after the other.
	godot::Array take_live(); // [sums, places]. Empty: nothing new.

	// For reports.
	godot::Array get_nodes();
	godot::PackedInt64Array get_scopes();
	godot::PackedFloat64Array get_counters();
	godot::Dictionary get_match();
	godot::PackedFloat64Array get_sums();
	godot::TypedArray<godot::Dictionary> get_slow();
	godot::PackedByteArray make_trace(int64_t which, const godot::PackedStringArray &marks, const godot::PackedFloat64Array &marks_at);
	int64_t get_trace_size();
	godot::PackedByteArray make_table();
	double measure_zone_ns();

	// For tests.
	void set_clock(int64_t ns); // The time stands still at `ns`. -1: the real one.
	void set_held(bool held); // The helper takes nothing out.
	int64_t get_room() const;
	void add_clock(double ghz);
};

// First of all nodes in every frame and tick. Ends the one before and begins the next, and does everything that is due that often, so that no script has to.
class NeonPerfPump : public godot::Node {
	GDCLASS(NeonPerfPump, godot::Node)

protected:
	static void _bind_methods();

public:
	enum { EVERY = 31, LOOK_TICKS = 64 }; // `Perf.EVERY`, `MatchPrint.EVERY`.

	// sampled(on, deep, asks): other zones are timed from here on. second(): the first frame, and then once a second. look(): every LOOK_TICKS ticks played.
	// ended(): what `set_run` said has been recorded.
	void set_up(const godot::RID &p_viewport, const godot::Callable &p_sampled, const godot::Callable &p_second, const godot::Callable &p_look, const godot::Callable &p_ended);
	void set_run(int64_t p_ticks, double p_sec);
	void set_switches(int64_t p_switches);
	void set_playing(bool p_playing); // Its ticks count.
	void set_after_scripts(const godot::Callable &p_after); // Called when all `_process` of a frame are done.
	int64_t get_ticks() const { return ticks; }
	int64_t get_recorded_frames() const { return recorded_frames; }
	double get_recorded_sec() const { return recorded_sec; }

	void _ready() override;
	void _process(double delta) override;
	void _physics_process(double delta) override;
	void after_scripts();
	void end_deferred();
	void end_navigation();
	void on_draw_began();
	void on_draw_ended();

private:
	godot::RID viewport;
	godot::Callable sampled;
	godot::Callable second;
	godot::Callable look;
	godot::Callable ended;
	godot::Callable after;
	int64_t switches = 0;
	int64_t run_ticks = 0;
	double run_sec = 0.0;
	bool playing = false;
	bool frame_open = false; // The frame that runs counts: it did not begin in a pause.
	bool drawn = false;
	bool draws = false; // Something was drawn in the last frame.
	int steps = 0;
	int64_t ticks = 0;
	int64_t recorded_frames = 0;
	double recorded_sec = 0.0;
	double next_second = 0.0;

	void choose(int64_t number);
	void tell_drawing();
};

// A node that begins a part of the frame or tick when its turn comes. A match has about ten of them.
class NeonPerfMark : public godot::Node {
	GDCLASS(NeonPerfMark, godot::Node)

protected:
	static void _bind_methods();

public:
	void set_up(int64_t p_zone, bool p_in_ticks, godot::Object *p_pump); // With a pump it is the last one of a frame, and says so.
	void _ready() override;
	void _process(double delta) override;
	void _physics_process(double delta) override;

private:
	int zone = 0;
	bool in_ticks = false;
	NeonPerfPump *pump = nullptr;
};
