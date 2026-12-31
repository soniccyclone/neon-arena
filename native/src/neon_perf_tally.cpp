#include "neon_perf_tally.h"

#include <algorithm>
#include <cmath>
#include <cstdio>

namespace {
// The first two zones of the table.
const int ZONE_FRAME = 0;
const int ZONE_TICK = 1;
// 48 MB.
const size_t MOST_CELLS = 4000000;

uint32_t to_32(int64_t ns) {
	return uint32_t(std::min(ns, int64_t(UINT32_MAX)));
}
} // namespace

NeonPerfTally::NeonPerfTally(const NeonPerfPlan &p_plan, int64_t p_origin) :
		plan(p_plan), origin(p_origin) {
	std::fill(event_ticks, event_ticks + EVENTS, int64_t(-1000));
	find(-1, ZONE_FRAME);
	frame_number = -1;
	begin_frame(origin);
}

void NeonPerfTally::take(const NeonPerfRecord &r) {
	taken++;
	switch (r.kind) {
		case NeonPerfFeed::ENTER:
			open(r.zone, int(r.value), r.at);
			break;
		case NeonPerfFeed::LEAVE:
			// Never a mark: whatever a script does wrong, the parts still make up the whole.
			if (depth > 0 && (stack[depth - 1] < 0 || plan.level[place[stack[depth - 1]].zone] != MARK)) {
				close(r.at);
			}
			break;
		case NeonPerfFeed::MARK:
			mark(r.depth, r.zone, r.at);
			break;
		case NeonPerfFeed::BEGIN_TICK:
			tick_number = r.value;
			mark(1, ZONE_TICK, r.at);
			open(r.zone, 0, r.at);
			break;
		case NeonPerfFeed::END_FRAME:
			end_frame(r.at, int(r.value));
			break;
		case NeonPerfFeed::ASK:
			ask(r);
			break;
		case NeonPerfFeed::COUNT:
			if (r.zone < plan.counters) {
				counter_open[r.zone] += r.value;
			}
			break;
		case NeonPerfFeed::PUT: {
			const int parent = find(0, int(r.value));
			const int at = parent < 0 ? -1 : find(parent, r.zone);
			if (at >= 0) {
				add(at, r.at);
			}
		} break;
		case NeonPerfFeed::SAMPLED:
			for (int i = 1; i < 4; i++) {
				timed[i] = r.value & (1 << (i - 1));
			}
			if (!is_in_tick()) {
				std::copy(timed, timed + 4, frame_timed);
			}
			break;
		case NeonPerfFeed::TELL: {
			double value;
			std::memcpy(&value, &r.at, sizeof(value));
			hear(r.zone, value);
		} break;
		case NeonPerfFeed::EVENT:
			if (r.zone < EVENTS) {
				event_ticks[r.zone] = tick_number + (is_in_tick() ? 0 : 1);
			}
			break;
		case NeonPerfFeed::CLEAR:
			clear_stats();
			break;
		case NeonPerfFeed::RESYNC:
			gaps++;
			forget_frame();
			begin_frame(r.at);
			break;
	}
}

// Forgets the sums and keeps the places: the opening of a match is over.
void NeonPerfTally::clear_stats() {
	std::fill(&histogram[0][0], &histogram[0][0] + MAX_NODES * BUCKETS, uint32_t(0));
	for (int i = 0; i < places; i++) {
		Node &n = place[i];
		n.total_ns = 0;
		n.calls = 0;
		n.worst_ns = 0;
		n.hits = 0;
		std::fill(n.asked, n.asked + KINDS, int64_t(0));
	}
	std::fill(counter_total, counter_total + MAX_COUNTERS, 0.0);
	std::fill(counter_worst, counter_worst + MAX_COUNTERS, 0.0);
	std::fill(ticks, ticks + 4, int64_t(0));
	std::fill(frames, frames + 4, int64_t(0));
}

void NeonPerfTally::hear(int what, double value) {
	if (what >= NeonPerfFeed::TOLD) {
		return;
	}
	const bool is_new = what == NeonPerfFeed::SWITCHES && int(value) != switches;
	told[what] = value;
	if (what == NeonPerfFeed::TRACE_FROM && recorded_frames == 0) {
		trace_from = value;
	} else if (is_new) {
		// By the console in the middle of a match: a trace from now on, or no more of it.
		if (((int(value) ^ switches) & TRACE) && recorded_frames > 0) {
			traced = false;
			tracing = false;
			trace_from = recorded_sec;
		}
		switches = int(value);
	}
}

