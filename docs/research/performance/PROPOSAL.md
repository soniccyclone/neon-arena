# Performance, round 2: research proposal (ticket #71)

Status: a proposal. No game code has been changed. The owner decides the order and the target.

## The problem in one table

A bot match, 8 against 8, on the owner's laptop (four cores, eight threads, 2019, integrated graphics), on battery, release v2026.12.30-7:

| | value |
|---|---|
| frame rate | 50 fps, 1 % low 15 to 17 |
| one game tick | 6.7 to 7.2 ms of the 15.6 ms a tick has |
| of that, moving 16 characters | 2.5 to 3.3 ms, about 0.2 ms for one character once |
| frames over 50 ms in a minute | 36 to 44 |

On the development desktop the same tick costs 1.2 to 1.4 ms.

## How this was researched

Five pieces of work, each with its own notes file in this folder. Every source in them is marked as read in full, read in part, or not opened, and figures are marked as the source's own, as our arithmetic, or as an estimate.

| file | what it covers | sources |
|---|---|---|
| [our_code.md](our_code.md) | a profile of our own tick, every question our characters ask the world, engine time against script time, threads | measured here |
| [source1_era.md](source1_era.md) | Quake, Half-Life and Source 1 era: movement, collision, bots, think rates, animation | 16 read first-hand, engine code at function level |
| [modern_era.md](modern_era.md) | Source 2 era and modern shooters: budgets, job systems, what is and is not threaded | 39 listed |
| [crowds_dod.md](crowds_dod.md) | many agents on cheap machines, the Jonathan Blow video and the Indie Game Jam of 2002, script costs | 31 listed |
| [godot.md](godot.md) | Godot 4.7.1 itself: what a character move does inside, GDScript against C++, GDExtension, threads | engine source of our exact version, issues, docs |

Other games' source was read to learn techniques. Nothing was copied, and nothing will be: this repo is MIT and those sources are GPL or under their publishers' licences. One source in the notes is a community reconstruction of an old game's code; one number was taken from it (bots think ten times a second), which other sources confirm, and it will not be used further. The circulating source of the 2003 gun-and-sword shooter was not read.

## What we found

### 1. Where a tick goes (measured, desktop, sampled with under 2 % slowdown)

| part | arena | rooftops |
|---|---|---|
| engine: a character's hull tested against the map | 42 % | 33 % |
| our scripts (about 1000 small calls a tick, no single one dominant) | 45 % | 53 % |
| of the scripts: engine properties read by name | 13 % | 16 % |
| positional sound players | 4 % | 4 % |
| rays | 2 % | 3 % |
| the physics engine's own step | about 1 % | about 1 % |

So the owner's three charges come out like this:

- **Naive checks: partly right, and not where we first thought.** One character move walks a map mesh about 65 to 75 times and tests 83 to 161 triangles, where about 3 are near the body. The cause is the method Godot's Jolt layer uses for a character move (several push-out rounds, then a binary search of 4 to 16 full overlap tests for every body touched, in place of one sweep), multiplied by our hull shape. Cutting the map into pieces saved only 4 to 20 % in our test. The author of that layer says a move averages 20 collision checks and "should ideally not be used for anything else" than a main character (godot issue 93184). We use it for 16.
- **One core: right.** Worker threads do 0.02 ms of a tick.
- **Is the scripting language the cost: about half of it.** A perfect port of every script to C++ would take the laptop's tick from about 7.1 to 3.9 ms at best. C++ alone does not reach 2 ms, because the character move is already C++.

### 2. Why the laptop is five times slower than the desktop

The processors differ by about two on paper. The measured factor is 5.2 to 5.5, with the same hot spots. The likely cause is that the laptop on battery runs at a low clock (an estimate: 1.2 to 1.5 GHz of a possible 4.2). Plugged in, the same laptop was over twice as fast per tick. The performance report did not record the real clock; a commit on this ticket's branch makes it do so. **The next laptop run decides this**, and it changes what target is honest.

### 3. What prior art did

