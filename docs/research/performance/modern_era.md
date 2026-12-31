# The multicore era (2007 to today): how shooters keep their simulation cheap

Notes for the performance research proposal. All pages opened 2026-12-30.
"Derived" marks my own arithmetic; it is not a claim made by the source.
Text copies of what was read are in `dl_modern/<key>/text.txt` (or `dl_modern/pw/<key>.txt`) next to this file.

## 1. Sources

### 1a. Opened and read
| # | Source | Author, date | How much I read | Key |
|---|---|---|---|---|
| S1 | https://technology.riotgames.com/news/valorants-128-tick-servers | Brent Randall, Riot, 2020-08-31 | Full text (charts are images, not seen) | valorant |
| S2 | https://cdn.akamai.steamstatic.com/apps/valve/2007/GDC2007_SourceMulticore.pdf | Tom Leonard, Valve, GDC 2007-03-09 | All slide text (no speaker notes) | valve07 |
| S3 | https://bit-tech.net/reviews/gaming/pc/Multi_core_in_the_Source_Engin/2/ | bit-tech on Valve's 2006 hardware day | Page 2 | bittech2 |
| S4 | https://www.anandtech.com/show/2114/4 to /6 (web.archive.org copies) | AnandTech, Valve Hardware Day 2006 | Pages 4, 5, 6 | anandwb, anandwb5, anand6 |
| S5 | https://developer.valvesoftware.com/wiki/Thread (archive copy) | Valve Developer Community wiki | First half | vdcthread |
| S6 | https://media.gdcvault.com/gdc2015/presentations/Gyrling_Christian_Parallelizing_The_Naughty.pdf | Christian Gyrling, Naughty Dog, GDC 2015 | All slide text | naughtydog |
| S7 | https://raw.githubusercontent.com/id-Software/DOOM-3-BFG/master/neo/idlib/ParallelJobList.h (and .cpp, skimmed) | id Software, 2012 source release | Header in full | d3bfg, bfgtech |
| S8 | http://s09.idav.ucdavis.edu/talks/05-JP_id_Tech_5_Challenges.pdf (archive copy) | J.M.P. van Waveren, id, SIGGRAPH 2009 | Slides 15 to 37 | idtech5 |
| S9 | https://www.sohu.com/a/148848770_466876 | Tim Ford, Blizzard, GDC 2017; Chinese translation by "kevinan" (Tencent GAD) | Architecture and threading sections. A third-party translation: my English is a second translation | sohu |
| S10 | https://www.ea.com/games/apex-legends/news/servers-netcode-developer-deep-dive | Lead engineer "@ricklesauceur", Respawn, 2021 | Nearly all | apex |
| S11 | https://dev.epicgames.com/community/learning/knowledge-base/mo9O/unreal-engine-character-movement-optimizations | Zak M., Epic, 2021-12-08, updated 2026-03-01 | Full except collapsed code (headless browser) | pw/kb |
| S12 | https://dev.epicgames.com/documentation/en-us/unreal-engine/animation-optimization-in-unreal-engine | Epic docs, UE 5.9 | Most | ueanimopt |
| S13 | https://dev.epicgames.com/documentation/en-us/unreal-engine/animation-budget-allocator-in-unreal-engine | Epic docs, UE 5.9 | Part (overview, budget settings) | ueaba |
| S14 | https://dev.epicgames.com/documentation/en-us/unreal-engine/significance-manager-in-unreal-engine | Epic docs, UE 5.9 | Part (overview) | uesig |
| S15 | https://www.unrealengine.com/en-US/tech-blog/unreal-engine-improvements-for-fortnite-battle-royale (archive copy) | Epic, 2017 | Full | fortnite |
| S16 | https://www.unrealengine.com/en-US/tech-blog/replication-graph-overview-and-proper-replication-methods (archive copy) | Epic, 2018-12-05 | Full | repgraph |
| S17 | https://dev.epicgames.com/documentation/unreal-engine/API/Plugins/Mover/UNavWalkingMode | Epic API docs | Description and members | uemover |
| S18 | https://forums.unrealengine.com/t/large-performance-regression-in-ue5-cpu-performance/1524868 (page 3) | User "TheRedPixel", 2025-02-09, and replies | Part. One user's test | cmcreg |
| S19 | https://forums.unrealengine.com/t/solved-2d-game-many-ais-performance-issues-with-character-movement-component/2236991 | Forum users, Dec 2024 | Full. One user's test, no hardware given | uecmc2 |
| S20 | https://forums.unrealengine.com/t/why-is-the-first-charactermovementcomponent-slower/2067674 | Forum user | Question only | cmcfirst |
| S21 | https://forums.unrealengine.com/t/how-do-i-modify-or-create-an-ai-sense/433551 | Forum user | Part | sight2 |
| S22 | https://www.slideshare.net/guerrillagames/killzone-2-multiplayer-bots | Champandard, Verweij, Straatman, Paris Game AI Conference, June 2009 | Relevant slides from the transcript | pw/kz2 |
| S23 | https://www.slideshare.net/guerrillagames/the-playstation3s-spus-in-the-real-world-a-killzone-2-case-study-9886224 | Guerrilla, 2009 | AI, particle, scheduling and lessons slides with notes | pw/kzspu |
| S24 | https://www.slideshare.net/guerrillagames/killzones-ai-dynamic-procedural-tactics-9885496 | Guerrilla, GDC Europe, 2005-08-31 | Line-of-fire and position-picking slides | pw/kzdyn |
| S25 | https://www.guerrilla-games.com/media/News/Files/VUA07_Verweij_Hierarchically-Layered-MP-Bot_System.pdf | Tim Verweij, MSc thesis, 2007 | Section 3.2.4 plus keyword search | kzbotthesis |
| S26 | https://www.gamedeveloper.com/programming/gdc-2005-proceeding-handling-complexity-in-the-i-halo-2-i-ai | Damian Isla, Bungie, GDC 2005 | About the first two thirds | isla |
| S27 | http://halo.bungie.net/images/Inside/publications/presentations/publicationsdes/engineering/nips07.pdf (archive copy) | Max Dyckhoff, Bungie, Halo 3, 2007 | All slide text | isla08 |
| S28 | https://www.gamedeveloper.com/game-platforms/in-depth-bungie-on-eight-years-of-i-halo-i-ai | Report on an Isla keynote | Part | bungieAI |
| S29 | https://advances.realtimerendering.com/destiny/gdc_2015/Tatarchuk_GDC_2015__Destiny_Renderer_web.pdf | Natalya Tatarchuk, Bungie, GDC 2015 | Part (frame structure, first ~50 slides) | tatarchuk |
| S30 | https://www.gdcvault.com/play/1022164/Multithreading | Barry Genova, Bungie, GDC 2015 | ABSTRACT ONLY; the video was not watched | genovayt |
| S31 | https://api.steampowered.com/ISteamNews/GetNewsForApp/v2/?appid=730 | Valve, official CS2 patch notes, Sept 2025 to Apr 2026 | Searched for CPU, server, bot, animgraph | cs2news |
| S32 | https://www.counter-strike.net/cs2 | Valve, CS2 feature page | Sub-tick section | pw/subtick |
| S33 | https://docs.unity3d.com/Packages/com.unity.entities@1.4/manual/job-overhead.html | Unity docs | Full | unityov |
| S34 | https://docs.unity3d.com/ScriptReference/RaycastCommand.html | Unity docs | Most | unityray |
| S35 | https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html and .../classes/class_workerthreadpool.html | Godot docs | Relevant parts | gdphys, gdwtp |
| S36 | https://hexus.net/qaejad | Hexus on IGN's interview with Billy Khan, id, 2020 | Full. Second-hand | hexus |
| S37 | https://help.dathost.net/article/130-cs2-server-hardware-information | DatHost, 2026-12-01 | Full | dathost |
| S38 | https://forums.blurbusters.com/viewtopic.php?p=127777 | Forum user's CS2 frame analysis | First posts. Unverified, client side | blur |
| S39 | https://www.techspot.com/news/92361-battlefield-2042-cpu-benchmark-feat-128-player-battles.html | TechSpot, 2021 | Bot section | bots42 |

