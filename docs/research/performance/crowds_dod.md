# Many agents on cheap hardware, data-oriented design, cost yardsticks

Read on 2026-12-30. "Computed" marks arithmetic done here, not a source's own figure. Captions are machine-made; quotes from them are lightly punctuated.

## 1. Sources

| # | Source | Read | Used for |
|---|---|---|---|
| 1 | "Finishing reading this long article ... then working on water stuff a bit.", UNOFFICIAL Jonathan Blow stream archive, https://youtu.be/kh6_9Dp6UMw (stream 2025-01-04, uploaded 2025-03-05, 5:19:28) | captions, about 170:00-191:00 of 319 min | the original statement |
| 2 | "The First Indie Game Jam in 2002 (Jonathan Blow)", gamedev cuts, 2025-03-27, https://youtu.be/fRmVe7mKIrA | captions, full (9:59) | clip of the same moment |
| 3 | "Jonathan Blow Did 100k Enemies Before It Was Cool", Cakez, 2026-12-03, https://youtu.be/vRZak0Ob-7k | captions, full (9:40) | reaction to that clip |
| 4 | "Leaving Rust gamedev after 3 years", LogLog Games, 2024-04-26, https://loglog.games/blog/leaving-rust-gamedev/ | searched, relevant parts | the duck game |
| 5 | Indie Game Jam 0 site (Chris Hecker), index/games/source pages, http://web.archive.org/web/20031202142336/http://www.indiegamejam.com:80/igj0/index.html (live site is down) | index, games and source pages in full (see "Indie Game Jam 0, primary sources") | 100,000 Guys |
| 6 | "Data-Oriented Design (Or Why You Might Be Shooting Yourself in The Foot With OOP)", Noel Llopis, https://gamesfromwithin.com/data-oriented-design | main text | DOD |
| 7 | "Data-Oriented Design and C++" slides, Mike Acton, CppCon 2014, https://neil3d.github.io/assets/img/ecs/DOD-Cpp.pdf | text extract, large parts (video captions were intro only) | cache cost |
| 8 | "'Clean' Code, Horrible Performance", Casey Muratori, https://www.computerenhance.com/p/clean-code-horrible-performance | the measurement passages | virtual calls |
| 9 | "Data-Oriented Design", Richard Fabian, https://www.dataorienteddesign.com/dodbook/ (nodes 4, 9) | skimmed | background only |
| 10 | "10000 Update() calls", Unity, https://unity.com/blog/engine-platform/10000-update-calls | text in full; result charts are images, not read | script call overhead |
| 11 | "UnrealScript Language Reference", Tim Sweeney / Epic, http://web.archive.org/web/20081202132242/http://unreal.epicgames.com/unrealscript.htm | performance section | 20x |
| 12 | "Lua Versus Unreal Script", lua-users wiki, https://lua-users.org/wiki/LuaVersusUnrealScript | in part | script speed |
| 13 | "1500 Archers on a 28.8", Terrano and Bettner, https://www.gamedeveloper.com/programming/1500-archers-on-a-28-8-network-programming-in-age-of-empires-and-beyond | in part | AoE budget |
| 14 | "Crowd Pathfinding and Steering Using Flow Field Tiles", Elijah Emerson, Game AI Pro ch. 23, http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter23_Crowd_Pathfinding_and_Steering_Using_Flow_Field_Tiles.pdf | in part | SupCom 2 |
| 15 | "Phenomenal AI Level-of-Detail Control with the LOD Trader", Ben Sunshine-Hill, Game AI Pro ch. 14, http://www.gameaipro.com/GameAIPro/GameAIPro_Chapter14_Phenomenal_AI_Level-of-Detail_Control_with_the_LOD_Trader.pdf | in part | budgeted LOD |
| 16 | GAME Watch report on Cournoyer's GDC 2015 talk "Massive Crowd on AC Unity: AI Recycling" (Japanese), https://game.watch.impress.co.jp/docs/news/691715.html | article body (own translation) | per-NPC costs |
| 17 | "High Zombie Throughput in Modern Graphics", Krupkin and Sladkov, Saber, GDC 2019, https://gpuopen.com/gdc-presentations/2019/gdc-2019-agtd4-high-zombie-throughput-in-modern-graphics.pdf | text extract, in part | World War Z |
| 18 | "The AI Systems of Left 4 Dead", Mike Booth, Valve 2009, https://cdn.fastly.steamstatic.com/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf | path section and keyword search | cheap path following |
| 19 | Overwatch "Gameplay Architecture and Netcode", Tim Ford, GDC 2017, Chinese translation, https://juejin.cn/post/6844903635864780813 | in part | deferment, threads |
| 20 | Factorio Friday Facts 421, 176, 204, 364, 317 (https://factorio.com/blog/post/fff-421 etc.) | first half of each, roughly | sleeping, latency, grouping |
| 21 | "The making of early access hit They Are Billions", GamesBeat, https://gamesbeat.com/the-making-of-early-access-hit-they-are-billions/ | relevant parts | 400 to 30,000 units |
| 22 | Godot issue 93184, https://github.com/godotengine/godot/issues/93184 (2024) | most of the 54 comments | CharacterBody3D cost |
| 23 | godot-jolt issue 626, https://github.com/godot-jolt/godot-jolt/issues/626 (2023) | description | needless floor snap |
| 24 | Godot source, modules/jolt_physics/spaces/jolt_physics_direct_space_state_3d.cpp, 4.6-stable, cast function compared with 4.7-stable | the motion functions | how a move is computed |
| 25 | Epic forum, character movement cost, https://forums.unrealengine.com/t/2236991 (Dec 2024) | full | Unreal per-character cost |
| 26 | Godot forum, "Thousands of 2D enemies in plain GDScript", https://forum.godotengine.org/t/146378 (Nov 2026) | full | GDScript over arrays; the author sells an add-on |
| 27 | Godot forum, "How to optimize 3D npc movement?", https://forum.godotengine.org/t/76559 (Aug 2024) | most | smix8's advice |
| 28 | Godot forum, Rust Crowd Manager, https://forum.godotengine.org/t/148519 (Dec 2026) | in part | native crowd |
| 29 | bevy_mod_raycast issue 3, https://github.com/aevyrie/bevy_mod_raycast/issues/3 | one comment | ray cost |
| 30 | Beyond All Reason, multithreaded pathing, https://www.beyondallreason.info/news/groundbreaking-engine-improvements-are-live-multithreaded-pathing-and-new-renderer-deployed | in part | threading by request |
| 31 | Dwarf Fortress interview, Stack Overflow blog 2021-12-31 | in part | reachability indices |

Not opened or not usable: YouTube captions for the Overwatch, AC Unity, Nikolov, Watch Dogs 2 and "Blow on Why Gameplay Code Gets Slow" (XygcGZrFaVA) videos (rate limit, then a sign-in demand, not bypassed); Intel's Hitman 2 PDF (403); GDC Vault "Crowds in Hitman" (abstract seen only in search results). No Total Annihilation or Supreme Commander 1 post-mortem with CPU figures was found, nor numbers for UEBS, Dead Rising, Megacity, Flecs or Bevy ECS from a page I read.

## 2. The Blow video: found

- Original: Blow's stream of 2025-01-04 (source 1). The clip the owner most likely saw is source 3 (3 December 2026) or source 2.
- The ducks: he was reading source 4, whose closing section advertises LogLog's *Unrelaxing Quacks*, a survivors game: "Thanks to Rust we managed to have lots of enemies and projectiles while still achieving great performance." The captions catch "unrelaxing quacks" just before his reply. No duck count is given. I did not see the picture he was looking at.
- He also says "dudes" throughout, and Hecker's invitation says "guys (or dudes, if you prefer)".
- What he says:
  - "this isn't that many enemies ... we made games 22 years ago where you had 100,000 enemies"
  - "on Pentium 4 computers we made a bunch of games and the goal ... was to have 100,000 guys"
  - Frame bars: "either running at 40 FPS or 80 FPS"; machine: 256 MB RAM, GeForce 4.
  - Today: "10 million or more easily, I don't know, it depends."
  - "computers that are hundreds or thousands of times faster ... and we still think this is like a lot of stuff for them to do ... That's how low software has fallen."
- The method (source 1, about 185:54): "memory wasn't the problem, CPU was the problem". Guys had velocity vectors set and behaviour, "and they wouldn't update every frame"; "you wouldn't run gameplay logic for all the guys every frame because that's like slow if statements"; each game "could decide how often to tick different subsets of objects". He credits Sean Barrett with that part.
- Corrections to the memory: 2002, not 2004; 100,000, not tens of thousands. CORRECTED: an earlier version said "Doom-style sprites" and stopped there. That is only how they were drawn. The guys moved and collided in a 3D world; see "Indie Game Jam 0, primary sources" below.
- Source 5: 14 developers, 12 games, 15-18 March 2002; core engine by Hecker, Barrett, Blow, Muratori, Church. Hecker: Shogun: Total War "top out around 1000 visible guys"; 100,000 sprites looked possible "on a <1Ghz machine with a GF2". The sample game showed "only" 80k flocking guys.
- Computed from Blow's spoken 40 or 80 fps: 0.13-0.25 us per guy per frame, drawing included. Treat as loose: the only written engine figure is 28 fps for 100K guys (0.36 us per guy), see below.
- Limit: Cakez asks whether they collided with each other; the clip has no answer, but the engine docs do: yes, approximately, and not every pair every frame. No capsule sweeps are described.

## 3. What the engine programmers say

- Llopis: "Where there's one, there are many. OOP ignores that and deals with each object in isolation." Process blocks of same-type data; threading then becomes much simpler.
- Acton slides: "Where there is one, there are many. Try looking on the time axis." A read from a new cache line is about 200 cycles, a float mul/add about 10, a square root about 30; waiting on L2 versus work about 10:1 in his example.
- Muratori: 35 cycles per shape with virtual calls, 24 with a switch, 3.0-3.5 with a table (about 10x), nearly 15x in his second test.
- Factorio 204: update rate is "mostly limited by memory performance"; prefetching the next entity gave 9-13% on several saves.
- Computed: at 2 GHz, 200 us is 400,000 cycles, or about 2,000 back-to-back cache misses at Acton's figure.

## 4. Games and technology with numbers

| Case | Agents | Hardware | Cost or result | Technique |
|---|---|---|---|---|
| Indie Game Jam 0 (1-5, primary sources section) | 80,000-100,000 guys: 3D position and velocity, terrain, building bounce, flocking, approximate collision; drawn as sprites | jam PCs: P4 1.8 GHz, 256 MB, GeForce 4 Ti 4600 | 28 fps at 100K in a commit note of 8 Mar 2002 (machine not stated); 40 or 80 fps from Blow's memory of a screenshot | AI timers, slices of guys per frame, bins, slow flocking/collision rates |
| Age of Empires (13) | thousands of map objects; 250 moving units was the limit for sending state | Pentium 90, 16 MB | 30% graphics, 30% AI and pathing, 30% simulation | lockstep commands |
| Supreme Commander 2 (14) | "hundreds to thousands" | not stated | no ms given | shared flow fields, dirty tiles, rebuild queue with a fixed ms slice |
| LOD Trader (15) | hundreds of characters | not stated | the LOD picker itself: 57 us per frame | AI, locomotion and avoidance LOD traded within a budget |
| AC Unity (16) | full NPCs capped at 40; earlier engine 100 NPCs in all | consoles (from memory, unconfirmed: about 1.6-1.75 GHz cores) | far <25 us, mid <150 us, full 500 us-5 ms each | three tiers at 12 m and 40 m; far tier uses a 2D grid and navmesh, no Havok |
| World War Z (17) | 5,000+ visible, 300+ real entities, 50 full brains | Xbox One / PS4, 30 fps | no per-agent ms | background swarm is GPU animation on fixed tracks |
| Left 4 Dead (18) | hordes of 20-30 | not stated | none | look-ahead path following; "(Re)pathing is cheap" |
| They Are Billions (21) | up to 30,000 | not stated | Unity was not smooth "[with] even as little as 400" | own engine, repeated optimisation |
| Factorio 421 (20) | roboports | not stated | 1 ms to 0.025 ms per tick | switched off until something needs them |
| Factorio 176 (20) | 20,000 belt items | not stated | item movement x50-100, x5-10 expected overall | update two gap values, not every item |
| Overwatch (19) | 16 ms command frame | not stated | none | side effects queued and spread; read-only data lets systems run in parallel; most ECS updates still on the main thread |
| Rust Crowd Manager (28) | 28,000-35,000 | Ryzen 5 5600 | 145-180 fps | native threads, grid, MultiMesh, no physics bodies |

Threading pattern: Factorio 364 groups belts that cannot affect each other and updates groups in parallel; Beyond All Reason gives each thread whole path requests.

## 5. Script per entity

- Epic (11): "A typical C++ program runs at about 50 million base language instructions per second, while UnrealScript runs at about 2.5 million - a 20X performance hit." The remedy: "Write scripts that are almost always idle ... not the rote tasks, like basic movement". Script then took 5-10% of CPU time in a typical level.
- Lua wiki (12), P4 2.8 GHz: Lua ran at 1/7 to 1/40 of C++ speed in one test, about 24% faster than UnrealScript.
- Unity (10): over a one-minute capture, 9,979 ms went on 10,000 empty-ish Updates; the user's own code was 42 ms of it. Computed, assuming 60 fps: 0.28 us per call. So call overhead matters at thousands of calls, not at 16 characters.
- GDScript (26): 1,000 / 2,000 / 4,000 enemies in packed arrays took 3.2 / 6.5 / 12.5 ms on a 2.1 GHz server CPU, against 6.9 / 25.3 / 91.3 ms as nodes. That is about 3.2 us per enemy, with no wall collision.

## 6. What a Godot character move costs, and why

- mihe, the Godot Jolt author (22), on `body_test_motion`: up to 4 `collide_shape` calls to recover, 5-17 for the cast with Godot Jolt, then a rest query. An average of 20 collision checks per `move_and_slide` is easy to reach, more with several slides.
- His view: `move_and_slide` "might be suitable for something like a main character, but should ideally not be used for anything else, unless you have plenty of performance headroom." smix8 (27) calls CharacterBody a "hero" node.
- Checked in source (24): the cast is a binary search of 4-16 steps, repeated for each body the swept shape hits. The file never calls Jolt's own `CastShape`. `cast_motion` uses the same function, so native code calling it does not get a true sweep. `intersect_ray` does use Jolt's `CastRay`.
- The floor snap adds another motion test; Godot Jolt often ran it needlessly (23). I did not check whether that still happens in 4.7.
- Figures in 22: `move_and_collide` 30-40 us (Godot Physics, Quake-detail map), 30 us (clayjohn, M2 MacBook Pro); 100-200 us per motion test, about 3 per body, in the reporter's larger project; one commenter puts `move_and_slide` at about 0.2 ms.
- One tester went from about 100 to 700 fps with Jolt after replacing hundreds of convex shapes with one trimesh body. The reporter tried triangle collision and saw no gain; another tester saw a small one.
- From the same thread, second-hand (Calinou): Quake stepped enemy AI and movement at 10 Hz, Doom at 8.75 Hz.

## 7. Yardstick

Measured by others:

| Work | Cost each | Machine | Source |
|---|---|---|---|
| Unreal character, walking, with collision | 31-32 us (14-17 without collision or mesh) | Ryzen 3900X | 25 |
| Unreal simple pawn, with collision | 18 us (9-12 without) | Ryzen 3900X | 25 |
| Godot `move_and_collide` | 30-40 us | dev PC, M2 | 22 |
| Ray into 1,500 triangles / 5 M triangles | up to 1 us / 6 us (computed) | one thread, i7-6700K | 29 |
| Whole simple enemy in GDScript arrays, no walls | 3.2 us | 2.1 GHz server CPU | 26 |
| AC Unity mid-tier NPC / full NPC | <150 us / 500-5,000 us | console | 16 |

My estimate for a 2019 laptop core at reduced clock (assuming about half the speed of those desktops; not measured):

- One capsule move in native code with real sweeps and a few queries: 5-30 us. A general engine controller: 30-70 us. A cheap bot move (navmesh or straight step plus one or two rays): 2-10 us of query time.
- One bot's thinking, averaged per tick: 5-20 us native, 20-60 us in GDScript, if decisions run at about 10 Hz and only steering runs each tick. This has the weakest support; no source gives it directly.
- So 200 us is about 3-7x a general engine controller and 7-40x a purpose-built one. It is in line with reports of Godot's `move_and_slide` on detailed levels.
- At 64 ticks/s, 16 moves at 200 us are 3.2 ms of the 7 ms; the other 3.8 ms is about 240 us per character of everything else (computed).
- Against the "pathetic" reading: AC Unity paid 500 us or more per full NPC, though with up to 300 bones and full AI. Its answer was to cap and tier them.

## 8. What this suggests for a Godot game with 16 characters

Ranked by expected gain for the effort. All need measuring in the game first.

1. Count the work inside one move: motion tests per move, bodies hit per test, whether the floor snap runs a second test. The cost is per body hit, so overlapping or finely split static colliders multiply it.
2. Simplify static collision: merge static geometry into fewer bodies and compare. Results in issue 93184 were mixed, so test it.
3. Give bots a cheaper move than the player: step along known-clear navmesh with a ground ray, and use the full move near walls, in the air, when dodging or when knocked about. This can change how bots move, so it belongs behind a switch.
4. Think in buckets: decisions at about 10 Hz, staggered so 2-3 bots think per tick; aim and steering every tick.
5. Replace whole-map checks with a grid or precomputed lists, rebuilt once per tick and shared by all bots.
6. Sleep what is idle (pads, pickups, far effects) and wake it on an event, as Factorio does.
7. Fixed time budget per tick for paths and line-of-sight checks, with a queue.
8. Native code (GDExtension) for the per-tick loops. It speeds up the script share. It does not speed up `move_and_slide`, which is already C++; that needs a different algorithm, such as an own sweep against the level's triangles.
9. Threads after 1-8: split read-only work (sight, scoring) per bot, then apply results on the main thread.
10. Structure-of-arrays layout matters least here: with 16 characters the data is small. It pays for bullets, particles and pickups.

Addendum to section 6, from the 4.7-stable source (`jolt_project_settings.cpp`): the binary-search cast is the same in 4.7-stable and master. Project settings that affect a move: `physics/jolt_physics_3d/motion_queries/recovery_iterations` (default 4) and `.../use_enhanced_internal_edge_removal` (default on; it makes each check collect faces). Both affect movement quality, so changing them needs a play test.

## Indie Game Jam 0, primary sources

### Sources

| Source | Read |
|---|---|
| Blow stream, 2025-01-04, youtube kh6_9Dp6UMw, captions 2:54:48-3:07:12 | that part |
| IGJ0 page, http://web.archive.org/web/20031202142336/http://www.indiegamejam.com:80/igj0/index.html | full |
| IGJ0 games page, http://web.archive.org/web/20031207094314/http://www.indiegamejam.com:80/igj0/games.html | full |
| Engine docs.txt r1.22, http://web.archive.org/web/20050111222450/http://cvs.sourceforge.net:80/viewcvs.py/igj/0/docs.txt?annotate=1.22 | nearly full; end of the sample code is cut off |
| guys.h r1.43 (HEAD), http://web.archive.org/web/20050125172828/http://cvs.sourceforge.net:80/viewcvs.py/igj/0/guys.h?rev=1.43&view=auto | full; plus the Charles' Chopper and Dueling Machine branches (struct and API) |
| guys.cpp commit log to r1.71, http://web.archive.org/web/20050123154447/http://cvs.sourceforge.net:80/viewcvs.py/igj/0/guys.cpp?rev=1.71&view=log | full (messages, not code) |
| hf.h r1.6 and hf.cpp r1.7, http://web.archive.org/web/20050125192831/http://cvs.sourceforge.net:80/viewcvs.py/igj/0/hf.cpp?rev=1.7&view=auto | hf.h full; hf.cpp: ground functions and terrain drawing |
| Ernest Adams, "Technology Inspires Creativity: Indie Game Jam Inverts Dogma 2001!", Gamasutra, 31 May 2002, http://web.archive.org/web/20021208104107/http://www.gamasutra.com/features/20020531/adams_01.htm | page 1 full, page 2 (Hecker interview) nearly full |
| Justin Hall, Indie Game Jam article, gamedesignworkshop.com | most |
| Slashdot thread on the source release, 1 Aug 2002, http://web.archive.org/web/2002/http://slashdot.org/articles/02/08/01/2137226.shtml | in part: comments by "nothings" (says they were a main engine author and wrote RoboDOOM, so Sean Barrett) and Chris Carollo |
| Screenshots start80k.jpg, angry.jpg, robodoom.jpg from igj.sourceforge.net/images (Wayback) | viewed |
| worship.zip, wrath.zip | file lists and wrath.txt only; nothing was run |

### 1. What Blow opened

No URL is spoken. 2:55:06 "hopefully the page is still up this was in 2002 I think oh no / the page is down"; 2:55:39 "let's try to way back machine this". Inference: it is the IGJ0 page above. It has the group photo he comments on, the Pentium 4 / 256 MB / GeForce 4 line he looks for, and the "80k guys" screenshots.

3:00:30 "this is how many dudes we had at once"; 3:00:45 "this is Chris's frame counter, each bar is like either five or 10, I don't remember, this is either running at 40 FPS or 80 FPS". The start80k.jpg screenshot has such a bar with two segments. At 5 or 10 ms per segment that is near his 80 or 40 fps, so the bar seems to be frame time (inference). That picture was attached to Hecker's invitation of 23 Dec 2001: 80,000 guys, before the Intel machines arrived, machine not stated. So 40 or 80 fps is not a measurement of 100,000 guys on the jam PCs.

### 2. What a guy was

- Drawn as a sprite: Doom sprites in the Worship archive have 8 view directions (cposa1-a8) and four walking frames (A-D), other letters for further poses. Docs: guys "have physics, can stay on the terrain, animate, and automatically have the correct views picked".
- Record (`struct Guy`, 64 bytes): 3D position, 3D velocity, bin, animation mode/direction/timing offset, collide and be-collided-with flags, ai_mode, 16-bit ai_timer, flock count, speed, physics mode, 19 bytes for the game.
- Movement: PM_FLOORED "traversing terrain and bouncing off buildings"; also fly-through, fly-avoid-buildings and gravity modes. "Guys cannot stand on top of buildings."
- Ground: `ground(x,y)` in hf.cpp is a direct array lookup in a 64x64 height field plus interpolation on one triangle. No search.
- Guy against guy: flocking plus approximate collision. "100,000 guys is just too many to get exact collision detection. We provide inaccurate collision detection"; "we only stochastically sample the map at a certain frequency".
- AI: a mode plus a countdown timer with a callback.

### 3. How 100,000 fitted

- "you cannot really do things for 'everything' ... Each frame, a 'slice' of the guys gets to evaluate"; "process relatively few guys per frame".
- AI timers, "the preferred method": "set the timer to the next time you need to do processing". `guyAimFor` returns the milliseconds until arrival, to use as that timer.
- Collision manager: `fraction_of_bins_to_process_per_second`, `next_bin_index_to_process`; a rolling pass over bins.
- Tuning advice: slower collision and flocking timers; no large-radius findGuys, not every frame, and "take turns every frame between them"; fewer guys flocking with each other.
- Exact queries only for a few guys (the bowling ball).
- One compact array of up to 128k guys, incremental re-binning, 8 collide flags so uninteresting pairs are skipped.
- Every frame, as Blow tells it: guys keep their velocity; game logic resets it only when they are ticked.
- Written speed figure, commit of 8 Mar 2002: "optimize flocking, now 28fps 100K guys 2flocks/sec". Computed: 35.7 ms / 100,000 = 0.36 us per guy, drawing included. Machine not stated.
- Jam machines: "16 Pentium 4 1.8Ghz machines with 256MB DDR ram and GeForce 4 Ti 4600 cards". Slashdot, "nothings": "Performance will suck without a top-end machine".

What the games did: Angry God Bowling (crushed by a ball, flock, flee, follow a prophet); RoboDOOM (75,000 enemies converge on the player, get shot); Dueling Machine (first-person hunt among thousands of pedestrians, networked for 2); Charles' Chopper (4-player networked rescue); Total Age (RTS, thousands of units); Red Rover (two armies); Wrath and Worship (converted, attracted, killed, carried off); Troopers (a small squad against hordes); Spotlight (drawn to or away from light); Flow (guys as fluid particles); Firefighter (guys are trees).

### 4. Transfer to 16 characters (judgement)

Transfers: next-think timers set to when a decision is due; taking turns on expensive queries; one shared grid instead of whole-map scans; flags that skip pairs that cannot interact; exact tests for the few cases that matter and cheap ones elsewhere; a direct ground lookup instead of a general sweep where a bot walks on known-clear ground; per-tick work kept to moving.

Does not transfer: accepting missed collisions (not for bullets or player hits); a height field and a few boxes as the world (ours has roofs, ledges and solid decoration, and standing on them is the point); sprite drawing; the memory layout, which gains little at 16.

A guy did less than our bot: nothing read mentions path finding, line of sight, weapons handling, skeletal animation, or a swept capsule. So 0.36 us per guy against about 200 us per character move is not like for like. It shows that a cheap, special-purpose move is possible, not that ours should reach that figure.

### Not found

- Code of guys.cpp, the animation, the drawing and the sample game. So how sprites were batched is unknown. The live SourceForge viewer and Software Heritage block automated reading; not bypassed.
- The first Slashdot thread (404), Newsweek article (not opened), Hecker's d6.com pages (archive error, not retried), Blow's "Inner Product" columns (not checked). Game Developer September 2002 has no hit for the jam in a text search.
- Meaning of the second number on the screenshots (59.84 on start80k, 37.61 on angry). It may be fps; no source says.