| what they did | who | where it is in the notes |
|---|---|---|
| A whole player step, move and game logic, in about 110 to 165 microseconds on a 400 MHz processor; 16 players left that server 75 % idle | a profiled Quake server (University of Toronto, 2000) | source1_era |
| A clear walking move is 3 to 5 cheap traces: try the straight move first, slide and step only on a hit | Quake 3, Half-Life, Source (their published code) | source1_era |
| Maps are convex blocks that a trace rules out at the first plane; the map holds copies already grown by the player's size, so a body sweep becomes a point sweep | Quake | source1_era |
| Bots decide 10 times a second, staggered; they move and aim every tick | Quake 3, the Counter-Strike bot, Source's NextBot | source1_era |
| Before any ray: range, field of view, then a table made in advance of which map areas see which | Source's navigation areas; Killzone (4000 points in 64 KB) | source1_era, modern_era |
| A sight check between two characters is shared by both for a tenth of a second | Source | source1_era |
| Bots have a fixed share of processor time, 10 to 15 % | the Quake 3 bot thesis | source1_era |
| "You cannot really do things for everything": each agent has a timer for when it next needs to think; a slice of them runs each frame; exact tests only for the few that matter | the engine of the 2002 Indie Game Jam, 100,000 agents with 3D position, flocking and rough collision | crowds_dod |
| Script is for decisions made rarely: "write scripts that are almost always idle", never "rote tasks, like basic movement" (script was a 20 times slowdown) | Epic, on UnrealScript | crowds_dod |
| A server step from 50 ms to under 2 ms for 10 players by budgets per piece of code, reacting to events in place of polling, animating every fourth frame; no threads inside a match | Valorant's 128-tick servers | modern_era |
| Bones are built only when a shot needs them, and not for what is out of view | Source; Valorant | source1_era, modern_era |
| Threading came last and in batches (bones, particles, sight lines); splitting client and server across cores gave "more like 1.2x"; character movement is not threaded in Unreal either | Valve 2007, Epic, id, Naughty Dog | modern_era |

What does not carry over: a server tick of 20 or 30 a second with heavy interpolation (the owner wants tight input), collisions that may be missed (the 2002 jam), and worlds made only of boxes (ours has solid roofs, ledges and masts).

### 4. Yardsticks

- Others measure 30 to 40 microseconds for one Godot character move and about 31 for a walking character in Unreal, both on fast desktops. Our move on the desktop is 20 to 29: ordinary for Godot, and several times a purpose-built mover.
- Valorant's result is about 150 microseconds per player per tick, in compiled code on server hardware, with networking. We are at about 440 on the laptop on battery, 85 on the desktop.
- **Under 2 ms for 16 characters is in line with prior art for compiled code, and ambitious.**

## Proposed work

Each stage ends with a laptop run. Items that can change what a player sees or feels are marked **switch**: each gets its own commit and its own on/off, as the owner asked. Gains are estimates for the laptop's arena tick of about 7.1 ms unless marked measured.

### Stage 0: measure the laptop properly (no game change)

- A build with the real-clock line in the report, and one laptop run on battery and one plugged in.
- Decide the target from that. If the clock is as low as estimated, part of the gap is the power profile and not the game.

### Stage 1: stop doing work nobody needs (nothing lost; proven identical where it can be)

| item | prior art | saving |
|---|---|---|
| Read engine properties once per function, through the direct getters (56 ns by name, 14 ns by getter) | profile | up to 13 to 16 % of the tick; perhaps half of that is reachable |
| Dead bodies, and bodies standing still with nothing near, skip the full move (a fifth of all moves are standing still) | idle things cost nothing: `nextthink`, Factorio | about 4 to 6 % |
| The edge check reuses the floor the move has just found, in place of a 41 m ray per bot per tick | reuse of the first trace (Source) | about 5 % |
| Do not animate the player's own hidden body; do not animate characters that are not in view | Source, Valorant | most of 0.34 ms per frame on the desktop, more on the laptop. Risk: a pose that is one frame late when a body comes into view |
| Spread the rare dear calls (a jump-over-cover survey of 1.6 ms, a decision of 0.7 ms, a weapon swap of 0.65 ms) so that no tick gets two | time budgets for bots | little on average; cuts the worst ticks, which are the hitches |
| Sound players that do engine work every tick while playing | profile | up to 4 % |

Expected after stage 1: about 5.5 to 6 ms. Movement and bot behaviour unchanged; the existing 90-second movement recording and the seeded match tests must come out identical.

### Stage 2: make one move cheap in the engine we have (each a **switch**, each needs the owner's play test)

Measured cost of one move, microseconds, arena / rooftops:

| hull and settings | cost |
|---|---|
| as now: a cylinder with no margin | 28.8 / 19.5 |
| cylinder with a 4 cm margin | 21.2 / 17.3 (second test set, from 30.9 / 21.2) |
| one push-out round in place of four | 20.9 / 14.4 |
| capsule of the same size | 12.5 / 13.6 |
| capsule, one round, no internal edge removal | 9.4 / 8.8 |

- These are costs only. Nobody has tested how they feel. The sharp rim of the cylinder is there for clean step-ups, and a capsule slides off edges, which matters for platforming.
- The order to try: margin, then push-out rounds, then edge removal, then the capsule last. Each one is kept only if the owner cannot feel it and the movement recording stays within a stated tolerance.
- Expected if the cheaper settings hold up without the capsule: the move share falls by about a third, the tick by about 0.8 ms. With the capsule: by about 1.8 ms.

