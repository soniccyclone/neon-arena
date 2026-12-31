#include "neon_perf.h"

#include "neon_metrics.h"
#include "neon_perf_tally.h"

#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>
#include <condition_variable>
#include <fstream>
#include <cstdlib>
#include <memory>
#include <mutex>
#include <thread>
#ifdef __linux__
#include <dirent.h>
#include <pthread.h>
#endif

using namespace godot;

namespace {
// How often the helper looks. The ring has room for many times that.
const auto NAP = std::chrono::milliseconds(4);
// Records in one go, about half a millisecond: a report never waits longer for the lock.
const uint32_t BATCH = 8192;
// Frames for the strip on the screen.
const uint32_t SHOWN_ROOM = 512;
// What the bars show is gathered over at least so long.
const int64_t LIVE_NS = 150000000;

struct ShownFrame {
	float ms[NeonPerfTally::CHANNELS];
};

struct Live {
	int places = 0;
	double told[8 + NeonPerfTally::MAX_NODES * 2] = {};
	int32_t node[NeonPerfTally::MAX_NODES][3] = {}; // Zone, parent, of a tick.
};

struct Helper {
	std::thread thread;
	std::mutex sleeping;
	std::condition_variable wake;
	bool quit = false;
};

NeonPerfPlan plan;
std::mutex lock; // Whoever has it takes the records out of the ring, and reads `tally`.
std::unique_ptr<NeonPerfTally> tally;
Helper *helper = nullptr;
std::atomic<int64_t> helper_ns{ 0 };
std::atomic<bool> held{ false };

// From the helper to the display. The frames in a ring; the bars in three buffers: one for each side, and the one between them, which has DIRTY while it is new.
const int DIRTY = 4;
std::atomic<bool> shown{ false };
ShownFrame shown_frames[SHOWN_ROOM];
std::atomic<uint32_t> shown_head{ 0 };
std::atomic<uint32_t> shown_tail{ 0 };
Live live[3];
std::atomic<int> live_between{ 1 };
int live_written = 0;
int live_read = 2;
int64_t live_began = 0;

// Once a frame has ended.
void show_frame(int64_t now) {
	const uint32_t head = shown_head.load(std::memory_order_relaxed);
	if (tally->frame_counted_last && head - shown_tail.load(std::memory_order_acquire) < SHOWN_ROOM) {
		std::copy(tally->values, tally->values + NeonPerfTally::CHANNELS, shown_frames[head % SHOWN_ROOM].ms);
		shown_head.store(head + 1, std::memory_order_release);
	}
	// What nobody has picked up yet stays, and this goes on: then no peak is lost.
	if (now - live_began < LIVE_NS || (live_between.load(std::memory_order_relaxed) & DIRTY)) {
		return;
	}
	live_began = now;
	Live &to = live[live_written];
	to.places = tally->places;
	for (int i = 0; i < 4; i++) {
		to.told[i] = double(tally->live_ticks[i]);
		to.told[4 + i] = double(tally->live_frames[i]);
		tally->live_ticks[i] = 0;
		tally->live_frames[i] = 0;
	}
	for (int i = 0; i < tally->places; i++) {
		NeonPerfTally::Node &n = tally->place[i];
		to.told[8 + i * 2] = double(n.live_ns) * 1e-3;
		to.told[9 + i * 2] = double(n.live_peak) * 1e-3;
		n.live_ns = 0;
		n.live_peak = 0;
		to.node[i][0] = n.zone;
		to.node[i][1] = n.parent;
		to.node[i][2] = n.of_tick;
	}
	live_written = live_between.exchange(live_written | DIRTY, std::memory_order_acq_rel) & 3;
}

// With the lock. Whether there may be more.
bool take_out(uint32_t most) {
	if (tally == nullptr || NeonPerfFeed::ring == nullptr) {
		return false;
	}
	uint32_t at = NeonPerfFeed::tail.load(std::memory_order_relaxed);
	const uint32_t head = NeonPerfFeed::head.load(std::memory_order_acquire);
	const uint32_t end = at + std::min(head - at, most);
	for (; at != end; at++) {
		const NeonPerfRecord &record = NeonPerfFeed::ring[at & (NeonPerfFeed::ROOM - 1)];
		tally->take(record);
		if (record.kind == NeonPerfFeed::END_FRAME && shown.load(std::memory_order_relaxed)) {
			show_frame(record.at);
		}
	}
	NeonPerfFeed::tail.store(end, std::memory_order_release);
	return end != head;
}

// --- The machine, as Linux tells it. Asking the kernel takes a moment, so the helper does it. ---

#ifdef __linux__
std::string read_line(const std::string &path) {
	std::ifstream file(path);
	std::string line;
	std::getline(file, line);
	return line;
}

// How fast the core runs that the game's thread is on, GHz. 0 where the system does not say.
double read_ghz() {
	// Field 39, counted from behind the program's name, which may have spaces in it.
	std::string line = read_line("/proc/self/stat");
	size_t at = line.rfind(") ");
	for (int i = 0; i < 37 && at != std::string::npos; i++) {
		at = line.find(' ', at + 1);
	}
	if (at == std::string::npos) {
		return 0.0;
	}
	const std::string core = std::to_string(atoi(line.c_str() + at));
	return atof(read_line("/sys/devices/system/cpu/cpu" + core + "/cpufreq/scaling_cur_freq").c_str()) * 1e-6;
}

// 1: on mains, 0: on battery, -1: no battery. The same as `PerfHardware.read_plugged`.
int read_plugged() {
	const std::string folder = "/sys/class/power_supply/";
	bool mains = false;
	bool battery = false;
	if (DIR *all = opendir(folder.c_str())) {
		while (const dirent *supply = readdir(all)) {
			const std::string path = folder + supply->d_name;
			if (supply->d_name[0] == '.') {
				continue;
			}
			if (read_line(path + "/type") == "Battery") {
				battery = battery || read_line(path + "/scope") != "Device"; // Not that of a mouse.
			} else if (read_line(path + "/online") == "1") {
				mains = true;
			}
		}
		closedir(all);
	}
	return battery ? int(mains) : -1;
}
#else
double read_ghz() {
	return 0.0;
}

int read_plugged() {
	return -1;
}
#endif

void help(Helper *self) {
#ifdef __linux__
	pthread_setname_np(pthread_self(), "neon-perf");
#endif
	double next_look = 0.0;
	while (true) {
		bool more = false;
		bool look = false;
		bool look_at_power = false;
		if (!held.load(std::memory_order_relaxed)) {
			const std::lock_guard<std::mutex> ours(lock);
			more = take_out(BATCH);
			look = tally->recorded_frames > 0 && tally->recorded_sec >= next_look;
			look_at_power = look && tally->wants_plugged();
			if (look) {
				next_look = tally->recorded_sec + 1.0;
			}
		}
		if (look) {
			const double ghz = read_ghz();
			const int plugged = look_at_power ? read_plugged() : 0;
			const std::lock_guard<std::mutex> ours(lock);
			tally->add_clock(ghz);
			if (look_at_power) {
				tally->add_plugged(plugged);
			}
		}
		helper_ns.store(neon_read_thread_clock(true), std::memory_order_relaxed);
		std::unique_lock<std::mutex> nap(self->sleeping);
		if (self->quit) {
			return;
		}
		if (!more) {
			self->wake.wait_for(nap, NAP);
		}
	}
}

// Takes the lock and everything out that the game's thread has written until now.
class Reader {
public:
	Reader() :
			ours(lock) {
		if (!held.load()) {
			take_out(UINT32_MAX);
		}
	}
	explicit operator bool() const { return tally != nullptr; }

private:
	const std::lock_guard<std::mutex> ours;
};

void stop_helper() {
	NeonPerfFeed::close();
	if (helper == nullptr) {
		return;
	}
	{
		const std::lock_guard<std::mutex> nap(helper->sleeping);
		helper->quit = true;
	}
	helper->wake.notify_all();
	helper->thread.join();
	delete helper;
	helper = nullptr;
	const Reader rest;
}

PackedByteArray to_bytes(const std::string &text) {
	PackedByteArray bytes;
	bytes.resize(int64_t(text.size()));
	std::copy(text.begin(), text.end(), bytes.ptrw());
	return bytes;
}

template <typename T>
PackedFloat64Array to_floats(const T *from, int64_t size) {
	PackedFloat64Array all;
	all.resize(size);
	std::copy(from, from + size, all.ptrw());
	return all;
}

template <typename T>
PackedInt32Array to_ints(const T *from, int64_t size) {
	PackedInt32Array all;
	all.resize(size);
	std::copy(from, from + size, all.ptrw());
	return all;
}
} // namespace