### 1b. Could not open, or not usable
- Barry Genova's Destiny talk: no public slides found (guessed PDF address returned 403). Abstract only.
- Tim Ford's original talk video: not watched. No English transcript found (Glasp summary returned 403).
- Digital Foundry / Axel Gneiting on id Tech 7: only search snippets, which attribute "no main thread, everything is a job" to Gneiting. Not confirmed at source.
- Titanfall 2 "Inside Development: Servers": the page loads but its article text is missing. A GameStar search snippet says client/server update rates were doubled to 60 Hz and 20 Hz; not opened.
- Valve wiki pages on CS:GO bot behaviour trees: 403 or a corrupt archive copy. Snippets only.
- Unreal source code (needs an Epic-linked GitHub account); Epic's async-trace docs (the page did not render); Unity's DOTS shooter sample (README only, nothing about performance).
- Dan Ginsburg's Source 2 talks and any Valve talk on Source 2 simulation or its job system: none found.
- Halo Infinite bots, Battlefield AI soldiers, Overwatch bots: no CPU figures found.

## 2. Findings

### Q1. Valve

**Source, 2007 (S2, S3, S4)**
- First experiment was coarse: client on one core, server on another. Result: "Can approach 2x in contrived maps", "More like 1.2x in real single player". They used it mainly because it "forced [us] to confront systems that are not thread safe".
- They settled on hybrid threading: "Use the appropriate tool for the job". Some systems sit on a core (sound); some split coarsely; "Split expensive iterations across cores fine grained"; "Queue some work to run when a core goes idle".
- What the revised pipeline parallelises: scene lists for several views, graphics simulation overlapped with them, "Compute character bone transformations for all characters in all scenes in parallel", and drawing serialised onto another core. Code examples: particle systems and ropes.
- The deck describes no parallel server game logic or bot processing. I found no statement that bots were threaded. (AnandTech reports demos of creature swarms scaling with cores: about 500 creatures on a quad core against about 80 on a Pentium 4.)
- Pool: "N-1 threads for N cores". Tools must be "easy to use, hard to mess up".
- Shared data: "Mutexes are terrible". The best option is no synchronisation, with each thread owning private data. The trace code went from a global lock to a per-query context taken from a pool. The spatial partition was made concurrent; bit-tech quotes "95% of the time, you're trying to read from a data set".
- The key enabling step was a refactor, not threads: lazy bone setup became "a single pass per view", then a single pass for all views, and only then was it run in parallel.

