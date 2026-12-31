# Seeing where the time goes: prior art and a design (ticket #96)

Status: **built, all four stages at once, by the owner's decision.** What follows was written before that and is kept as it was; what was built and where it differs is in the next section.

Labels: **[read]** = seen in the source itself. **[summary]** = only a search engine's summary of the page was seen. **[measured]** = a small headless
experiment on the development desktop for this document. **[estimate]** = our arithmetic, to be replaced by a measurement.

## What was built, and where it differs

| stage | built | differs from section 5 |
|---|---|---|
| 1 | `Perf` and `NeonPerf`: about 20 marks without gaps, zones inside them, `no name` lines, counters, JSON beside the text, `tools/perf_compare.py`, the seeded `--perf-run` | zones in one tick and frame of 31, not 7: seen from outside even the coarse level cost more than its own sums said. The counts of questions to the engine are taken in the same ones. JSON is a file of its own, not a line in the text. Objects made per second can be told in a release build after all, from the engine's own numbering |
| 2 | `--perf-tour`, `perf_tour` | the match does not stand still: the same seeded stretch is played again for each thing, with everything on in between, which gives the noise. So it takes about 5 minutes, not 25 s, and tells about ticks too |
| 3 | `perf 1`, `2`, `3` | about eleven bars in two groups, for the tick and for the frame; the strip has 288 frames |
| 4 | `--perf-levels=detail,queries,slow,frames,trace` | the parts called over-built below are in: all zones of every frame, who asked for every question, a trace of any stretch. Each is a switch. Files are plain `.json`, not compressed |
| all | proof that measuring changes nothing: `tests/test_perf_match.gd` | |

### Two builds, and a thread for the work (the owner's decisions after the first version)

The first version measured every match with the coarse level, in one build, on the game's thread. That cost 39 µs a turn for coarse, about 125 for a closer level, and some 20 with everything off. Now:

- **A normal and a dev build.** In the normal one the zones in C++ are macros that expand to nothing, and those in scripts look at a flag that nothing sets. The dev build has them, off until something asks. Decision 3 of section 6 is therefore answered b): off unless asked for.
- **Fire and forget.** The game's thread writes 16 bytes per begin or end into a ring and goes on; a helper thread works out everything. Nothing ever waits for it: a full ring drops records, counts them and says so.
- **No instruments without the C++ part.** The second set of sums in GDScript is gone. Without the library, or in the normal build, there is the frame rate, frame times, drawing and memory, and a line that says why there is no more.
- Zones of the coarse level are timed in one tick and frame of 31, not 17.

**What it costs**, seen from outside: exported release builds, desktop, no window, 16 bots, the same match in all of them (equal to the last bit), ten processes of each in turns. A turn of the main loop is a tick and the scripts of a frame: 1098.5 µs in the game
before this ticket. The range holds 90 % of what other draws of the same runs would have given; differences of about 3 µs either way are also what another layout of the same program in memory makes.

| build | against the game before | range | against the dev build that does not measure |
|---|---|---|---|
| normal | -3.2 µs, -0.3 % | -5.3 to -0.6 | |
| normal, without the C++ part (`--no-native`; 1708 µs a turn) | +3.3 µs, +0.2 % | -0.9 to 7.3 | |
| dev, nothing asked for | +3.0 µs, +0.3 % | 0.5 to 5.6 | |
| dev, coarse | +12.9 µs, +1.2 % | 9.4 to 17.3 | +9.9 µs, 0.9 % |
| dev, `slow` | +85.0 µs, +7.7 % | 82.9 to 87.8 | +82.0 µs, 7.4 % |
| dev, `detail` | +87.1 µs, +7.9 % | 84.7 to 90.5 | +84.1 µs, 7.6 % |
| dev, `queries` | +88.7 µs, +8.1 % | 85.3 to 91.6 | +85.7 µs, 7.8 % |
| dev, `frames` | +87.0 µs, +7.9 % | 84.6 to 90.1 | +84.0 µs, 7.6 % |
| dev, `trace` | +85.7 µs, +7.8 % | 83.7 to 88.2 | +82.7 µs, 7.5 % |
| dev, all | +92.0 µs, +8.4 % | 89.5 to 94.9 | +89.0 µs, 8.1 % |