void NeonPerf::_bind_methods() {
	ClassDB::bind_static_method("NeonPerf", D_METHOD("get_own_zones"), &NeonPerf::get_own_zones);
	ClassDB::bind_method(D_METHOD("setup", "names", "levels", "kinds", "channels", "counter_is_tick"), &NeonPerf::setup);
	ClassDB::bind_method(D_METHOD("start"), &NeonPerf::start);
	ClassDB::bind_method(D_METHOD("stop"), &NeonPerf::stop);
	ClassDB::bind_method(D_METHOD("is_helping"), &NeonPerf::is_helping);
	ClassDB::bind_method(D_METHOD("enter", "zone"), &NeonPerf::enter);
	ClassDB::bind_method(D_METHOD("enter_for", "zone", "who"), &NeonPerf::enter_for);
	ClassDB::bind_method(D_METHOD("leave"), &NeonPerf::leave);
	ClassDB::bind_method(D_METHOD("ask", "zone"), &NeonPerf::ask);
	ClassDB::bind_method(D_METHOD("count", "counter", "amount"), &NeonPerf::count);
	ClassDB::bind_method(D_METHOD("cut", "depth", "zone"), &NeonPerf::cut);
	ClassDB::bind_method(D_METHOD("begin_tick", "zone", "number"), &NeonPerf::begin_tick);
	ClassDB::bind_method(D_METHOD("end_frame", "drop"), &NeonPerf::end_frame);
	ClassDB::bind_method(D_METHOD("put", "parent_zone", "zone", "usec"), &NeonPerf::put);
	ClassDB::bind_method(D_METHOD("set_sampled", "on", "deep", "asks"), &NeonPerf::set_sampled);
	ClassDB::bind_method(D_METHOD("tell", "what", "value"), &NeonPerf::tell);
	ClassDB::bind_method(D_METHOD("note", "event"), &NeonPerf::note);
	ClassDB::bind_method(D_METHOD("clear_stats"), &NeonPerf::clear_stats);
	ClassDB::bind_method(D_METHOD("get_now"), &NeonPerf::get_now);
	ClassDB::bind_method(D_METHOD("get_clock_reads"), &NeonPerf::get_clock_reads);
	ClassDB::bind_method(D_METHOD("get_dropped"), &NeonPerf::get_dropped);
	ClassDB::bind_method(D_METHOD("set_shown", "shown"), &NeonPerf::set_shown);
	ClassDB::bind_method(D_METHOD("take_frames"), &NeonPerf::take_frames);
	ClassDB::bind_method(D_METHOD("take_live"), &NeonPerf::take_live);
	ClassDB::bind_method(D_METHOD("get_nodes"), &NeonPerf::get_nodes);
	ClassDB::bind_method(D_METHOD("get_scopes"), &NeonPerf::get_scopes);
	ClassDB::bind_method(D_METHOD("get_counters"), &NeonPerf::get_counters);
	ClassDB::bind_method(D_METHOD("get_match"), &NeonPerf::get_match);
	ClassDB::bind_method(D_METHOD("get_sums"), &NeonPerf::get_sums);
	ClassDB::bind_method(D_METHOD("get_slow"), &NeonPerf::get_slow);
	ClassDB::bind_method(D_METHOD("make_trace", "which", "marks", "marks_at"), &NeonPerf::make_trace);
	ClassDB::bind_method(D_METHOD("get_trace_size"), &NeonPerf::get_trace_size);
	ClassDB::bind_method(D_METHOD("make_table"), &NeonPerf::make_table);
	ClassDB::bind_method(D_METHOD("measure_zone_ns"), &NeonPerf::measure_zone_ns);
	ClassDB::bind_method(D_METHOD("set_clock", "ns"), &NeonPerf::set_clock);
	ClassDB::bind_method(D_METHOD("set_held", "held"), &NeonPerf::set_held);
	ClassDB::bind_method(D_METHOD("get_room"), &NeonPerf::get_room);
	ClassDB::bind_method(D_METHOD("add_clock", "ghz"), &NeonPerf::add_clock);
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
	ERR_FAIL_COND(p_names.size() > NeonPerfPlan::MAX_ZONES || p_levels.size() != p_names.size() || p_kinds.size() != p_names.size() || p_channels.size() != p_names.size());
	ERR_FAIL_COND(p_counter_is_tick.size() > NeonPerfPlan::MAX_COUNTERS);
	stop();
	plan = NeonPerfPlan();
	for (const String &name : p_names) {
		plan.names.push_back(name.utf8().get_data());
	}
	plan.zones = int(p_names.size());
	plan.counters = int(p_counter_is_tick.size());
	for (int i = 0; i < plan.zones; i++) {
		plan.level[i] = p_levels[i];
		plan.kind[i] = p_kinds[i];
		plan.channel[i] = p_channels[i] < NeonPerfTally::CHANNELS ? p_channels[i] : -1;
	}
	for (int i = 0; i < plan.counters; i++) {
		plan.counter_is_tick[i] = p_counter_is_tick[i] != 0;
	}
}

