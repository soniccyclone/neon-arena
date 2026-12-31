#pragma once

#include <atomic>
#include <chrono>
#include <cstdint>
#include <cstring>

// What the game's thread does when it is measured: it looks at the clock, writes 16 bytes into a ring, and goes on. It never waits, never allocates, adds nothing
// up and looks nothing up. A thread of its own (neon_perf.cpp) takes the records out and makes sense of them (neon_perf_tally.h).
//
// The main thread only. If the ring is full the records are dropped and counted, and with them the rest of that frame: from the end of the first frame with room
// again it goes on, and the frame that was cut short does not count.
struct NeonPerfRecord {
	int64_t at; // Nanoseconds on the clock, or what the kind says.
	uint32_t value;
	uint16_t zone;
	uint8_t kind;
	uint8_t depth;
};
static_assert(sizeof(NeonPerfRecord) == 16);

class NeonPerfFeed {
public:
	enum Kind : uint8_t {
		ENTER, // value: whose it is.
		LEAVE,
		MARK, // Ends whatever is open below `depth` and begins `zone` there.
		BEGIN_TICK, // value: the engine's number of it. zone: its first part.
		END_FRAME, // value: FrameFlag. Begins the next one.
		ASK, // value: 1, and it is timed.
		COUNT, // zone: the counter, value: how many.
		PUT, // at: nanoseconds that somebody else measured, value: the mark of the frame they are a part of.
		SAMPLED, // value: 1 zones, 2 deep ones, 4 questions are timed from here on.
		TELL, // at: the bits of a double, zone: what it is, see Told.
		EVENT, // zone: of PerfEvents.
		CLEAR, // Forget the sums.
		RESYNC, // Records are missing before this one. at: a frame begins.
	};
	enum FrameFlag { DROP = 1, DRAWN = 2, PAUSED = 4 };
	// What lasts until it is told again. Told all over after a gap. The same list is `PerfRecorder.Told`.
	enum Told { SWITCHES, SLOW_FRAME_MS, SLOW_TICK_MS, TRACE_FROM, TRACE_SEC, TRACE_MOST, FOCUSED, UNWATCHED, ALIVE, MAX_STEPS, DRAW_CALLS, PRIMITIVES, OBJECTS, SETUP_MS,
		DRIVER_MS, GPU_MS, TOLD };
	// 2 MB. The coarse level writes about 60 a tick, all levels together about 2000: room for a second of the helper not getting its turn even then.
	static constexpr uint32_t ROOM = 1 << 17;

	// What the zones ask before anything else. Changed only between two ticks or frames.
	static inline bool counting = false; // Questions to the engine are counted in this tick.
	static inline bool on = false; // Zones are timed in this tick.
	static inline bool deep = false; // And the ones inside them.
	static inline bool asks = false; // And every question to the engine by itself.
	static inline bool in_tick = false; // Marks of a tick still count.
	static inline bool running = false;

	static void open(); // Empties the ring and begins the first frame.
	static void close(); // From here on nothing is written.
	static void shut_down(); // Gives the memory back.

	static int64_t read_clock() {
		clock_reads++;
		if (fixed_clock >= 0) {
			return fixed_clock;
		}
		return std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now().time_since_epoch()).count();
	}
	static void enter(int zone, int who = 0) { push(ENTER, zone, uint32_t(who), read_clock()); }
	static void leave() { push(LEAVE, 0, 0, read_clock()); }
	static void ask(int zone) { push(ASK, zone, asks, asks ? read_clock() : 0); }
	static void count(int counter, int64_t amount) { push(COUNT, counter, uint32_t(amount), 0); }
	static void mark(int depth, int zone) { push(MARK, zone, 0, read_clock(), depth); }
	static void put(int parent, int zone, int64_t ns) {
		if (ns > 0) {
			push(PUT, zone, uint32_t(parent), ns);
		}
	}
	static void event(int which) { push(EVENT, which, 0, 0); }
	static void clear_stats() { push(CLEAR, 0, 0, 0); }
	static void begin_tick(int zone, uint32_t number) { push(BEGIN_TICK, zone, number, read_clock()); }
	static int64_t end_frame(int flags); // Returns how long it was.
	static void set_sampled(bool p_on, bool p_deep, bool p_asks);
	static void tell(int what, double value);
	static void work_from_here(); // From here to `waited`: what of it this thread did not work. Only while zones are timed: asking takes the system a moment.
	static void waited(int parent, int zone);

	static inline int64_t clock_reads = 0;
	static inline int64_t fixed_clock = -1; // For tests: the time stands still there.
	static inline int64_t origin = 0;
	static inline int64_t dropped = 0;

	// For the one who takes them out.
	static inline NeonPerfRecord *ring = nullptr;
	alignas(64) static inline std::atomic<uint32_t> head{ 0 };
	alignas(64) static inline std::atomic<uint32_t> tail{ 0 };

private:
	alignas(64) static inline uint32_t next = 0; // `head`, without asking for it.
	static inline uint32_t limit = 0; // No further than here without a look at `tail`.
	static inline bool lost = false;
	static inline int64_t frame_began = 0;
	static inline int64_t work_wall = 0;
	static inline int64_t work_thread = -1;
	static inline double told[TOLD] = {};
	static inline bool was_told[TOLD] = {};

	static bool make_room();
	static void push(uint8_t kind, int zone, uint32_t value, int64_t at, int depth = 0) {
		if (next == limit && !make_room()) {
			return;
		}
		ring[next & (ROOM - 1)] = { at, value, uint16_t(zone), kind, uint8_t(depth) };
		next++;
		head.store(next, std::memory_order_release);
	}
};

// How long the calling thread has really worked, in ns. -1 where the system does not say. `rough`: also where it only says so to a hundredth of a second.
int64_t neon_read_thread_clock(bool rough);

class NeonZone {
public:
	NeonZone(int zone, bool wanted) :
			open(wanted) {
		if (open) {
			NeonPerfFeed::enter(zone);
		}
	}
	~NeonZone() {
		if (open) {
			NeonPerfFeed::leave();
		}
	}

private:
	const bool open;
};

class NeonParts {
public:
	explicit NeonParts(int zone) :
			open(NeonPerfFeed::on) {
		if (open) {
			NeonPerfFeed::enter(zone);
		}
	}
	void next(int zone) {
		if (open) {
			NeonPerfFeed::leave();
			NeonPerfFeed::enter(zone);
		}
	}
	~NeonParts() {
		if (open) {
			NeonPerfFeed::leave();
		}
	}

private:
	const bool open;
};

class NeonAsk {
public:
	explicit NeonAsk(int zone) :
			open(NeonPerfFeed::asks) {
		if (NeonPerfFeed::counting) {
			NeonPerfFeed::ask(zone);
		}
	}
	~NeonAsk() {
		if (open) {
			NeonPerfFeed::leave();
		}
	}

private:
	const bool open;
};
