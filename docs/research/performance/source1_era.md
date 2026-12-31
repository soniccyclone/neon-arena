# Quake / GoldSrc / Source 1 era: how shooters ran many players and bots cheaply

Research notes, 2026-12-30. Reading only; no game code was changed and nothing was benchmarked.
Confidence labels: **[read]** = seen in the source itself. **[derived]** = my arithmetic or trace count from code I read.
**[memory]** = from memory, unconfirmed. Code was read as shallow clones in `src_s1/`, documents in `pages_s1/`.

## 1. Sources

| # | Source | Read? | Used for |
|---|---|---|---|
| 1 | Quake + QuakeWorld source, id Software (1996; release bf4ac42), github.com/id-Software/Quake. `WinQuake/world.c`, `sv_phys.c`, `pr_cmds.c`, `host.c`; `QW/client/pmovetst.c`, `QW/server/sv_user.c` | Named functions | Clip hulls, areanodes, think, PVS check client |
| 2 | Quake 2 source, id (1997; 372afde), github.com/id-Software/Quake-2. `game/g_main.c`, `g_phys.c`, `g_ai.c`, `g_local.h`, `server/sv_main.c` | Named functions | 10 Hz server, sight client |
| 3 | Quake III Arena source, id (1999; dbe4ddb), github.com/id-Software/Quake-III-Arena. `game/bg_slidemove.c`, `bg_pmove.c` (part), `g_active.c`, `g_main.c`, `ai_main.c`, `ai_dmq3.c`; `qcommon/cm_trace.c`; `server/sv_world.c`, `sv_main.c`, `sv_snapshot.c`, `sv_game.c`; `botlib/be_aas_route.c` (part) | Named functions | Movement, traces, bots, PVS |
| 4 | Half-Life SDK, Valve (b1b5cf5), github.com/ValveSoftware/halflife. `pm_shared/pm_shared.c`, `dlls/monsters.cpp`, `monsterstate.cpp`, `schedule.cpp`, `animating.cpp`, `client.cpp` | Named functions | Movement, monsters |
| 5 | Source SDK 2013, Valve (93cc9fd), github.com/ValveSoftware/source-sdk-2013. `shared/gamemovement.cpp`, `shared/querycache.cpp`, `server/ai_basenpc.cpp`, `ai_senses.cpp`, `basecombatcharacter.cpp`, `baseanimating.cpp`, `player_lagcompensation.cpp`, `nav_area.cpp`, `nav_generate.cpp`, `NextBot/*`, `tf/bot/tf_bot_vision.cpp`, `client/c_baseanimating.cpp` | Named functions | Most of Q1, 3-6, 8 |
| 6 | ReGameDLL_CS (856e0d2), github.com/s1lentq/ReGameDLL_CS. `game_shared/bot/bot.{h,cpp}`, `dlls/bot/cs_bot_update.cpp`, `cs_bot_vision.cpp`, `cs_bot_pathfind.cpp` | Named functions | The CS 1.6 / Condition Zero bot. **A community reverse-engineering, not Valve's release.** Blocks under `REGAMEDLL_ADD/FIXES` are later additions and are not used here |
| 7 | J.M.P. van Waveren, *The Quake III Arena Bot*, thesis, TU Delft, 28 June 2001, 118 pp. fabiensanglard.net/fd_proxy/quake3/The-Quake-III-Arena-Bot.pdf | In part: requirements, ch. 5, 6 (collision, routing, entities), 18, 19 | Bot budget, 10 Hz, AAS |
| 8 | Abdelkhalek, Bilas, Moshovos, *Behavior and Performance of Interactive Multi-player Game Servers*, Univ. of Toronto, ISPASS 2000 (per file name). cs.ubc.ca/~krasic/cpsc538a/papers/quake_ispass00.pdf | Most of it, incl. figures 12-21 | **Measured** server cost |
| 9 | Tom Leonard (Valve), *Dragged Kicking and Screaming: Source Multicore*, GDC, 9 March 2007, 57 slides. cdn.fastly.steamstatic.com/apps/valve/2007/GDC2007_SourceMulticore.pdf | Full text of slides (charts are images; not read) | Threading |
| 10 | Wil Harris, *Multi-core in the Source Engine*, bit-tech, 2 Nov 2006, page 2 (page 3 via summariser only) | p2 full, p3 summary | Leonard quotes |
| 11 | Michael Booth (Valve), *The AI Systems of Left 4 Dead*, 2009, 95 slides. cdn.fastly.steamstatic.com/apps/valve/2009/ai_systems_of_l4d_mike_booth.pdf | About two thirds of slide text | Nav mesh, repathing, active area |
| 12 | Yahn Bernier (Valve), *Latency Compensating Methods...*, GDC 2001. gamedevs.org/uploads/latency-compensation-in-client-server-protocols.pdf | In part: interpolation and lag compensation | Update rates, rewind |
| 13 | John Carmack .plan archive 1996 (2 Aug 1996) and 1999 (May 1999), fabiensanglard.net/fd_proxy/doom3/pdfs/johnc-plan_1996.pdf, ..._1999.pdf | Keyword search, then those entries | P90 server load, SMP |
| 14 | *Game Server HOWTO*, Half-Life chapter, tldp.org/HOWTO/archived/Game-Server-HOWTO/halflife.html | Most of chapter | Server CPU advice |
| 15 | Steam store page, Counter-Strike, store.steampowered.com/app/10 | Requirements block | 500 MHz minimum |
| 16 | FlexBot manual, *System Requirements*, users.cs.northwestern.edu/~gdunham/flexbot/manual/system_req.htm | Full page | Half-Life minimum, bots on listen servers |
| 17 | Fabien Sanglard, Quake 3 review (AI page, index), Quake source review | Via summariser | Pointers only, no facts taken |
| 18 | GunZ: Wikipedia; gamepressure.com listing; gunz.gitbook.io lead guide | Wikipedia excerpts, other two via summariser | Peer-to-peer, requirements |