- **Off is inside the noise**, in the normal build and in the dev build. Nothing of it can be told from another build of the same game.
- **The aim of 0.5 % for the coarse level is missed**: 0.9 %. The report's own sums (zones times an empty zone) find about 4 µs of the 10; the rest is only seen from outside.
- **The closer levels cost 7.5 to 8 %, not a few percent.** They cost nearly the same because each has the zones of every tick, 321 in a tick instead of 16, and that is most of it; what the thread does with them no longer matters, so all together is hardly dearer than one. The time is the scripts' own calls: an empty zone
  takes 0.17 to 0.18 µs in a script and 0.04 µs in C++.
- **The helper thread** takes 2.3 ms of another core for every second of a match with the coarse level, 3.2 ms with all of them (3800 and 62600 records a second). The ring holds two seconds of all levels; nothing was dropped.
- Not measured: the laptop, Windows, macOS, and anything with a picture.

### The other half: a sampling profiler from outside (Linux)

`perf` is a program of the Linux kernel's tools that stops nothing and changes nothing in the game: 999 times a second it notes where each thread is. It works on a released build of either kind. Only described here: it is not installed on the development desktop any more, so these two lines were not tried.

```
perf record -F 999 -o neon.perf.data ./neon-arena.x86_64 -- --perf-run=30
perf report -i neon.perf.data --no-children --sort comm,dso,symbol
```

- **What it shows and zones cannot:** what is inside the engine, the graphics driver and the system's libraries, and what the *other* threads do (audio, workers, `neon-perf` itself). A zone around `move_and_slide` says 30 µs; this says which part of the collision search they went to.
- **What it does not show:** our own systems. All scripts together are one function of the engine, so "bot senses" or "HUD" does not exist there, nor does a tick, a frame, a slow frame, or time spent waiting (add `--off-cpu` where the version has it).
- **Names:** the official engine of an export and our library are stripped. Without symbols the list says how much went to the engine, the driver, our library and the kernel per thread, but not to which function. [our_code.md](our_code.md) was made with an engine that has its symbols.
- Where the system refuses, `/proc/sys/kernel/perf_event_paranoid` is above 2. At 2 one's own programs can be looked at, without the kernel's part.
- Two samples a millisecond at most say nothing about a single frame; run it for half a minute and read shares, not times.

**Shader compilation:** a slow frame says whether the time was in `draw` (and there in `driver`) or in the ticks, and names what was shot, held or seen for the first time just before. That makes the case but does not prove it: the
renderer keeps no count of compiled shaders. The proof is the same run twice, once with the folder `shader_cache` in the game's user folder renamed: frames that are long only without the cache were compiling. (The driver may have a cache of its own.)

## The answer in short

- The shooters of 1996 to 2007 shipped their instruments in the game itself, switched on from the console. The usual set was: one line that cuts the
  frame into four to seven parts, counts of work next to it, a graph of the last frames, and a demo played back for timing. Source added named, nested
  zones, each belonging to a budget group, and showed the groups as bars.
- That confirms the direction of the issue. It corrects three things: a few parts that add up to the whole matter more than many zones; what has no name
  must be a line of its own; and detail was a second level, not always on.
- It adds two things the issue does not have: **the same match every time**, and **switching parts of the picture off one after the other and looking at the difference**.
- Our own laptop reports, read again with this in mind, already point somewhere. About half of a tick on battery has no name. And the long frames are mostly
  in drawing, not in the tick: 348 of the 479 ms in the eight longest frames. Zones in the tick alone would not have explained the stutter.

## 1. What the old games had

### Games and engines

