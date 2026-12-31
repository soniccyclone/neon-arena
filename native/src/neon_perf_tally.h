#pragma once

#include "neon_perf_feed.h"

#include <string>
#include <vector>

// Makes sense of what `NeonPerfFeed` wrote, on a thread of its own: the tree of zones with their sums, the numbers of every frame, slow frames, the trace, the
// table. Nothing of the engine's in here. One thread at a time: whoever holds the lock in neon_perf.cpp.
//
// The same zone under two parents is two places in the tree (`Node`). A place is made when it is first met.
struct NeonPerfPlan {
	enum { MAX_ZONES = 128, MAX_COUNTERS = 32 };
	std::vector<std::string> names;
	int zones = 0;
	int counters = 0;
	int level[MAX_ZONES] = {};
	int kind[MAX_ZONES] = {}; // 1 to KINDS, 0: no question.
	int channel[MAX_ZONES] = {}; // -1: none.
	bool counter_is_tick[MAX_COUNTERS] = {};
};

class NeonPerfTally {
public:
	enum { MAX_NODES = 384, MAX_ZONES = NeonPerfPlan::MAX_ZONES, MAX_DEPTH = 48, MAX_COUNTERS = NeonPerfPlan::MAX_COUNTERS, KINDS = 4, BUCKETS = 416, RING = 1 << 16,
		FRAMES = 1 << 10, SLOW_KEPT = 8, SLOW_BEFORE = 3 };
	enum Level { MARK, ZONE, DEEP, QUERY }; // As in perf_zones.gd.
	enum Switch { DETAIL = 1, QUERIES = 2, SLOW = 4, TABLE = 8, TRACE = 16 }; // As in perf.gd.
	// As `PerfRecorder.Channel`, PerfStats and the other tables of perf_recorder.gd.
	enum Channel { FRAME, OWN_SCRIPTS, OTHER_SCRIPTS, DEFERRED, DRAW, OUTSIDE, TICK_BOTS, TICK_CHARACTERS, TICK_ENGINE, PHYSICS, DRAW_SETUP, DRAW_CPU, GPU, CHANNELS };
	enum { STAT_BUCKETS = 2000, FINE_BUCKETS = 1000, MAX_SLICES = 360, SLICE_FIELDS = 10, MOMENT_FIELDS = 14, MAX_STEPS = 16, LOAD_STEP = 100, LOAD_ROWS = 15, EVENTS = 8 };
	static constexpr int KEPT[2] = { 4, 8 };
	static constexpr double OPENING_SEC = 5.0;
	static constexpr double SLICE_SEC = 5.0;
	static constexpr int EVENT_TICKS = 6;

	struct Node {
		int32_t zone = 0;
		int32_t parent = -1;
		bool of_tick = false;
		int32_t open_calls = 0; // Of the tick or frame that runs.
		int64_t open_ns = 0;
		int64_t total_ns = 0; // Of all that count.
		int64_t calls = 0;
		int64_t worst_ns = 0;
		int64_t hits = 0;
		int64_t asked[KINDS] = {};
		int64_t live_ns = 0; // Since the display last looked.
		int64_t live_peak = 0;
	};
	struct Span {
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
		double at = 0.0;
		double gpu = 0.0;
		double draw_calls = 0.0;
		int events = 0;
		int64_t tick = 0;
		int steps = 0;
		std::vector<Frame> frames; // `first` and `end` count in `spans`.
		std::vector<Span> spans;
	};
	struct Cell {
		uint32_t frame;
		uint32_t ns;
		uint16_t node;
		uint16_t calls;
	};
	struct Stats {
		int64_t frames = 0;
		int32_t counts[CHANNELS * STAT_BUCKETS] = {};
		double sums[CHANNELS] = {};
		double worst[CHANNELS] = {};
	};

	NeonPerfTally(const NeonPerfPlan &p_plan, int64_t p_origin);
	void take(const NeonPerfRecord &record);
	void clear_stats();
	void add_clock(double ghz);
	void add_plugged(int plugged);
	bool wants_plugged() const;

