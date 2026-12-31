#include "neon_perf.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <chrono>
#include <cstdio>
#include <string>
#if defined(__linux__) || defined(__APPLE__)
#include <time.h>
#endif

using namespace godot;

namespace {
// The first two zones of the table.
const int ZONE_FRAME = 0;
const int ZONE_TICK = 1;
// 48 MB.
const size_t MOST_CELLS = 4000000;

// How long this thread has really worked, in ns. -1 where the system does not say, or not finely enough.
int64_t read_thread_clock() {
#if defined(__linux__) || defined(__APPLE__)
	timespec t;
	if (clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t) == 0) {
		return int64_t(t.tv_sec) * 1000000000 + t.tv_nsec;
	}
#endif
	return -1;
}
} // namespace

struct NeonPerf::State {
	std::vector<std::string> names; // Nothing of the engine's own in here: this is made before the engine is there.
	int zones = 0;
	int counters = 0;
	int channels = 0;
	int level[MAX_ZONES] = {};
	int kind[MAX_ZONES] = {}; // 1 to KINDS, 0: no question.
	int channel[MAX_ZONES] = {}; // -1: none.
	bool counter_is_tick[MAX_COUNTERS] = {};

	bool running = false;
	int64_t switches = 0;
	int64_t frame_limit = 0;
	int64_t tick_limit = 0;
	int64_t clock = -1;
	int64_t origin = 0;

	int depth = 0;
	int stack[MAX_DEPTH] = {}; // Places. -1: there was no more room for one.
	int64_t began[MAX_DEPTH] = {};
	int who[MAX_DEPTH] = {};

	int places = 0;
	Node place[MAX_NODES];
	uint16_t child[MAX_NODES][MAX_ZONES] = {}; // 0: not met yet. The root is nobody's child.
	uint32_t histogram[MAX_NODES][BUCKETS] = {};
	int touched[2][MAX_NODES] = {}; // Places with time in the frame and in the tick that runs.
	int touched_count[2] = {};

	int64_t ticks[4] = {}; // By Level: all, and those in which zones, deep ones and questions were timed.
	int64_t frames[4] = {};
	bool frame_counted[4] = { true, false, false, false }; // What was timed in the part of the frame before its ticks.
	int64_t live_ticks[4] = {};
	int64_t live_frames[4] = {};
	int64_t frame_number = 0;
	int frame_ticks = 0;
	int64_t frame_worst_tick = 0;
	double channel_ms[MAX_COUNTERS] = {};

	int64_t counter_open[MAX_COUNTERS] = {};
	int64_t counter_total[MAX_COUNTERS] = {};
	int64_t counter_worst[MAX_COUNTERS] = {};

	int64_t native_zones = 0;
	int64_t script_zones = 0;
	int64_t marks = 0;
	int64_t work_wall = 0;
	int64_t work_thread = -1;

	Record ring[RING];
	int64_t written = 0;
	Frame frame[FRAMES];
	std::vector<Slow> slow;
	int slow_new = -1;
	std::vector<Record> trace;
	size_t trace_most = 0;
	bool tracing = false;
	bool trace_full = false;
	std::vector<Cell> table;
};

NeonPerf::State NeonPerf::s;

