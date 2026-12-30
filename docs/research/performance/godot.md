# Godot 4.7.1: what costs time, what can run on more cores, and what C++ would change

Reading date 2026-12-30. Reading only: **no benchmark was run and the game was not started.**
Labels: *[source]* = read in the source or page named. *[inference]* = my conclusion from it. *[estimate]* = my arithmetic.
"Laptop" is the owner's 2019 4-core/8-thread machine on battery. "Desktop" is the development machine.

## 1. Sources

### Engine and library source (local clones, function level)

| Source | Version | Read | Facts taken |
|---|---|---|---|
| github.com/godotengine/godot | tag 4.7.1-stable, a13da4feb8d8 (same commit as the installed build) | the functions named below | see Q1-Q6 |
| - `scene/3d/physics/character_body_3d.cpp` | same | in part | `move_and_slide`, `_move_and_slide_grounded`, `apply_floor_snap` |
| - `scene/3d/physics/physics_body_3d.cpp` | same | in part | `move_and_collide` sets the global transform on every non-test call |
| - `modules/jolt_physics/spaces/jolt_physics_direct_space_state_3d.cpp` | same | in part | `body_test_motion`, `_body_motion_recover`, `_cast_motion_impl`, `_body_motion_collide`, `intersect_ray` |
| - `modules/jolt_physics/jolt_project_settings.cpp` | same | in part | defaults of the motion query settings |
| - `servers/physics_3d/physics_server_3d_wrap_mt.h` | same | in part | main-thread checks |
| - `core/object/worker_thread_pool.cpp`, `modules/jolt_physics/jolt_job_system.cpp` | same | in part | waiting behaviour; Jolt jobs use the same pool |
| - `modules/gdscript/gdscript_vm.cpp`, `gdscript_function.h` | same | in part | typed and untyped opcodes |
| - `scene/main/scene_tree.cpp`, `doc/classes/Node.xml` | same | in part | process thread groups |
| - `modules/navigation_3d` (`NavMap3D::query_path`) | same | in part | path query slots |
| - `scene/3d/skeleton_3d.cpp`, `animation_mixer.cpp`, `drivers/gles3/storage/mesh_storage.cpp` | same | in part | bone upload, transform feedback |
| - `platform/web/export/export_plugin.*`, `js/engine/features.js`, `detect.py` | same | in part | template choice, cross-origin check, dlink flags |
| Same physics files in branch 4.8 and master | 4.8, 4.9.dev | diffed | `body_test_motion` and `move_and_slide` unchanged apart from type renames |
| github.com/godotengine/godot CHANGELOG.md, 4.7 and 4.8 (4.8 dated 2026-12-10) | branches 4.7, 4.8 | searched for performance, thread and Jolt lines | GH-117277, GH-118155, GH-118236, GH-121260 |
| github.com/jrouwe/JoltPhysics | 294d99a680c0 (2026-12-30) | `Docs/Architecture.md` in part, `CharacterVirtual.cpp` in part, `InternalEdgeRemovingCollector.h` | Q1, Q2 |
| github.com/godotengine/godot-docs | c8f2332886da (2026-12-29) | pages named below | Q2-Q7 |

Docs pages read: `using_jolt_physics.rst`, `thread_safe_apis.rst`, `cpu_optimization.rst`, `using_servers.rst`, `about_godot_cpp.rst`, `exporting_for_web.rst`, and the physics interpolation pages.

### Issues, pull requests, articles