// --- Zones ----------------------------------------------------------------------------------------

// The place of `zone` under `parent`, made if it is new. -1: no room.
int NeonPerfTally::find(int parent, int zone) {
	if (zone >= plan.zones && zone > ZONE_TICK) {
		return -1;
	}
	if (parent >= 0 && child[parent][zone] != 0) {
		return child[parent][zone];
	}
	if (places >= MAX_NODES) {
		return -1;
	}
	const int at = places++;
	Node &n = place[at];
	n.zone = zone;
	n.parent = parent;
	n.of_tick = zone == ZONE_TICK || (parent >= 0 && place[parent].of_tick);
	if (parent >= 0) {
		child[parent][zone] = uint16_t(at);
	}
	return at;
}

inline void NeonPerfTally::open(int zone, int p_who, int64_t now) {
	if (depth >= MAX_DEPTH) {
		return;
	}
	const int parent = depth == 0 ? -1 : stack[depth - 1];
	stack[depth] = depth == 0 ? 0 : parent < 0 ? -1 : find(parent, zone);
	began[depth] = now;
	who[depth] = p_who != 0 || depth == 0 ? p_who : who[depth - 1];
	depth++;
}

// Adds to a place what it took in the tick or frame that runs.
inline void NeonPerfTally::add(int at, int64_t ns) {
	Node &n = place[at];
	if (n.open_calls == 0) {
		const int list = n.of_tick ? 1 : 0;
		touched[list][touched_count[list]++] = at;
	}
	n.open_calls++;
	n.open_ns += ns;
}

inline void NeonPerfTally::close(int64_t now) {
	depth--;
	const int at = stack[depth];
	if (at < 0) {
		return;
	}
	const int64_t lasted = now - began[depth];
	add(at, lasted);
	if (switches & (SLOW | TRACE)) {
		const Span span = { began[depth], to_32(lasted), uint16_t(at), uint16_t(who[depth]) };
		ring[written++ & (RING - 1)] = span;
		if (tracing) {
			if (trace.size() < size_t(told[NeonPerfFeed::TRACE_MOST])) {
				trace.push_back(span);
			} else {
				trace_full = true;
			}
		}
	}
	if (place[at].zone == ZONE_TICK) {
		settle(true);
		settle_counters(true);
		for (int i = 0; i < 4; i++) {
			ticks[i] += int(timed[i]);
			live_ticks[i] += int(timed[i]);
		}
		frame_ticks++;
		frame_worst_tick = std::max(frame_worst_tick, lasted);
	}
}

// One look at the clock ends whatever is open below `p_depth` and begins `zone` there: between two marks nothing is lost.
void NeonPerfTally::mark(int p_depth, int zone, int64_t now) {
	if (depth < p_depth) {
		return;
	}
	while (depth > p_depth) {
		close(now);
	}
	open(zone, 0, now);
}

void NeonPerfTally::ask(const NeonPerfRecord &r) {
	if (depth == 0 || r.zone >= plan.zones || plan.kind[r.zone] == 0) {
		return;
	}
	const int at = stack[depth - 1];
	const int kind = plan.kind[r.zone] - 1;
	const bool of_tick = at >= 0 && place[at].of_tick;
	// The first counters are the questions of a tick by kind, the next ones those of the rest of a frame.
	counter_open[of_tick ? kind : KINDS + kind]++;
	if (at >= 0) {
		place[at].asked[kind]++;
	}
	if (r.value) {
		open(r.zone, 0, r.at);
	}
}

bool NeonPerfTally::is_in_tick() const {
	return depth >= 2 && stack[1] >= 0 && place[stack[1]].zone == ZONE_TICK;
}