**Source 2 / CS2**
- Sub-tick (S32): "Previously, the server only evaluated the world in discrete time intervals (called ticks)... servers know the exact instant that motion starts, a shot is fired, or a 'nade is thrown." It timestamps inputs. It is not a higher simulation rate and not a performance feature. The 64 Hz server rate comes from secondary guides, not a Valve page I opened.
- Animgraph 2 (S31): beta 2026-04-01, live 2026-04-20: "reduces the CPU and networking costs associated with animation". No numbers.
- Other CPU work (S31, 2025-10-14): "Reworked bullet penetration simulation to reduce CPU usage. Improved core utilization of some client particle and sound effects processing". So the leaves are threaded, and hot queries are rewritten to do less.
- 2025-09-18: "Fixed a regression in server performance that caused frequent long server frames". Valve tracks long frames, not only averages.
- Server cost per core: no trustworthy measurement found. Hosts watch "svms", the time the server simulation step took (S37), but publish no values. Vendor guides contradict each other.
- One forum user (S38) reports a client tick of about 1.5 ms on an empty map and 6 to 10+ ms in a live 5v5 on mid-range CPUs. Unverified.
- Job system internals: nothing public found.

### Q2. Job systems and parallel game logic

**Naughty Dog, The Last of Us Remastered (S6)**
- "Everything is a job": game object updates, animation, ray casts, command buffers. 6 workers locked to cores, about 800 to 1000 jobs per frame. PS3 version: single-threaded game logic, "Very little gameplay code ran on SPUs".
- CPU frame time: initial port 132 ms; game object updates and command buffers jobified 55 ms; "More jobs and fewer locks" 36 ms; then 25 ms with "Diminishing returns" and "Lots of idle time on CPU cores". About 100 ms of total work.
- The last step, 25 to 15.5 ms, came from running game logic and render logic at the same time on different frames, not from more jobs.
- A cited use case: "Player update with kick and wait for ray casts".