// --- From start to stop ---------------------------------------------------------------------------

void NeonPerf::start() {
	stop();
	NeonPerfFeed::open();
	tally = std::make_unique<NeonPerfTally>(plan, NeonPerfFeed::origin);
	shown_head.store(0);
	shown_tail.store(0);
	live_between.store(1);
	live_written = 0;
	live_read = 2;
	live_began = NeonPerfFeed::origin;
	helper_ns.store(0);
	helper = new Helper;
	helper->thread = std::thread(help, helper);
}

// The numbers stay until the next start.
void NeonPerf::stop() {
	stop_helper();
}

void NeonPerf::shut_down() {
	stop_helper();
	tally.reset();
	NeonPerfFeed::shut_down();
}

bool NeonPerf::is_helping() const {
	return helper != nullptr;
}

// --- The game's thread ----------------------------------------------------------------------------

void NeonPerf::enter(int64_t zone) {
	NeonPerfFeed::enter(int(zone));
}

void NeonPerf::enter_for(int64_t zone, int64_t who) {
	NeonPerfFeed::enter(int(zone), int(who));
}

void NeonPerf::leave() {
	NeonPerfFeed::leave();
}

void NeonPerf::ask(int64_t zone) {
	NeonPerfFeed::ask(int(zone));
}

void NeonPerf::count(int64_t counter, int64_t amount) {
	NeonPerfFeed::count(int(counter), amount);
}