| game, engine | what it showed | how it was used | source |
|---|---|---|---|
| Quake (1996) | `host_speeds`: total, server, graphics and sound in ms, one line per frame. `r_speeds`: ms and polygon counts. `r_dspeeds`: the renderer's total and six parts of it. A graph of the last 100 frame times. `serverprofile`: mean server time over 1000 frames with the number of players. `profile`: the ten script functions that ran the most instructions | console; text on the screen | WinQuake `host.c`, `r_misc.c`, `pr_exec.c` [read] |
| Quake, timed runs | `timedemo NAME` plays a recording one step per frame, as fast as it can, and prints frames, seconds, fps; the first frame is left out. `timerefresh` turns the view once round in 128 pictures | the common benchmark, for developers, players and the press | `cl_demo.c`, `r_misc.c` [read] |
| QuakeWorld server | `status`: processor use in percent, mean response time, packets per frame | server operators | `QW/server/sv_ccmds.c`, `sv_main.c` [read] |
| Quake II (1997) | `host_speeds`: all, server, game, client, renderer; the inner parts are taken off the outer ones, so nothing counts twice. `timegraph`, `netgraph`, `debuggraph`: one scrolling bar graph for any of them. A log with the ms of every frame and the counts of entities, lights and particles | console; file | `common.c`, `cl_scrn.c`, `cl_main.c`, `cl_view.c` [read] |
| Quake III (1999) | `com_speeds`: frame number, all, server, events, client, game, renderer front end, back end. `r_speeds 1` to `6`: counts by subject. `com_showtrace`: collision questions per frame by kind. `cg_drawFPS`: mean of four frames. `cg_lagometer`: two small graphs, colour says what went wrong | console | `common.c`, `tr_cmds.c`, `cg_draw.c` [read] |
| Quake III, repeatable runs | a timed demo moves game time by a fixed 50 ms per frame on every machine. `journal 1` records everything the game receives, time included, `journal 2` plays it back | benchmark; finding rare faults; profiling | `cl_cgame.c`, `common.c` [read] |
| Doom 3 (2004) | `com_speeds`: frame, game, front end, back end. `g_frametime`: thinking and events, with the number of entities. **`g_timeEntities N`: prints every entity whose thinking took N ms or more, by name.** `com_showMemoryUsage`: allocations per frame. `timeDemoQuit`: time a demo, then quit | console | `Common.cpp`, `Game_local.cpp`, `Session.cpp`, `Console.cpp` [read] |
| Half-Life (1998) | `r_speeds 1`: fps, ms, world polygons, model polygons. Mappers kept their rooms under a polygon count with it | console; level design | TWHL tutorial [read] |
| Source (2004 on), `net_graph` | fps, ping, traffic, loss and choke; at the highest level the server's frame rate **and how much it varies**; numbers change colour when they are bad | players and server operators | SDK 2013 `vgui_netgraphpanel.cpp` [read] |
| Source, `vprof` | named zones that nest, kept as a tree. Per zone: calls and time, last frame, total, peak, with and without what is inside. Each zone belongs to one of some forty budget groups (NPCs, Physics, Client Animation, Swap Buffers ...). **Time that no group claims goes to "Unaccounted".** Detail levels, deeper ones normally not compiled in. Counters. Reports sorted by total, mean, peak, and peak over average | reports from the console | SDK 2013 `tier0/vprof.h` [read]; report command: AlliedModders wiki [read] |
| Source, `+showbudget` | a bar per budget group in ms per frame, a frame rate graph above it | hold a key while walking through a level | Valve wiki [summary] |
| Source, `perfvisualbenchmark` | stops the game, then **switches one thing off at a time** (world, entities, props, HUD, particles, shadows, a fifth of the resolution ...), measures the fps of each, prints them sorted | what does each part of this picture cost? | SDK 2013 `perfvisualbenchmark.cpp` [read] |
| Source, `cl_showfps 2` | smoothed fps, lowest, highest, ms, map; where known also the processor's clock in percent | players | SDK 2013 `vgui_fpspanel.cpp` [read]. The clock line is probably newer than 2007 |
| Unreal Tournament (1999) | `stat global`: FRAME = GAME + CLI + BLIT + PLAT, below that script, actors, paths, sight, spawning, audio, moves, net. Groups: `stat game`, `net`, `mesh`, `hardware` ... | console, one group at a time | Unreal Wiki, UT page [read] |
| UT2003, UT2004 | the same in groups with ms and counts side by side; `stat hardware` gives time and number for each kind of driver call; `stat none` | console. On `stat all`, the wiki's UT page: "Great for information overload. Not so great for actually finding anything out." | Unreal Wiki [read] |
| UT2004, timed runs | `-benchmark -exec=FILE -exitafterdemo`, result in `benchmark.log`, so that a batch file can run several. Timed demos, camera flights, and matches between bots for a set number of seconds | press and players | Tom's Hardware 2005 [read]; bot matches: forum posts, UMark pages [summary] |
| Unreal Engine 3 (2006 on) | `stat unit`: frame, game thread, render thread, GPU, "where is the bottleneck". `stat startfile`: capture to a file. Performance of levels stored and compared over time | first look, then detail | Epic's UDK pages [summary] |
| Serious Sam (2001-2002) | `hud_iStats 2`: timers and counts in a column. `dem_bProfile`: a demo with mean, highest and lowest peak, **mean of the good and of the bad stretches**, with and without outliers, and one line per 5 s. `RecordProfile`: 50 frames by subsystem, to console or file. Measures the cost of its own timers and takes it off | console, file | Serious Engine 1 `Game.cpp`, `Statistics.cpp`, `Profiling.h` [read] |
| Torque (the engine that came out of Tribes 2) | named nested zones; on with a key, dumped to console or file on release; deeper zones can be switched off by name. In debug builds, or with a compile switch | developers | Torque wiki [read] |
| Battlefield 1942, Battlefield 2 | an fps number from the console | players | [summary] |