**id Software**
- id Tech 5 (S8), work per frame against a 16 ms frame: animation blending ~2 ms, collision detection ~4, obstacle avoidance ~4, transparency ~2, virtual texturing ~8, misc ~4, rendering ~10, audio ~4 (derived total ~38 ms).
- "Death by Synchronization": "Job processing given 1 frame of latency to complete". Exception: "Player physics does not use delayed detection - 16 msec extra delay in user feedback undesirable".
- Obstacle avoidance: "One job per character", with inputs gathered beforehand from the Area Awareness System. Jobs are "Independent stateless", with defined input and output.
- Doom 3 BFG header (S7): "A job should be at least a couple of 1000 clock cycles in order to outweigh any job switching overhead... no more than a couple of 100,000 clock cycles to maintain a good load balance". Derived at 3 GHz: from about 1 microsecond to about 70 microseconds, in C++.
- id Tech 7 (S36, second-hand): job system rewritten "without a core needed to be dedicated to scheduling".

**Bungie, Destiny**
- S30, abstract: "turning almost every part of our engine into a job graph, with only limited use of thread-based pre-emption", with a runtime validator for every data access.
- S29: Halo: Reach used one thread per big system. "heavy utilization on the threads for simulation and render loops... but the other threads saw plenty of idle time." Destiny simulates the tick "multi-threaded where possible", then extracts only what is visible into a frame packet, which unblocks the next tick. Cloth and particles moved out of the tick.

**Overwatch (S9, translated)**
- Most ECS work, such as updating Systems, happens on the main thread, with fork and join for heavy leaves. Examples: projectile creation, contact effects, and rebuilding path data.
- Declaring components read-only makes parallel Systems possible in principle, because the reads and writes are known in advance.
- Costly side effects are deferred to a queue, so they can be budgeted and spread over later frames.
- Fixed 16 ms command frame (7 ms for tournaments).

**Riot, Valorant (S1)**
- "a server frame took 50ms, and by the end we reached sub-2ms". Target: 7.8125 ms / 3 games per core, less 10% = 2.34 ms.
- Every line was scoped to a budget bucket: replication, fog of war, network, animation, gameplay, movement, equippable, character, physics, other. Per-bucket values are in chart images only.
- Replication: "I consider 'polling' systems like this a performance anti-pattern." Moving to events gave "100x to 10000x" in many cases.
- Animation: every 4th frame with interpolation on rewind, "cut animation costs down by 75%"; off in the buy phase, another 33% over a round.
- 1.5 ms with one instance on the host, about 5.7 ms with 168 instances: the cause was cache contention.
- Parallelism in this article means many games per host. It mentions no threading inside a game.
- "Above all measure, measure, measure."

**Respawn, Apex (S10)**: 20 Hz. A 60 Hz server means "triple the bandwidth and CPU costs" to save about two frames of latency. Profiles are split into "ballistic simulation, network in and out, player movements, etc". Cost spike example: all players spawned overlapping, so physics kept pushing them apart.

**Epic, Fortnite and Unreal**
- 100 players at 20 Hz (S15). Clients send moves at 20 Hz, or 15 Hz above a 24-player threshold; engine defaults are 60 and 45 (S11).
- Replication Graph (S16): "testing each actor against each client on every frame does not scale". Grid cells hold ready-made lists instead. This is the owner's "bots check the whole map" point, stated by Epic.
- **"character movement is not multi-threaded"** (S12). Only animation update and evaluation go to workers, and only when root motion is not needed.

### Q3. Techniques and what each bought

| Technique | Published effect | Source |
|---|---|---|
| Polling replaced by events | 100x to 10000x on the affected items | S1 |
| Server animation every 4th tick plus interpolation | -75% | S1 |
| Animation off when it cannot matter | another -33% over a round | S1 |
| Hard animation budget, throttled by significance | example settings 1.0 to 2.5 ms game thread by quality level | S13 |
| Animation update rate for distant characters | Epic suggests 15 Hz and under | S12 |
| Run "complex AI code less frequently" by significance | no number | S14 |
| Capped sight traces per tick | default 6 traces, "only taking 0.5ms per frame" (one user); side effect: slow reactions with many AIs | S21 |
| Batched ray casts in a job | "performed asynchronously and in parallel"; no number | S34 |
| Particle code made data-oriented, with queued ray casts | main thread ~20 ms to <1 ms, ~15 ms on SPUs; also "Runs faster on Intel Xeons" | S23 |
| Precomputed line-of-fire tables | "Tactical decisions involve hundreds of LoF checks. Ray casts typically expensive"; 4000 waypoints in 64 KB | S24 |
| Fewer overlap events, attached colliders and floor checks | advice, no number: overlap events "perform a scene query every move as well" | S11 |
| Walking on the navmesh | "using an active navmesh when moving the actor rather than collision checks"; optional sweep; lookups randomised so they do not coincide | S17 |