void NeonPerf::cut(int64_t p_depth, int64_t zone) {
	NeonPerfFeed::mark(int(p_depth), int(zone));
}

void NeonPerf::begin_tick(int64_t zone, int64_t number) {
	NeonPerfFeed::begin_tick(int(zone), uint32_t(number));
}

void NeonPerf::end_frame(bool drop) {
	NeonPerfFeed::end_frame(drop ? NeonPerfFeed::DROP : 0);
}

// Time that somebody else measured, as a part of a mark of the frame. The marks themselves do not grow by it.
void NeonPerf::put(int64_t parent_zone, int64_t zone, double usec) {
	NeonPerfFeed::put(int(parent_zone), int(zone), int64_t(usec * 1000.0));
}

void NeonPerf::set_sampled(bool p_on, bool p_deep, bool p_asks) {
	NeonPerfFeed::set_sampled(p_on, p_deep, p_asks);
}

void NeonPerf::tell(int64_t what, double value) {
	ERR_FAIL_INDEX(what, NeonPerfFeed::TOLD);
	NeonPerfFeed::tell(int(what), value);
}

void NeonPerf::note(int64_t event) {
	NeonPerfFeed::event(int(event));
}

void NeonPerf::clear_stats() {
	NeonPerfFeed::clear_stats();
}

