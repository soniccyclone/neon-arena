# What was changed for speed (ticket #71, stages 1, 2 and 4)

Item by item: what the game does differently inside, what a player could notice, and what it saves.

**Two kinds.** *No-loss* items change nothing at all: a recording of 90 s of every move a player has comes out the same to the last bit on the test level and on both maps, and six
matches of bots with fixed seeds (3 on each map, 60 s) go exactly the same way: every place, speed, view, shot, hit, sound and pose in every tick. Everything else is a *switch* that can be
turned off on its own, in the console (`perf_switch NAME 0|1`, backquote key; `perf_switch` alone lists them) or on the command line (`-- --perf-off=NAME,NAME --perf-on=NAME`, or `all`).
All work at once, none needs a restart. The performance report has a line "speed switches" that names those that are not as they come.

**How it was measured.** Bots-only match, 8 against 8, no window, on a desktop processor; milliseconds per tick; the old and the new version in turns, 6 or 9 pairs of runs of 30 s per map.
"±" is the standard error of the difference. A small laptop on battery takes about four and a half times as long.

## All together

| | arena, before | arena, now | rooftops, before | rooftops, now |
|---|---|---|---|---|
| whole tick, mean | 1.381 | 1.217 (-0.164 ±0.009, -12 %) | 1.230 | 1.103 (-0.128 ±0.006, -10 %) |
| range of the 9 runs | 1.355 to 1.446 | 1.173 to 1.258 | 1.192 to 1.265 | 1.044 to 1.159 |
| the dearest 5 % of the ticks begin at | 1.780 | 1.596 | 1.655 | 1.460 |
| bot brains | 0.422 | 0.360 | 0.432 | 0.369 |
| characters, weapons, pickups | 0.889 | 0.791 | 0.729 | 0.666 |
| only the no-loss items (6 pairs) | 1.373 | 1.270 (-0.102 ±0.007) | 1.218 | 1.125 (-0.092 ±0.004) |
| per drawn frame, besides ticks and drawing (2 runs) | 0.56 | 0.30 | 0.54 | 0.28 |

The last row comes once per picture, not 64 times a second: at 150 pictures a second it weighs more than all the rest here.

## No-loss items (always on)

| what is different inside | a player could notice | saves per tick, arena / rooftops | commit |
|---|---|---|---|
| **Numbers of the engine are read the short way.** Places, speeds and directions of bodies are fetched through the direct functions instead of by name, and once per function instead of again and again. | nothing | 0.056 ±0.003 / 0.065 ±0.006 ms | 3f5bb33 |
| **Whoever stands perfectly still is not pushed against the map again.** After two ticks that changed nothing, with no enemy within 1.6 m. A key, a hit, a push, a new place or another posture ends it in the same tick, and every half second it is tried anyway. | nothing | not measured apart; it is part of "only the no-loss items" above. A body at rest costs 9 instead of 19 to 23 µs | f10941e |
| **Bots know the ground.** A chart of the walkable ground in half-metre squares, made once per map beside the game (0.2 to 0.3 s on another core), answers "is there ground ahead?" and "can I walk there?" away from edges. Near edges, walls and stairs they look as before. | nothing | not measured apart; with the next item and "standing still" (its switch included) 0.09 / 0.03 ms | 87b5ddf |
| **Fewer and reused questions to the physics engine.** Shots and lines of sight reuse their query. A respawn asks who can see a spawn place only for places that can still win. Sound players no longer look for echo zones, of which there are none. | nothing | see above | 6427f92 |
| **Picking the next place to go** reads its settings once, not once for each of a hundred places. Rare, but one of the dearest single decisions. | nothing | not measurable in the mean | e9820fc |
| **Bodies that have come to rest after dying**, and shadows of whoever stands still, are not worked out again per picture. | nothing | not measured apart | 8f4c062 |

## Switches that are on

