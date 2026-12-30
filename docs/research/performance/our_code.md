# Ticket 71: what our own code costs (measurement only)

Everything is a bots-only 8 v 8 match, headless, fixed seed, one frame for each tick, on the desktop, unless it says "laptop".
"M" = measured, "E" = estimated or inferred. Laptop figures come from the owner's four reports of v2026.12.30-7.

## In short

1. **The hull against the map is the largest single cost.** Moving 16 bodies is 42 % of a tick on the arena, 33 % on the rooftops (M). It is all inside the engine's C++.
2. **GDScript itself is 45 % (arena) to 53 % (rooftops) of a tick** (M). A perfect port of every script to C++ could save at most that: 7.1 ms to about 3.9 ms on the laptop (E). It cannot reach 2 ms alone.
3. **Charge 1 (naive checks): partly right.** One `move_and_slide` walks a map mesh about 65 times and tests about 160 triangles (M), where only about 3 triangles are near a hull (M). But the cause is mostly how the engine searches, times our choice of hull shape, and not the size of the map: cutting the map into better pieces saved only 4 to 20 % of a move (M), another hull shape 30 to 57 % (M).
4. **Charge 2 (one core): right.** Practically the whole tick is on the main thread; the workers do 0.02 ms per tick (M). Queries and script work do scale over threads, with identical answers (M).
5. The laptop is about 5.2 times slower per tick. Its report cannot say why; the next one will show the real clock.

## 1. Where one tick goes

Method: Linux `perf`, 1500 samples a second of the main thread with full call stacks and the engine's debug symbols, 46 s of match for each map, seed 1. It changes nothing in the game and slows it by under 2 % (tick 1.387 ms sampled, 1.361 not). One run per map, about 10 000 samples, so a row of 1 % is good to about +-0.15 points. Where stacks were cut off inside the physics engine (19 % of the arena samples) they were assigned by the function they were in.

| part of a tick | arena ms | % | rooftops ms | % |
|---|---|---|---|---|
| hull against map: push-out of overlaps ("recover") | 0.160 | 11.5 | 0.128 | 10.4 |
| hull against map: sweep, a binary search | 0.165 | 11.9 | 0.136 | 11.0 |
| hull against map: contacts | 0.056 | 4.0 | 0.048 | 3.9 |
| hull against map: the rest, nearly all penetration depth (EPA) whose step is unknown | 0.198 | 14.3 | 0.095 | 7.7 |
| **hull against map, together** | **0.579** | **42** | **0.407** | **33** |
| script: bytecode loop | 0.202 | 14.6 | 0.211 | 17.2 |
| script: Variants, reference counts, built-in functions | 0.216 | 15.6 | 0.213 | 17.3 |
| script: properties looked up by name | 0.186 | 13.4 | 0.197 | 16.0 |
| script: call dispatch | 0.025 | 1.8 | 0.029 | 2.4 |
| **script, together** | **0.629** | **45** | **0.650** | **53** |
| positional sound players (engine) | 0.058 | 4.2 | 0.047 | 3.8 |
| rays | 0.032 | 2.3 | 0.033 | 2.6 |
| transforms passed on to children and server | 0.027 | 1.9 | 0.027 | 2.2 |
| navigation | 0.024 | 1.7 | 0.024 | 1.9 |
| the physics engine's own step | 0.018 | 1.3 | 0.018 | 1.5 |
| other engine | 0.020 | 1.4 | 0.024 | 2.0 |
| **whole tick** | **1.387** | | **1.230** | |

The bots' jump-over-cover sweeps (`cast_motion`, about 0.01 ms) are inside the sweep row.

Repeatability without any probe (3 seeds, 30 s): arena 1.36, 1.39, 1.37 ms; rooftops 1.21, 1.20, 1.26. An official release build gives the same as the editor build used here within 5 % (2 seeds, both maps), so the profile holds for what players run.

### By script (own time, without what they call)

Method: `tools/tick_profile.gd --level=2`, mean of seeds 1 and 2, 40 s each. The stamps nearly double the tick (1.36 to 2.3 ms). Their cost is taken off, but small functions still look too dear: read this as a ranking. `[f]` runs per frame and is not part of a tick.