// What the places took in this tick or frame goes into their sums.
void NeonPerfTally::settle(bool of_tick) {
	const int list = of_tick ? 1 : 0;
	for (int i = 0; i < touched_count[list]; i++) {
		const int at = touched[list][i];
		Node &n = place[at];
		n.total_ns += n.open_ns;
		n.calls += n.open_calls;
		n.worst_ns = std::max(n.worst_ns, n.open_ns);
		n.hits++;
		n.live_ns += n.open_ns;
		n.live_peak = std::max(n.live_peak, n.open_ns);
		histogram[at][get_bucket(n.open_ns)]++;
		const int channel = plan.channel[n.zone];
		if (channel >= 0) {
			channel_ms[channel] += double(n.open_ns) * 1e-6;
		}
		if ((switches & TABLE) && table.size() < MOST_CELLS) {
			table.push_back({ uint32_t(frame_number), to_32(n.open_ns), uint16_t(at), uint16_t(std::min(n.open_calls, 65535)) });
		}
		n.open_ns = 0;
		n.open_calls = 0;
	}
	touched_count[list] = 0;
}

void NeonPerfTally::settle_counters(bool of_tick) {
	for (int i = 0; i < plan.counters; i++) {
		if (plan.counter_is_tick[i] == of_tick) {
			counter_total[i] += double(counter_open[i]);
			counter_worst[i] = std::max(counter_worst[i], double(counter_open[i]));
			counter_open[i] = 0;
		}
	}
}

// --- Frames ---------------------------------------------------------------------------------------

// Records are missing: what is open can not be added up.
void NeonPerfTally::forget_frame() {
	depth = 0;
	for (int list = 0; list < 2; list++) {
		for (int i = 0; i < touched_count[list]; i++) {
			place[touched[list][i]].open_ns = 0;
			place[touched[list][i]].open_calls = 0;
		}
		touched_count[list] = 0;
	}
	std::fill(counter_open, counter_open + MAX_COUNTERS, int64_t(0));
	std::fill(channel_ms, channel_ms + CHANNELS, 0.0);
	Frame &f = frame[frame_number & (FRAMES - 1)];
	f.lasted = 0;
	f.end = written;
	f.ticks = frame_ticks;
}

void NeonPerfTally::begin_frame(int64_t now) {
	frame_ticks = 0;
	frame_worst_tick = 0;
	frame_number++;
	Frame &f = frame[frame_number & (FRAMES - 1)];
	f = Frame();
	f.began = now;
	f.first = written;
	open(ZONE_FRAME, 0, now);
}

// Ends the frame and begins the next one with the same look at the clock.
void NeonPerfTally::end_frame(int64_t now, int flags) {
	while (depth > 0) {
		close(now);
	}
	Frame &f = frame[frame_number & (FRAMES - 1)];
	f.lasted = now - f.began;
	f.end = written;
	f.ticks = frame_ticks;
	frame_counted_last = !(flags & NeonPerfFeed::DROP);
	if (flags & NeonPerfFeed::PAUSED) {
		paused_frames++;
	}
	if (!frame_counted_last) {
		// Its ticks have been counted; there are none while the game is paused.
		for (int i = 0; i < touched_count[0]; i++) {
			Node &n = place[touched[0][i]];
			n.open_ns = 0;
			n.open_calls = 0;
		}
		touched_count[0] = 0;
	} else {
		settle(false);
		settle_counters(false);
		for (int i = 0; i < 4; i++) {
			frames[i] += int(frame_timed[i]);
			live_frames[i] += int(frame_timed[i]);
		}
		std::copy(channel_ms, channel_ms + CHANNELS, values);
		if (flags & NeonPerfFeed::DRAWN) {
			drawn_frames++;
		}
		const double frame_limit = told[NeonPerfFeed::SLOW_FRAME_MS];
		const double tick_limit = told[NeonPerfFeed::SLOW_TICK_MS];
		int kept = -1;
		if ((switches & SLOW) && ((frame_limit > 0.0 && double(f.lasted) * 1e-6 > frame_limit) || (tick_limit > 0.0 && double(frame_worst_tick) * 1e-6 > tick_limit))) {
			kept = keep_slow();
		}
		record_frame(recorded_sec < OPENING_SEC ? 0 : 1);
		if (kept >= 0) {
			Slow &one = slow[kept];
			one.at = recorded_sec;
			one.gpu = values[GPU];
			one.draw_calls = told[NeonPerfFeed::DRAW_CALLS];
			one.events = get_events();
			one.tick = tick_number + 1;
			one.steps = frame_ticks;
		}
		follow_trace();
	}
	std::fill(channel_ms, channel_ms + CHANNELS, 0.0);
	begin_frame(now);
}