void NeonPerf::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "names", "levels", "kinds", "channels", "counter_is_tick"), &NeonPerf::setup);
	ClassDB::bind_static_method("NeonPerf", D_METHOD("get_own_zones"), &NeonPerf::get_own_zones);
	ClassDB::bind_method(D_METHOD("set_switches", "switches", "frame_limit_ms", "tick_limit_ms"), &NeonPerf::set_switches);
	ClassDB::bind_method(D_METHOD("start"), &NeonPerf::start);
	ClassDB::bind_method(D_METHOD("stop"), &NeonPerf::stop);
	ClassDB::bind_method(D_METHOD("clear_stats"), &NeonPerf::clear_stats);
	ClassDB::bind_method(D_METHOD("set_sampled", "on", "deep", "asks"), &NeonPerf::set_sampled);
	ClassDB::bind_method(D_METHOD("enter", "zone"), &NeonPerf::script_enter);
	ClassDB::bind_method(D_METHOD("enter_for", "zone", "who"), &NeonPerf::script_enter_for);
	ClassDB::bind_method(D_METHOD("leave"), &NeonPerf::script_leave);
	ClassDB::bind_method(D_METHOD("ask", "zone"), &NeonPerf::script_ask);
	ClassDB::bind_method(D_METHOD("count", "counter", "amount"), &NeonPerf::count);
	ClassDB::bind_method(D_METHOD("cut", "depth", "zone"), &NeonPerf::cut);
	ClassDB::bind_method(D_METHOD("begin_tick", "zone"), &NeonPerf::begin_tick);
	ClassDB::bind_method(D_METHOD("end_tick"), &NeonPerf::end_tick);
	ClassDB::bind_method(D_METHOD("end_frame", "drop"), &NeonPerf::end_frame);
	ClassDB::bind_method(D_METHOD("put", "parent_zone", "zone", "usec"), &NeonPerf::put);
	ClassDB::bind_method(D_METHOD("work_from_here"), &NeonPerf::work_from_here);
	ClassDB::bind_method(D_METHOD("waited", "parent_zone", "zone"), &NeonPerf::waited);
	ClassDB::bind_method(D_METHOD("take_slow"), &NeonPerf::take_slow);
	ClassDB::bind_method(D_METHOD("get_now"), &NeonPerf::get_now);
	ClassDB::bind_method(D_METHOD("set_clock", "ns"), &NeonPerf::set_clock);
	ClassDB::bind_method(D_METHOD("get_nodes"), &NeonPerf::get_nodes);
	ClassDB::bind_method(D_METHOD("get_scopes"), &NeonPerf::get_scopes);
	ClassDB::bind_method(D_METHOD("get_counters"), &NeonPerf::get_counters);
	ClassDB::bind_method(D_METHOD("take_live"), &NeonPerf::take_live);
	ClassDB::bind_method(D_METHOD("get_costs"), &NeonPerf::get_costs);
	ClassDB::bind_method(D_METHOD("measure_zone_ns"), &NeonPerf::measure_zone_ns);
	ClassDB::bind_method(D_METHOD("get_slow"), &NeonPerf::get_slow);
	ClassDB::bind_method(D_METHOD("make_trace", "slow", "marks", "marks_at"), &NeonPerf::make_trace);
	ClassDB::bind_method(D_METHOD("begin_trace", "most"), &NeonPerf::begin_trace);
	ClassDB::bind_method(D_METHOD("end_trace"), &NeonPerf::end_trace);
	ClassDB::bind_method(D_METHOD("get_trace_size"), &NeonPerf::get_trace_size);
	ClassDB::bind_method(D_METHOD("is_trace_full"), &NeonPerf::is_trace_full);
	ClassDB::bind_method(D_METHOD("make_table"), &NeonPerf::make_table);
}

PackedStringArray NeonPerf::get_own_zones() {
	PackedStringArray all;
#define X(id, number, name) all.push_back(String(#name) + "=" + String::num_int64(number));
	NEON_ZONES(X)
#undef X
	return all;
}

void NeonPerf::setup(const PackedStringArray &p_names, const PackedInt32Array &p_levels, const PackedInt32Array &p_kinds, const PackedInt32Array &p_channels,
		const PackedInt32Array &p_counter_is_tick) {
	ERR_FAIL_COND(p_names.size() > MAX_ZONES || p_levels.size() != p_names.size() || p_kinds.size() != p_names.size() || p_channels.size() != p_names.size());
	ERR_FAIL_COND(p_counter_is_tick.size() > MAX_COUNTERS);
	stop();
	s.names.clear();
	for (const String &name : p_names) {
		s.names.push_back(name.utf8().get_data());
	}
	s.zones = p_names.size();
	s.counters = p_counter_is_tick.size();
	s.channels = 0;
	for (int i = 0; i < s.zones; i++) {
		s.level[i] = p_levels[i];
		s.kind[i] = p_kinds[i];
		s.channel[i] = p_channels[i];
		s.channels = MAX(s.channels, p_channels[i] + 1);
	}
	for (int i = 0; i < s.counters; i++) {
		s.counter_is_tick[i] = p_counter_is_tick[i] != 0;
	}
	clear_places();
}

void NeonPerf::set_switches(int64_t p_switches, double p_frame_limit_ms, double p_tick_limit_ms) {
	s.switches = p_switches;
	s.frame_limit = int64_t(p_frame_limit_ms * 1e6);
	s.tick_limit = int64_t(p_tick_limit_ms * 1e6);
	if (p_switches & SLOW) {
		s.slow.reserve(SLOW_KEPT);
	}
}