| script | arena ms | calls/tick | rooftops ms |
|---|---|---|---|
| engine: move_and_slide | 0.546 | 16 | 0.379 |
| character_motor | 0.185 | 127 | 0.194 |
| bot_nav | 0.152 | 113 | 0.159 |
| character | 0.110 | 143 | 0.116 |
| avatar_visual [f] | 0.096 | 46 | 0.101 |
| weapon_pickup (partly [f]) | 0.094 | 181 | 0.088 |
| bot_brain | 0.080 | 42 | 0.086 |
| engine: intersect_ray (partly [f]) | 0.077 | 37 | 0.080 |
| bot_senses | 0.071 | 35 | 0.072 |
| blob_shadow [f] | 0.069 | 16 | 0.072 |
| weapon_handler | 0.060 | 68 | 0.064 |
| bot_aim | 0.055 | 51 | 0.057 |
| stride_modifier [f] | 0.043 | 36 | 0.045 |
| bot_grab | 0.039 | 18 | 0.038 |
| bot_gun | 0.036 | 40 | 0.036 |
| character_audio | 0.033 | 19 | 0.035 |

About 1070 to 1090 script functions are called per tick and frame together, some 65 for each character. No single function stands out: script cost is spread thin. Single functions are in `runs/level2b_s1.txt` and `_s2.txt`.

Dearest single calls (M, seed 1, with probes): a bot surveying a jump over cover (`BotVault.look`) 1.6 ms, `BotBrain._think` 0.7 ms, swapping a weapon 0.65 ms, a respawn place 0.5 ms. One of these can double a tick.

## 2. Every world query

Arena / rooftops, seed 1, 40 s (M). Times include about 0.6 us of probe and dispatch.

| who | call | per tick | us each | reach | mask |
|---|---|---|---|---|---|
| every living character | move_and_slide | 14.8 / 15.0 | 35.6 / 26.0 | 0.06 m on average | world + enemy bodies |
| the dead | move_and_slide | 1.25 / 1.05 | 23.7 / 25.9 | 0 m | world |
| step-up (hull met a wall) | test_move | 0.71 / 0.98 | 19.7 / 21.6 | 0.3 m | world + enemy bodies |
| bot: is there a drop ahead | ray | 14.7 / 15.0 | 3.1 / 3.3 | 41 m down | world |
| blob shadow [per frame] | ray | 16 / 16 | 3.2 / 3.5 | 3.5 m down | world |
| bot: can I see them | ray | 3.4 / 2.8 | 2.5 / 2.9 | 30 m | world |
| bot: way over cover | ray | 1.6 / 1.0 | 2.2 / 2.4 | 8 m | world |
| bot: jump over cover | cast_motion | 0.83 / 1.75 | 13.3 / 9.5 | 2.8 m | world |
| bot: jump over cover | intersect_shape | 0.81 / 1.67 | 1.9 / 1.8 | - | world |
| bot: next corner of the path | get_next_path_position | 7.9 / 7.9 | 1.6 | - | - |
| bot: is this on the navmesh | map_get_closest_point | 0.38 / 0.52 | 39 / 37 | whole navmesh | - |
| footstep: grass or stone | ray | 0.39 / 0.39 | 3.6 | 0.8 m | world |
| a shot | ray | 0.22 / 0.21 | 4.7 | 154 m | world + hitboxes |
| line of sight, mainly for picking a respawn place | ray | 0.18 / 0.09 | 2.8 | 60 m | world |

**A human** makes one `move_and_slide` per tick, a step-up test (3 to 4 `test_move`) on ticks that meet a wall, a headroom test when standing up, and a ray per shot. **A bot** adds one 41 m ray in every tick and the rest now and then; seeing is already spread out.

**What could be hit:** a hull moves about 6 cm per tick. World triangles whose box touches a standing hull: mean 3.3 (arena, 180 marker places), 2.7 (rooftops, 282). Of enemies, only those within about a metre.

**What is asked** (M, calls counted with a debugger over 64 ticks, one stretch per map):

| per move_and_slide | arena | rooftops |
|---|---|---|
| hull motions tried (slide, then snap to the floor); includes the few `test_move` | 1.7 | 1.9 |
| walks through a map mesh | 65 | 75 |
| triangles tested | 161 | 83 |
| penetration-depth solutions (EPA) | 17 | 15 |

Why (read in the engine source, 4.7.1, `jolt_physics_direct_space_state_3d.cpp`): each motion runs up to 4 push-out rounds, then a **binary search of 4 to 16 steps per touching body** in place of a real sweep, then one contact query. Every step is a full hull-against-mesh test on every candidate body, and internal edge removal is on by default.

**How the world is built** (M): only concave triangle meshes, one for each kind of thing and each spanning the whole map. Arena: 14 bodies, 7945 triangles. Rooftops: 10 bodies, 4462 triangles. So their boxes overlap everywhere: a standing hull touches the boxes of 6 bodies on average, and a ray visits about 6. The first, coarse sorting-out does little; the tree inside each mesh does the work.

**And how much that matters.** 5755 (arena) and 5770 (rooftops) moves of a real match replayed one by one (M; 3 passes, within 2 %). us for each `move_and_slide`:

| | arena | rooftops |
|---|---|---|
| as the game (cylinder, no margin) | 28.8 | 19.5 |
| capsule of the same size | 12.5 | 13.6 |
| 1 push-out round in place of 4 | 20.9 | 14.4 |
| no internal edge removal | 27.1 | 18.8 |
| both of those | 18.6 | 13.2 |
| capsule and both | 9.4 | 8.8 |

The settings runs each recorded their own match, so they compare averages over slightly different moves. In a second set (hull 0.40 m wide and snap 0.35 m in place of 0.38 and 0.45):

| | arena | rooftops |
|---|---|---|
| cylinder, no margin | 30.9 | 21.2 |
| cylinder, margin 0.04 | 21.2 | 17.3 |
| box | 24.6 | 19.1 |
| capsule | 11.2 | 12.8 |
| cylinder, all the map in 1 mesh | 27.4 | 17.0 |
| cylinder, 32 m pieces | 28.1 | 17.2 |
| cylinder, 8 m pieces | 29.5 | 17.8 |

These are costs, not proposals. Any of them can change how movement feels: the code says the sharp rim is there for clean step-ups, and a capsule slides off edges.

By situation (first set, arena): running free 32 us, **standing still 17 us**, against a wall 84 us (only 15 cases), in the air 3 us. 20 to 22 % of the recorded moves were bodies standing still.

## 3. Engine or script: what C++ would buy

From the table in part 1: script 0.63 to 0.65 ms, engine 0.76 (arena) / 0.58 ms (rooftops).

| change (E, scaled to the laptop by 5.1 to 5.4) | arena | rooftops |
|---|---|---|
| now | 7.1 ms | 6.7 ms |
| all tick scripts free of charge (upper bound of any port) | 3.9 | 3.1 |
| hull against map at 40 % of its cost, scripts as they are | 5.3 | 5.4 |
| both, with scripts at 10 % | 2.4 | 2.2 |

So neither is enough alone, and both together land just above 2 ms on one core. A port of only the motor and `Character` touches roughly a third of the tick's script time.

What things cost in GDScript here (M, 300 000 turns, third pass, ns): float multiply 8, two Vector3 operations 12, own variable 5, variable of another script object 18, empty function call 54, call into another script 59, `x.velocity` 35, `x.global_position` 56 but `x.get_global_position()` 14, `x.is_on_floor()` 12, `c.tuning.gravity` 78, signal with one listener 147, new ray query object 155, a ray in an empty world 75. Properties of engine objects are looked up by name even on typed variables, 3 to 4 times the cost of the getter: that is the 13 to 16 % row above.

## 4. Serial, and what could be parallel

- Per tick, on workers: 0.02 ms (M). The physics step does hand jobs to the worker threads (2 in our settings), but the whole step costs the main thread 0.018 ms. **Confirmed: our cost is not in the physics step** but in queries made from script. On the laptop "physics engine, navigation" is 0.54 ms a frame, 6 % of the ticks.
- **Per character and nearly pure:** stamina, friction, acceleration, dodge and slide state, aim smoothing, spread and recoil decay, choosing a target from known contacts.
- **Shared, so order matters:** hulls block enemies, so each character moves against where those before it have just gone; shots do damage at once; `BotWorld` claims and sightings, squads, pickups, `Game.characters`; sounds and effects started by signals; one shared random generator for spawns (bots have their own).
- **Engine limits** (source and M): `body_test_motion` refuses to run off the main thread, and `move_and_slide` and `test_move` go through it. Rays and `cast_motion` on the space state do run on workers outside the step. The engine calls this only partly thread-safe; my test had no writes at the same time.

Speed-up on workers, main thread waiting (M, 6400 places on the arena, 2 passes; answers identical every time):

| workers | hull sweeps | rays | pure script maths |
|---|---|---|---|
| 2 | 1.8 to 1.9 | 1.5 to 1.6 | 1.7 to 1.8 |
| 3 | 2.6 | 2.1 to 2.4 | 2.6 to 2.7 |
| 4 | 3.3 to 3.6 | 2.3 to 2.8 | 3.1 to 3.4 |

Handing out 16 jobs costs 11 us when the workers are awake, 27 us (2 workers) to 63 us (4) after 8 ms of sleep. With 15 us of work each, 4 workers took 139 us against 248 us. The laptop has 4 real cores, and waking them on battery will cost more; not measured.

## 5. Per frame, not per tick

Same samples (M; desktop, headless, so without drawing commands and HUD): 0.575 ms a frame on the arena, 0.561 on the rooftops.