| switch | what is different inside | a player could notice | saves | commit |
|---|---|---|---|---|
| `pose_only_seen` | Characters outside the picture, and the own body in first person, are not animated, and no shadow on the ground is looked for. When one comes into the picture, everything it missed is made up in that same picture. Hits do not depend on it: shots test the hit shapes, never the drawn body. | At most: which leg of a runner is in front when it comes into view. The tracer and sound of a shot from outside the picture start at the eye line instead of the muzzle, a few decimetres apart. Tested against a twin that is always seen: standing, looking up, changing guns, firing, reloading, crouching, respawning are within 1 to 3 cm in the first picture (a fall in progress is two frames ahead); third person shows the right pose at once. | nothing per tick; per drawn frame 0.26 ms of 0.56 (arena), 0.26 of 0.54 (rooftops) | 8f4c062 |
| `rest_while_turning` | "Standing still" also counts while a body turns on the spot. | Nothing found: 441 places on both maps, standing and turning, moved by exactly 0 m with and without it. But the engine's idea of the slope underfoot differs in the last bits, so matches of bots do not repeat exactly, and it cannot be called no-loss. | 0.047 ±0.006 / 0.041 ±0.007 ms | f10941e |
| `one_dear_thought` | Measuring a jump over cover is the dearest thing a bot does (up to 1.4 ms). Now one bot does it per tick, one line at a time; others wait for the next tick. | A bot may begin a jump over cover 1/64 s later. | The mean hardly changes (0.017 ±0.008 / 0.027 ±0.013 ms). The dearest single call falls from 1.4 to 1.0 ms and two can no longer meet in one tick | edb7550 |

Ten matches per map with all three off and all three on: kills 18.1 ±0.9 and 18.1 ±0.8 (arena), 16.3 ±0.9 and 14.9 ±0.5 (rooftops); falls none; stuck 22 and 23, 39 and 34 times. No difference beyond chance.

## Stage 4: moving in C++

Both need the C++ library (`tools/native_build.sh`). Without it the scripts do the same as ever.

| | arena, before | arena, now | rooftops, before | rooftops, now |
|---|---|---|---|---|
| whole tick, mean | 1.278 | 0.822 (-0.456 ±0.010, -36 %) | 1.158 | 0.846 (-0.312 ±0.010, -27 %) |
| range of the 8 runs | 1.233 to 1.307 | 0.796 to 0.868 | 1.097 to 1.202 | 0.816 to 0.879 |
| the dearest 5 % of the ticks begin at | 1.672 | 1.204 | 1.547 | 1.254 |
| characters, weapons, pickups | 0.835 | 0.375 | 0.699 | 0.387 |

"Before" is this version with both switches off, "now" with both on; 8 pairs in turns, on a machine that had other work as well.

| switch | kind | what is different inside | a player could notice | saves per tick, arena / rooftops | default | commit |
|---|---|---|---|---|---|---|
| `native_motor` | no-loss, but with a switch | All rules of moving (friction, acceleration, air control, jumps, steps, slides, rolls, throws, stamina) are one call into C++ per character and tick instead of some hundred lines of script. The scripts stay, for whoever has no library. | nothing: 90 s of every move on three levels, every signal on the way, and six seeded matches are the same to the last bit | 0.094 ±0.001 / 0.098 ±0.002 ms | on | 7137a45 |
| `native_mover` | changes places by fractions of a millimetre | A body that meets nothing new is not moved by the engine's `move_and_slide` (two to three tests of the hull against the map, each with up to four rounds of pushing out) but by one plain sweep and one ray. Walls, steps, edges, landings, take-offs and heads are left to the engine and the old rules. | see below; nothing found that is worse | 0.36 / 0.21 ms, on top of `native_motor` (the difference of two series, 8 pairs each) | on | 7137a45 |

**What `native_mover` changes, in numbers.** The same inputs with both movers, 20 runs of 90 s per level (`tools/mover_proof.gd`), begun anew from a fixed place every 6 s ("stretch"):