void NeonPerf::start() {
	clear_places();
	s.origin = read_clock();
	s.frame_number = 0;
	s.written = 0;
	s.slow.clear();
	s.trace.clear();
	s.trace_full = false;
	s.slow_new = -1;
	s.table.clear();
	if (s.switches & TABLE) {
		s.table.reserve(MOST_CELLS / 8);
	}
	s.running = true;
	open(ZONE_FRAME, 0, s.origin);
	s.frame[0].began = s.origin;
	s.frame[0].first = 0;
}

void NeonPerf::stop() {
	s.running = false;
	counting = false;
	on = false;
	deep = false;
	asks = false;
	s.depth = 0;
	s.tracing = false;
}

void NeonPerf::clear_places() {
	s.depth = 0;
	s.places = 0;
	std::fill(&s.child[0][0], &s.child[0][0] + MAX_NODES * MAX_ZONES, uint16_t(0));
	std::fill(&s.histogram[0][0], &s.histogram[0][0] + MAX_NODES * BUCKETS, uint32_t(0));
	std::fill(s.place, s.place + MAX_NODES, Node());
	s.touched_count[0] = 0;
	s.touched_count[1] = 0;
	std::fill(s.counter_open, s.counter_open + MAX_COUNTERS, int64_t(0));
	std::fill(s.live_ticks, s.live_ticks + 4, int64_t(0));
	std::fill(s.live_frames, s.live_frames + 4, int64_t(0));
	s.frame_ticks = 0;
	s.frame_worst_tick = 0;
	s.work_thread = -1;
	find(-1, ZONE_FRAME);
	for (int i = 0; i < MAX_COUNTERS; i++) {
		s.counter_total[i] = 0;
		s.counter_worst[i] = 0;
	}
	std::fill(s.ticks, s.ticks + 4, int64_t(0));
	std::fill(s.frames, s.frames + 4, int64_t(0));
	s.native_zones = 0;
	s.script_zones = 0;
	s.marks = 0;
}

// Forgets the sums and keeps the places: the opening of a match is over. Right after `end_frame`.
void NeonPerf::clear_stats() {
	std::fill(&s.histogram[0][0], &s.histogram[0][0] + MAX_NODES * BUCKETS, uint32_t(0));
	for (int i = 0; i < s.places; i++) {
		Node &n = s.place[i];
		n.total_ns = 0;
		n.calls = 0;
		n.worst_ns = 0;
		n.hits = 0;
		std::fill(n.asked, n.asked + KINDS, int64_t(0));
	}
	for (int i = 0; i < MAX_COUNTERS; i++) {
		s.counter_total[i] = 0;
		s.counter_worst[i] = 0;
	}
	std::fill(s.ticks, s.ticks + 4, int64_t(0));
	std::fill(s.frames, s.frames + 4, int64_t(0));
	s.native_zones = 0;
	s.script_zones = 0;
	s.marks = 0;
}

void NeonPerf::set_sampled(bool p_on, bool p_deep, bool p_asks) {
	on = p_on && s.running;
	counting = on;
	deep = p_deep && on;
	asks = p_asks && on;
	if (s.depth < 2 || s.stack[1] < 0 || s.place[s.stack[1]].zone != ZONE_TICK) {
		s.frame_counted[1] = on;
		s.frame_counted[2] = deep;
		s.frame_counted[3] = asks;
	}
}

// --- Zones ----------------------------------------------------------------------------------------

inline int64_t NeonPerf::read_clock() {
	if (s.clock >= 0) {
		return s.clock;
	}
	return std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
}

// The place of `zone` under `parent`, made if it is new. -1: no room.
int NeonPerf::find(int parent, int zone) {
	if (parent >= 0 && s.child[parent][zone] != 0) {
		return s.child[parent][zone];
	}
	if (s.places >= MAX_NODES) {
		return -1;
	}
	const int at = s.places++;
	Node &n = s.place[at];
	n.zone = zone;
	n.parent = parent;
	n.of_tick = zone == ZONE_TICK || (parent >= 0 && s.place[parent].of_tick);
	if (parent >= 0) {
		s.child[parent][zone] = uint16_t(at);
	}
	return at;
}

inline void NeonPerf::open(int zone, int p_who, int64_t now) {
	ERR_FAIL_COND(s.depth >= MAX_DEPTH);
	const int parent = s.depth == 0 ? -1 : s.stack[s.depth - 1];
	s.stack[s.depth] = s.depth == 0 ? 0 : parent < 0 ? -1 : find(parent, zone);
	s.began[s.depth] = now;
	s.who[s.depth] = p_who != 0 || s.depth == 0 ? p_who : s.who[s.depth - 1];
	s.depth++;
}