Nothing first-hand was found for the instruments of Halo, Call of Duty, GunZ, or Tribes 2 as shipped. The Halo 2 engine slides [read] mention
a separate kind of build for profiling, and no more.

### How developers of the time described it

- **Jonathan Blow, "Interactive Profiling", Game Developer, December 2002 to February 2003** [read, all three parts].
  - "Just about every game gets rigged with a homemade profiler": sections marked by name, and a display of what each takes.
  - A profiler that averages hides the case that matters: one frame in 30 that takes three times as long hardly shows in a mean. Watch it live.
  - It has to be cheap enough to stay in every build. A second build for profiling is a build one does not have when the problem shows up.
  - Sort by cost, smooth the numbers so that they can be read, and show how much each zone **varies**.
  - Show counts of the game next to the times (monsters, objects in view), because the question is why something is called, not only what is slow.
  - Laptops that change their clock spoil measurements, he found, and advised a desktop. We cannot: the laptop is the target. His timer counted
    clock cycles; today's clocks give true time, but the work done per millisecond still changes with the clock.
- **John Carmack, .plan, 14 October 1998** [read]. A slowed down game does more catching up, so a profiler that weighs on the game changes the thing it
  measures. Time is an input like the mouse: record it too, and a session can be played back at any speed over exactly the same code. In January 1998
  a profile of a 70-player server gave him the ranking he needed: 60 % was the movement of the players.
- **Hjelstrom and Garrabrant, "Real-Time Hierarchical Profiling", Game Programming Gems 3 (2002); Rabin, "Real-Time In-Game Profiling", Gems 1 (2000).**
  Only the catalogue entries were seen. The first is the tree-of-zones method; `vprof.h` describes itself with the same words.
- **Automatic runs.** Christopher Hazard (2010) [read] describes a set of replays run on every change, and seeded matches of the AI against itself as test cases,
  and warns that a fixed set misses what players do. For shooters before 2007 no first-hand account of nightly performance runs was found.

### What they share

1. **In the shipped game, from the console.** The machine with the problem is the one that measures.
2. **A few parts that add up.** Four to seven parts of a whole frame come first. Detail is asked for afterwards, one subject at a time.
3. **The rest has a name.** "Unaccounted" is on the display, so nobody can forget it.
4. **Counts next to times.** How many traces, entities, polygons.
5. **A graph of the last frames** for unevenness, and numbers for cost.
6. **The same thing again.** A demo or a bot match that everybody can repeat.
7. **Switch it off and look** when the driver cannot be looked into.
8. **A threshold with a name** for rare things: Doom 3's list of slow entities.

### What came later, and is cheap for us

| later practice | take it? |
|---|---|
| 1 % lows and percentiles instead of a mean | we have them |
| A timeline file opened in a free viewer. Perfetto opens the Chrome JSON format [read]; speedscope works inside the browser, without uploading, and can be installed offline [read] | yes, for a few captured frames |
| Splitting a frame into processor busy, waiting, and graphics card busy, as Intel's PresentMon does [read] | yes, it answers our open question about "drawing, may include waiting" |
| Live remote profilers such as Tracy | no. A second program, a network connection, a library to build for three systems. Godot 4.7.1's source has hooks for Tracy and Perfetto [read], but only in an engine one compiles oneself. Keep it in mind for the desktop |

## 2. What we have, and what is missing

### More than the issue says

The performance report (`game/debug/perf_recorder.gd`, `perf_report.gd`) runs in every match, in release builds, and already has:

- the whole frame in parts that add up: scripts (own, others), poses, three parts of the tick, drawing, outside;
- of drawing: preparing, handing over to the driver, and the graphics card's time;
- mean, 95 %, worst; 1 % and 0.1 % low; ticks per frame and catching up; draw calls and frame time by draw calls;
- the eight longest frames with their parts, and what had just happened (first shot of a weapon, spawn, death);
- power source, governor, and the real clock of the game's core once a second;
- a line of JSON at the end, so two reports can already be compared by a program.

So the old games' first line is there. Two points of the issue ("the drawn frame is hardly split at all", "a slow frame cannot be opened up") are only partly true.

