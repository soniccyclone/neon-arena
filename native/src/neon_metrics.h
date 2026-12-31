#pragma once

// Every place in the C++ part that is timed or counted goes through these, and through nothing else. There are two flavours of the library
// (tools/native_build.sh, metrics=yes or no in SConstruct): in the dev build they record, in the normal one they are nothing at all, and neither the
// recording nor its classes are in the library. What a zone is and what the levels mean is written in game/perf/perf.gd; the numbers are in neon_zones.h.
//
//   NEON_ZONE(ZONE_PICKUP);          times the rest of the block it stands in
//   NEON_ZONE_DEEP(ZONE_FOLLOW);     the same for a zone inside zones, with the switch `detail` only
//   NEON_PARTS(ZONE_STATE);          zones that follow each other without a gap, to the end of the block ...
//   NEON_NEXT(ZONE_MOVE);            ... the next of them
//   NEON_ASK(ASK_SWEEP);             a question to the physics or navigation engine: counted, and with the switch `queries` timed
//
// One of a kind in a block.
#ifdef NEON_METRICS

#include "neon_perf_feed.h"
#include "neon_zones.h"

#define NEON_ZONE(zone) const NeonZone neon_zone_(zone, NeonPerfFeed::on)
#define NEON_ZONE_DEEP(zone) const NeonZone neon_zone_(zone, NeonPerfFeed::deep)
#define NEON_PARTS(zone) NeonParts neon_parts_(zone)
#define NEON_NEXT(zone) neon_parts_.next(zone)
#define NEON_ASK(zone) const NeonAsk neon_ask_(zone)

#else

#define NEON_ZONE(zone) static_cast<void>(0)
#define NEON_ZONE_DEEP(zone) static_cast<void>(0)
#define NEON_PARTS(zone) static_cast<void>(0)
#define NEON_NEXT(zone) static_cast<void>(0)
#define NEON_ASK(zone) static_cast<void>(0)

#endif
