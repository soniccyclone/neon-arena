#pragma once

#include "neon_zones.h"

#include <godot_cpp/classes/node.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/typed_array.hpp>
#include <vector>

// Where the time goes: named zones that nest, and counts of work. The scripts reach it as `Perf.core`; game/perf/perf_core.gd does the same without this
// library, except for the ring, slow frames, the table of frames and the trace. What a zone is and what the levels mean is written in game/perf/perf.gd.
//
// The main thread only. It reads the clock and nothing else of the game, and nothing in the game may ask it for anything.
//
// The same zone under two parents is two places in the tree (`Node`). A place is made when it is first met; all memory is reserved by then.
class NeonPerf : public godot::RefCounted {
	GDCLASS(NeonPerf, godot::RefCounted)

protected:
	static void _bind_methods();

public:
	enum { MAX_NODES = 384, MAX_ZONES = 128, MAX_DEPTH = 48, MAX_COUNTERS = 32, KINDS = 4, BUCKETS = 416, RING = 1 << 16, FRAMES = 1 << 10, SLOW_KEPT = 8, SLOW_BEFORE = 3 };
	// As in perf.gd.
	enum Level { MARK, ZONE, DEEP, QUERY };
	enum Switch { DETAIL = 1, QUERIES = 2, SLOW = 4, TABLE = 8, TRACE = 16 };

	// What the zones in C++ ask before anything else. Changed only between two ticks or frames.
	static inline bool counting = false; // Questions to the engine are counted in this tick.
	static inline bool on = false; // Zones are timed in this tick.
	static inline bool deep = false; // And the ones inside them.
	static inline bool asks = false; // And every question to the engine by itself.

	static void enter(int zone, int who = 0);
	static void leave();
	static void mark(int depth, int zone); // Ends whatever is open below `depth` and begins `zone` there.
	static bool is_in_tick(); // And its marks still count.
	static void ask(int zone); // Counts it, and opens the zone if `asks`.

	// For the scripts.
	void setup(const godot::PackedStringArray &p_names, const godot::PackedInt32Array &p_levels, const godot::PackedInt32Array &p_kinds,
			const godot::PackedInt32Array &p_channels, const godot::PackedInt32Array &p_counter_is_tick);
	static godot::PackedStringArray get_own_zones();
	void set_switches(int64_t p_switches, double p_frame_limit_ms, double p_tick_limit_ms);
	void start();
	void stop();
	void clear_stats();
	void set_sampled(bool p_on, bool p_deep, bool p_asks);
	void script_enter(int64_t zone);
	void script_enter_for(int64_t zone, int64_t who);
	void script_leave();
	void script_ask(int64_t zone);
	void count(int64_t counter, int64_t amount);
	void cut(int64_t p_depth, int64_t zone);
	void begin_tick(int64_t zone);
	void end_tick();
	godot::PackedFloat64Array end_frame(bool drop);
	void put(int64_t parent_zone, int64_t zone, double usec);
	void work_from_here();
	void waited(int64_t parent_zone, int64_t zone);
	int64_t take_slow();
	double get_now() const;
	void set_clock(int64_t ns); // For tests: the time stands still at `ns`. -1: the real one.

	godot::Array get_nodes() const;
	godot::PackedInt64Array get_scopes() const;
	godot::PackedFloat64Array get_counters() const;
	godot::PackedFloat64Array take_live();
	godot::PackedFloat64Array get_costs() const;
	double measure_zone_ns() const;
	godot::TypedArray<godot::Dictionary> get_slow() const;
	godot::PackedByteArray make_trace(int64_t slow, const godot::PackedStringArray &marks, const godot::PackedFloat64Array &marks_at) const;
	void begin_trace(int64_t most);
	void end_trace();
	int64_t get_trace_size() const;
	bool is_trace_full() const;
	godot::PackedByteArray make_table() const;

private:
	struct Node {
		int32_t zone = 0;
		int32_t parent = -1;
		bool of_tick = false;
		// Of the tick or frame that runs.
		int64_t open_ns = 0;
		int32_t open_calls = 0;
		int64_t frame_ns = 0; // Of a tick zone: all ticks of the frame.
		int32_t frame_calls = 0;
		// Of all that count.
		int64_t total_ns = 0;
		int64_t calls = 0;
		int64_t worst_ns = 0;
		int64_t hits = 0;
		int64_t asked[KINDS] = {};
		// Since the display last looked.
		int64_t live_ns = 0;
		int64_t live_peak = 0;
	};
	struct Record {
		int64_t began;
		uint32_t lasted;
		uint16_t node;
		uint16_t who;
	};
	struct Frame {
		int64_t began = 0;
		int64_t lasted = 0;
		int64_t first = 0; // Its records in the ring: from this one up to `end`.
		int64_t end = 0;
		int32_t ticks = 0;
	};
	struct Slow {
		int64_t number = 0;
		double worst_tick_ms = 0.0;
		std::vector<Frame> frames; // `first` and `end` count in `records`.
		std::vector<Record> records;
	};
	struct Cell {
		uint32_t frame;
		uint32_t ns;
		uint16_t node;
		uint16_t calls;
	};

	struct State;
	static State s;

	static int64_t read_clock();
	static int find(int parent, int zone);
	static void open(int zone, int who, int64_t now);
	static void close(int64_t now);
	static void add(int place, int64_t ns);
	static void settle(bool of_tick);
	static void settle_counters(bool of_tick);
	static void finish_tick(int64_t lasted);
	static void clear_places();
	static void keep_slow(int64_t worst_tick);
	static int64_t get_scopes_of(const Node &node);
	static double get_percentile(int place, double share, int64_t scopes);
	static int get_bucket(int64_t ns);
	static double get_middle(int bucket);
};

// A node that begins a part of the frame or tick when its turn comes: `PerfRecorder.Mark` in C++. A match has ten of them.
class NeonPerfMark : public godot::Node {
	GDCLASS(NeonPerfMark, godot::Node)

protected:
	static void _bind_methods();

public:
	void set_up(int64_t p_zone, bool p_in_ticks);
	void _ready() override;
	void _process(double delta) override;
	void _physics_process(double delta) override;

private:
	int zone = 0;
	bool in_ticks = false;
};

// Times the rest of the block it stands in.
class NeonZone {
public:
	explicit NeonZone(int zone, bool wanted = NeonPerf::on, int who = 0) :
			open(wanted) {
		if (open) {
			NeonPerf::enter(zone, who);
		}
	}
	~NeonZone() {
		if (open) {
			NeonPerf::leave();
		}
	}

private:
	bool open;
};

// Zones that follow each other without a gap, to the end of the block it stands in.
class NeonParts {
public:
	explicit NeonParts(int zone) :
			open(NeonPerf::on) {
		if (open) {
			NeonPerf::enter(zone);
		}
	}
	void next(int zone) {
		if (open) {
			NeonPerf::leave();
			NeonPerf::enter(zone);
		}
	}
	~NeonParts() {
		if (open) {
			NeonPerf::leave();
		}
	}

private:
	bool open;
};

// The same for one question to the physics or navigation engine.
class NeonAsk {
public:
	explicit NeonAsk(int zone) :
			open(NeonPerf::asks) {
		if (NeonPerf::counting) {
			NeonPerf::ask(zone);
		}
	}
	~NeonAsk() {
		if (open) {
			NeonPerf::leave();
		}
	}

private:
	bool open;
};