**Cost of one character move in Unreal (forum tests, C++; treat as order of magnitude)**
- 0.065 ms (4.27 PhysX), 0.09 ms (4.27 Chaos), 0.10 ms (UE 5.4/5.5) per moving character (S18).
- Another user on that thread: 0.14 ms on 5.4, 0.20 ms on 5.6 (S18).
- 1000 characters: 31 to 32 ms; without collision 16 to 17; simple pawn without collision 11 to 12 (S19). Derived: ~31, ~16 and ~11 microseconds each. Collision is about half.
- One user got to ~7 microseconds per character, except the first of the frame at 173 (S20).
- I found no published count of sweeps per move and no published NavWalking against Walking measurement; forums only say it is cheaper.

### Q4. Bots

- **Killzone 2 (S22)**, the best bot figure found: with 14 bots plus up to 10 turrets and up to 6 drones and squads, "Approx. 500 plans generated per second", 8000 decompositions, 24000 branch evaluations per second. Derived at a 30 Hz frame: ~17 plans per frame for everyone.
- Planning rates (S25): individuals "five times per second", squads "two times per second". If the current task is still valid it is updated, not replanned.
- Division of labour (S23): planning stays on the main thread. The heavy geometric parts are jobs: line of fire, threat prediction (at most 4 jobs per AI, one per lost threat), obstacle avoidance. AI jobs are started at the beginning of the AI update and collected in the same frame. AI "sees" from waypoint to waypoint using cover maps computed offline.
- Squad pathfinder: work per update is adjustable, "trading off quality for speed" (S22).
- **Halo 2 (S26)**: run-time complexity "stems from our desire to avoid work we don't need to do". Conditions packed in a bit vector are checked before any behaviour's real test. Event-driven behaviours are inserted for one or two seconds after an event, not polled. About 50 behaviours in the core graph.
- **Halo 3 (S27)**: "n2 starts getting really big!"; allies near each other share one perception record, and detailed tracking is allocated only for important targets.
- Perception ray casts and pathfinding stayed the AI performance problem across the Halo series (S28).
- **CS:GO/CS2**: search snippets say behaviour trees are used for Guardian, Co-op Strike and Deathmatch. Whether CS2 bots still follow Booth's design: from memory, unconfirmed.
- **Battlefield 2042 (S39)**: a bot match used ~15% less CPU than a 128-player match on a Ryzen 5 5600X, with fewer players. Says little about cost per bot.

### Q5. Budget yardstick

| Case | Players | Rate | Cost | Derived per character |
|---|---|---|---|---|
| Valorant, one instance on a server core (S1) | 10 | 128 Hz | 1.5 ms | 150 us |
| Valorant budget (S1) | 10 | 128 Hz | 2.34 ms | 234 us |
| Unreal movement alone, moving (S18) | 1 | - | 0.065 to 0.10 ms | 65 to 100 us |
| Unreal movement alone, simplest case (S19) | 1000 | - | 31 to 32 ms | ~31 us |
| This game now (from the brief) | 16 | 64 Hz | ~7 ms | ~440 us |
| **Proposed target** | 16 | 64 Hz | **2 ms** | **125 us** |

Is "under 2 ms for 16 characters, bots included" in line? **Yes in compiled code, but it is ambitious, not easy.**
- Valorant scaled linearly to 16 is 2.4 ms (measured) to 3.7 ms (budget). So 2 ms is slightly tighter per character than Valorant.
- For us: no replication, no fog of war, half the tick rate, small maps. Against us: 15 bots thinking, animation for display, a 2019 laptop on battery, and GDScript.
- Unreal-style movement for 16 characters alone would be 0.5 to 1.6 ms.
- No source gives a cost per tick for shooter bots. The bot share of our target is therefore a judgement, not prior art.
- Suggested steps: **4 ms** (work removed, still GDScript), **2 to 2.5 ms** on the main thread (hot paths compiled, leaves threaded), **under 2 ms** as the stretch goal. Also a worst-tick limit of about 4 ms, because long ticks are what players feel.
- Suggested split of 2 ms: movement 0.7, bot senses and decisions 0.5, animation on the main thread 0.3, weapons and projectiles 0.2, everything else 0.3.