| URL | Author, date | Read | Facts taken |
|---|---|---|---|
| github.com/godotengine/godot/issues/93184 | jitspoe, 2024-06-15, open | in full | character move cost; statements by the Jolt integration author and by renderer developers |
| github.com/godot-jolt/godot-jolt/issues/626 | mihe, 2023-10-01, closed 2025-01-02 | in full | unneeded floor snap makes `move_and_slide` about 2x slower |
| github.com/godot-jolt/godot-jolt/issues/758 | - | in part | shape cast uses the same binary search |
| github.com/godotengine/godot/pull/70522 "Use exact sweep tests for CharacterBody" | open, unmerged | status, and as described in #93184 | the real fix is not in any release |
| github.com/godotengine/godot/pull/114447 | open | in part | an attempt with CharacterVirtual was "problematic" |
| github.com/godotengine/godot/issues/60322 | 2022, open | in part | separate physics thread slower with `move_and_slide` (4.0 alpha) |
| github.com/jrouwe/JoltPhysics/discussions/1515 | jrouwe, Feb 2025 | in part | mesh shape against many convex shapes |
| "Jolt Physics" multicore PDF | J. Rouwe, 2022 | first pages | 4.9x on 8 threads with 3,680 bodies |
| github.com/godotengine/godot/issues/58279 | 2022, open; comments 2026-07-22 and 2026-12-18 | in part | GDScript scaling over threads |
| github.com/godotengine/godot/issues/65404 | comment 3764530939, Jan 2026 | in part | same, per kind of access |
| github.com/godotengine/godot/pull/70838 | reduz, Jan 2023 | in part | GDScript VM 40 %+ faster |
| github.com/godotengine/godot/pull/117850 | mihe, merged 2026-03-30, 4.7 | in part | about 20 % on a function-call benchmark |
| github.com/godotengine/godot/pull/118813 | merged 2026-06-26, 4.8 | in part | fewer reference count changes |
| github.com/godotengine/godot-proposals/issues/6031 | reduz, 2023-01-01, open | in part | compiling GDScript to C is an idea, not a feature |
| Boids benchmark by sanchitgulati (Godot 4.7.2) | - | in part | GDScript 51.2 ms, C++ 7.5 ms, C# 7.8 ms at 10,000 boids |
| gdext-evaluation by franziskusz | - | in part | GDScript level with Rust when the work is engine calls |
| github.com/godotengine/godot-cpp/issues/1063 | 2023 | in part | per-call overhead, since fixed |
| Godot forum, tomsterBG, Aug 2025 | - | in part | C++ about 2x for a tree search |
| github.com/godotengine/godot-cpp-template `.github/workflows/make_build.yml` | - | in full | build matrix, Emscripten 3.1.62 |
| github.com/godotengine/godot/issues/94537, /95077 | - | in part | web thread variant must match |
| godot-rust book, web export page | - | in part | "experimental"; no isolation headers without threads |
| godotengine.org/article/progress-report-web-export-in-4-3 | Adam Scott, 2024-05-15 | via a page-reading tool | single-threaded builds avoid the headers |
| github.com/godotengine/godot/pull/106125, /118976 | 2025, 2026 | in part | C# on the web is not merged (#118976 closed, superseded by #123930) |
| github.com/godotengine/godot/pull/75901 | reduz, merged 2023-05-10 | in part | process thread groups, 3x on about 100 animated characters |
| github.com/godotengine/godot/issues/92446, /126143, pull/126519 | 2024, Dec 2026 | in part | thread group problems |
| github.com/godotengine/godot/pull/117277 | merged 2026-03-14, 4.7 | in part | AnimationTree frame time -17 to -34 % |
| github.com/godotengine/godot/pull/125987 | open, Dec 2026 | in part | bone upload cost |
| github.com/godotengine/godot/issues/88954, /108997, /101494 | - | in part | skeletons on OpenGL; hidden skeletons still cost |
| github.com/godotengine/godot-proposals/issues/10015 | jitspoe, 2024-06-23, open | via a page-reading tool | spreading enemy updates |
| godotengine.org "Why isn't Godot an ECS-based game engine?" | J. Linietsky, 2021-02-26 | in full | nodes are fine at hundreds of objects |
| github.com/DinkeyKing/Improved-KCC | 0661e04 | README and mover functions | GDScript mover on `body_test_motion` |
| github.com/ratmarrow/GoldGdt | fc63ac5 | mover functions | stock calls plus extra tests |
| github.com/bearlikelion/SUCC | 4743814 | mover functions | same |
| docs.kernel.org `admin-guide/pm/intel_pstate` | kernel docs | in part | power hints |
| power-profiles-daemon README; tuned `balanced-battery` profile | current main | in part | profile behaviour on battery |
| github.com/FeralInteractive/gamemode README and example config | - | in part | what GameMode changes |

## 2. Findings per question

### Q1. What `move_and_slide` really does

