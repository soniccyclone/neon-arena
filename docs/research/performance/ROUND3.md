# Performance, round 3: what the map is made of, and the shape of the body (ticket #79)

## Outcome: not built

The issue was closed on 2026-12-31 because the ceiling for both levers is about 17 % of a tick (arena) and the recommended changes would save an estimated 8 to 14 %. The next step is instrumentation (issue #96).

What follows is the proposal as it was written, kept for its findings. Nothing in the game has changed. Corrected since: the laptop figures, which were estimates and are now the owner's measured runs. The measuring tools are `tools/blocks_*.gd`, and
`tools/blocks_dump.py` in the Blender repo.

**Not everything here can be repeated as it stands.** Two things were measured with C++ code that is not in the repo. A trial class, `NeonTrial`, gave the "step" column of the table of single questions (and the figures for a step in the dearest places), and
everything under "The old idea: asking the blocks ourselves": the cost of our own test and how often the filter was right. A scratch copy of the library with timers around its engine calls gave the table "What the time goes into now", and so the 17 and 14 %.
The class was removed because nothing used it. All other figures come from the tools that are here.

## In short

- **The ticket's premise no longer holds.** Before round 2, testing the body against the map was a third to two fifths of a tick. With `native_mover` on, everything that walking bodies ask the engine is
  **17 % of a tick on the arena and 14 % on the rooftops** (0.10 and 0.09 ms of about 0.6, measured). That is the most either of the ticket's two levers could give if collision became free.
- **Convex blocks as such give little.** What helps is that the map is cut into many small bodies, and today's triangles can be cut just as well. Cut up, the triangle map saves about 3 % of the arena's tick
  and 7 % of the rooftops'. As blocks it saves 4 % and 8 %, within the noise of the same.
- **Another shape for the body: no.** The capsule stops climbing steps that are climbed today and slides off edges. The box gets stuck in gaps a player fits through today. Both break the owner's rules, and with the new
  mover they hardly save anything in the mean.
- **What the old shooters really had was their own quick question to the map.** Tried here: 19 to 37 times cheaper than the engine's test on today's map. Used only as a filter ("nothing is near, so do not ask the engine") it was never wrong in 4955
  recorded moves, and 93 to 94 % of them needed nothing more.
- **Recommended:** first cut the triangle meshes into pieces, then the filter. Together perhaps 8 to 14 % of a tick (estimate). **That does not bring the laptop under 2 ms.** The laptop has since been measured (below): most of its gap is the power state.

## How it was measured

On the development desktop, without a window, with the debug library and the packaged editor build of Godot 4.7.1. Ratios carry over to another machine better than microseconds do. All kinds of map and body were asked in turns, in
changing order, within the same second. The machine was quiet (load about 1).

- Single questions: 800 and then 500 places and speeds out of a recorded match of 16 bots, 4 to 5 rounds. The ratios spread by 0.01 or less within a run; between the two runs, which drew different places, the
  means differ by up to 0.09 and the dearest 5 % by up to 0.3.
- Whole ticks: a running match in which the map is swapped every second, 50 turns with one seed and 25 with each of three more. **The error of one run is about 2 % of a tick, and the seeds differ by as much**, so differences of less than about
  3 % are not proven.

## What the time goes into now

The engine calls of a match were timed one by one, in a scratch copy of the library (60 s per map, two runs that agree within 4 %). Microseconds per tick, all 16 bodies together:

| question to the engine | arena | rooftops |
|---|---|---|
| the mover's one test along the way | 36 | 31 |
| the mover's look at the floor (a ray, or a contact question at edges) | 30 | 19 |
| `move_and_slide`, in the 3 to 4 % of moves the mover hands over | 23 | 21 |
| tries for steps and room to stand up | 13 | 17 |
| **all of it** | **about 102** | **about 88** |
| whole tick, for comparison | about 600 | about 610 |

Two things to take from it. The few moves that are handed over cost more than a third of all collision. And the bots' own questions to the map (lines of sight, jumps over cover) are another 35 or so, which the same means would make
cheaper. The rest of a tick is not collision: about 0.25 ms are the bots' brains, and about 0.2 ms the rest of the characters, weapons and pickups.

## Prior art

| who | the player | the map | read |
|---|---|---|---|
| Quake (1996) | an upright box 32 x 32 x 56 units that never turns | convex blocks, stored a second time already grown by the player's box, so that a moving body becomes a moving point | published source |
| Quake 2, Quake 3 | the same kind of box (30 wide in Quake 3, lower when crouched) | convex blocks whose faces are pushed out by the body when asked. Quake 3 also has a capsule, which is not what its players use | published source |
| Half-Life, Source | a box 32 wide, 72 high, 36 crouched | the same idea | official SDKs |
| MDK2 (2000) | an **upright cylinder** | faces pushed out by the cylinder when asked; 2.5 to 3.5 times the price of a ray | article by its author, Stan Melax |
| Neverwinter Nights | - | trees of boxes over plain triangles | the same article |
| Unreal 1 and 2 | an upright cylinder in name | later documentation of the same engine family describes the moves as box checks | wiki read; the later documentation only as a search excerpt |

Nothing first-hand was found on Halo, Call of Duty, Tribes or GunZ, and GunZ's circulating source was not opened. No code was copied or translated.

Why it was cheap: the body never turns, one sweep answers the whole step, and most blocks are ruled out by one comparison. It was the question that was cheap, more than the box. **Capsules were not the habit of those shooters, and an upright
cylinder like ours has a precedent.**

About our engine:

- **Jolt.** Its author expects a few mesh bodies to do better than many convex shapes, advises compounds of "a couple of bodies per room" otherwise, and says to profile
  ([discussion 1515](https://github.com/jrouwe/JoltPhysics/discussions/1515)). For us the many small bodies won, because the engine works through every body it touches as a whole.
  Smoothing over inner edges works only within one body ([Jolt documentation](https://jrouwe.github.io/JoltPhysics/)).
- **Godot.** Its `body_test_motion` has no real sweep: up to 4 rounds of pushing out, then for each body touched a search of 4 to 16 overlap tests (engine source of our version). The documentation calls boxes the most reliable shape but wider
  across the corner, and capsules poor for exact platforming
  ([troubleshooting](https://docs.godotengine.org/en/4.8/tutorials/physics/troubleshooting_physics_issues.html), [Jolt in Godot](https://docs.godotengine.org/en/4.4/tutorials/physics/using_jolt_physics.html)).
  No published measurement of triangles against convex shapes for characters was found.

## Our maps as blocks

Every solid piece goes through one function of the map scripts, so they can write the blocks beside the mesh without guessing. Counted by running the scripts:

| | arena | rooftops |
|---|---|---|
| solid today | 7945 triangles, 14 bodies | 4944 triangles, 11 bodies |
| convex pieces | **400**: 318 boxes, 22 upright prisms, 60 other hulls | **359**: 279 boxes, 40 prisms, 40 other hulls |
| not convex | the uneven ground and two platforms (1453 triangles), cliffs (336), the island's sides (472), 4 boat hulls (64) | 2 halves of the helicopter cabin (50), the street (2) |

- The hard pieces should stay triangles. Turned into one hull each, a boat would be up to 0.77 m off, and the ground cannot be a hull at all.
- **Nothing gets lost.** Rays straight down every 21 cm found the same 194,191 and 475,184 places to stand, at most 0.24 mm apart. Of 40,000 shots per map one met something else: on the rooftops, one that passes a corner of the mesh.
- **Navmesh.** It is baked from the triangles. As long as those stay in the map file for baking, it does not change.
- **Bots.** `BotGround` reads triangle meshes only. On a map of blocks it would find nothing and say nothing. Blocks need a change there; triangles cut into pieces do not. Two map tests also look for today's body names and shapes.
- **Shots and sight** become 25 to 35 % cheaper per ray on a map in pieces.
- **Loading.** Building the bodies takes 6 to 15 ms per map in all variants. Memory was not measured.

## Measurements

### One question, in ratio to today (below 1 is cheaper)

"step" is the game's own mover, "engine" is `move_and_slide`. Both runs, where they differ.

| map | body | arena: step | engine | ray | rooftops: step | engine | ray |
|---|---|---|---|---|---|---|---|
| triangles, as today | cylinder, as today | 1 (3.9 to 4.3 µs) | 1 (27 to 29 µs) | 1 (1.3 µs) | 1 (4.3 to 4.6 µs) | 1 (25 to 26 µs) | 1 (1.4 µs) |
| | rounded rim | 0.99 | 0.75 | 1 | 0.88 to 0.92 | 0.80 | 1 |
| | capsule | 1.01 to 1.10 | 0.52 | 1 | 0.76 to 0.81 | 0.67 | 1 |
| | box | 1.02 to 1.06 | 0.85 | 1 | 0.88 to 0.91 | 0.92 | 1 |
| blocks, bodies as today | cylinder | 0.95 to 0.98 | 1.00 | 0.98 | 0.82 to 0.86 | 0.84 | 0.97 |
| **triangles, a body per piece** | cylinder | **0.70 to 0.73** | 0.85 | 0.75 | **0.61** | 0.71 | 0.72 |
| blocks, a body per piece | cylinder | 0.71 | 0.87 | 0.70 | 0.47 to 0.49 | 0.60 | 0.64 |
| blocks with rounded edges, a body per piece | cylinder | 0.70 | 0.77 | 0.70 | 0.40 to 0.43 | 0.46 | 0.64 |

(The rooftops' triangles in pieces are from the second run only. In the first, the tool had left out the roof tops.)

In the dearest places the differences are larger. On the rooftops a step there costs 0.83 of today with cut triangles, 0.38 to 0.46 with blocks, and 0.21 to 0.26 with a capsule on today's map.

### Whole ticks in a running match

Difference to today's map in ms per tick, for the four seeds one after another; each has an error of about 0.01 to 0.02:

| map | arena (today 0.60 to 0.65) | mean | rooftops (today 0.62 to 0.65) | mean |
|---|---|---|---|---|
| triangles, a body per piece | -0.010, -0.008, -0.020, -0.051 | -0.022 (3 to 4 %) | -0.025, -0.056, -0.048, -0.052 | -0.045 (7 %) |
| blocks, a body per piece | -0.012, -0.001, -0.039, -0.048 | -0.025 (4 %) | -0.041, -0.045, -0.063, -0.058 | -0.052 (8 %) |
| blocks with rounded edges | -0.015, -0.022, -0.025, -0.055 | -0.029 (5 %) | -0.044, -0.076, -0.067, -0.075 | -0.066 (10 %) |

Blocks kept in as few bodies as today saved nothing that could be told from noise. On the rooftops the dearest 1 % of the ticks begin 13 to 24 % lower with blocks, and 3 to 21 % lower with cut triangles.

### Does it move the same?

First, 417 set tries on steps, stairs, ledges, rims, gaps, low roofs, seams and ramps (`tools/blocks_ledges.gd`), against today with the same mover:

| | tries that end differently | largest difference | what happens |
|---|---|---|---|
| **triangles, a body per piece** | **0** | **1 cm**, along a wall in pieces; else 0.3 mm | nothing |
| blocks, a body per piece | 0 | 1.2 m, along a wall in pieces | in one of 12 slides along a wall the body catches on a seam that it passes today. Under low roofs once 0.25 m; everything else within 5 mm |
| blocks with rounded edges | 3 | 2 m | standing on the outermost centimetre of an edge no longer holds |
| cylinder with a rounded rim (engine's mover) | 1 | - | 8 snags on stairs where there were none |
| **capsule** (engine's mover) | **116** | - | 71 of 168 steps and 18 of 27 stairs end differently (steps of 0.2 m and more are no longer climbed), 12 of 27 stands at an edge slip off |
| **box** (engine's mover) | **20** | - | stuck in 12 of 21 narrow gaps, stands further over edges |

Then 150 stretches of 6 s per map with random inputs of every kind (`tools/blocks_walk.gd`). The yardstick is today's map with the start moved by 1 mm:

| | same jumps, landings and rolls in the same ticks: arena, rooftops | 90 % of the stretches stay within |
|---|---|---|
| today, begun 1 mm aside | 148, 149 of 150 | 1 cm |
| **triangles, a body per piece** | 147, 150 | 1 cm |
| blocks, a body per piece | 148, 150 | 1 cm |
| blocks with rounded edges | 141, 142 | 0.3 m |
| rounded rim (engine's mover) | 145, 148 | 2 cm |
| capsule (engine's mover) | 126, 106 | 0.7 m, 2.1 m |
| box (engine's mover) | 99, 84 | 5 m, 10 m |

With `native_mover` switched off, one more thing shows: blocks end 8 of the 90 tries at a ledge differently, all at 1.50 m, the very limit of a jump. With the game's own mover none does.

Nobody went through a wall in any variant. These random runs hardly ever go up a step; the set tries cover that.

The game's own mover knows the cylinder only, so the other bodies walked with the engine's. A mover fitted to them might climb steps better, but it would be a new feel.

### The old idea: asking the blocks ourselves

`NeonTrial` keeps all blocks and the remaining triangles in one tree and moves a point through blocks grown by our cylinder (the class and its tool are no longer in the repo):

| | arena | rooftops |
|---|---|---|
| the engine's test on today's map | 1.6 to 1.7 µs | 2.4 µs |
| the engine's test on a map in pieces | 1.0 µs | 1.0 µs |
| our own, from the blocks | 0.065 µs | 0.064 µs |
| our own, from today's triangles alone | 0.085 µs | 0.126 µs |
| moves clear for a body 2 cm wider | 94.3 % of 2471 | 92.7 % of 2484 |
| of those, the engine met something in | **0** | **0** |

- Our figure is a best case: the same question 64 times in a row, everything at hand. In a match I would expect a few tenths of a microsecond (estimate).
- As it is, it may only be used as a filter. Its slanted blocks are a little too large at sharp edges, so in 5 of 1600 moves it stopped a body that the engine lets pass. It never let one pass that the engine stops.

**It does not need the blocks.** Built from nothing but today's collision triangles when the map loads (about 1 ms), the filter lets 92.9 and 92.1 % of the moves through and was not wrong either. It then needs no change to the map scripts, and cannot
fall out of step with the map, because it is made from the very triangles the engine uses.

## The plan

Each stage is a switch of its own in `game/perf/perf_switches.gd`, off until the owner has played it, and is measured alone. Today's collision stays in the game behind the switch. Bots go through the same code as players in every stage.
The savings overlap: the cheaper the engine's test, the less the filter saves.

### Stage 0: the laptop run (no code), largely answered

The owner has made the runs on battery and plugged in; see "The laptop, measured". Only the comparison with everything switched off is missing.

### Stage 1: the map in pieces (`map_pieces`)

- **What changes.** The same triangles in about 520 bodies on the arena and 360 on the rooftops, one per piece of the map script, the ground in squares of 12 m. The map scripts write which triangle belongs to which piece.
- **Saves.** 3 to 4 % of the arena's tick, 7 % of the rooftops' (measured). On the laptop the arena's share would be about 0.2 ms of the measured 5.17 on battery (estimate).
- **Risk to the feel.** The smallest of all: the surfaces are the same. Only the smoothing over seams stops at the border of a piece.
- **Proof before the owner plays.** The ledge tries end the same in every case; `mover_proof` no worse than its own 1 mm yardstick; the ground check finds every place to stand; an hour of `mover_soak` with nobody in or through a wall; the movement recording
  within its tolerance; the same navmesh.
- **Given up if** a snag turns up that today's map does not have, or a repeat measurement on the rooftops shows less than 4 %.

### Stage 2: a quick look before asking the engine (`near_filter`)

- **What changes.** Our own code, with a list made from the map's own triangles at loading, asks whether anything solid is within 2 cm of the way. If not, the body moves on without the engine's test. If so, everything goes as today. It must know the other bodies too; they are upright cylinders and cheap to check.
- **Saves.** At most the share of that one test: 0.036 and 0.031 ms, about 5 to 6 % of a tick on today's map, less after stage 1. Letting it answer the look at the floor as well could add up to 5 % and 3 %, but the height of the floor then comes from our
  arithmetic, so that is a step and a switch of its own (`near_floor`). All estimates from the measured shares.
- **Risk to the feel.** None from the way itself as long as the filter is never wrong, since the engine's answer would have been "all of it". A wrong "clear" would let a body into a wall, so that is what has to be proven.
- **Proof.** A test mode that asks both, over an hour of `mover_soak` per map, with no disagreement at all; then the proofs of stage 1.
- **Given up if** there is a single wrong "clear" that cannot be explained and closed, or if it saves less than 3 % after stage 1.

### Stage 3, only if wanted: walls and steps in our own mover

- The 3 to 4 % of moves handed to the engine cost 0.035 to 0.04 ms, about 6 % of a tick, and sit in the dearest ticks. Doing them ourselves means our own sliding along walls and our own steps. **This is where the feel lives, and so by far the riskiest item.** I would not start it unless
  measurements on the laptop say that it matters.

### Not recommended

- **Blocks in place of triangles.** They save about 1 % of a tick more than cut triangles, which is not proven, for a new seam to catch on and a change to the bots' chart. Even the filter does without them.
- **Rounded blocks, a rounded rim, a capsule, a box.** See above. A box would be 41 % wider across its corners than our cylinder.

### What this does not do

If walking bodies asked the engine nothing at all, a sixth of the tick would be gone. I expect 8 to 14 % from the first two stages, the upper end with the floor: on the laptop about 4.4 to 4.8 ms where 5.17 are measured on battery, and 2.4 to 2.6 where 2.79 are measured plugged in (estimates). **Under 2 ms is not to be had from collision.** The larger parts are the bots' brains (about 40 % of a tick)
and the rest of the characters' tick (about 35 %).

## Decisions for the owner

1. **What to build.** (a) Stage 1, then stage 2 (recommended). (b) Stage 1 only: the least risk, about half the gain. (c) Nothing: collision is no longer where the time is, and the work goes to bots and characters instead.
2. **The body.** (a) Keep the cylinder (recommended). (b) Try the capsule or the box behind a switch anyway, knowing what the tries above show.
3. **How strict "the same feel" is.** (a) No worse than today's map begun 1 mm aside (recommended). (b) Stricter: identical to the last bit. That rules out stage 1.
4. **The target.** Keep "under 2 ms on the laptop on battery", or set it anew now that the clock is known: 1.1 GHz.

## The laptop, measured

The owner's runs with release v2026.12.30-10, a bot match of 30 s on the arena (the map with the lighthouse), from the comment on issue #79:

| | on battery | plugged in |
|---|---|---|
| one tick | **5.17 ms** | **2.79 ms** |
| of that, movement | 1.05 ms | 0.60 ms |
| clock of the game's core while playing | 1.10 GHz (0.70 to 2.38) | 1.88 GHz (1.10 to 3.40) |
| frame rate, 1 % low | 51.8 fps, 19.3 | 59.6 fps, 34.4 |

- This file first used an estimate of 3.3 to 3.4 ms on battery, by multiplying the desktop's tick by the old factor of 5.2 to 5.5. **That was wrong:** the factor is now about 8.
- The rule written here before the runs was: if the clock on battery is about 1.2 to 1.5 GHz, the power state explains most of the gap. It is lower still, on a processor that can reach 4.2 GHz. From battery to plugged in the clock rises 1.7 times
  and the tick gets 1.9 times faster, so the two go together. The power state alone is worth far more than all stages here.
- 2 ms on battery is a very hard target at that clock: it asks for 2.6 times less work.
- Still open: whether the system lowers the clock further the less the game has to do, which would hide savings. One run on battery with everything switched off would show it: `./neon-arena.x86_64 -- --perf-run=30 --perf-off=all --no-native`

## Corrections to earlier notes

- The "4 cm margin" of `hull_margin` is really about 3 cm: the engine allows at most 8 % of the thinnest half side.
- The rooftops have 4944 solid triangles in 11 bodies since ticket #68, not 4462 in 10.
- "Cutting the map into pieces saved only 4 to 20 %" (round 2) holds for the engine's whole move with pieces of 12 m. With the new mover and one body per piece a step gets 27 to 39 % cheaper.

## Not measured, not verified

- Nothing of the variants here on the laptop. What they would save there is the desktop's share of the laptop's measured tick.
- The exported release build; all figures are from the debug library, and its shares may differ a little.
- Memory. Matches over the network. How anything here feels to a person.
- The filter inside a real match: its saving is calculated from shares, not measured.
- Whether the seam that catches on blocks exists on our two maps. The random runs did not find it.

## Repeating it

In the Blender repo: `blender -b --python tools/blocks_dump.py -- --out=<game repo>/.ticket/blocks`. Then in the game repo, each with `godot --headless --path . --fixed-fps 64 -s`: `tools/blocks_record.gd` first (the recorded match),
`tools/blocks_bench.gd` (single questions), `tools/blocks_match.gd` (whole ticks), `tools/blocks_ledges.gd` and `tools/blocks_walk.gd` (moving the same), `tools/blocks_ground.gd` (solid in the same places). `blocks_bench.gd` no longer has the column "step", for which it needed the trial class.

## Sources

Read: the published source of [Quake](https://github.com/id-Software/Quake), [Quake 2](https://github.com/id-Software/Quake-2) and [Quake 3](https://github.com/id-Software/Quake-III-Arena); the [Half-Life](https://github.com/ValveSoftware/halflife) and
[Source 2013](https://github.com/ValveSoftware/source-sdk-2013) SDKs (player size and movement); Godot 4.7.1's Jolt module and the Jolt version in it; Stan Melax,
[BSP Collision Detection As Used In MDK2 and NeverWinter Nights](https://www.gamedeveloper.com/programming/bsp-collision-detection-as-used-in-mdk2-and-neverwinter-nights); the Unreal wiki's page on the collision cylinder (unrealarchive.org); the Jolt and Godot pages linked above.
Seen only as a search excerpt: Epic's UDK collision guide (the page refused to open) and the Valve developer wiki on bounding boxes.