// Adds to a place what it took in the tick or frame that runs.
inline void NeonPerf::add(int place, int64_t ns) {
	Node &n = s.place[place];
	if (n.open_calls == 0) {
		const int list = n.of_tick ? 1 : 0;
		s.touched[list][s.touched_count[list]++] = place;
	}
	n.open_calls++;
	n.open_ns += ns;
}

inline void NeonPerf::close(int64_t now) {
	s.depth--;
	const int place = s.stack[s.depth];
	if (place < 0) {
		return;
	}
	const int64_t began = s.began[s.depth];
	add(place, now - began);
	if (s.switches & (SLOW | TRACE)) {
		const Record r = { began, uint32_t(MIN(now - began, int64_t(UINT32_MAX))), uint16_t(place), uint16_t(s.who[s.depth]) };
		s.ring[s.written++ & (RING - 1)] = r;
		if (s.tracing) {
			if (s.trace.size() < s.trace_most) {
				s.trace.push_back(r);
			} else {
				s.trace_full = true;
			}
		}
	}
	if (s.place[place].zone == ZONE_TICK) {
		finish_tick(now - began);
	}
}

void NeonPerf::enter(int zone, int p_who) {
	s.native_zones++;
	open(zone, p_who, read_clock());
}

void NeonPerf::leave() {
	// Never a mark: whatever a script does wrong, the parts still make up the whole.
	if (s.depth > 0 && (s.stack[s.depth - 1] < 0 || s.level[s.place[s.stack[s.depth - 1]].zone] != MARK)) {
		close(read_clock());
	}
}

void NeonPerf::ask(int zone) {
	if (s.depth == 0) {
		return;
	}
	const int place = s.stack[s.depth - 1];
	const int kind = s.kind[zone] - 1;
	const bool in_tick = place >= 0 && s.place[place].of_tick;
	// The first counters are the questions of a tick by kind, the next ones those of the rest of a frame.
	s.counter_open[in_tick ? kind : KINDS + kind]++;
	if (on && place >= 0) {
		s.place[place].asked[kind]++;
	}
	if (asks) {
		enter(zone);
	}
}

void NeonPerf::script_enter(int64_t zone) {
	s.script_zones++;
	open(int(zone), 0, read_clock());
}

void NeonPerf::script_enter_for(int64_t zone, int64_t p_who) {
	s.script_zones++;
	open(int(zone), int(p_who), read_clock());
}

void NeonPerf::script_leave() {
	leave();
}

void NeonPerf::script_ask(int64_t zone) {
	ask(int(zone));
}

void NeonPerf::count(int64_t counter, int64_t amount) {
	ERR_FAIL_INDEX(counter, MAX_COUNTERS);
	s.counter_open[counter] += amount;
}

// --- Marks ----------------------------------------------------------------------------------------

// One look at the clock ends whatever is open below `depth` and begins `zone` there: between two marks nothing is lost.
void NeonPerf::cut(int64_t p_depth, int64_t zone) {
	mark(int(p_depth), int(zone));
}

void NeonPerf::mark(int p_depth, int zone) {
	if (!s.running || s.depth < p_depth) {
		return;
	}
	const int64_t now = read_clock();
	s.marks++;
	while (s.depth > p_depth) {
		close(now);
	}
	open(zone, 0, now);
}

bool NeonPerf::is_in_tick() {
	return s.depth >= 2 && s.stack[1] >= 0 && s.place[s.stack[1]].zone == ZONE_TICK;
}

void NeonPerfMark::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_up", "zone", "in_ticks"), &NeonPerfMark::set_up);
}

void NeonPerfMark::set_up(int64_t p_zone, bool p_in_ticks) {
	zone = int(p_zone);
	in_ticks = p_in_ticks;
}

void NeonPerfMark::_ready() {
	set_process(!in_ticks);
	set_physics_process(in_ticks);
}

void NeonPerfMark::_process(double delta) {
	NeonPerf::mark(1, zone);
}

void NeonPerfMark::_physics_process(double delta) {
	if (NeonPerf::is_in_tick()) {
		NeonPerf::mark(2, zone);
	}
}

void NeonPerf::begin_tick(int64_t zone) {
	if (!s.running) {
		return;
	}
	cut(1, ZONE_TICK);
	open(int(zone), 0, s.began[s.depth - 1]);
}