- **A grounded walk costs at least two full motion tests**: one for the move, one for the floor snap. Each slide against a wall adds one. (`_move_and_slide_grounded`, `apply_floor_snap`) *[source]*
- **One motion test is not one sweep.** `body_test_motion` does, in order:
  1. up to `recovery_iterations` (4) overlap tests to push the body out (`_body_motion_recover`);
  2. for **each** body in the swept box, one overlap test, and if that hits, a binary search of `clamp(log2(1000 * length), 4, 16)` more (`_cast_motion_impl`);
  3. one more overlap test that builds the contact points (`_body_motion_collide`). *[source]*
- At 8 m/s and 64 ticks a move is 0.125 m, so 6 search steps. A snap of about 0.4 m is 8 steps. *[estimate from the formula]*
- mihe, who wrote the Jolt integration (#93184): "you can very easily end up doing an average of 20 collision checks per `move_and_slide` call". They add that it "might be suitable for something like a main character, but should ideally not be used for anything else".
- **Edge removal makes each of those tests dearer.** `physics/jolt_physics_3d/motion_queries/use_enhanced_internal_edge_removal` is on by default. It forces the search to collect faces, and `InternalEdgeRemovingCollector` holds back edge and vertex hits until all are gathered, so the "any hit is enough" early exit is mostly lost. *[source; the size of the effect is inference]* The game's `project.godot` does not set it.
- Every non-test move also sets the global transform, which walks all Node3D children of the character. *[source]*
- godot-jolt #626: `move_and_slide` went from 3.41 to 6.11 ms in a test scene because the floor snap runs when it is not needed. Closed when that repo went into maintenance, not fixed.
- **Upgrading does not help.** The code is the same in 4.8 and master. The exact-sweep change (PR #70522) is still open.

### Q2. Shapes, map bodies, Jolt characters

- A static map as a concave mesh is right. jrouwe: a few bodies with a mesh shape are probably more efficient than many convex ones. In #93184 one tester went from 100 to 700 fps by replacing hundreds of convex bodies with one trimesh.
- Our maps: arena 14 bodies and 7,945 triangles, rooftops 10 bodies and 4,462 triangles. They are grouped by kind (ground, buildings, decor), so most bodies span the whole map and the broadphase rejects few of them. The dear part, the binary search, is paid per body actually touched. *[inference]*
- Jolt's docs call the cylinder the "least stable of all shapes, so use another shape if possible". The game's hull is a cylinder. No speed figure found.
- Jolt has two character classes. `Character` is a rigid body, "cheap so it is recommended for e.g. simple AI characters". `CharacterVirtual` uses queries with a real sweep, and "Multiple CharacterVirtuals can update concurrently". **Godot exposes neither.**

### Q3. Cheaper movers, and queries off the main thread

- **`move_and_slide`, `move_and_collide` and `test_move` cannot run off the main thread.** `body_test_motion` and `space_get_direct_state` in `physics_server_3d_wrap_mt.h` fail with `ERR_FAIL_COND_V(!Thread::is_main_thread(), ...)`. C++ in an extension meets the same check. Same in 4.8 and master. *[source]*
- **Read-only queries look possible from worker threads.** The space state object, fetched on the main thread first, has no thread check: `intersect_ray`, `cast_motion`, `collide_shape` and `get_rest_info` use Jolt's no-lock query. Nothing may move or be added meanwhile. This is my reading of the source; the docs do not promise it and I did not test it.
- `cast_motion` and `collide_shape` use the same binary search. A real sweep (`CastShape`) is not reachable from script or extension, only from an engine module or our own collision code.
- The Quake-style controllers I read (Improved-KCC, GoldGdt, SUCC) all sit on `body_test_motion`, `move_and_collide` or `test_move`, with more calls than stock. They improve feel, not cost.
- Ideas offered in #93184: on open navmesh, add velocity to the position and use one floor ray; use the full mover only in the air or near obstacles; stagger updates ("drastically improved", jitspoe).
- From the game's own measurements: a ray or overlap test 1-2 us, a `move_and_slide` 25-40 us on the desktop.

### Q4. GDScript speed

| Kind of work | Measured difference | Source |
|---|---|---|
| Arithmetic over many items | C++ 6.8x faster at 10,000 boids, 13x at 5,000 | boids benchmark |
| Tree search | C++ about 2x faster | forum, one person |
| Mostly engine calls | GDScript 6.8-10.4 % *more* objects than Rust | gdext-evaluation |

- Docs, `cpu_optimization.rst`: "Built-in engine functions run at the same speed regardless of the scripting language you choose."
- Typed code uses direct calls. Reading a native property by name goes through `ClassDB::get_property`, a lookup per class level, so keeping values in locals is cheaper. *[source; gain not measured]*
- There is no official compiler or JIT for GDScript. Community compilers exist; I did not test them.

### Q5. GDExtension, the web build, CI

- godot-cpp 10.0.1 (2026-12-14) targets Godot 4.3 and later, and works with later minor versions. The engine is not rebuilt.
- **Web is possible without building templates.** The official 4.7.1 templates installed here include `web_dlink_nothreads_release.zip` (11.5 MB against 10.2 MB for the current kind). It needs the export option "extensions support" and a `web.wasm32.nothreads` library.
- **Headers:** the docs say extension support needs cross-origin isolation. The engine's `features.js` asks for it only when threads are on, and the godot-rust book agrees with the engine. A test page on GitHub Pages must settle it.
- Emscripten: the extension template uses 3.1.62, Godot 4.7 builds with 4.0.11. Match them.
- CI today is one runner with official templates. An extension adds builds for Linux, Windows, macOS and web, and the libraries must also reach the preview workflow, every worktree and local runs.
- C# is out: no web export in a release.
- An engine module gives full Jolt access, but we would build the editor and all export templates ourselves, again for each Godot update.

### Q6. Using the cores

- **The game now caps the pool at 2 workers** (`worker_pool/max_threads=2`, ticket #64), because Jolt woke every core each tick. Any threaded work must raise that cap or use its own threads.
- `wait_for_group_task_completion` makes the main thread sleep, not help. Give the main thread a share of the work. *[source]*
- **GDScript does scale over threads in release builds, if data is local.** On an i5-9300H (4 cores, 8 threads, close to the laptop), Godot 4.7.1: 21.0 s on the main thread, 12.4 with 2 threads, 8.6 with 3, 7.0 with 4, 6.0 with 8 (#58279). That is 3x on 4 threads.
- **Touching another object's properties from many threads is a disaster**: 9.6 ms became 2,326 ms with 14 threads (same issue, 4.7.2/4.8). Copy to locals or packed arrays first. Editor builds also get slower with threads, so measure in release.
- **Navigation is the officially supported case**: `thread_safe_apis.rst` says NavigationServer3D is "thread-safe and thread-friendly". `navigation/pathfinding/max_threads` defaults to 4.
- **`process_thread_group`**: 3x for about 100 animated characters when introduced, but AnimationTree in a sub-thread has an open crash report on our renderer (#92446), and a draft PR of 2026-12-15 is titled "Start fixing Process Thread Groups". Physics queries through the server fail there.
- `run_on_separate_thread` moves only the physics step, about 0.07 ms here. `thread_model` "Separate" is marked experimental, with known crashes. Neither is worth it.
- **Animation**: AnimationTree already got 17-34 % faster in 4.7. On OpenGL, each changed skeleton is uploaded, then each skinned surface is run through transform feedback, so fewer skinned surfaces per character helps. Skeletons hidden by distance still cost; `VisibleOnScreenEnabler3D` stops them. Calinou suggests updating half the characters per frame.
- **Tick rate**: the docs advise the default rate or higher for fast player movement. Interpolation shows the world one tick late, so 30 ticks instead of 64 adds about 18 ms. Lowering only the bots' body rate is possible, but it is a logic change.
- **The web build has no threads**, so threading gains nothing there.

### Q7. Godot prior art

- Linietsky: most games are "in the hundreds of objects at most", and ECS pays at "dozens of thousands". Sixteen characters as nodes are not the problem.
- #93184: "Quake handles 100s of NPCs by reducing the cost per NPC" (clayjohn). Calinou: Quake's enemies think and move at 10 Hz.
- Forum, Oct 2025: 1,000 enemies went to 60 fps with batched drawing and `move_and_slide` every 5th frame.
- I found no shipped game's write-up of moving GDScript to C++ with milliseconds.

### Q8. Laptop power

- With hardware P-states, the "powersave" governor leaves the energy hint at its firmware value and "performance" sets it to 0 (kernel docs). tuned's battery profile sets the hint to `balance_power`.
- A game thread that sleeps until vsync looks partly idle, so clocks may stay low. *[inference; no source found for games]*
- GameMode requests the performance governor while the game runs, Linux only. Its example config falls back to powersave when the integrated GPU draws much of the power, so it may do less on this laptop.
- This is advice for the player, not a fix. The performance report should record governor, energy hint and mains or battery.

## 3. Would C++ simply fix it?

**No.** Desktop figures from `docs/ARCHITECTURE.md`; the rest is *[estimate]*:

- A tick is 1.35 ms. It holds about 16.5 `move_and_slide` calls at 25-40 us, so 0.41-0.66 ms, or 30-50 %. That is C++ already and would not change.
- Rays and overlap tests are about 0.1 ms, also engine code.
- The remaining 0.6-0.8 ms is script. If C++ makes it 3-10x faster, the tick becomes 1.5-2x faster: on the laptop about 7 ms to 3.5-4.5 ms.
- Making moves cheaper is worth about as much and mostly needs no C++. Both together: perhaps 3-4x.

## 4. Options for this game

Gains are estimates until measured. "Tick" means the whole game tick.

| # | Option | Expected gain | Confidence | Cost | Web build |
|---|---|---|---|---|---|
| A | Turn off edge removal for motion queries; try `recovery_iterations` 1-2 | 20-50 % of move cost | low to medium | hours; risk of catching on triangle seams | helps |
| B | Merge the map into one body, or cut it into spatial chunks; try capsule or box hull | unknown, part of move cost | low | hours to a day; hull change alters feel | helps |
| C | Skip or shorten the floor snap when one ray shows flat floor | up to about 40 % of a grounded move | medium | days; touches the movement core | helps |
| D | Bots on open ground: velocity plus one floor ray, full mover near obstacles or in the air | most of the move cost of those bots | medium to high | days; logic change, own switch | helps |
| E | Move bot bodies every 2nd tick, interpolated | nearly half of bot move cost | medium to high | days; logic change, affects hit timing | helps |
| F | Parallel read phase: gather on main, run paths, rays and scoring on workers, apply on main | up to 3x on the part moved | medium for paths, low for rays | a week or more; pool cap must change | none |
| G | `process_thread_group` for animation | up to 3x on animation | low | days; open crash reports | none |
| H | Animation at reduced rate for far or off-screen characters; fewer skinned surfaces | large part of the 1.8 ms per frame for unseen characters | medium | days; hit poses must stay right | helps |
| I | GDExtension for one hot kernel (place scoring, vault measuring), GDScript fallback kept | 3-10x on that kernel | medium | 4-platform CI, second language | works in principle, needs the dlink template and a Pages test |
| J | Engine module with a real sweep or CharacterVirtual | best result for movement, parallel too | medium | own editor and templates for every platform and every update | own web template |
| K | GDScript tidying: locals instead of properties of other objects | small; also a condition for F | medium | hours per file | helps |
| L | Advise GameMode or the performance profile; log the governor | possibly large on battery | low | hours | none |

Not worth doing for this: separate physics thread, separate render thread, C#, moving to 4.8.

**Suggested order:** a small headless micro-benchmark first (move cost with edge removal on and off, recovery 4/2/1, 1 against 14 bodies, cylinder against capsule and box, rays from workers). Then A-C, H and K. Then D and E as switchable items. Then F. Then I, only for a kernel that still shows up in the profile. J is the last resort.

## 5. Not found, not opened, not verified

- No published microseconds for Jolt's CharacterVirtual or for one ray.
- No shipped game's GDScript-to-C++ write-up with milliseconds.
- No source on vsync and CPU governors for games.
- PR #72491 (open, races in the physics server wrappers): title and status only.
- Search snippets only: the "Destroy The Monoliths" devlog, the libriscv sandbox's 2.5x claim, reduz's "40-100X" remark on GDScript against C++.
- Untested: queries from worker threads, a dlink no-threads build on GitHub Pages, every gain in section 4.