### What the laptop reports already say

Release -10, lighthouse map, 30 s, the two reports attached to #10. Per tick, ms:

| | on battery | plugged in |
|---|---|---|
| one tick | 5.17 | 2.80 |
| bots: seeing and hearing, deciding | 0.63 | 0.33 |
| **bots: no name** | **1.56** | **0.88** |
| characters: movement, weapons | 1.39 | 0.79 |
| **characters and pickups: no name** | **0.98** | **0.45** |
| physics engine, navigation | 0.61 | 0.35 |
| share of the tick without a name | 49 % | 47 % |

And per frame, on battery:

- 19.3 ms, of that ticks 6.3, drawing 8.8, scripts and poses 3.8.
- The biggest single cost is handing the picture to the driver: 4.1 ms on average, 78 ms at worst.
- The eight longest frames: 348 of 479 ms were drawing, while the graphics card was busy 6 to 9 ms in each. Five of the eight came right after a weapon's first shot. That looks
  like shaders being compiled when first seen. It is not proven, and one run each is little.

### What is missing

| gap | note |
|---|---|
| half of the tick has no name | the timers of `TickCost` cover four places, in one tick of seven |
| no line that says so | the reader has to add up the parts, as was done here |
| "drawing, may include waiting": working or waiting? | |
| which part of the picture costs the driver's time | Godot does not tell scripts |
| the match is a different one in every `--perf-run` | its bots are not seeded |
| nothing on the screen but five lines of text | no bars, no graph |
| the clock and the power state over time | one mean for the whole run |
| no tool to compare | the data are there |
| hardware model names in the reports | against the rule for this ticket, see decision 4 |
| two sets of tools | `tick_profile.gd` rewrites the scripts in memory, which only works from the project folder |

## 3. What Godot gives us

| | exported release build | cost and limits |
|---|---|---|
| `Performance` monitors | frame rate, process, physics and navigation time, draw calls, objects, nodes, video memory. **Not** memory and orphan nodes (always 0) [read] | process and physics time are the worst value of the last second [read, `main.cpp`]; useless for a breakdown. Counts of compiled pipelines exist, but the Compatibility renderer answers 0 [read] |
| custom monitors | work, but are shown in the editor [read] | only a way of display |
| the script profiler | **no**, it is compiled for debug builds only [read, `gdscript_vm.cpp`] and shown in the editor | so zones of our own are needed |
| `viewport_get_measured_render_time_cpu/gpu`, `get_frame_setup_time_cpu` | yes, in use | the GPU figure needs desktop OpenGL [read], and is a frame or two late. It rises when the card clocks down [read] |
| **`--gpu-profile`** | yes as far as the source shows; **not tried**, it needs a window | prints once a second what each pass costs the graphics card: shadows, opaque, sky, transparent, 2D. Nothing to build. Standard output only |
| the clock, `Time.get_ticks_usec()` | yes | whole microseconds. A single short zone reads 0 or 1; sums over many are right |
| the clock in C++ | yes | nanoseconds with the system's own clock |

Measured on the desktop, nanoseconds, best of several rounds [measured]:

| | ns |
|---|---|
| reading the clock in C | 17 |
| reading the clock from a script, debug build | 25 |
| a zone in script that is off (two tests) | 19 |
| a zone in script that is on (two calls, two clocks, a sum), debug build | 267 |
| asking the system how long this thread has really worked, in C | 522 |

A release build is faster in script; there was no release template for Linux here to measure it. A zone in C++ should cost about 50 ns [estimate]. No trustworthy
figures for Windows and macOS were found; the game has to measure its own overhead where it runs, as Serious Sam did.

**What this means for the number of zones** [estimate]. With a timer around every step of every bot and character there are 100 to 250 zones a tick:

| zones a tick | in script, every tick | share of the desktop's 0.6 ms tick |
|---|---|---|
| 20 | 5 µs | 1 % |
| 120 | 32 µs | 5 % |
| 250 | 67 µs | 11 % |

The share should be similar on the laptop, where both get slower. So "every sub-step, always, in script" does not stay under a few percent. One tick in seven, as today, does: under 1 % for 120 zones.

**File sizes**, 30 s in the Chrome JSON format, synthetic data [measured]: 15 zones a tick 4 MB (0.4 MB zipped), 60 zones 10 MB (0.9), 250 zones 35 MB (3.3). A few slow frames with their neighbours are far below 1 MB.