| part | arena ms |
|---|---|
| animation trees: blending tracks | 0.124 |
| animation trees: walking the nodes of the tree | 0.087 |
| skeletons (63 bones): poses and bone transforms | about 0.08 |
| skeleton modifier scripts (stride, aim pitch) | 0.048 |
| `_process` scripts, mainly `avatar_visual`, `blob_shadow`, `weapon_pickup` | about 0.12 |
| smoothing of positions between ticks, transforms | 0.059 |
| blob shadow rays | 0.028 |
| other | about 0.03 |

- Animation and skeletons are 0.34 ms, about 60 %.
- I found no gate on distance or visibility in `AvatarVisual`: all 16 avatars animate in every frame, behind walls or not. In first person the player's own body is only hidden (`model.visible = false`); its tree goes on. The dead stop after 1.5 s. The blob shadow does stop beyond 60 m.
- The laptop's 1.8 ms ("other characters, animation") and 1.3 ms ("skeleton poses, HUD drawing, timers") could not be split the same way: HUD drawing does not exist headless.

## 6. Desktop and laptop

- The report did **not** record the real clock. It does now: once a second the clock of the core the game's main thread is on, as average, lowest and highest ("speed while playing", under HARDWARE). It costs 75 us once a second here.
- Factor per tick: 7.1 / 1.37 = 5.2 (arena), 6.7 / 1.22 = 5.5 (rooftops).
- Hot spots look the same there: movement is 45 % of the laptop's tick, and the arena's movement costs 1.3 times that of the rooftops on the laptop, 1.4 times here.
- My guess is a low clock (E). At full boost I would expect a factor near 2; 5.2 fits a core at roughly 1.2 to 1.5 GHz. The next laptop run decides it. If true, plugging in or another power profile changes more than any single code change.
- Imitation here (M, 2 runs each, arena, ms): free 1.35 to 1.37; pinned to 2 cores / 4 threads 1.40 to 1.44; one thread 1.60 to 1.62 (the physics step rises from 0.07 to 0.25); one thread with its twin on the same core busy 2.37 to 2.39, brains and characters up alike. A shared core is thus worth a factor of 1.7. A clock limit needs root and was not tried.

## 7. Suspects, ranked

| # | suspect | evidence | share of the tick |
|---|---|---|---|
| 1 | Hull against map: a zero-margin cylinder, pushed out up to 4 times and then swept by binary search | parts 1 and 2 | 33 to 42 % |
| 2 | Script spread over about 1000 small calls | part 1 | 45 to 53 % |
| 3 | Of that: engine properties read by name, often the same one several times in a function (`velocity`, `global_position`) | 0.19 ms; micro-benchmark | 13 to 16 % |
| 4 | Bodies standing still, and the dead on the ground, get the full move in every tick | 17 us each standing; about a fifth of moves | about 4 to 6 % (E) |
| 5 | `BotNav.keep_ashore`: one 41 m ray per bot in every tick, also in the middle of the map | 14.7 rays; 0.07 to 0.10 ms with its script, with probes | about 5 % (E) |
| 6 | Sound players in the world do engine work in every tick while they play | 0.05 ms | 4 % |
| 7 | Rare dear calls: jump over cover 1.6 ms, deciding 0.7 ms, weapon swap 0.65 ms | longest calls | little on average; makes the worst ticks |
| 8 | `map_get_closest_point` goes through **every** navmesh polygon (1237 / 1121) for each question | source; 37 to 39 us | about 1 % |

Per frame, outside the tick: all avatars animated whether seen or not, the player's hidden body included (0.34 ms of 0.575).

**Waste rather than cost:**
- The blob shadow and the edge check each send a ray down near the same feet; `move_and_slide` has just found the same floor.
- Step-ups repeat the hull queries (up to 4 `test_move`) after a full `move_and_slide` that failed.
- `Hitscan.shoot` builds a query object and a list of up to 30 excluded hitboxes for each shot. `has_line_of_sight` and the footstep ray also build a query each time. All rare.
- `WeaponHandler.get_in_slot` is called 24 times a tick, mostly for bots asking about the blade again (0.02 ms).

I found no outright bug.

## Not determined

- The laptop itself: all per-function figures are from the desktop. Cache and memory differ there.
- Which step the 0.198 / 0.095 ms of unassigned EPA belongs to (probably mostly the sweep).
- The cost of Jolt's own character class (`CharacterVirtual`), which Godot does not expose, and of a hand-written hull trace.
- Whether other hulls or settings keep the movement: only cost was measured.
- A human's own moves: the recorded ones are bots', only 2 to 5 % of them in the air.

Raw output: `runs/`, scripts: `tools/`, both next to this file. They are in a temporary folder.