double NeonPerf::get_now() const {
	return double(NeonPerfFeed::read_clock() - NeonPerfFeed::origin) * 1e-3;
}

// Since the game began.
int64_t NeonPerf::get_clock_reads() const {
	return NeonPerfFeed::clock_reads;
}

// Records for which there was no room since `start`.
int64_t NeonPerf::get_dropped() const {
	return NeonPerfFeed::dropped;
}

void NeonPerf::set_shown(bool p_shown) {
	if (p_shown && !shown.load()) { // What is left from the last time is old.
		take_frames();
		take_live();
	}
	shown.store(p_shown);
}

PackedFloat64Array NeonPerf::take_frames() {
	const uint32_t head = shown_head.load(std::memory_order_acquire);
	uint32_t at = shown_tail.load(std::memory_order_relaxed);
	PackedFloat64Array all;
	all.resize(int64_t(head - at) * NeonPerfTally::CHANNELS);
	double *to = all.ptrw();
	for (; at != head; at++) {
		const ShownFrame &frame = shown_frames[at % SHOWN_ROOM];
		to = std::copy(frame.ms, frame.ms + NeonPerfTally::CHANNELS, to);
	}
	shown_tail.store(head, std::memory_order_release);
	return all;
}

// Sums: ticks by Level, frames by Level, then sum and peak of every place in microseconds. Places: zone, parent and whether it is of a tick, one after the other.
Array NeonPerf::take_live() {
	if (!(live_between.load(std::memory_order_acquire) & DIRTY)) {
		return Array();
	}
	live_read = live_between.exchange(live_read, std::memory_order_acq_rel) & 3;
	const Live &from = live[live_read];
	return Array::make(to_floats(from.told, 8 + from.places * 2), to_ints(&from.node[0][0], from.places * 3));
}

// --- Reports --------------------------------------------------------------------------------------

// By place: [zone, parent, of a tick, scopes, total, calls, 95 %, 99 %, worst, questions by kind ...], times in microseconds.
Array NeonPerf::get_nodes() {
	Array all;
	const Reader reader;
	for (int i = 0; reader && i < tally->places; i++) {
		const NeonPerfTally::Node &n = tally->place[i];
		const int64_t scopes = tally->get_scopes_of(n);
		Array row = Array::make(n.zone, n.parent, n.of_tick, scopes, double(n.total_ns) * 1e-3, n.calls, tally->get_percentile(i, 0.95, scopes) * 1e-3,
				tally->get_percentile(i, 0.99, scopes) * 1e-3, double(n.worst_ns) * 1e-3);
		for (int64_t asked : n.asked) {
			row.push_back(asked);
		}
		all.push_back(row);
	}
	return all;
}

// Ticks by Level, then frames by Level.
PackedInt64Array NeonPerf::get_scopes() {
	PackedInt64Array all;
	all.resize(8);
	all.fill(0);
	const Reader reader;
	for (int i = 0; reader && i < 4; i++) {
		all[i] = tally->ticks[i];
		all[4 + i] = tally->frames[i];
	}
	return all;
}