// Only for a tick that no other one or frame follows.
void NeonPerf::end_tick() {
	const int64_t now = read_clock();
	while (s.depth > 1) {
		close(now);
	}
}

void NeonPerf::finish_tick(int64_t lasted) {
	settle(true);
	settle_counters(true);
	const bool counted[4] = { true, on, deep, asks };
	for (int i = 0; i < 4; i++) {
		s.ticks[i] += int(counted[i]);
		s.live_ticks[i] += int(counted[i]);
	}
	s.frame_ticks++;
	s.frame_worst_tick = MAX(s.frame_worst_tick, lasted);
}

// What the places took in this tick or frame goes into their sums.
void NeonPerf::settle(bool of_tick) {
	const int list = of_tick ? 1 : 0;
	for (int i = 0; i < s.touched_count[list]; i++) {
		const int place = s.touched[list][i];
		Node &n = s.place[place];
		n.total_ns += n.open_ns;
		n.calls += n.open_calls;
		n.worst_ns = MAX(n.worst_ns, n.open_ns);
		n.hits++;
		n.live_ns += n.open_ns;
		n.live_peak = MAX(n.live_peak, n.open_ns);
		s.histogram[place][get_bucket(n.open_ns)]++;
		const int channel = s.channel[n.zone];
		if (channel >= 0) {
			s.channel_ms[channel] += double(n.open_ns) * 1e-6;
		}
		if ((s.switches & TABLE) && s.table.size() < MOST_CELLS) {
			s.table.push_back({ uint32_t(s.frame_number), uint32_t(MIN(n.open_ns, int64_t(UINT32_MAX))), uint16_t(place), uint16_t(MIN(n.open_calls, 65535)) });
		}
		n.open_ns = 0;
		n.open_calls = 0;
	}
	s.touched_count[list] = 0;
}

void NeonPerf::settle_counters(bool of_tick) {
	for (int i = 0; i < s.counters; i++) {
		if (s.counter_is_tick[i] == of_tick) {
			s.counter_total[i] += s.counter_open[i];
			s.counter_worst[i] = MAX(s.counter_worst[i], s.counter_open[i]);
			s.counter_open[i] = 0;
		}
	}
}

// Ends the frame, begins the next one with the same look at the clock, and tells what the parts of the ended one took, in ms by channel. `drop`: it does not
// count (the game was paused).
PackedFloat64Array NeonPerf::end_frame(bool drop) {
	PackedFloat64Array told;
	told.resize(s.channels);
	double *to = told.ptrw();
	std::fill(to, to + s.channels, 0.0);
	if (!s.running) {
		return told;
	}
	const int64_t now = read_clock();
	s.marks++;
	while (s.depth > 0) {
		close(now);
	}
	Frame &f = s.frame[s.frame_number & (FRAMES - 1)];
	f.lasted = now - f.began;
	f.end = s.written;
	f.ticks = s.frame_ticks;
	if (drop) {
		// Its ticks have been counted; there are none while the game is paused.
		for (int i = 0; i < s.touched_count[0]; i++) {
			Node &n = s.place[s.touched[0][i]];
			n.open_ns = 0;
			n.open_calls = 0;
		}
		s.touched_count[0] = 0;
	} else {
		settle(false);
		settle_counters(false);
		for (int i = 0; i < 4; i++) {
			s.frames[i] += int(s.frame_counted[i]);
			s.live_frames[i] += int(s.frame_counted[i]);
		}
		if ((s.switches & SLOW) && ((s.frame_limit > 0 && f.lasted > s.frame_limit) || (s.tick_limit > 0 && s.frame_worst_tick > s.tick_limit))) {
			keep_slow(s.frame_worst_tick);
		}
	}
	for (int i = 0; i < s.channels; i++) {
		to[i] = s.channel_ms[i];
		s.channel_ms[i] = 0.0;
	}
	s.frame_ticks = 0;
	s.frame_worst_tick = 0;
	s.frame_number++;
	Frame &next = s.frame[s.frame_number & (FRAMES - 1)];
	next = Frame();
	next.began = now;
	next.first = s.written;
	open(ZONE_FRAME, 0, now);
	return told;
}

// Time that somebody else measured, as a part of a mark of the frame. The marks themselves do not grow by it.
void NeonPerf::put(int64_t parent_zone, int64_t zone, double usec) {
	const int parent = find(0, int(parent_zone));
	const int place = parent < 0 ? -1 : find(parent, int(zone));
	if (s.running && place >= 0 && usec > 0.0) {
		add(place, int64_t(usec * 1000.0));
	}
}