void NeonPerfTally::record_frame(int bank) {
	if (bank == 1 && banks[1].frames == 0) {
		clear_stats(); // The zones, too, are those of the match after its opening.
	}
	values[DRAW_SETUP] = told[NeonPerfFeed::SETUP_MS];
	values[DRAW_CPU] = told[NeonPerfFeed::DRIVER_MS];
	values[GPU] = told[NeonPerfFeed::GPU_MS];
	const double ms = values[FRAME];
	const double calls = told[NeonPerfFeed::DRAW_CALLS];
	Stats &stats = banks[bank];
	stats.frames++;
	for (int i = 0; i < CHANNELS; i++) {
		sums[i] += values[i];
		stats.sums[i] += values[i];
		stats.worst[i] = std::max(stats.worst[i], values[i]);
		const int bucket = values[i] < 50.0 ? int(values[i] * 20.0) : int(std::min(FINE_BUCKETS + std::floor(values[i] - 50.0), STAT_BUCKETS - 1.0));
		stats.counts[i * STAT_BUCKETS + std::max(bucket, 0)]++;
	}
	sums[CHANNELS] += calls;
	recorded_frames++;
	step_counts[std::min(frame_ticks, int(MAX_STEPS))]++;
	tick_counts[bank] += frame_ticks;
	max_step_hits += int(told[NeonPerfFeed::MAX_STEPS] > 0.0 && frame_ticks >= int(told[NeonPerfFeed::MAX_STEPS]));
	unfocused_frames += int(told[NeonPerfFeed::FOCUSED] == 0.0);
	unwatched_frames += int(told[NeonPerfFeed::UNWATCHED] != 0.0);

	for (int i = 0; i < 3; i++) {
		const double seen = told[NeonPerfFeed::DRAW_CALLS + i];
		view_sums[i] += seen;
		view_peaks[i] = std::max(view_peaks[i], seen);
	}
	const int row = std::min(int(calls) / LOAD_STEP, LOAD_ROWS - 1);
	load_frames[row]++;
	load_sums[row * 3] += ms;
	load_sums[row * 3 + 1] += values[DRAW_SETUP] + values[DRAW_CPU];
	load_sums[row * 3 + 2] += values[GPU];

	const int slice = int(recorded_sec / SLICE_SEC);
	if (slice < MAX_SLICES) {
		double *to = slices + slice * SLICE_FIELDS;
		to[0] += 1.0;
		to[1] += ms;
		to[2] = std::max(to[2], ms);
		to[3] += values[OWN_SCRIPTS] + values[OTHER_SCRIPTS] + values[DEFERRED];
		to[4] += values[PHYSICS];
		to[5] += values[DRAW];
		to[6] += values[GPU];
		to[7] += calls;
	}
	if (ms > shortest_kept[bank]) {
		keep_moment(bank);
	}
	recorded_sec += ms * 0.001;
}

// Takes the place of the shortest of the frames kept.
void NeonPerfTally::keep_moment(int bank) {
	double *all = moments[bank];
	int shortest = 0;
	for (int i = 1; i < KEPT[bank]; i++) {
		if (all[i * MOMENT_FIELDS + 1] < all[shortest * MOMENT_FIELDS + 1]) {
			shortest = i;
		}
	}
	const double kept[MOMENT_FIELDS] = { recorded_sec, values[FRAME], values[OWN_SCRIPTS] + values[OTHER_SCRIPTS], values[DEFERRED], values[PHYSICS], values[DRAW],
		values[OUTSIDE], values[GPU], double(frame_ticks), told[NeonPerfFeed::DRAW_CALLS], told[NeonPerfFeed::PRIMITIVES], told[NeonPerfFeed::ALIVE], double(get_events()),
		double(tick_number + 1) };
	std::copy(kept, kept + MOMENT_FIELDS, all + shortest * MOMENT_FIELDS);
	shortest_kept[bank] = INFINITY;
	for (int i = 0; i < KEPT[bank]; i++) {
		shortest_kept[bank] = std::min(shortest_kept[bank], all[i * MOMENT_FIELDS + 1]);
	}
}

