# What was changed for speed (ticket #71, stages 1 to 5)

Afterwards: [ROUND3.md](ROUND3.md), research on the map's collision and the shape of the body (ticket #79). Not built. It also has the laptop's measured ticks, which replace the estimates below.

## Where the ticket stands

Milliseconds per tick, mean, 8 against 8 bots, no window, on a desktop processor. Each row was measured in turns on its own day, so a row's "before" is not quite the "after" of the row above.

| stage | arena, before -> after | rooftops, before -> after | on, as the game comes | off, to try |
|---|---|---|---|---|
| 1 and 2: less work, bodies at rest, poses only in view | 1.381 -> 1.217 | 1.230 -> 1.103 | `pose_only_seen`, `rest_while_turning`, `one_dear_thought`; six items without a switch | `hull_margin`, `fewer_pushouts`, `no_edge_removal` |
| 3: bots | 1.217 -> 1.189 | 1.096 -> 1.065 | `bots_take_turns`; four items without a switch | `bots_think_when_due`, `bots_share_sight` |
| 4: moving in C++ | 1.278 -> 0.822 (without stage 3) | 1.158 -> 0.846 (without stage 3) | `native_motor`, `native_mover` (by the owner's decision after a full match, 2026-12-30) | |
| 5: the rest of the tick in C++ | 0.753 -> 0.626 | 0.747 -> 0.623 | `native_characters`, `native_bots`, `native_pickups`, `native_stride` | |
| **all switches and the library off -> as it comes** (3 pairs, one day) | **1.227 -> 0.625 (-49 %)** | **1.077 -> 0.626 (-42 %)** | | |

The last row's "before" still has the items without a switch in it, so against the game before the ticket it is somewhat more.

**The goal was under 2 ms per tick on a small laptop on battery. It is not reached.** That laptop took 5.2 (arena) and 5.5 times (rooftops) as long as the desktop, so this is an estimate and not a measurement: about 3.3 ms on
the arena and 3.4 on the rooftops, from about 6.4 and 5.9 with everything off. 2 ms there would be 0.38 ms here. What is left is told at the end of stage 5.

Item by item: what the game does differently inside, what a player could notice, and what it saves.

**Two kinds.** *No-loss* items change nothing at all: a recording of 90 s of every move a player has comes out the same to the last bit on the test level and on both maps, and six
matches of bots with fixed seeds (3 on each map, 60 s) go exactly the same way: every place, speed, view, shot, hit, sound and pose in every tick. Everything else is a *switch* that can be
turned off on its own, in the console (`perf_switch NAME 0|1`, backquote key; `perf_switch` alone lists them) or on the command line (`-- --perf-off=NAME,NAME --perf-on=NAME`, or `all`).
All work at once, none needs a restart. The performance report has a line "speed switches" that names those that are not as they come.

**How it was measured.** Bots-only match, 8 against 8, no window, on a desktop processor; milliseconds per tick; the old and the new version in turns, 6 or 9 pairs of runs of 30 s per map.
"±" is the standard error of the difference. A small laptop on battery takes about five times as long.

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

## Switches that are off

These make moving a body cheaper but not exactly the same. The bar for "on" was: never more than 1 mm from the recording of all moves. None passes, so all are off until somebody has felt them. All numbers here are from before stage 4: with `native_mover`, which is on now, most moves no longer go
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

# Stage 3: bots

What bots do in a tick, on top of everything above. "Before" is the branch as stage 2 left it. No-loss items were proven with six seeded matches of 60 s (3 per map) that go the same way to the last bit
with all three switches of this stage off (`tools/match_fingerprint.gd`).

**How it was measured.** As above: 9 pairs of runs of 30 s per map, old and new in turns, nothing else running. "±" is the standard error of the difference.
How bots play: `tools/bot_compare.gd`, seeded matches of 4 minutes, 8 against 8.

| ms per tick | arena, before | arena, now | rooftops, before | rooftops, now |
|---|---|---|---|---|
| bot brains, mean | 0.355 | 0.316 (-0.039 ±0.004, -11 %) | 0.367 | 0.329 (-0.038 ±0.002, -10 %) |
| bot brains, the dearest 5 % begin at | 0.581 | 0.511 | 0.625 | 0.525 |
| bot brains, the dearest 1 % begin at | 0.812 | 0.605 (-0.207 ±0.016) | 0.828 | 0.627 (-0.201 ±0.011) |
| bot brains, dearest tick of a run | 1.180 | 0.774 | 1.246 | 0.756 |
| whole tick, mean | 1.217 | 1.189 (-0.028 ±0.010, -2 %) | 1.096 | 1.065 (-0.032 ±0.008, -3 %) |
| whole tick, range of the 9 runs | 1.174 to 1.262 | 1.135 to 1.224 | 1.044 to 1.137 | 1.029 to 1.102 |
| whole tick, the dearest 5 % begin at | 1.582 | 1.522 | 1.460 | 1.378 |
| whole tick, the dearest 1 % begin at | 1.801 | 1.695 (-0.105 ±0.013) | 1.683 | 1.566 (-0.117 ±0.016) |

So the mean gains little; what is gained is the peaks. One run of 60 s with every function timed: the dearest single call is still measuring a jump, 0.51 / 0.54 ms instead of 1.02 / 0.94; the dearest tick of one bot
0.68 / 0.62 ms instead of 1.42 / 1.31; rays asked by bots 5.4 / 4.9 per tick instead of 8.8 / 8.9.

## No-loss items (always on)

| what is different inside | a player could notice | saves per tick, arena / rooftops | commit |
|---|---|---|---|
| **The chart of the ground knows the real floor**, from the faces of the map and not only the navmesh, and also whether there is floor everywhere within 3.5 m. In the middle of the map a bot then does not look for an edge for a tenth of a second. Rays for edges: 0.2 / 0.7 per tick instead of 4.1 / 4.9. | nothing | all items of this table together: 0.048 ±0.003 / 0.049 ±0.005 ms (5 pairs) | 5f2653c |
| **Cheap questions first**: too far away before out of view before a ray; is there anything to fetch before where it is. | nothing | see above | 5f2653c |
| **Picking a spawn place stops** at the fourth that nobody sees, since only four can win. | nothing | rare; not measurable in the mean | 5f2653c |
| **Leaving a match no longer waits for the chart.** It takes longer to make now (0.8 / 0.4 s instead of 0.2 to 0.3, on another core), and whoever left or restarted a match within that time stood still until it was done. Now it is dropped, in about 1 ms. | a quick restart does not hang | nothing per tick | 865f979 |

## Switch that is on

| switch | what is different inside | a player could notice | saves | commit |
|---|---|---|---|---|
| `bots_take_turns` | Per tick at most 2 decisions and one dear search: a place to go to, cover, a jump over cover (24 tries of the hull per tick, a long line takes several ticks), a review of a squad. The others wait for the next tick, first come, first served. The answer to an enemy who has been noticed or lost waits for nobody. | A bot may set out for its next place some hundredths of a second later. | Costs 0.008 ±0.005 / 0.008 ±0.003 ms in the mean. The dearest 1 % of the ticks of the brains begin 0.159 ±0.017 / 0.140 ±0.013 ms lower, the dearest tick is 0.35 / 0.40 ms cheaper | b2ac2f7, fbafb24, 319a3d3 |

60 matches per map before, 30 with the switch on (as it comes):

| | arena, before | arena, now | rooftops, before | rooftops, now |
|---|---|---|---|---|
| kills a minute | 18.1 ±0.2 | 17.8 ±0.2 | 17.9 ±0.2 | 18.1 ±0.2 |
| shots that hit, % | 15.8 ±0.2 | 15.5 ±0.2 | 14.1 ±0.1 | 13.9 ±0.1 |
| from coming into view to being the target, s | 0.640 ±0.003 | 0.635 ±0.003 | 0.650 ±0.002 | 0.643 ±0.004 |
| from coming into view to the first shot, s | 0.955 ±0.004 | 0.948 ±0.006 | 0.936 ±0.005 | 0.937 ±0.005 |
| falls per match | 0.03 | 0 | 0.17 ±0.05 | 0.07 ±0.05 |
| times stuck | 77.7 ±1.8 | 73.9 ±2.1 | 131.1 ±2.2 | 137.1 ±2.7 |
| jumps over cover | 30.6 ±0.7 | 29.2 ±1.0 | 54.8 ±1.0 | 52.5 ±1.6 |
| time on vantage points, % | 12.7 ±0.2 | 12.9 ±0.2 | 16.8 ±0.2 | 16.9 ±0.3 |
| weapons fetched | 75.8 ±1.0 | 73.6 ±1.3 | 35.4 ±0.8 | 36.4 ±0.9 |

Of 62 figures compared 4 differ by 2 to 2.4 standard errors, the rest by less; chance alone makes about 3. With 12 tries per tick instead of 24 bots made 11 % fewer jumps on the rooftops (3.6 standard errors): the answer came when the run-up was over.

## Switches that are off

| switch | what is different inside | a player could notice | saves | commit |
|---|---|---|---|---|
| `bots_think_when_due` | Bots with nobody to fight decide every 0.4 s instead of 0.2, and at once when something happens. | Nothing that can be seen, but measured on 30 matches on the rooftops: an enemy who comes into view is taken on 0.009 s later (2.2 standard errors), and bots walk 1.3 % less (3.4). An earlier version with both switches on was 0.008 / 0.012 s later over 60 matches per map. Slower is slower, so it is off. | 0.016 ±0.003 / 0.016 ±0.006 ms of the brains, next to nothing of the peaks | b2ac2f7 |
| `bots_share_sight` | If a bot sees nothing of an enemy, the enemy does not look for it either for a tenth of a second. | An enemy may be noticed up to 0.1 s late. How bots play with it was not compared. | nothing: +0.001 ±0.003 / +0.004 ±0.003 ms. A quarter fewer rays, but keeping the books costs more than a ray | b2ac2f7 |

## Looked at and left alone

- **A table of what can be seen from where.** Built, tested against some 186,000 rays on both maps without one mistake, and thrown away. What can be proven hidden (pairs of boxes with one solid block between them) is 3 to 4 % of the lines
  bots ask about. A lookup in script costs 1.5 µs, the ray 2.1. At best it would save 0.002 ms per tick, for half a megabyte and 4 to 8 s of work per map. A table from samples would catch 15 to 24 %, but hide up to 1.3 % of enemies who can be seen.
- **Fewer sight rays.** There are about 3 to 4 per tick, some 200 a second for all 16 bots, 0.01 ms per tick. There is nothing left to gain.
- **A budget in milliseconds.** The turns count decisions instead: a clock would make the same match go differently on every machine.

# Stage 4: moving in C++

Both need the C++ library (`tools/native_build.sh`). Without it the scripts do the same as ever.

| | arena, before | arena, now | rooftops, before | rooftops, now |
|---|---|---|---|---|
| whole tick, mean | 1.278 | 0.822 (-0.456 ±0.010, -36 %) | 1.158 | 0.846 (-0.312 ±0.010, -27 %) |
| range of the 8 runs | 1.233 to 1.307 | 0.796 to 0.868 | 1.097 to 1.202 | 0.816 to 0.879 |
| the dearest 5 % of the ticks begin at | 1.672 | 1.204 | 1.547 | 1.254 |
| characters, weapons, pickups | 0.835 | 0.375 | 0.699 | 0.387 |

"Before" is this version (without stage 3) with both switches off, "now" with both on, as the game comes; 8 pairs in turns, on a machine that had other work as well.

| switch | kind | what is different inside | a player could notice | saves per tick, arena / rooftops | default | commit |
|---|---|---|---|---|---|---|
| `native_motor` | no-loss, but with a switch | All rules of moving (friction, acceleration, air control, jumps, steps, slides, rolls, throws, stamina) are one call into C++ per character and tick instead of some hundred lines of script. The scripts stay, for whoever has no library. | nothing: 90 s of every move on three levels, every signal on the way, and six seeded matches are the same to the last bit | 0.094 ±0.001 / 0.098 ±0.002 ms | on | 7137a45 |
| `native_mover` | changes places by fractions of a millimetre | A body that meets nothing new is not moved by the engine's `move_and_slide` (two to three tests of the hull against the map, each with up to four rounds of pushing out) but by one plain sweep and one ray. Walls, steps, edges, landings, take-offs and heads are left to the engine and the old rules. | see below; nothing found that is worse | 0.36 / 0.21 ms, on top of `native_motor` (the difference of two series, 8 pairs each) | **on**, by the owner's decision after playing a full match with it on 2026-12-30. Until then it was off, for one new snag in a gap exactly as high as the hull, and because on the arena it is a little less often the same as the engine's mover is with itself. `perf_switch native_mover 0` or `--perf-off=native_mover` brings the engine's mover back | 7137a45, 4ab4acb |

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

# Stages 1 to 4 together

As the game came then, with `native_mover` off, and the same with it on, which is how it comes now; 6 pairs of runs of 30 s per map in turns, nothing else running. In brackets the range of the runs; "±" is the standard error of the difference.

| ms per tick | arena, without `native_mover` | arena, with it | rooftops, without | rooftops, with it |
|---|---|---|---|---|
| whole tick, mean | 1.098 (1.046 to 1.128) | 0.752 (0.718 to 0.791), -0.346 ±0.013 | 0.964 (0.934 to 1.006) | 0.748 (0.725 to 0.762), -0.215 ±0.014 |
| the dearest 5 % begin at | 1.434 | 1.058 | 1.277 | 1.073 |
| the dearest 1 % begin at | 1.613 | 1.307 | 1.462 | 1.286 |
| dearest tick of a run | 2.156 | 1.910, -0.25 ±0.26 | 1.925 | **2.327, +0.40 ±0.10** |
| bot brains, mean | 0.315 | 0.325, +0.010 ±0.004 | 0.326 | 0.326, 0.000 ±0.005 |

With `native_mover` the single dearest tick of a run is dearer on the rooftops, not cheaper. It came from "characters, weapons, pickups"; why, and what was done about it, is under stage 5.

With the three bot switches off the merged version plays six seeded matches exactly as the game did before stage 3, with `native_motor` and with the scripts. With stage 3's switches as they come and `native_mover` off it plays them exactly as stage 3 does without stage 4. With `native_mover` on there is
nothing to compare with bit by bit: it moves bodies by fractions of a millimetre differently, and the matches part ways.

# Stage 5: the rest of the tick in C++

Needs the C++ library, like stage 4; without it the scripts do the same as ever. Everything here is no-loss: a match goes the same way to the last bit with each switch on or off, and when it is turned over in the middle.
Each has a switch all the same, so that a fault can be pinned down in seconds.

**How it was measured.** 6 pairs of runs of 30 s per map, the version before this stage and this one in turns, nothing else running. In brackets the range of the runs; "±" is the standard error of the difference.
As the game comes (`native_mover` on):

| ms per tick | arena, before | arena, now | rooftops, before | rooftops, now |
|---|---|---|---|---|
| whole tick, mean | 0.753 (0.749 to 0.757) | 0.626 (0.623 to 0.631), -0.127 ±0.001, -17 % | 0.747 (0.735 to 0.759) | 0.623 (0.618 to 0.629), -0.124 ±0.002, -17 % |
| the dearest 5 % begin at | 1.062 | 0.909 | 1.066 | 0.923 |
| the dearest 1 % begin at | 1.316 | 1.118 | 1.253 | 1.116 |
| dearest tick of a run | 1.897 | 1.507, -0.39 ±0.07 | 2.010 | 1.539, -0.47 ±0.08 |
| bot brains, mean | 0.324 | 0.249 | 0.331 | 0.252 |
| characters, weapons, pickups, mean | 0.363 | 0.311 | 0.350 | 0.305 |
| calls of script functions per tick | 788 | 429 | 730 | 409 |

The rooftops' numbers are from one build earlier; what changed after it (the chart of the ground is no longer copied, see below) cost time in two or three ticks of a match on the arena.

With the engine's mover (`--perf-off=native_mover`):

| ms per tick | arena, before | arena, now | rooftops, before | rooftops, now |
|---|---|---|---|---|
| whole tick, mean | 1.101 (1.050 to 1.145) | 0.981 (0.937 to 1.024), -0.120 ±0.002 | 0.959 (0.950 to 0.965) | 0.839 (0.834 to 0.846), -0.120 ±0.002 |
| the dearest 5 % / 1 % begin at | 1.427 / 1.607 | 1.306 / 1.494 | 1.272 / 1.459 | 1.150 / 1.340 |
| dearest tick of a run | 2.031 | 1.915 | 1.815 | 1.637 |

So `native_mover` saves 0.354 ±0.015 / 0.216 ±0.001 ms now, and the dearest tick is cheaper with it on both maps (by 0.42 ±0.05 / 0.11 ±0.06 ms), no longer dearer.

## Switches that are on (no-loss)

| switch | what is different inside | a player could notice | saves per tick, arena / rooftops |
|---|---|---|---|
| `native_bots` | What a bot does in every tick is one call into C++: following its way, turning its view with its errors, keeping off edges and team mates, roaming, and which enemies are worth a look. Decisions, fighting, cover, jumps over cover stay in script and are called when due. | nothing | 0.083 ±0.002 / 0.087 ±0.002 ms (4 pairs) |
| `native_characters` | The whole tick of a living character is one call: view, eye height, a weapon that is only held, the sea. Triggers, reloads, changes of weapon, sights stay in script. | nothing | 0.029 ±0.001 / 0.028 ±0.003 ms (3 pairs) |
| `native_pickups` | C++ watches whether anybody is near a weapon on the ground; the script is called when somebody is. | nothing | 0.022 ±0.005 / 0.016 ±0.005 ms (4 pairs) |
| `native_stride` | The longer steps of a runner are worked out in C++. | nothing | nothing per tick; 0.011 ±0.002 ms per drawn frame with all 16 in view, of 0.55 |

**Proof.** Six matches of 60 s (three per map) with the same places, views, shots, sounds and poses as before the stage, with each mover; twelve more of 120 s with the engine's mover and twenty of 120 s with the own one, without
the poses. `tests/test_native_match.gd` plays 20 s per map in C++, in script and changing over all the time.

## The dearest ticks

With `native_mover` the dearest tick of a run on the rooftops was 0.4 ms dearer than with the engine's mover. The reason was in the own mover: at a wall it asked everything twice. The straight move was tried at two heights, and
a step-up that led nowhere once more 5 mm lower. Near some huts and bridges of the rooftops one such question costs 45 to 110 µs, so one body at one wall took 1.4 ms. Now a try is left out where it cannot succeed: if the hull was stopped
higher up than a bump, and at a plain wall with the old floor still below. Where bodies end up is the same.

That took three attempts. The first version was wrong uphill, where the hull has climbed by the time it touches something, and at the round edges of rocks, where 5 mm lower may be told otherwise: 1 match in 12 went another way. Then a
version that makes every skipped try all the same, and reports each that would have led somewhere, played 60 matches of 2 minutes: none.

What is left at such a wall is the price of single questions to the engine.

## How bots play as the game comes now

The comparison of stage 3 was made with the engine's mover. Again with the own one, 30 matches of 4 minutes per map each (`tools/bot_compare.gd`):

| | arena, engine's mover | arena, as it comes | rooftops, engine's mover | rooftops, as it comes |
|---|---|---|---|---|
| kills a minute | 18.1 ±0.2 | 17.7 ±0.3 | 18.0 ±0.2 | 18.3 ±0.2 |
| shots that hit, % | 15.5 ±0.2 | 15.5 ±0.2 | 13.9 ±0.2 | 13.9 ±0.2 |
| from coming into view to being the target, s | 0.64 | 0.64 | 0.65 | 0.65 |
| from coming into view to the first shot, s | 0.95 ±0.01 | 0.96 ±0.01 | 0.94 ±0.01 | 0.96 ±0.01 |
| falls per match | 0 | 0.03 ±0.03 | 0.20 ±0.07 | 0.17 ±0.07 |
| times stuck | 74.4 ±2.0 | 77.8 ±2.3 | 137.2 ±3.3 | 137.3 ±2.4 |
| jumps over cover | 30.8 ±1.3 | 31.0 ±1.2 | 52.7 ±1.7 | 51.1 ±1.7 |

Of 58 figures one differs by more than 2 standard errors (weapons and rounds fetched from pads on the arena, 48.1 and 45.8, 2.4); chance alone makes about 3.

## Tried or measured, and left alone

- **Poses on other cores.** The 16 bodies in a thread group of the engine, arena, 4 pairs of 20 s. With the pool of 2 threads that the game has: 0.061 ms less per drawn frame, but the dearest 5 % of the frames 0.060 dearer. With 4 threads: 0.160 less of 0.538 when
  all 16 are in view, 0.044 ±0.002 less of 0.304 as a player sees a match. In turn every tick costs 0.013 ±0.003 more, and another 0.024 for the larger pool (the physics engine wakes all of it, as #64 found). At 60 pictures a second that is nothing gained. The effects at the muzzle
  would also have to stop following the pose directly, and there is an open report of crashes with thread groups and this renderer.
- **Bots on other cores.** Not built. Handing out work costs 27 to 63 µs. The brains take 250 µs in all, and most of that is decisions in script that read and change the same state in a fixed order.
- **Paths on other cores.** Asking for the next corner costs 0.005 ms per tick, the nearest place of the navmesh 0.006 to 0.012. Nothing to gain.
- **Per drawn frame.** About 0.54 ms with everybody in view, 0.30 as a player sees it. The rest is the engine's animation, the shadows on the ground (0.06 plus a ray each) and the values handed to the animation tree (0.05). C++ saves nothing on handing values
  to the engine, so these stay in script.
- **One node in C++ in place of `Character._physics_process`.** Not built. Only the way from the engine through the script is left of it, a call of under 1 µs for each of 16: about 0.01 ms (estimated).

## What is left

Of 0.62 ms about 0.31 are characters, weapons and pickups, 0.25 bots, 0.07 the physics engine. Most of the first is questions to the engine about the map (sweeps, contacts, `move_and_slide` at walls), which cost the same from any language.
In script no function takes more than 0.03 ms any more. Another large step would need cheaper collision shapes or fewer questions, not another language. The body as a capsule was turned down for now.

# Observability (ticket #96)

Nothing here makes the game faster, and nothing changes how it plays: seeded matches go the same way to the last bit as before the ticket, and with every level of measuring on as with none.

## What a player can notice

- **Reports name no hardware.** No processor or graphics card model, only cores, clock while playing, power source and governor, system, renderer, and the label typed with `--perf-label`.
- **`--perf-run` is the same match every time** (seed 1 on the arena), and as many ticks long on every machine. `--perf-seed=0` is the old way.
- **TIMING ON SCREEN** on the report's screen in place of LIVE NUMBERS ON/OFF: off, numbers, bars, bars and graph. Who had live numbers on has to switch them on again. `perf` in the console takes 0 to 3.
- **A match is measured only when asked**, and in full only by the dev build (`-dev-` in the download's name, `.dev` at the end of the version). Before, every match was. MEASURE EVERY MATCH on the report's screen brings that back.
- **The normal build has no instrumentation.** Its reports have frame rate, frame times, drawing and memory; the FPS counter is the same in both.
- **A `.json` beside every report** in place of the long line at its end.

## What is new for finding things

- One tree of named zones over scripts and C++, for every tick and frame, with a line for what has no name: 6.8 % of a tick and 3.7 % of a frame on the desktop without a window (49 % of a tick on the laptop before).
- Counts: questions to the engine by kind and by who asks, bots that thought, characters posed, sounds, shots, net messages and bytes, objects made.
- The tour, slow frames with what had just happened, a table of all frames, traces, the comparison of two sets of reports.

## What it costs

Exported release builds on the desktop, of 1.1 ms for a tick and the scripts of a frame; the table is in [OBSERVABILITY.md](OBSERVABILITY.md).

- The normal build, and the dev build until something is asked of it: within 3 µs of the game before, which is the noise.
- The dev build while it measures: 10 µs (0.9 %) for the coarse level, 82 to 89 (7.5 to 8 %) for any closer one or all. The rest of the work is done by a thread of its own, 2 to 3 ms for every second of a match.

## Gone

`TickCost`, `tools/tick_profile.gd` and `tools/tick_probe.gd`: `--perf-run --perf-levels=detail,queries` says the same and more, in an exported dev build too. The old one could time every single function; this one times what has a zone.

# Hitches: the first tick and the first shot (ticket #105)

Two freezes came back in every one of the laptop's runs. Both were work that was done the moment it was first needed. It is now done behind the loading screen. What a match plays like is the same: `--perf-run=8 --perf-seed=1` has the
fingerprint `e7dba9fb` after 512 ticks before and after.

## The first tick: 1.6 s (found by measuring)

A seeded match does not begin before the bots' chart of the ground is there, so that it goes the same way every time. The chart was only begun at the end of the countdown, in the same tick that then waited for it. So
this freeze was in performance runs and tours **only**. A match somebody plays never waited: the chart was made beside it, on another core, while the bots already ran. What such a match did have in its first tick was the work around it on the game's own thread
(93 ms for that frame in one of the laptop's older, played matches, 69 of them in the tick).

- The chart is begun when the level is there, before anybody is placed. A seeded match waits for it behind the loading screen. Others do not wait; the chart is ready during the countdown.
- What bots gather about the map besides (cover, vantage points) is gathered in the countdown, not in the tick in which they start.

Headless on the desktop, 3 runs each, `--perf-run=8 --perf-seed=1`:

| | before | after |
|---|---|---|
| the tick in which the match begins, ms | 758.9, 751.1, 740.5 | 2.9, 3.5, 2.8 |
| longest frame of the first 5 s, ms | 765.7, 758.0, 747.3 | 12.4, 14.1, 12.6 (the first one of all) |
| frames over 33 ms in the first 5 s | 1, 1, 1 | 0, 0, 0 |
| longest frame afterwards, ms | 8.4, 8.3, 8.5 | 8.1, 8.4, 9.0 |
| loading this seeded match, s | 0.1 | 0.8 (the wait has moved here) |
| loading a match that is played (no seed), ms | 34 to 38, the first one 50 to 51 | 36 to 42, the first one 53 to 60 |

## The first shot: 50 to 120 ms (found by reading, not measured)

Without a window nothing is drawn, so the following comes from the laptop's reports, our code and the source of Godot 4.7.1 (`drivers/gles3/shader_gles3.cpp` and `.h`, `particles_storage.cpp`, `rasterizer_gles3.cpp`).

- The laptop's reports put all of the time in `draw`, in the frames right after the first shot.
- A shader of the Compatibility renderer is got ready when something is first drawn with it, on the spot, and the frame waits (`_version_bind_shader`).
- The cache on the disk saves compiling from source, not that wait. At the first use the file is read, and **every** version in it is handed to the driver: the four that Godot always makes, and each one
  that was ever needed for some fog or light. What the driver still does at the first real draw comes on top. That is why the freeze came in every run although the cache was there.
- The first shot of a match shows several shaders at once that nothing has worn so far: the tracer, the glow of the muzzle flash in the world and that of the own gun, and the sparks, which need two, one to be drawn and one that moves them. The volt
  rifle adds its lightning. A hammer adds the shockwave, a fall into the sea the drops. Meshes and pictures are not it: those are handed over when they are loaded.
- Of the 70 ms at `heavy_pistol in hand` the cause is not known. All guns wear the same two shaders, which the SMG has shown before. It may be something else that was first seen then.

Everything is now drawn once while loading (`WarmUp`, see `docs/ARCHITECTURE.md`, Loading). The same way is recommended by Godot's manual for this renderer, which has no ubershaders and no compiling ahead ("Reducing stutter from shader (pipeline)
compilations"). Unreal's older shader cache could draw recorded states ahead, and its newer one prepares them when something is loaded [summary]. We draw without showing the picture (`RenderingServer.force_draw(false)`), so there is nothing to
cover up and no tick goes by.

The switch `draw_ahead` (on) turns this off, to compare on one and the same build: `--perf-off=draw_ahead`. It changes nothing about how a match goes. The report says how long it took, in the line "loading the match".