// From here to `waited`: what of it this thread did not work.
void NeonPerf::work_from_here() {
	s.work_thread = read_thread_clock();
	s.work_wall = read_clock();
}

void NeonPerf::waited(int64_t parent_zone, int64_t zone) {
	if (s.work_thread < 0) {
		return;
	}
	const int64_t worked = read_thread_clock() - s.work_thread;
	put(parent_zone, zone, double(read_clock() - s.work_wall - worked) * 1e-3);
	s.work_thread = -1;
}

double NeonPerf::get_now() const {
	return double(read_clock() - s.origin) * 1e-3;
}

void NeonPerf::set_clock(int64_t ns) {
	s.clock = ns;
}

// --- Slow frames ----------------------------------------------------------------------------------

// The frame that has just ended, with those before it that the ring still holds, takes the place of the shortest one kept.
void NeonPerf::keep_slow(int64_t worst_tick) {
	const Frame &last = s.frame[s.frame_number & (FRAMES - 1)];
	int at = int(s.slow.size());
	if (at < SLOW_KEPT) {
		s.slow.emplace_back();
	} else {
		at = 0;
		for (int i = 1; i < SLOW_KEPT; i++) {
			at = s.slow[i].frames.back().lasted < s.slow[at].frames.back().lasted ? i : at;
		}
		if (s.slow[at].frames.back().lasted >= last.lasted) {
			return;
		}
	}
	Slow &kept = s.slow[at];
	kept.number = s.frame_number;
	kept.worst_tick_ms = double(worst_tick) * 1e-6;
	kept.frames.clear();
	kept.records.clear();
	for (int64_t number = MAX(int64_t(0), s.frame_number - SLOW_BEFORE); number <= s.frame_number; number++) {
		Frame f = s.frame[number & (FRAMES - 1)];
		if (f.first < s.written - RING) {
			continue;
		}
		const int64_t first = int64_t(kept.records.size());
		for (int64_t i = f.first; i < f.end; i++) {
			kept.records.push_back(s.ring[i & (RING - 1)]);
		}
		f.first = first;
		f.end = int64_t(kept.records.size());
		kept.frames.push_back(f);
	}
	if (kept.frames.empty()) { // More zones in it than the ring has room for.
		Frame f = last;
		f.first = 0;
		f.end = 0;
		kept.frames.push_back(f);
	}
	s.slow_new = at;
}

// Which of the kept ones the last frame has become, or -1. Says it once.
int64_t NeonPerf::take_slow() {
	const int at = s.slow_new;
	s.slow_new = -1;
	return at;
}

TypedArray<Dictionary> NeonPerf::get_slow() const {
	TypedArray<Dictionary> all;
	for (const Slow &kept : s.slow) {
		Dictionary one;
		one["number"] = kept.number;
		one["worst_tick_ms"] = kept.worst_tick_ms;
		Array frames;
		for (const Frame &f : kept.frames) {
			std::vector<int64_t> ns(s.places, 0);
			std::vector<int64_t> calls(s.places, 0);
			std::vector<int64_t> longest(s.places, 0);
			std::vector<int64_t> of(s.places, 0);
			for (int64_t i = f.first; i < f.end; i++) {
				const Record &r = kept.records[i];
				ns[r.node] += r.lasted;
				calls[r.node]++;
				if (r.lasted >= longest[r.node]) {
					longest[r.node] = r.lasted;
					of[r.node] = r.who;
				}
			}
			Array places;
			for (int i = 0; i < s.places; i++) {
				if (calls[i] > 0) {
					places.push_back(Array::make(i, double(ns[i]) * 1e-3, calls[i], double(longest[i]) * 1e-3, of[i]));
				}
			}
			Dictionary told;
			told["at"] = double(f.began - s.origin) * 1e-9;
			told["ms"] = double(f.lasted) * 1e-6;
			told["ticks"] = f.ticks;
			told["places"] = places;
			frames.push_back(told);
		}
		one["frames"] = frames;
		all.push_back(one);
	}
	return all;
}

// --- Files ----------------------------------------------------------------------------------------

void NeonPerf::begin_trace(int64_t most) {
	s.trace.clear();
	s.trace_most = size_t(MAX(most, int64_t(0)));
	s.trace.reserve(MIN(s.trace_most, size_t(200000)));
	s.trace_full = false;
	s.tracing = true;
}

void NeonPerf::end_trace() {
	s.tracing = false;
}

int64_t NeonPerf::get_trace_size() const {
	return int64_t(s.trace.size());
}