// Sum and most in one tick or frame, by counter.
PackedFloat64Array NeonPerf::get_counters() {
	PackedFloat64Array all;
	all.resize(plan.counters * 2);
	all.fill(0.0);
	const Reader reader;
	for (int i = 0; reader && i < plan.counters; i++) {
		all[i * 2] = tally->counter_total[i];
		all[i * 2 + 1] = tally->counter_worst[i];
	}
	return all;
}

// The numbers of all frames, in the tables that `PerfRecorder` turns into a report.
Dictionary NeonPerf::get_match() {
	Dictionary told;
	const Reader reader;
	if (!reader) {
		return told;
	}
	const NeonPerfTally &t = *tally;
	Array banks;
	Array moments;
	for (int i = 0; i < 2; i++) {
		const NeonPerfTally::Stats &stats = t.banks[i];
		banks.push_back(Array::make(stats.frames, to_ints(stats.counts, NeonPerfTally::CHANNELS * NeonPerfTally::STAT_BUCKETS), to_floats(stats.sums, NeonPerfTally::CHANNELS),
				to_floats(stats.worst, NeonPerfTally::CHANNELS)));
		moments.push_back(to_floats(t.moments[i], NeonPerfTally::KEPT[i] * NeonPerfTally::MOMENT_FIELDS));
	}
	told["banks"] = banks;
	told["moments"] = moments;
	told["recorded_sec"] = t.recorded_sec;
	told["recorded_frames"] = t.recorded_frames;
	told["paused_frames"] = t.paused_frames;
	told["unfocused_frames"] = t.unfocused_frames;
	told["unwatched_frames"] = t.unwatched_frames;
	told["drawn_frames"] = t.drawn_frames;
	told["max_step_hits"] = t.max_step_hits;
	told["step_counts"] = to_ints(t.step_counts, NeonPerfTally::MAX_STEPS + 1);
	told["tick_counts"] = to_ints(t.tick_counts, 2);
	told["slices"] = to_floats(t.slices, NeonPerfTally::MAX_SLICES * NeonPerfTally::SLICE_FIELDS);
	told["load_frames"] = to_ints(t.load_frames, NeonPerfTally::LOAD_ROWS);
	told["load_sums"] = to_floats(t.load_sums, NeonPerfTally::LOAD_ROWS * 3);
	told["view_sums"] = to_floats(t.view_sums, 3);
	told["view_peaks"] = to_floats(t.view_peaks, 3);
	told["clock"] = to_floats(t.clock, 3);
	told["clock_samples"] = t.clock_samples;
	told["plugged"] = to_ints(t.plugged.data(), int64_t(t.plugged.size()));
	told["records"] = t.taken;
	told["dropped"] = NeonPerfFeed::dropped;
	told["gaps"] = t.gaps;
	told["helper_sec"] = double(helper_ns.load()) * 1e-9;
	return told;
}

// Milliseconds of all frames by channel, then their draw calls, then how many frames.
PackedFloat64Array NeonPerf::get_sums() {
	const Reader reader;
	if (!reader) {
		return PackedFloat64Array();
	}
	PackedFloat64Array all = to_floats(tally->sums, NeonPerfTally::CHANNELS + 1);
	all.push_back(double(tally->recorded_frames));
	return all;
}