| | test level | arena | rooftops |
|---|---|---|---|
| stretches with the same jumps, landings, steps, rolls and slides in the very same ticks | 295 of 300 | 290 of 300 | 299 of 300 |
| the same for the engine's mover against itself, begun 1 mm beside (10 runs) | 148 of 150 | 150 of 150 | 149 of 150 |
| how far apart at most, over the ground: half of the stretches / 9 of 10 / the worst | 0.05 / 0.9 mm / 1.5 m | 0.7 / 16 mm / 6.3 m | 0.1 / 3 mm / 0.46 m |
| mean speed, m/s | 6.6571 and 6.6573 | 7.6480 and 7.6489 | 6.9741 and 6.9741 |
| jumps, and their mean speed | 1371 and 1371, 5.693 and 5.691 | 952 and 953, 5.708 and 5.718 | 899 and 899, 5.133 and 5.134 |
| landings | 1528 and 1528 | 1115 and 1115 | 1060 and 1060 |
| steps up / down | 32 and 33 / 7 and 7 | none / 68 and 69 | none / 60 and 60 |
| share of the time in the air | 0.641 and 0.641 | 0.737 and 0.737 | 0.744 and 0.744 |

The worst ones are one wall touched at another angle, or a landing one tick earlier or later, after which the same keys lead elsewhere.

- Steps, stairs, ledges, gaps, low roofs, ramps, seams (the 417 tries of `tools/ledge_compare.gd`, each begun at ten places 1.3 mm apart by a variant of it that is not kept; the tool itself does each once: 13 -> 10, 0 -> 0, 15 -> 16, 1 -> 1): snags 110 -> 101 at single steps, 12 -> 0 on stairs, 143 -> 137 under low roofs,
  11 -> 12 in narrow gaps, the rest the same. Nothing that was reached before is missed now; the 1.5 m ledge from 0.6 m away at a sprint is now made. The fewer snags are on purpose: a step is looked at 2 cm
  farther on if the engine overlooks its edge, and tried again 5 mm lower if the hull catches on a roof above it.
- Slides, rolls, throws of 20 m/s, hops: the same distance to the millimetre. Slopes from 3 to 45 degrees: within 0.7 %, straight uphill 0.06 %. Steeper than 46 degrees: as before, no way up.
- 24 bodies doing anything at all for 600 s, five times per map (`tools/mover_soak.gd`): never through a wall, on both maps, with either mover. Ticks with somebody more than 5 mm inside the map, of 4.6 million: arena 4 before
  and 5 now, rooftops 384 and 392; they come from bodies put on top of each other and from standing up in narrow places.
- Ten matches per map: kills 18.1 ±0.8 and 16.1 ±0.4 (arena), 15.3 ±0.5 and 17.0 ±0.9 (rooftops); hits per shot 0.157 and 0.159, 0.143 and 0.142; falls none; stuck 23 and 19, 34 and 37 times. The kills go down on one map and up on the other,
  each by about two standard errors, so a small difference is not excluded.

**Questions to the engine, and time, per tick of one character** (`tools/move_bench.gd`, a level of a few triangles; on the maps everything costs more). A "test" is the hull tried against the map with pushing out. With the engine's mover they are counted from its
slides, so "at least".

| | before | now | µs before | µs now |
|---|---|---|---|---|
| running or sprinting free, sliding, rolling | 2 tests | 1 sweep, 1 ray | 20 to 21 | 7 to 8 |
| up a slope of 10 to 45 degrees | 3 tests | 1 sweep, 1 ray | 69 to 111 | 8 |
| down it | 2 tests | 1 sweep, 1 ray | 32 to 48 | 8 |
| along a ledge, half over it | 2 tests | 1 sweep, 1 ray, 1 contact | 28 | 10 |
| up stairs at a sprint | 2 tests and those of the step | 1 sweep, 0.5 rays, 0.3 contacts; 4 of 10 ticks as before | 38 | 32 |
| in the air | 1 test | 1 sweep | 5 to 7 | 5 to 7 |
| standing still | none, but for every 32nd tick | the same | 4.5 | 4.5 |
| at a wall, in a corner, on a head | 2 to 3 tests | as before | 45 to 56, head 8 | 45 to 56, head 9 |

In a match, per move: 1.00 sweep, 0.85 rays, 0.20 contacts on the arena, 0.97, 0.91 and 0.01 on the rooftops; 96 to 97 of 100 moves need no `move_and_slide`.

## Switches that are off