bool NeonPerf::is_trace_full() const {
	return s.trace_full;
}

// Zones as the "complete" events of the Chrome trace event format, microseconds since the start of the recording, and `marks` as its instant ones.
// `slow`: one of the kept frames, -2 for all of them, or -1 for what was recorded since `begin_trace`.
PackedByteArray NeonPerf::make_trace(int64_t slow, const PackedStringArray &marks, const PackedFloat64Array &marks_at) const {
	ERR_FAIL_COND_V(slow >= int64_t(s.slow.size()) || marks.size() != marks_at.size(), PackedByteArray());
	std::vector<Record> records;
	if (slow == -1) {
		records = s.trace;
	}
	for (int64_t i = 0; i < int64_t(s.slow.size()); i++) {
		if (slow == -2 || slow == i) {
			records.insert(records.end(), s.slow[i].records.begin(), s.slow[i].records.end());
		}
	}
	// Parents before their children: some viewers want it so.
	std::sort(records.begin(), records.end(), [](const Record &a, const Record &b) { return a.began != b.began ? a.began < b.began : a.lasted > b.lasted; });
	// Two slow frames close to each other both have those before them.
	records.erase(std::unique(records.begin(), records.end(), [](const Record &a, const Record &b) {
		return a.began == b.began && a.lasted == b.lasted && a.node == b.node;
	}), records.end());
	std::vector<std::string> names;
	for (int i = 0; i < s.zones; i++) {
		names.push_back(String::utf8(s.names[i].c_str()).json_escape().utf8().get_data());
	}
	std::string out = "{\"displayTimeUnit\":\"ms\",\"traceEvents\":[\n"
					  "{\"name\":\"process_name\",\"ph\":\"M\",\"pid\":1,\"tid\":1,\"args\":{\"name\":\"Neon Arena\"}},\n"
					  "{\"name\":\"thread_name\",\"ph\":\"M\",\"pid\":1,\"tid\":1,\"args\":{\"name\":\"main thread\"}}";
	out.reserve(records.size() * 90 + 1000);
	char line[320];
	for (const Record &r : records) {
		const Node &n = s.place[r.node];
		int size = snprintf(line, sizeof(line), ",\n{\"name\":\"%s\",\"cat\":\"%s\",\"ph\":\"X\",\"ts\":%.3f,\"dur\":%.3f,\"pid\":1,\"tid\":1", names[n.zone].c_str(),
				n.of_tick ? "tick" : "frame", double(r.began - s.origin) * 1e-3, double(r.lasted) * 1e-3);
		out.append(line, size);
		if (r.who != 0) {
			size = snprintf(line, sizeof(line), ",\"args\":{\"who\":%d}", int(r.who));
			out.append(line, size);
		}
		out += '}';
	}
	for (int64_t i = 0; i < marks.size(); i++) {
		const std::string name = marks[i].json_escape().utf8().get_data();
		out += ",\n{\"name\":\"" + name + "\",\"ph\":\"i\",\"s\":\"g\",\"pid\":1,\"tid\":1,\"ts\":" + std::to_string(marks_at[i]) + "}";
	}
	out += "\n]}\n";
	PackedByteArray bytes;
	bytes.resize(int64_t(out.size()));
	std::copy(out.begin(), out.end(), bytes.ptrw());
	return bytes;
}

// Every frame with all its zones, as text: a line for each that took time in it.
PackedByteArray NeonPerf::make_table() const {
	std::vector<std::string> paths;
	for (int i = 0; i < s.places; i++) {
		const std::string &name = s.names[s.place[i].zone];
		paths.push_back(s.place[i].parent < 0 ? name : paths[s.place[i].parent] + "/" + name);
	}
	std::string out = "frame\tzone\tusec\tcalls\n";
	out.reserve(s.table.size() * 48 + 100);
	char line[64];
	for (const Cell &c : s.table) {
		out += std::to_string(c.frame) + "\t" + paths[c.node];
		out.append(line, snprintf(line, sizeof(line), "\t%.1f\t%d\n", double(c.ns) * 1e-3, int(c.calls)));
	}
	PackedByteArray bytes;
	bytes.resize(int64_t(out.size()));
	std::copy(out.begin(), out.end(), bytes.ptrw());
	return bytes;
}

// --- Numbers --------------------------------------------------------------------------------------