// Bits by event: what happened in the ticks of this frame and a little before.
int NeonPerfTally::get_events() const {
	int bits = 0;
	for (int i = 0; i < EVENTS; i++) {
		bits |= int(tick_number + 1 - event_ticks[i] <= EVENT_TICKS + frame_ticks) << i;
	}
	return bits;
}

void NeonPerfTally::add_clock(double ghz) {
	if (ghz <= 0.0) { // The system does not say.
		return;
	}
	clock[0] += ghz;
	clock[1] = clock_samples == 0 ? ghz : std::min(clock[1], ghz);
	clock[2] = std::max(clock[2], ghz);
	clock_samples++;
	const int slice = int(recorded_sec / SLICE_SEC);
	if (slice < MAX_SLICES) {
		slices[slice * SLICE_FIELDS + 8] += ghz;
		slices[slice * SLICE_FIELDS + 9] += 1.0;
	}
}

// Once for every slice.
bool NeonPerfTally::wants_plugged() const {
	return int(recorded_sec / SLICE_SEC) >= int(plugged.size()) && plugged.size() < MAX_SLICES;
}

void NeonPerfTally::add_plugged(int p_plugged) {
	plugged.push_back(p_plugged);
}

// --- Slow frames ----------------------------------------------------------------------------------

// The frame that has just ended, with those before it that the ring still holds, takes the place of the shortest one kept. Which one it is now, or -1.
int NeonPerfTally::keep_slow() {
	const Frame &last = frame[frame_number & (FRAMES - 1)];
	int at = int(slow.size());
	if (at < SLOW_KEPT) {
		slow.emplace_back();
	} else {
		at = 0;
		for (int i = 1; i < SLOW_KEPT; i++) {
			at = slow[i].frames.back().lasted < slow[at].frames.back().lasted ? i : at;
		}
		if (slow[at].frames.back().lasted >= last.lasted) {
			return -1;
		}
	}
	Slow &kept = slow[at];
	kept.number = frame_number;
	kept.worst_tick_ms = double(frame_worst_tick) * 1e-6;
	kept.frames.clear();
	kept.spans.clear();
	for (int64_t number = std::max(int64_t(0), frame_number - SLOW_BEFORE); number <= frame_number; number++) {
		Frame f = frame[number & (FRAMES - 1)];
		if (f.first < written - RING) {
			continue;
		}
		const int64_t first = int64_t(kept.spans.size());
		for (int64_t i = f.first; i < f.end; i++) {
			kept.spans.push_back(ring[i & (RING - 1)]);
		}
		f.first = first;
		f.end = int64_t(kept.spans.size());
		kept.frames.push_back(f);
	}
	if (kept.frames.empty()) { // More zones in it than the ring has room for.
		Frame f = last;
		f.first = 0;
		f.end = 0;
		kept.frames.push_back(f);
	}
	return at;
}

// --- Files ----------------------------------------------------------------------------------------

void NeonPerfTally::follow_trace() {
	if (!(switches & TRACE)) {
		return;
	}
	if (!traced && recorded_sec >= trace_from) {
		traced = true;
		tracing = true;
		trace_full = false;
		trace.clear();
	} else if (tracing && recorded_sec >= trace_from + told[NeonPerfFeed::TRACE_SEC]) {
		tracing = false;
	}
}

// Text inside a string of JSON.
static std::string escape(const std::string &text) {
	std::string out;
	for (const char c : text) {
		if (c == '"' || c == '\\') {
			out += '\\';
		}
		out += uint8_t(c) < 32 ? ' ' : c;
	}
	return out;
}