These make moving a body cheaper but not exactly the same. The bar for "on" was: never more than 1 mm from the recording of all moves. None passes, so all are off until somebody has felt them. All numbers here are from before stage 4: with `native_mover` on most moves no longer go
through what these switches change, so they will save less. That was not measured.

| switch | what is different inside | saves per tick, arena / rooftops | one body's move, arena / rooftops (31 / 32 µs as it is) | commit |
|---|---|---|---|---|
| `hull_margin` | The rim of the hull is rounded by 4 cm, which the engine tries against the map faster. The size stays. **Snags on stairs, see below.** | **0.090 ±0.006 / 0.064 ±0.015 ms** | 26 / 27 µs | aa061f6 |
| `fewer_pushouts` | The engine pushes a body out of walls in up to 2 rounds, not 4. | 0.047 ±0.004 / 0.040 ±0.015 ms | 28.5 / 29 µs | 55df3c9 |
| `no_edge_removal` | The engine does not smooth over the seams between the triangles of the map. | not measurable (0.002 ±0.014 / 0.015 ±0.018 ms) | 30 / 32 µs | 187e7a2 |

How far a player ends up from the recording (15 stretches of 6 s with the same inputs; a stretch is long and an early millimetre grows):

| | test level | arena | rooftops |
|---|---|---|---|
| `hull_margin` | 6.5 cm, 2 of 15 over 1 mm | 38 cm, 13 of 15 | 1.4 cm, 4 of 15 |
| `fewer_pushouts` | 12 cm, 7 of 15 | 38 cm, 11 of 15 | 0.6 cm, 6 of 15 |
| `no_edge_removal` | the same | 12 cm, 11 of 15 | 1.9 m, 4 of 15 |

The mean speed stays within 0.05 % for each alone.

One by one (`tools/ledge_compare.gd`, 417 tries at steps of 5 to 50 cm, stairs, ledges, edges, gaps, low roofs, ramps and seams, at three speeds and several angles):

- **`hull_margin` snags on stairs.** There are 8 snags in 27 runs up stairs, down to a dead stop for a moment, and none as it is (single steps: 16 instead of 13 in 168 tries). The test
  "climbs stairs without losing the floor" fails with it as well. A snag is a tick that takes more than half of the speed.
- With `fewer_pushouts` there are no new snags anywhere. With `no_edge_removal` there is one more, at a single step.
- With all three everybody gets up, through and across wherever they did before, and nobody falls off an edge.
- One try of 90 at jumping onto a ledge ends otherwise with each of the three, in the player's favour: a ledge of 1.5 m from 0.6 m away, sprinting, is now reached. With 1 round of pushing out instead of 2, five
  such jumps were lost, so the switch uses 2.
- `test_movement`, `test_dodge` and `test_slide` with a switch on: besides the stairs with `hull_margin` only the recording of all moves on the test level fails, with `hull_margin` and `fewer_pushouts`; with `no_edge_removal` all pass.

Ten matches per map: `hull_margin` 16.6 ±1.0 kills and 17 times stuck (arena), 17.3 ±0.7 and 36 (rooftops); `fewer_pushouts` 15.7 ±0.8 and 18, 16.8 ±0.7 and 41, one fall in the ten rooftop matches; `no_edge_removal` 15.6 ±1.0 and 22, 16.7 ±1.0 and 38. As it comes: 18.1 ±0.8 and 23, 14.9 ±0.5 and 34.
No clear difference.

**Advice.** Leave `hull_margin` off: it saves the most, but not at the price of snagging on stairs. It is worth another look once the mover is written in C++ and its step-up can be made to fit.
`fewer_pushouts` is the one to try. `no_edge_removal` is not worth having: it saves nothing that can be measured and strays the most.

## Looked at and left alone

- Changing weapons, dropping them and respawning cost 0.05 to 0.2 ms when it is not the first time. Keeping models in store would save less than 0.02 ms of that.
- Sound: a voice that plays costs 0.6 µs per tick, a silent one nothing. In a real match few play at once.
- A bot that measures a jump tries the hull some 20 times along the line. All of these are needed for the answer; only spreading them helped.