	int64_t get_scopes_of(const Node &node) const;
	double get_percentile(int place, double share, int64_t scopes) const;
	std::string make_trace(int slow, const std::vector<std::string> &marks, const std::vector<double> &marks_at) const;
	std::string make_table() const;

	const NeonPerfPlan plan;
	const int64_t origin;
	int64_t taken = 0; // Records.
	int64_t gaps = 0; // Frames cut short because records were missing.

	int places = 0;
	Node place[MAX_NODES];
	int64_t ticks[4] = {}; // By Level: all, and those in which zones, deep ones and questions were timed.
	int64_t frames[4] = {};
	int64_t live_ticks[4] = {};
	int64_t live_frames[4] = {};
	double counter_total[MAX_COUNTERS] = {};
	double counter_worst[MAX_COUNTERS] = {};

	// Of the match, frame by frame.
	double values[CHANNELS] = {}; // Of the last frame, ms.
	bool frame_counted_last = false; // The last END_FRAME was one that counts.
	Stats banks[2]; // The opening, and everything after it.
	double recorded_sec = 0.0;
	int64_t recorded_frames = 0;
	int64_t paused_frames = 0;
	int64_t unfocused_frames = 0;
	int64_t unwatched_frames = 0;
	int64_t drawn_frames = 0;
	int64_t max_step_hits = 0;
	double sums[CHANNELS + 1] = {}; // Of all frames, by channel, then draw calls.
	int64_t step_counts[MAX_STEPS + 1] = {};
	int64_t tick_counts[2] = {};
	double slices[MAX_SLICES * SLICE_FIELDS] = {};
	double moments[2][8 * MOMENT_FIELDS] = {};
	int64_t load_frames[LOAD_ROWS] = {};
	double load_sums[LOAD_ROWS * 3] = {};
	double view_sums[3] = {};
	double view_peaks[3] = {};
	double clock[3] = {}; // GHz: sum, lowest, highest.
	int64_t clock_samples = 0;
	std::vector<int> plugged;

	std::vector<Slow> slow;
	std::vector<Span> trace;
	bool trace_full = false;

private:
	int depth = 0;
	int stack[MAX_DEPTH] = {}; // Places. -1: there was no more room for one.
	int64_t began[MAX_DEPTH] = {};
	int who[MAX_DEPTH] = {};
	uint16_t child[MAX_NODES][MAX_ZONES] = {}; // 0: not met yet. The root is nobody's child.
	uint32_t histogram[MAX_NODES][BUCKETS] = {};
	int touched[2][MAX_NODES] = {}; // Places with time in the frame and in the tick that runs.
	int touched_count[2] = {};
	bool timed[4] = { true, false, false, false };
	bool frame_timed[4] = { true, false, false, false }; // What was timed in the part of the frame before its ticks.
	int64_t frame_number = 0;
	int frame_ticks = 0;
	int64_t frame_worst_tick = 0;
	int64_t tick_number = 0;
	double channel_ms[CHANNELS] = {};
	int64_t counter_open[MAX_COUNTERS] = {};
	int64_t event_ticks[EVENTS] = {};
	double told[NeonPerfFeed::TOLD] = {};
	double shortest_kept[2] = {};
	int switches = 0;
	bool traced = false;
	bool tracing = false;
	double trace_from = 0.0;

	Span ring[RING];
	int64_t written = 0;
	Frame frame[FRAMES];
	std::vector<Cell> table;

	int find(int parent, int zone);
	void open(int zone, int p_who, int64_t now);
	void close(int64_t now);
	void add(int at, int64_t ns);
	void mark(int p_depth, int zone, int64_t now);
	void ask(const NeonPerfRecord &record);
	bool is_in_tick() const;
	void settle(bool of_tick);
	void settle_counters(bool of_tick);
	void forget_frame();
	void begin_frame(int64_t now);
	void end_frame(int64_t now, int flags);
	void record_frame(int bank);
	void keep_moment(int bank);
	int keep_slow();
	void hear(int what, double value);
	void follow_trace();
	int get_events() const;
	static int get_bucket(int64_t ns);
	static double get_middle(int bucket);
};