**The same match every time works already** [measured]. A seeded match of 16 bots on the lighthouse map, 1920 ticks, hashed after each tick: identical at 64, 128, 32 and 21 frames a second and in
real time without a fixed frame rate. So we do not need demo recording: the seed is the demo. Not shown: that it holds in a match started from the menu
with the player's camera (that path does not set the seeds today), and between two different machines.

## 4. The points of the issue, one by one

The issue numbers eight wishes; its rule "one way of naming and timing" is taken as the ninth.

| # | suggestion | prior art | recommendation |
|---|---|---|---|
| 1 | named, nested zones through the whole game | Source and Torque did this. The others had 4 to 15 fixed timers | **change**: two levels. About 20 zones that cover everything, with a line "no name" in each group. Detail (a bot's path, a step-up) as a second level, off by default |
| 2 | the frame, not only the tick | all of them, first of all | **keep, and move to the front**. Mostly there. Add working against waiting |
| 3 | counters | all of them | **keep, fewer**: rays, body moves, shape tests, bots that decided, characters posed, sounds started. Who asked: only in the detail level. Drop objects created per second: a release build does not say |
| 4 | slow-frame capture with a ring | simpler: a graph of the last 100 frames, Doom 3's threshold, Source's spike test | **change**: the ring yes, but last. The longest frames are kept already, and on the laptop they are drawing, where our zones cannot look |
| 5 | in the released build, off by default | the rule of the time. Blow: always in | **change**: the coarse level stays on in every match as today; only bars and detail are switched |
| 6a | text report | Source, Serious Sam | **keep** today's, add the tree |
| 6b | trace file | did not exist | **keep, small**: captured frames only |
| 6c | live view | bars and graphs, not a list of names | **change**: budget bars and a strip of recent frames |
| 7 | machine context | hardly; later Source shows the clock | **keep**, per 5 s and not only as a mean, and without model names |
| 8 | comparing two reports | benchmark numbers side by side; UE3 kept a history | **keep**, a small script. It needs the same match to be worth much |
| 9 | one naming, old tools built on it or retired | Source: one macro for all | **keep** |
| + | **a repeatable match** | timedemo, bot-match benchmark, journal | **add**, in the first stage |
| + | **switch off and look** | Source's `perfvisualbenchmark`; also `r_draw...` switches everywhere | **add**. It is the only way into the driver's share without a special engine |
| + | **"no name" as a line** | Source | **add** |

Over-built in the issue: a full tree for every frame, who asked for every query, and a trace of a whole match. None of them is needed to answer "which system, which frame".

One thing of the old games not to copy: a timed demo runs as fast as it can. On the laptop that would push the clock up and measure another machine than the one that is played on. Our run stays in real time with the player's settings.

## 5. Proposed design

Each stage is useful alone and ends with one run on the laptop with a released build. All costs are estimates until the game prints its own.

### Stage 1: everything has a name, and the same match every time

- **Type:** `neon-arena -- --perf-run=30 --perf-label=laptop-battery`
- **See:** the summary of today, and a tree: tick > bots > sight, deciding, way and steering, aim, no name; characters > moving, weapons, rest, no name; pickups; engine. Frame > scripts > HUD, view model, effects,
  others; poses; drawing > preparing, driver, waiting. Counts beside them.
- **File:** the same `perf_*.txt`, with the JSON line extended.
- **How:**
  - Zones have fixed numbers in one table with names such as `tick/bots/sight`. The same table in C++, and a test that compares the two. Numbers and not strings: strings cost time at every
    call and hide spelling mistakes (Blow).
  - The C++ part adds up its own zones in a fixed array and hands it over once per tick, in place of the two times packed into one number today.
  - `TickCost` becomes this table; still one tick in seven. The four parts of the tick are timed in every tick, as today.
  - Working or waiting: the time this thread really worked, asked for twice around drawing. Linux and macOS; elsewhere "not available".
  - `--perf-run` seeds everything (`--perf-seed=1` by default) and prints a fingerprint of the match. Same fingerprint: the same work was done.
  - Clock, power source and battery state for every 5 s.
  - The game times its own empty zones at the start and prints the overhead.
- **And a comparison:** `tools/perf_compare.py before.txt after.txt`, several files on each side allowed. Per zone: before, after, difference, the spread between runs of the same side, and "no difference to be seen" when it is inside the spread.
  It warns if fingerprint, clock, power or settings differ.
- **Cost:** on: under 1 % of a tick. There is no off; `--no-perf` for the proof.

Before that, with nothing built, one run of the present release can be tried: `neon-arena --gpu-profile -- --perf-run=30`.

### Stage 2: switch off and look

- **Type:** `perf_tour` in the console, or `-- --perf-tour`.
- **See:** the match stands still in the present view. One after the other goes off for 2 s: HUD, view model, other characters, their shadows, effects, sky, sea, map, and once the resolution drops to a fifth. Then a list, dearest first: "HUD: 1.1 ms driver, 0.3 ms graphics card".
- **File:** a section in the report.
- **Why second:** the driver's share is the biggest single cost on the laptop, and this is the one cheap way to divide it.
- **Limits:** some 25 s with a window. Vsync has to be off during it, so differences are read from the driver's and the graphics card's own times. Parts do not add up exactly.
- **Cost when off:** none. It follows Source's `perfvisualbenchmark` in idea and flow; the code is to be our own.

### Stage 3: budget bars

- **Type:** `perf 2` in the console (`perf 1` stays the text of today).
- **See:** at the left edge one bar for each of about eight groups, in ms, with marks at 16.7 and 33.3; the bar is the smoothed mean, a tick on it the worst of the last 2 s; under them a strip with the last 240 frames, long ones in another colour.
- **Cost:** on: one drawn element, updated four times a second, the strip per frame; under 0.3 ms a frame on the laptop, and it shows up in its own zone "display". Off: none.
- Away from the aim point, like the present text.

### Stage 4: open up a slow frame

- **Type:** `perf_capture 1`, or `-- --perf-run=30 --perf-detail`.
- **See:** in the report the five slowest frames as trees, and names over a limit, as Doom 3 did: "bot 7, way: 1.8 ms".
- **File:** `perf_*_frames.json.gz`, those frames with three before and after each, for Perfetto or speedscope. Under 1 MB.
- **How:** second-level zones in every tick, written into a ring of 5 s that was reserved beforehand (about 1 MB). Nothing goes to disk during the match. The ring is in C++; without the library there is no detail level.
- **Cost:** on: 3 to 6 % of a tick, printed. Off: one test per zone, about 1 µs a tick.
- **Only build it if stages 1 and 2 leave a question open.** If the long frames are shader compilation, they will have answered it.

### Rules for all stages

- **Measuring changes nothing in the match.** Zones only read the clock; no result may reach game code. Proof in the tests: the same fingerprint with everything on, off, and without the C++ library.
- **Frame and tick stay apart.** Tick zones are per tick, frame zones per frame. Ticks per frame link the two.
- **Read ms next to the clock.** On battery the processor runs at about 1.1 GHz, plugged in at 1.9. Report the counts, which do not depend on the clock, and the clock itself. Do not "correct" ms by the clock.
- **Only the main thread.** The worker threads did 0.02 ms of a tick in round 2.
- **Nothing leaves the machine.** Files stay in `user://perf`, the last ten are kept.
- **No user name, host name, path, address or hardware model.** The label is what the player types.
- **Old tools:** `tick_profile.gd` stays for "every function" on the desktop until stage 4 replaces its levels 0 and 1. `lag_trace.gd`, `move_bench.gd` and `native_bench.gd` answer other questions and stay.

## 6. Decisions for the owner

1. **How far to go now.**
   a) Stages 1 and 2, then look at the numbers (recommended). b) All four in one go. c) Stage 1 only.