### Stage 3: bots think when they need to (a **switch** where behaviour can change)

The profile shows bot sight is already spread over ticks, so this is smaller than the reading suggested: all bot scripts together are about 30 % of the tick.

- A next-think time per bot for decisions (10 a second, staggered, with events such as being shot at causing an immediate think); aim, steering and movement stay on every tick.
- A table made when the map is built of which navigation areas can see which, asked before any sight ray.
- One sight result per pair of characters, shared for a tenth of a second.
- A fixed time budget for bot work per tick; what does not fit waits a tick.
- Expected: about 0.5 to 1 ms. What a player could notice: nothing if reaction times are kept as they are, since bots already have a reaction delay; this is checked with the seeded matches (kills, hit rate, falls).

### Stage 4: one mover for everybody, in compiled code (the large item)

This is the answer to "would C++ simply fix it": not alone, but together with a cheaper move it is what reaches the target.

- **What:** the per-tick core (the character motor, the character's own tick, the per-tick part of bot steering) moves to C++ through GDExtension. Decisions, weapons' rules, menus and everything rare stay in script.
- **And a mover of our own** in that code, used by players and bots alike: the straight move first, slide and step only on a hit, a handful of engine sweeps in place of twenty overlap tests. One way of moving for everybody, so nothing has to be taught to two paths. It is written from the description of the technique, not from anybody's code.
- **The risk is the feel.** Bunny hopping, air control, slides and dodges must come out the same. The proof is the movement recording (it must match the script mover to a stated tolerance over long recorded sessions, human input included) before the owner ever plays it, and the script mover stays in the game as a switch until the owner retires it.
- **What it costs to keep:** a second language; library builds for Windows, Linux, macOS and the browser in the release workflow, the preview workflow and every worktree. The browser build needs a different export template (about 1.3 MB larger) and has to be tested on GitHub Pages **before** this stage starts, because the docs and the engine disagree on whether it needs special server headers there.
- **Expected:** with the scripts' per-tick share at a tenth and the move at 40 % of its cost, 2.2 to 2.4 ms on the laptop (estimate, from the profile's own table).
- **Not chosen:** a custom engine build to reach Jolt's own character class. It would need our own editor and export templates for every Godot update. Last resort only.

### Stage 5: use the other cores for read-only batches

- Measured here: body sweeps run 3.3 to 3.6 times as fast on four workers, rays 2.3 to 2.8 times, script maths 3.1 to 3.4 times, with identical answers. Handing out a batch costs 27 to 63 microseconds, so it is a few large batches per tick, never many small jobs.
- The pattern from prior art: the main thread owns the game; at the start of a tick positions, aims and teams are copied into flat arrays; workers read only that copy and the static map and each writes its own results; results are applied in a fixed order. No locks.
- What goes there: bot sight rays, path queries (officially safe to thread in Godot), bot scoring, and animation if the engine allows it safely (there is an open crash report for our renderer, so that is tested first).
- What never goes there: the player's own movement and shots. The engine also refuses character moves off the main thread.
- The cap of two worker threads from #64 is lifted for this. The browser build has no threads and gains nothing here.
- Expected: from about 2.3 ms to under 2 ms. Bot senses may be one tick old; the human's input never is.

## Targets proposed

| after | laptop on battery, arena tick | note |
|---|---|---|
| now | about 7.1 ms | |
| stage 1 | 5.5 to 6 ms | nothing lost |
| stage 2 | 4 to 5 ms | depends on which hull settings the owner accepts |
| stage 3 | 3.5 to 4.5 ms | |
| stage 4 | 2.2 to 2.5 ms | |
| stage 5 | under 2 ms | |

And for the hitches: no tick over 4 ms, no frame over 33 ms after the first seconds. All of these move if stage 0 shows the laptop's clock is not what we estimated.

## Decisions for the owner

1. The target: under 2 ms per tick on that laptop on battery, or a different one once the real clock is known.
2. Whether the hull may be changed at all (stage 2), given what it could do to step-ups and edges, or whether to go straight to our own mover (stage 4), which does not need the hull to change.
3. Whether C++ through GDExtension is accepted as part of the project, with what it costs to keep.
4. The order. The proposal is 0, 1, 2, 3, 4, 5; an alternative is 0, 1, 4, 3, 5, leaving the hull alone.

## Not known

- Per-function figures on the laptop itself; every profile figure is from the desktop.
- The cost of a hand-written mover in Godot, and of Jolt's own character class. No published figure was found for either.
- Whether rays from worker threads are safe while something else writes; our test had no writes at the same time, and the docs do not promise it.
- Any published processor cost per bot in a shooter. The bot share of the target is a judgement.
- Several talks were only available as slides, written reports or abstracts; the notes say which.