TypedArray<Dictionary> NeonPerf::get_slow() {
	TypedArray<Dictionary> all;
	const Reader reader;
	if (!reader) {
		return all;
	}
	for (const NeonPerfTally::Slow &kept : tally->slow) {
		Dictionary one;
		one["number"] = kept.number;
		one["worst_tick_ms"] = kept.worst_tick_ms;
		one["at"] = kept.at;
		one["gpu"] = kept.gpu;
		one["draw_calls"] = kept.draw_calls;
		one["bits"] = kept.events;
		one["tick"] = kept.tick;
		one["steps"] = kept.steps;
		Array frames;
		for (const NeonPerfTally::Frame &f : kept.frames) {
			const size_t places = size_t(tally->places);
			std::vector<int64_t> ns(places, 0);
			std::vector<int64_t> calls(places, 0);
			std::vector<int64_t> longest(places, 0);
			std::vector<int64_t> of(places, 0);
			for (int64_t i = f.first; i < f.end; i++) {
				const NeonPerfTally::Span &span = kept.spans[i];
				ns[span.node] += span.lasted;
				calls[span.node]++;
				if (span.lasted >= longest[span.node]) {
					longest[span.node] = span.lasted;
					of[span.node] = span.who;
				}
			}
			Array rows;
			for (size_t i = 0; i < places; i++) {
				if (calls[i] > 0) {
					rows.push_back(Array::make(int64_t(i), double(ns[i]) * 1e-3, calls[i], double(longest[i]) * 1e-3, of[i]));
				}
			}
			Dictionary told;
			told["at"] = double(f.began - tally->origin) * 1e-9;
			told["ms"] = double(f.lasted) * 1e-6;
			told["ticks"] = f.ticks;
			told["places"] = rows;
			frames.push_back(told);
		}
		one["frames"] = frames;
		all.push_back(one);
	}
	return all;
}

// `which`: one of the kept slow frames, -2 for all of them, -1 for the trace. `marks` with the time of each by `get_now`.
PackedByteArray NeonPerf::make_trace(int64_t which, const PackedStringArray &marks, const PackedFloat64Array &marks_at) {
	ERR_FAIL_COND_V(marks.size() != marks_at.size(), PackedByteArray());
	std::vector<std::string> names;
	for (const String &name : marks) {
		names.push_back(name.utf8().get_data());
	}
	const std::vector<double> times(marks_at.ptr(), marks_at.ptr() + marks_at.size());
	const Reader reader;
	return reader ? to_bytes(tally->make_trace(int(which), names, times)) : PackedByteArray();
}

int64_t NeonPerf::get_trace_size() {
	const Reader reader;
	return reader ? int64_t(tally->trace.size()) : 0;
}

PackedByteArray NeonPerf::make_table() {
	const Reader reader;
	return reader ? to_bytes(tally->make_table()) : PackedByteArray();
}

// What an empty zone in C++ takes of the game's thread. Not while something is recorded.
double NeonPerf::measure_zone_ns() {
	ERR_FAIL_COND_V(NeonPerfFeed::running, 0.0);
	const int ROUNDS = 7;
	const int COUNT = 4000;
	static_assert(ROUNDS * COUNT * 2 < NeonPerfFeed::ROOM);
	double best = INFINITY;
	NeonPerfFeed::open();
	NeonPerfFeed::set_sampled(true, false, false);
	for (int round = 0; round < ROUNDS; round++) {
		const int64_t began = NeonPerfFeed::read_clock();
		for (int i = 0; i < COUNT; i++) {
			NEON_ZONE(ZONE_MOVE);
		}
		best = std::min(best, double(NeonPerfFeed::read_clock() - began) / COUNT);
	}
	NeonPerfFeed::close();
	NeonPerfFeed::head.store(NeonPerfFeed::tail.load()); // Nobody is to see them.
	return best;
}

// --- Tests ----------------------------------------------------------------------------------------

void NeonPerf::set_clock(int64_t ns) {
	NeonPerfFeed::fixed_clock = ns;
}

void NeonPerf::set_held(bool p_held) {
	held.store(p_held);
}

int64_t NeonPerf::get_room() const {
	return NeonPerfFeed::ROOM;
}

void NeonPerf::add_clock(double ghz) {
	const Reader reader;
	if (reader) {
		tally->add_clock(ghz);
	}
}