### Q6. What is not worth threading for 16 characters

- Anything under a few microseconds per job (S7). Unity: use the main thread for "a tiny amount of data"; if each thread's share is small, use one worker (S33). Godot: WorkerThreadPool "could affect performance negatively if the task... is not computationally expensive" (S35).
- Decision logic: small, branchy, touches shared state. Killzone kept its planner on the main thread (S23).
- The player's own movement: must not be a tick late (S8). Epic does not thread character movement at all (S12).
- Anything behind a lock: "The simple thing is the worst thing" (S2).
- Threading before restructuring: Valve and Guerrilla both report the data refactor as the real work. Guerrilla's restructured particle code was also faster on ordinary CPUs (S23).
- False sharing: no source here measured it. General advice: each worker writes only its own block of results.
- Derived limits of threading alone, from 7 ms on 4 cores, ignoring overhead: 50% parallel gives 4.4 ms; 70% gives 3.3 ms; 90% gives 2.3 ms. Hyperthreads are not full cores. **Threads alone cannot reach 2 ms; doing less work must come first.**

## 3. What this suggests for a Godot game with 16 characters

I have not profiled the game. The ranking follows the prior art and must be checked against a profile of the 7 ms.

1. **Measure by bucket first** (S1): movement, senses, decisions, paths, animation, weapons, physics, other. Show worst tick as well as average.
2. **Stop polling and stop scanning the whole map** (S1, S16, S26, S27). Events for things that change; a grid or per-area lists for pickups, pads and vantage points; one shared "who is near whom" table per tick; teammates share sightings. Likely the largest gain per hour of work.
3. **Rate buckets for bots** (S25, S22, S21). Decisions around 5 to 10 Hz, squad choices around 2 Hz, staggered so 2 or 3 bots think per tick. Aim and movement stay at 64 Hz. Cap sight rays per tick. Risk: slower reactions, so let events such as being shot trigger an immediate think.
4. **Precompute visibility** between navigation points at map build (S24, S23). Bots look it up first and cast a ray only to confirm a shot. Small static maps are the ideal case.
5. **Compiled code for the hot paths** (C++ through GDExtension): movement step, senses, grid queries. Every published figure above is C++. How much GDScript costs against C++ is another researcher's area; I did not measure it.
6. **Cheaper bot movement** (S11, S17). Fewer collision queries per move first. Navmesh walking for bots on plain ground, switching to full movement when they jump, dodge, slide, fall or are near a fight. This changes bot behaviour, so it should be a separate, switchable item.
7. **Animation only when needed** (S1, S12, S13). Lower rates off-screen and far away; hitbox poses only when a shot could hit.
8. **Threads for the leaves** (S2, S6, S8, S23), below.
9. **Lower tick rate for bots' logic, not for the game.** 20 Hz servers exist (S10, S15), but the owner wants tight input, so 64 Hz movement stays.

### Recommended threading stance
**One main thread owns the game state. Work is reduced first. Then a few large batches of read-only work go to workers.**

1. Start of tick: the main thread copies positions, aim and teams into flat arrays (a snapshot).
2. Workers read only the snapshot and static map data, and each writes only its own result block: sight checks, target and position scoring, avoidance, path queries, pose calculation.
3. The main thread applies results in a fixed character order, so runs stay repeatable.
4. Bot senses and paths may arrive one tick late (15.6 ms, far below human reaction time). The human's movement and shots never do.
5. Use 3 workers on this 4-core laptop (N-1, S2), with 3 to 6 batches per tick, not one job per small task. Aim for at least 50 to 100 microseconds per batch in Godot; this is my estimate, to be measured.
6. No locks inside the tick.

Godot specifics (S35): the active scene tree is not thread-safe. Navigation queries "can be called by threads and run in true parallel", up to a configurable limit. Physics is "not thread-safe by default". Whether Jolt ray queries can safely run from several workers in our setup needs a test. A read-only copy of the static map in our own C++ code would avoid the question.

Expected share: threads might take 2.5 to 4 ms of remaining main-thread work down by a third to a half. That is an estimate from the arithmetic in Q6, not a published figure.