// Zones as the "complete" events of the Chrome trace event format, microseconds since the start of the recording, and `marks` as its instant ones.
// `which`: one of the kept slow frames, -2 for all of them, or -1 for the trace.
std::string NeonPerfTally::make_trace(int which, const std::vector<std::string> &marks, const std::vector<double> &marks_at) const {
	std::vector<Span> spans;
	if (which == -1) {
		spans = trace;
	}
	for (int i = 0; i < int(slow.size()); i++) {
		if (which == -2 || which == i) {
			spans.insert(spans.end(), slow[i].spans.begin(), slow[i].spans.end());
		}
	}
	// Parents before their children: some viewers want it so.
	std::sort(spans.begin(), spans.end(), [](const Span &a, const Span &b) { return a.began != b.began ? a.began < b.began : a.lasted > b.lasted; });
	// Two slow frames close to each other both have those before them.
	spans.erase(std::unique(spans.begin(), spans.end(), [](const Span &a, const Span &b) {
		return a.began == b.began && a.lasted == b.lasted && a.node == b.node;
	}), spans.end());
	std::vector<std::string> names;
	for (const std::string &name : plan.names) {
		names.push_back(escape(name));
	}
	std::string out = "{\"displayTimeUnit\":\"ms\",\"traceEvents\":[\n"
					  "{\"name\":\"process_name\",\"ph\":\"M\",\"pid\":1,\"tid\":1,\"args\":{\"name\":\"Neon Arena\"}},\n"
					  "{\"name\":\"thread_name\",\"ph\":\"M\",\"pid\":1,\"tid\":1,\"args\":{\"name\":\"main thread\"}}";
	out.reserve(spans.size() * 90 + 1000);
	char line[320];
	for (const Span &span : spans) {
		const Node &n = place[span.node];
		int size = snprintf(line, sizeof(line), ",\n{\"name\":\"%.100s\",\"cat\":\"%s\",\"ph\":\"X\",\"ts\":%.3f,\"dur\":%.3f,\"pid\":1,\"tid\":1", names[n.zone].c_str(),
				n.of_tick ? "tick" : "frame", double(span.began - origin) * 1e-3, double(span.lasted) * 1e-3);
		out.append(line, size_t(size));
		if (span.who != 0) {
			size = snprintf(line, sizeof(line), ",\"args\":{\"who\":%d}", int(span.who));
			out.append(line, size_t(size));
		}
		out += '}';
	}
	for (size_t i = 0; i < marks.size(); i++) {
		out += ",\n{\"name\":\"" + escape(marks[i]) + "\",\"ph\":\"i\",\"s\":\"g\",\"pid\":1,\"tid\":1,\"ts\":" + std::to_string(marks_at[i]) + "}";
	}
	return out + "\n]}\n";
}

// Every frame with all its zones, as text: a line for each that took time in it.
std::string NeonPerfTally::make_table() const {
	std::vector<std::string> paths;
	for (int i = 0; i < places; i++) {
		const std::string &name = plan.names[place[i].zone];
		paths.push_back(place[i].parent < 0 ? name : paths[place[i].parent] + "/" + name);
	}
	std::string out = "frame\tzone\tusec\tcalls\n";
	out.reserve(table.size() * 48 + 100);
	char line[64];
	for (const Cell &c : table) {
		out += std::to_string(c.frame) + "\t" + paths[c.node];
		out.append(line, size_t(snprintf(line, sizeof(line), "\t%.1f\t%d\n", double(c.ns) * 1e-3, int(c.calls))));
	}
	return out;
}

// --- Numbers --------------------------------------------------------------------------------------

// 16 steps for each doubling: a percentile is right to 3 %.
int NeonPerfTally::get_bucket(int64_t ns) {
	if (ns < 16) {
		return int(std::max(ns, int64_t(0)));
	}
	int power = 0;
	for (int64_t rest = ns >> 5; rest > 0; rest >>= 1) {
		power++;
	}
	return std::min(int(BUCKETS) - 1, (power + 1) * 16 + int((ns >> power) & 15));
}

double NeonPerfTally::get_middle(int bucket) {
	if (bucket < 16) {
		return bucket;
	}
	const int power = bucket / 16 - 1;
	return (16.0 + bucket % 16 + 0.5) * double(int64_t(1) << power);
}

int64_t NeonPerfTally::get_scopes_of(const Node &node) const {
	return node.of_tick ? ticks[plan.level[node.zone]] : frames[plan.level[node.zone]];
}

// Ticks or frames in which a place was not visited count as none.
double NeonPerfTally::get_percentile(int at, double share, int64_t scopes) const {
	const int64_t wanted = std::max(int64_t(1), int64_t(double(scopes) * share + 0.999999));
	int64_t seen = scopes - place[at].hits;
	if (seen >= wanted) {
		return 0.0;
	}
	for (int i = 0; i < BUCKETS; i++) {
		seen += histogram[at][i];
		if (seen >= wanted) {
			return std::min(get_middle(i), double(place[at].worst_ns));
		}
	}
	return double(place[at].worst_ns);
}