// 16 steps for each doubling: a percentile is right to 3 %.
int NeonPerf::get_bucket(int64_t ns) {
	if (ns < 16) {
		return int(MAX(ns, int64_t(0)));
	}
	int power = 0;
	for (int64_t rest = ns >> 5; rest > 0; rest >>= 1) {
		power++;
	}
	return MIN(int(BUCKETS) - 1, (power + 1) * 16 + int((ns >> power) & 15));
}

double NeonPerf::get_middle(int bucket) {
	if (bucket < 16) {
		return bucket;
	}
	const int power = bucket / 16 - 1;
	return (16.0 + bucket % 16 + 0.5) * double(int64_t(1) << power);
}

int64_t NeonPerf::get_scopes_of(const Node &node) {
	return node.of_tick ? s.ticks[s.level[node.zone]] : s.frames[s.level[node.zone]];
}

// Ticks or frames in which a place was not visited count as none.
double NeonPerf::get_percentile(int place, double share, int64_t scopes) {
	const int64_t wanted = MAX(int64_t(1), int64_t(double(scopes) * share + 0.999999));
	int64_t seen = scopes - s.place[place].hits;
	if (seen >= wanted) {
		return 0.0;
	}
	for (int i = 0; i < BUCKETS; i++) {
		seen += s.histogram[place][i];
		if (seen >= wanted) {
			return MIN(get_middle(i), double(s.place[place].worst_ns));
		}
	}
	return double(s.place[place].worst_ns);
}

// By place: [zone, parent, of a tick, scopes, total, calls, 95 %, 99 %, worst, questions by kind ...], times in microseconds.
Array NeonPerf::get_nodes() const {
	Array all;
	for (int i = 0; i < s.places; i++) {
		const Node &n = s.place[i];
		const int64_t scopes = get_scopes_of(n);
		Array row = Array::make(n.zone, n.parent, n.of_tick, scopes, double(n.total_ns) * 1e-3, n.calls, get_percentile(i, 0.95, scopes) * 1e-3,
				get_percentile(i, 0.99, scopes) * 1e-3, double(n.worst_ns) * 1e-3);
		for (int64_t asked : n.asked) {
			row.push_back(asked);
		}
		all.push_back(row);
	}
	return all;
}

// Ticks by Level, then frames by Level.
PackedInt64Array NeonPerf::get_scopes() const {
	PackedInt64Array all;
	for (int64_t count : s.ticks) {
		all.push_back(count);
	}
	for (int64_t count : s.frames) {
		all.push_back(count);
	}
	return all;
}

// Sum and most in one tick or frame, by counter.
PackedFloat64Array NeonPerf::get_counters() const {
	PackedFloat64Array all;
	for (int i = 0; i < s.counters; i++) {
		all.push_back(double(s.counter_total[i]));
		all.push_back(double(s.counter_worst[i]));
	}
	return all;
}

// Since the last call: ticks by Level, frames by Level, then sum and peak of every place in microseconds.
PackedFloat64Array NeonPerf::take_live() {
	PackedFloat64Array all;
	all.resize(8 + s.places * 2);
	double *to = all.ptrw();
	for (int i = 0; i < 4; i++) {
		to[i] = double(s.live_ticks[i]);
		to[4 + i] = double(s.live_frames[i]);
		s.live_ticks[i] = 0;
		s.live_frames[i] = 0;
	}
	for (int i = 0; i < s.places; i++) {
		to[8 + i * 2] = double(s.place[i].live_ns) * 1e-3;
		to[9 + i * 2] = double(s.place[i].live_peak) * 1e-3;
		s.place[i].live_ns = 0;
		s.place[i].live_peak = 0;
	}
	return all;
}

// How many zones were opened from C++, from scripts, and how many marks were set.
PackedFloat64Array NeonPerf::get_costs() const {
	return PackedFloat64Array({ double(s.native_zones), double(s.script_zones), double(s.marks) });
}

// What an empty zone in C++ takes. Not while something is recorded.
double NeonPerf::measure_zone_ns() const {
	ERR_FAIL_COND_V(s.running || s.zones == 0, 0.0);
	const int ROUNDS = 7;
	const int COUNT = 4000;
	double best = INFINITY;
	clear_places();
	open(ZONE_FRAME, 0, read_clock());
	for (int round = 0; round < ROUNDS; round++) {
		const int64_t began = read_clock();
		for (int i = 0; i < COUNT; i++) {
			NeonZone zone(ZONE_MOVE, true);
		}
		best = MIN(best, double(read_clock() - began) / COUNT);
	}
	clear_places();
	return best;
}