### Could not open
- **Valve Developer Wiki**: anti-bot page to curl, then HTTP 403 in the container browser. Not pushed further. Bernier's paper came from another host.
- **Booth's 2004 GDC talk on the Counter-Strike bot**: the vault page wants membership; the 2004 zip is a 404. His design is covered here by code (6) and the 2009 deck (11).
- **AnandTech 2006 Valve article**: browser check.
- **GunZ source**: Refined Gunz answers HTTP 451 (blocked for legal reasons). OpenGunZ is a fork of it. Neither was cloned or read. No technical write-up of RealSpace2 collision or movement turned up in four searches.
- **Follow-up paper on a multithreaded Quake server** (IPDPS 2004): abstract only, through a search result.

## 2. The size of the gap

Measured, Quake server, average time to execute **one client request** (source 8, figs 16, 20; text 6.3):

| CPU | Map | Players | Per request | Cycles [derived] |
|---|---|---|---|---|
| Pentium II 400 MHz | small | 1-16 | about 110-130 us | about 44-52 thousand |
| Pentium II 400 MHz | large, complex | 1-16 | about 145-165 us | about 58-66 thousand |
| Pentium III 800 MHz | large | up to 96 | "90us-range" | about 72 thousand |

(Bar values are read off the charts by eye. A request is one client's input packet, so it includes the move and whatever game logic it triggers, but not sending the reply.)

- 16 players left the 400 MHz server **about 75% idle** (small map), with the busy part split about evenly between game and network. So game logic for 16 players took roughly **12% of a 400 MHz Pentium II** [derived].
- Processor efficiency was poor: 0.416 instructions per cycle. A modern core does several times more per cycle.
- Carmack, 2 Aug 1996: "a p90 dedicated server is about 50% loaded with eight players".
- Half-Life HOWTO: "At least P2 266 for hosting a full game... 400MHz recommended."

Ours: 0.2 ms to move one character once. At an **assumed** 2-4 GHz that is 400-800 thousand cycles, against 44-72 thousand for a *whole* Quake player request. So **about 6-18 times more cycles per character step**, before counting that modern cycles do more work [derived; the laptop's real clock on battery is needed to firm this up].

Per second: 7 ms x 64 = 448 ms, or 45% of one core.

**Fair caveats.** The Quake figures have no bots (its "automatic players" were remote clients replaying input). Its players are boxes with no skeletons on the server. Maps were simpler.

### Rate alone explains part of it

| Game | Bot decisions | Character moves | Moves/s for 16 |
|---|---|---|---|
| Ours | up to 64 Hz | 64 Hz | 1024 |
| Quake 3 bots | 10 Hz | 20 Hz | 320 |
| CS 1.6 / CZ bot | 10 Hz | 30 Hz | 480 |
| Source (TF2 bots) | 10 Hz | 66 Hz | about 1067 |

Source moved everyone at 66 Hz, so 64 Hz movement is not itself naive. Running *everything else* at 64 Hz is.

## 3. Findings

### Q1. Movement and collision

**A box trace became a point trace.** The map compiler stores extra collision trees with walls already pushed out by the player's size. `SV_HullForEntity` picks a tree by mover size (point, up to 32 units wide, larger). `SV_RecursiveHullCheck` then runs a *line* down that tree: one plane-distance test per node, a plain subtraction when the plane is axis-aligned (`plane->type < 3`). No shapes, no contact manifolds.

**Quake 3 expands on the fly.** `CM_TraceThroughTree` finds leaves; `CM_TraceThroughLeaf` tests that leaf's brushes. What keeps it cheap:
- `checkcount`: a brush spanning several leaves is tested once per trace.
- Contents mask rejects brushes before any maths.
- `CM_TraceThroughBrush` returns as soon as one plane shows the whole move is outside.
- Subtrees further than the nearest hit so far are skipped.
- Brushes are convex plane sets, so a wall is about 6 planes, not a triangle list.

**World first, entities second.** `SV_Trace` clips to the world and returns at once if fully blocked. `SV_AreaEntities` then finds nearby entities through a fixed 4-level tree (`AREA_DEPTH 4`), box check first, exact test last. Players are boxes to each other.

**One neighbour query per move, not per trace.** QuakeWorld `AddLinksToPmove` collects entities near the whole move once into `pmove.physents`. Every trace in that move then uses that short list.

**Traces per walking move** [derived from the code]:

| Engine | Unobstructed | Hit a wall or step, worst case |
|---|---|---|
| Quake 3 (`PM_GroundTrace` x2, `PM_StepSlideMove`) | 3 | about 13 |
| Half-Life (`PM_CheckStuck`, `PM_CatagorizePosition` x2, `PM_WalkMove`) | about 4 | about 14 |
| Source 2013 (`WalkMove`, `StayOnGround` x2, `CategorizePosition`, ladder probe) | 4-5 | about 20, plus stuck re-tests |

All three try the straight move first and stop if it is clear. Slide-and-step runs only on a hit.

**Valve optimised this path by hand** (`gamemovement.cpp`, `g_bMovementOptimizations = true`):
- Stuck check once per **1.0 s** per player in multiplayer; ground *surface type* interval 0.3 s.
- Checks are staggered: `(CurrentCommandNumber() + entindex()) % tickInterval == 0`.
- `TryPlayerMove` reuses the trace `WalkMove` already did.
- With `sv_optimizedmovement 1`, the ground check *before* a walking move is skipped; last tick's answer is reused.
- Water lookups are cached until the point moves more than 1 unit.

### Q2. Visibility and "only what could matter"
- Quake `PF_checkclient`: one candidate player is chosen every 0.1 s for **all** monsters, its visible-set is looked up once, and each monster does a **single bit test** before any ray.
- Quake 2 `AI_SetSightClient`: one candidate per frame. `FindTarget` orders tests cheap to dear: range, light, ray, facing. Hearing uses `inPHS` plus area portals.
- Quake 3 `SV_AddEntitiesVisibleFromPoint`: snapshots include an entity only if its area is connected (doors) and its cluster bit is set.
- Half-Life `RunAI`: `Look()` and `Listen()` run only if a player is in the visible set, or the monster is in combat.
- Source `CNavArea::ComputeVisibilityToMesh`: visibility between **nav areas** is computed offline. `IVision::IsAbleToSee` tests range, fog, field of view, then `IsPotentiallyVisible`, commented "subject is not potentially visible, skip the expensive raycast". **This needs a nav mesh, not a BSP map, so it transfers to us directly.**

### Q3. Scheduling
- `SV_RunThink` / `G_RunThink`: an entity's code runs only when `nextthink` is due. An idle entity costs one comparison.
- Server rates: Quake `sys_ticrate 0.05` (20 Hz); Quake 2 `FRAMETIME 0.1` (10 Hz); Quake 3 `sv_fps 20`; Source `DEFAULT_TICK_INTERVAL 0.015` (66 Hz).
- Bernier: Half-Life sends 20 updates/s by default and clients interpolate over 100 ms. Smoothness came from interpolation, not simulation rate.
- Half-Life monsters: think every 0.1 s, with a random 0.1-0.4 s at spawn to "spread think times".
- Source NPCs (`ai_basenpc.cpp`): decision interval by efficiency tier **0.1 / 0.2 / 0.4 / 0.6 s**, chosen from a table of state x in-view x facing x distance. Every 3-5 s a rebalancer spreads thinks across ticks, capped at ceil(N / ticks per 0.1 s) per tick.

### Q4. Bots

**Quake 3.** `bot_thinktime` 100 ms, start offsets `thinktime * botnum / numbots`. Movement input is re-sent each server frame; bots move in `G_RunClient` at 20 Hz.
- Thesis budget: all bot code at most "10 to 15% of the available CPU time", and "as constant as possible".
- Sight (`BotFindEnemy`, `BotEntityVisible`): distance, team, field of view first, then 1-3 rays, stopping at the first clear one.
- AAS: walkable volumes and links precomputed. Most maps have 261-1893 routing areas. Travel times are cached per goal in clusters, so a route query is mostly a table read. The thesis admits routing could slow very large maps "somewhat".

**Counter-Strike 1.6 / CZ** (source 6). `g_flBotCommandInterval = 1/30`, `g_flBotFullThinkInterval = 1/10`.
- 30 Hz `Upkeep()`: aim and view angles only ("aiming must be smooth - update often").
- 10 Hz `Update()`: sensing, target choice, state machine, path.
- Sight: up to **5 rays** per enemy in view (chest, head, feet, two sides), 1 per teammate. No early exit. For 8v8 that is up to about 50 rays per think [derived]. They limited the *rate*, not the rays per check.
- **Reaction time is a queue**: snapshots go in at 10 Hz and the bot acts on one from N steps ago. Slower sensing is invisible because the delay is wanted.
- Repath at most every 0.4-0.6 s. Approach points recomputed only after moving 50 units. Hiding, encounter and sniper spots precomputed.

**Source NextBot (TF2, L4D).** `nb_update_frequency 0.1`, `nb_update_framelimit 15` (ms per frame, release build), `nb_update_maxslide 2`: at most ceil(bots / ticks per interval) scheduled per tick, and a bot slides a tick or two if the budget is spent. `Upkeep()` is "lightweight update guaranteed to occur every server tick".
- Recognition time 1.0 / 0.5 / 0.3 / 0.2 s by difficulty. In the horde mode, vision scans drop to about 1 Hz "for perf at the expense of reaction times".
- TF2 attack repath timer: 3-5 s.
- Booth 2009: skip path smoothing; steer to a look-ahead point with local avoidance, because "(Re)pathing is cheap". Bots outside the active area do not exist.

**Shared sight results.** `CBaseCombatCharacter::FVisible` caches by *unordered pair* for 0.09 s, so A-sees-B and B-sees-A cost one ray.

### Q5. Hit detection and lag compensation
- Players collide as boxes. Bones and hitboxes are only built when something asks: `TestHitboxes` -> `GetBoneCache` -> `SetupBones`, then cached for that time.
- `StartLagCompensation` runs only around a shot and returns early for bots ("not for bots"). It filters players via `WantsLagCompensationOnEntity`.
- Bernier: projectiles are not lag compensated.

### Q6. Animation
- Half-Life `StudioFrameAdvance`: server animation is adding to one frame number. No bones.
- Source server: `sv_pvsskipanimation 1` "Skips SetupBones when npc's are outside the PVS". Only bones flagged for hitboxes and attachments are built.
- Quake 3 players are three rigid vertex-animated parts joined by tags. No skeleton.
- Client bones are set up on demand; `boneMask` limits which.

### Q7. Budgets
See section 2. Also: Counter-Strike minimum "500 mhz processor, 96mb ram" for client and all. Half-Life minimum Pentium 133. The FlexBot manual warns a listen server "can dramatically slow the game, particularly when a large number of bots are running", so bots plus rendering on one machine was a known problem then too. GunZ: one third-party listing gives Pentium III 800 MHz as *recommended*; no official figure found. GunZ matches were peer-to-peer (Wikipedia), so each PC presumably simulated its own player [inference], not 15 bots.

### Q8. Threading
- Nothing above needed threads. Quake 3's SMP was renderer only: Carmack measured 27.8 to 37.8 fps (35%).
- Leonard 2007: client and server on separate cores approached 2x "in contrived maps", "more like **1.2x** in real single player".
- Settled on "hybrid": whole systems on a core where independent (sound), "split expensive iterations across cores".
- Threaded: bone transforms, particles, scene lists, ropes. Not to do: "Mutexes are terrible". Give each thread its own data; the example is a **private copy of the spatial partition**. Trace state had to move out of globals first.
- `shared/querycache.cpp`: 1024 sight-line results, refreshed **in parallel in 8 slices**, used by bots next time. The L4D path asks for a refresh interval of 1.0 s.
- The movement and AI thinking I read are not run in parallel.

## 4. What this suggests for a Godot game with 16 characters

Ranked by how much of the gap each probably explains. Sizes are judgement, not measurement.

1. **Make one move cheap.** The per-step cost is the biggest gap. Straight move first, slide-and-step only on a hit; 3-5 queries per clear tick; one neighbour query per move; reuse last tick's floor result; stagger rare checks. *Count our queries per move first, then split the 0.2 ms into physics time and script time.* If script dominates, port the movement function to C++.
2. **Split bots into 10 Hz thinking and per-tick upkeep.** Sensing, targets, goals, paths at 10 Hz, staggered so 1-3 of 15 think per tick. Aim, steering and input stay every tick. On its own this cuts decision cost by about 6x.
3. **Precomputed nav-area visibility.** Bake area-to-area visibility from the existing nav mesh; a table lookup replaces most rays. This answers the "bots check the whole map" complaint.
4. **Shared sight cache by pair**, about 0.1 s. 16 characters is 120 pairs, not 240 looks.
5. **Reaction time as a queue**, so 10 Hz sensing plays the same or better.
6. **Simplify collision.** Convex shapes and boxes over triangle meshes; characters as one simple shape to each other; hitboxes only when a shot passes near. Every drawn thing can stay solid.
7. **Animate only what is seen or shot at.** Gameplay should read a clip time, not bones.
8. **A bot time budget with sliding**, as NextBot does, so spikes become a slightly later think.
9. **Threads last, and for batches**: sight rays, animation, path queries. Expect nearer 1.2x than 4x from putting whole systems on cores.

**Do not copy**: 20 Hz player movement or 100 ms interpolation. They would hurt the tight input the owner wants. Moving *bots* at 32 Hz with interpolation is an option to put to the owner, not a default.

**Open checks on our side**: real CPU clock on battery; queries per move; script versus physics share; bot rays per second; triangle count in the map collision.
