#include "neon_perf_feed.h"

#include <algorithm>
#if defined(__linux__) || defined(__APPLE__) || defined(__MINGW32__)
#include <time.h>
#endif
#ifdef __MINGW32__
#include <pthread_time.h>
#endif

int64_t neon_read_thread_clock(bool rough) {
#ifdef __MINGW32__
	if (!rough) {
		return -1;
	}
#endif
#if defined(__linux__) || defined(__APPLE__) || defined(__MINGW32__)
	timespec t;
	if (clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t) == 0) {
		return int64_t(t.tv_sec) * 1000000000 + t.tv_nsec;
	}
#endif
	return -1;
}

void NeonPerfFeed::open() {
	if (ring == nullptr) {
		ring = new NeonPerfRecord[ROOM];
	}
	// Touched once here, so that the system does not have to find the memory page by page during the match.
	std::memset(static_cast<void *>(ring), 0, sizeof(NeonPerfRecord) * ROOM);
	next = 0;
	limit = ROOM;
	head.store(0);
	tail.store(0);
	lost = false;
	dropped = 0;
	in_tick = false;
	work_thread = -1;
	std::fill(was_told, was_told + TOLD, false);
	origin = read_clock();
	frame_began = origin;
	running = true;
}

void NeonPerfFeed::close() {
	running = false;
	counting = false;
	on = false;
	deep = false;
	asks = false;
	in_tick = false;
	limit = next; // Whoever still has a zone open finds no room.
}

void NeonPerfFeed::shut_down() {
	close();
	delete[] ring;
	ring = nullptr;
}

// `next` has come to `limit`: the other side may have taken something out since. False: no room, and what was to be written is lost.
bool NeonPerfFeed::make_room() {
	if (!running) {
		return false;
	}
	if (!lost) {
		limit = tail.load(std::memory_order_acquire) + ROOM;
		if (limit != next) {
			return true;
		}
		lost = true;
	}
	dropped++;
	return false;
}

int64_t NeonPerfFeed::end_frame(int flags) {
	const int64_t now = read_clock();
	const int64_t lasted = now - frame_began;
	frame_began = now;
	if (!lost) {
		push(END_FRAME, 0, uint32_t(flags), now);
	}
	if (lost && running) {
		const uint32_t end = tail.load(std::memory_order_acquire) + ROOM;
		if (end - next > ROOM / 4) {
			lost = false;
			limit = end;
			push(RESYNC, 0, 0, now);
			for (int i = 0; i < TOLD; i++) {
				if (was_told[i]) {
					tell(i, told[i]);
				}
			}
		}
	}
	return lasted;
}

void NeonPerfFeed::set_sampled(bool p_on, bool p_deep, bool p_asks) {
	on = p_on && running;
	counting = on;
	deep = p_deep && on;
	asks = p_asks && on;
	push(SAMPLED, 0, uint32_t(on) | uint32_t(deep) << 1 | uint32_t(asks) << 2, 0);
}

void NeonPerfFeed::tell(int what, double value) {
	told[what] = value;
	was_told[what] = true;
	int64_t bits;
	std::memcpy(&bits, &value, sizeof(bits));
	push(TELL, what, 0, bits);
}

void NeonPerfFeed::work_from_here() {
	if (on) {
		work_thread = neon_read_thread_clock(false);
		work_wall = read_clock();
	}
}

void NeonPerfFeed::waited(int parent, int zone) {
	if (work_thread >= 0) {
		const int64_t worked = neon_read_thread_clock(false) - work_thread;
		put(parent, zone, read_clock() - work_wall - worked);
		work_thread = -1;
	}
}