2. **The bars (stage 3).** They are the thing most like the old games and nice to have while playing, but the report finds the same.
   a) After stage 2 (recommended). b) First, because they are visible at once. c) Leave them out.
3. **Always on or not.** The issue says off by default; today's recorder runs in every match.
   a) Coarse level always on, detail switched (recommended: a report exists when something was slow). b) All off unless asked for.
4. **Hardware names.** Reports today contain the processor and graphics card model, and the ones attached to #10 are public.
   a) Leave the models out: maker, cores, threads, highest clock, driver version, and a label typed by the player (recommended). b) Keep them as they are.
5. **What the benchmark match is.**
   a) One fixed seed on the lighthouse map in real time, three runs for a comparison (recommended). b) Both maps, which doubles the time.

## 7. Not known

- Whether `--gpu-profile` gives sensible figures on the laptop, and whether switching parts off splits the driver's time cleanly. Both need a window.
- Whether a match from the menu, with the player's camera and a seed, repeats as exactly as the bots-only match does, and whether two machines play the same one.
- What a zone costs in a release build, on the laptop, on Windows and on macOS.
- Whether the long frames after a first shot are shader compilation.
- How Source's budget panel looks in detail, and Epic's own pages for Unreal Engine 2 and 3: those sites refuse automated reading. What is said about them here is from search summaries, the published SDK and the Unreal Wiki.

## 8. Sources

Published engine source was read for the technique only and is described in our own words. Nothing was copied. No leaked or reverse-engineered code was opened.

| source | read | used for |
|---|---|---|
| github.com/id-Software/Quake: `WinQuake/host.c`, `r_misc.c`, `cl_demo.c`, `pr_exec.c`; `QW/server/sv_ccmds.c`, `sv_main.c` | the functions named | Quake, QuakeWorld |
| github.com/id-Software/Quake-2: `qcommon/common.c`; `client/cl_main.c`, `cl_view.c`, `cl_scrn.c` | the functions named | Quake II |
| github.com/id-Software/Quake-III-Arena: `qcommon/common.c`; `client/cl_main.c`, `cl_cgame.c`; `renderer/tr_cmds.c`; `cgame/cg_draw.c` | the functions named | Quake III |
| github.com/id-Software/DOOM-3: `framework/Common.cpp`, `Session.cpp`, `Console.cpp`; `renderer/RenderSystem.cpp`; `game/Game_local.cpp`, `gamesys/SysCvar.cpp` | the functions named | Doom 3 |
| github.com/ValveSoftware/source-sdk-2013: `public/tier0/vprof.h`; `game/client/vgui_netgraphpanel.cpp`, `vgui_fpspanel.cpp`, `perfvisualbenchmark.cpp` | header to line 740, the others in the main parts | Source. It is the 2013 branch with later updates, so not every detail is from 2004 |
| github.com/Croteam-official/Serious-Engine: `Engine/Base/Statistics.cpp`, `Profiling.h`; `GameMP/Game.cpp` | the functions named | Serious Sam |
| developer.valvesoftware.com, Showbudget (English and Chinese), Net graph | summary only; the site refuses automated reading | budget panel |
| wiki.alliedmods.net/SourceMod_Profiler | full | `vprof_generate_report` |
| twhl.info/wiki/page/Tutorial%3A_R_Speeds | first part | Half-Life |
| unrealarchive.org, Unreal Wiki, "Stats Console Commands" and the same for UT | full | Unreal Tournament, UT2004 |
| docs.unrealengine.com/udk/Three/StatsDescriptions.html, PerfStats.html, ProfilingBasics.html | summary only | Unreal Engine 3 |
| tomshardware.com/reviews/thg,1056-6.html and -10.html | the benchmark parts | UT2004, Doom 3 timed demos |
| ut2k3botbench.sourceforge.net (UMark), hardforum.com thread 728603 | summary only | UT2004 bot-match benchmarks |
| bl.kenko.dev copy of the Torque wiki, Torque/Profiler | full | Torque |
| realtimerendering.com/erich/bf1942, forums.anandtech.com | summary only | Battlefield |
| jmeiners.com/shamans/papers/engine/the_tech_of_halo_2.pdf, haloengine.pdf | keyword search | Halo 2; nearly nothing on this subject |
| number-none.com/product, "Interactive Profiling" parts 1 to 3 | full | Blow |
| fabiensanglard.net/fd_proxy/doom3/pdfs/johnc-plan_1998.pdf; also 1996, 1997, 1999, 2000 | two entries of 1998; the others by keyword | Carmack |
| gameenginegems.com/gemsdb, articles 74 and 214 | catalogue entries | Game Programming Gems |
| gamedeveloper.com, "Developing a Performance Test Suite Using Replays" (Hazard, 2010) | full | automatic runs |
| Godot 4.7 class reference: Performance, RenderingServer, EngineProfiler, EngineDebugger; "The Profiler", "Custom performance monitors" | the entries named | section 3 |
| github.com/godotengine/godot, tag 4.7.1-stable: `main/main.cpp`, `core/profiling/profiling.h`, `drivers/gles3/storage/utilities.cpp`, `drivers/gles3/rasterizer_scene_gles3.cpp`, `servers/rendering/rendering_server_default.cpp`, `modules/gdscript/gdscript_vm.cpp`, `drivers/unix/os_unix.cpp`, `platform/windows/os_windows.cpp` | the functions named | section 3 |
| perfetto.dev/docs/getting-started/other-formats; speedscope and Tracy README; PresentMon's capture README | the parts named | later practice |
| the two laptop reports of release -10 attached to issue #10 | full | section 2 |
