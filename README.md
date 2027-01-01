# Neon Arena

A single-player first-person arena shooter: 8 v 8 team deathmatch against bots on a lighthouse island,
with Source-style movement. Built with Godot 4.7.1.

The whole game was built by AI coding agents from a handful of prompts. The full conversation is in
the [build ledger](docs/LEDGER.md): every prompt, reply, subagent brief and report, with an
[index by ticket](docs/ledger/TICKETS.md) and [what every subagent cost](docs/ledger/USAGE.md). The model's
own assessment of how it went is in [docs/RETROSPECTIVE.md](docs/RETROSPECTIVE.md).

## Run

```
godot --path .
```

After a fresh clone, or after deleting `.godot/`, run `godot --headless --path . --import` once first.

Play > choose kill limit, time limit, bot skill and team > pick a character > Deploy.
Defaults: first to 50 kills or 10 minutes, normal bots.

### With friends

The same 8 v 8 as alone, with your friends in it: bots play in every seat that nobody has taken, on both teams. Whoever joins takes the seat of a bot, and when they leave a bot takes it back. Shooting, health,
kills, respawns, the clock, the score and the results are the same on every machine. So are the weapons on the map: a weapon goes to whoever is first, what the dead and the leaving drop lies there for all, and the hammer throws people on other machines too.

- **Host**: main menu > HOST > choose map, limits, bots, bot skill and team > pick a character. With BOTS off the match has people only: seats that nobody has taken stay empty, so the teams can be uneven, and a friend who leaves is not replaced. The game remembers the choice. YOUR NAME is what the others see, here and in JOIN; it is remembered too. The address to type is in the top left corner until the first friend is there, and in the menu (Esc).
- **Friends**: main menu > JOIN > pick the match from the list > pick a character. They drop into the running match, at a spawn point of their team, with a fresh account. Friends who want to play together pick the same team in JOIN; they get it unless 8 people are on it already, and then the other one. Up to 16 people, all with the same version of the game.
  The list shows every match on your network: the host's player name, map, how many people are in it (bots do not count: their seats are free), and whether their version is yours. It refreshes by itself (also REFRESH).
  Not listed, or not in the same house? Type the host's address into the field under the list: `192.168.1.20`, `play.example.org`, `[2001:db8::5]`, with `:PORT` behind it if it is not the usual one. It is remembered.
- Or from the command line: `godot --path . -- --host` and `godot --path . -- --join` (the first match found on the network) or `--join=192.168.1.20`. `--no-announce` keeps a host off the list. Also `--port=N` (default 24680), `--name=Ann` (instead of the remembered name), `--team=cyan`
  or `amber`, `--map=rooftops`, `--difficulty=easy|normal|hard`, `--no-bots` or `--bots` (host; instead of the remembered choice), `--net-stats` (prints ping and smoothness every 2 s).
- **It does not connect, or the list stays empty?** The host has to be reachable on **UDP port 24680** (the game) and **UDP port 24681** (the list, only on one network). Windows asks on the first start: allow it on
  private networks. On Linux open the ports if a firewall runs, e.g. `sudo firewall-cmd --add-port=24680-24681/udp`; a strict firewall on a friend's computer can also swallow the answers to the
  list. Guest Wi-Fi often keeps devices from talking to each other: use the normal network or a cable. Some routers only block the search (broadcast): then type the address.
- The bots run on the host's machine, so let the strongest one host. Cheats and the developer tools' orders to bots are refused in a net match, for everybody.
- The menu never stops a net match: whoever has it open stands there and can be shot. Only the host can restart the match, and it takes everybody along. When the host leaves, it is over for all.
- Who comes and goes is told at the top right, between the kills. If the line to the host goes dead, a red line at the top left says so, and after 15 to 20 seconds the match ends with the reason and JOIN AGAIN.

### Friends far away

The game connects your computers directly. There is no server of ours, no account and no list of matches on the internet, and the game contacts nobody but the address you type. So the
host has to be reachable from outside, in one of two ways. **Neither has been tried by the makers yet**: the game itself was tested with delay and loss added on one computer.

**Play this only with people you trust.** Every player's own computer says where they are and whom they hit, and the host believes it: somebody with a changed game can cheat at will. Friends see the host's address and the
host sees theirs. What is sent is not encrypted by the game.

*A port forward*, once, by the host:

1. Find the host's address at home, such as `192.168.1.20`: it is on the screen when you HOST. Best tell the router to always give this computer the same one.
2. Open your router's settings in a browser and look for "port forwarding", "port sharing" or "virtual server". Add a rule: **UDP**, port **24680**, to that address, same port. (24681 is only for the list on your own network; do not forward it.)
3. Allow the game through the firewall of the host's computer (below).
4. Look up your public address: the router shows it as "WAN" or "internet" address. Send it to your friends, only them.
5. HOST. Your friends type that address in JOIN. It can change from day to day.
6. When you are done for good, remove the rule.

It cannot work if your internet provider shares one public address among several customers (the WAN address in the router then begins with 100.64 to 100.127, 10, or 192.168, or is not the one others see). Then take the other way.

*An overlay network*, which makes far computers look as if they were on one network, and needs nothing changed on the router. Tailscale and ZeroTier are two of several; we have nothing to do with either.

1. The host and every friend install the same one and join the same network. (Tailscale can also share only the host's computer with a friend; ZeroTier wants the host to authorise each new member.)
2. The host looks up their own address in that network, in the program's window. With Tailscale it begins with 100.
3. HOST. The friends type that address, or the name the program gives that computer, in JOIN. The list usually stays empty.

If two computers cannot reach each other directly, such a network sends everything through a relay: it works, but slower.

A button that opens the port on the router by itself is planned (issue #86).

What the connection needs: the host's computer sends about 0.17 Mbit/s to each friend, so 1.2 Mbit/s with seven of them (measured; have 2 to spare), and a friend sends 0.05. Your own movement and aim are never delayed, however bad the line. Others are shown
about 0.1 s and the way through the network ago, up to 0.1 s more when the line keeps hanging; hits count as the shooter saw them, so with a slow connection you can be hit just after you got behind a wall.
Try a bad one on your own computer: host, run `python3 tools/bad_net.py --ping 100 --loss 2`, and join `127.0.0.1:24690`.

## Controls

These are the defaults. Every key, mouse button and pad button can be changed under Settings > CONTROLS; prompts and notes in the game then name yours.

| | |
|---|---|
| W A S D, mouse | move, look |
| Space / Shift | jump / sprint (forward only, uses stamina) |
| Space at low cover | a jump clears it (crates, barrels, stone walls), at any speed; crouch in the air (Ctrl) to pull up your feet and reach about half a metre higher |
| C | crouch on/off (jumping or a new press of sprint stands you up) |
| Ctrl | crouch while held |
| C or Ctrl while sprinting | slide (costs no stamina); A / D steer a little, jump out of it to keep the speed |
| V | dodge roll along the held direction, backwards without one (uses stamina; guns cannot fire during it, the katana and the hammer can swing). Also in the air, out of a slide, and in the middle of another roll to change direction, while stamina lasts; you keep the speed you had |
| Space during a dodge roll | bullet jump: ends the roll and takes its speed into the jump. The earlier, the faster |
| Left mouse | fire, swing, confirm the highlighted weapon |
| Right mouse (hold) | iron sights for the machine gun, the pistols, the volt rifle and the shotgun, a 4x scope for the sniper rifle: zoom, tighter spread, slower walking and mouse. Also in the air, crouched and in a slide; a sprint, dodge roll, reload or weapon switch lowers them, and they come back while the button is held. Settings > Toggle aim makes it a click on, click off |
| R | reload |
| E | swap your weapon for the one on the ground in reach (primary for primary, and so on); yours stays there |
| Mouse wheel, 1 2 3 | open the weapon bar at the top and move through it |
| Q | last weapon |
| P | third-person view on/off: the camera over your right shoulder. The reticle stays on the screen, also while aiming, and always marks where a shot lands; the sniper rifle still aims through its scope |
| Tab (hold) | scoreboard |
| Esc | pause: settings, restart, quit to menu |
| G, ` | developer menu and console, only with Settings > Developer tools |
| F11 | full screen |

### Controller

Plug in a gamepad and use it at any time; keyboard and mouse go on working, and prompts and menus follow whichever was used last.
Buttons are named as on an Xbox pad; on others it is the button in the same place.

| | |
|---|---|
| Left stick, right stick | move (a small tilt walks slowly), look |
| RT / LT | fire / iron sights or scope |
| A | jump; out of a dodge roll a bullet jump |
| B | crouch on/off; slide while sprinting |
| LB | dodge roll along the left stick, backwards without a direction |
| L3 (click the left stick) | sprint on/off. It ends when you stop pushing forward or aim |
| X | swap for the weapon on the ground when the prompt shows, otherwise reload |
| Y / RB | last weapon / next weapon |
| D-pad left, up, right | primary, secondary, melee |
| Start | pause |
| Back | scoreboard (hold) |
| In menus | D-pad or left stick, A to accept, B to go back |

Settings > CONTROLLER has the turn speeds, dead zone, stick curve, inverted Y, aim assist (the view turns a little slower over an enemy; 0 is off), sprint as toggle or hold, and vibration.
SWAP STICKS there makes the left stick look and the right one move.

Settings > CONTROLS lists what every key and button does, for both devices. Press a binding, then the new key, mouse button (the wheel and side buttons too), pad button or trigger. If something else has it already, you choose
between swap, replace and cancel. RESET puts one row back, RESET EVERYTHING all of them. Fixed are Esc and Start (pause), F11 and what works the menus. Reload and taking a weapon share a button on the pad; move them together, or give
each its own. Third-person view, crouch while held and the previous weapon have no pad button until you choose one. Keys are remembered by their place on the keyboard and shown with your layout's label. The developer console and menu need a keyboard and a mouse.

The game also pauses when its window loses focus (a net match goes on, with the menu open). Sensitivity, field of view, volumes and more are under Settings.

## What is in it

- Three weapon slots, primary, secondary and melee, with one weapon in each. Everyone starts with machine gun, pistol and katana
- The machine gun is best up close: full damage to 15 m, 40 % of it from 40 m on. At a distance fire short bursts in the sights; held down it scatters there too
- A sniper rifle floats over a pad at two places on the map. It is a primary weapon: E swaps the machine gun for it. One shot to the
  head or two to the body kill, scoped and standing still it hits exactly where you look, and it has 12 rounds. The pad has a new one 30 s later
- A volt rifle floats over a pad in each team's yard. It is a primary weapon too: a single-shot rifle with iron sights that shoots lightning, faster than the sniper rifle. One shot to the head kills
  up to about 56 m; to the body it takes four. On the ground, aimed shots go exactly where you look, also walking and sliding. Its five power cells are the magazine, ten
  rounds in all: the first shot from a cell dims it, the second uses it up and it pops off. A reload puts fresh cells in one by one, two rounds each. Firing stops the reload with whatever is in. 40 rounds; the pad has a new one 30 s later
- A shotgun floats over a pad in each team's home, behind the volt rifle. It is a primary weapon too: a pump gun with eight pellets that kills with one shot up to about 6 m if you aim at the chest, takes two or three up to 15 m, and is
  nearly useless beyond 20 m. Running, jumping and sliding do not spread it, and the crosshair shows exactly where the pellets go. Six shells and 12 more, loaded one by one; firing stops the loading. The pad has a new one 30 s later
- A heavy pistol, the BREAKER, floats over the pad in the village street, between the well and the stacked crates, and over two pads in each team's yard, at its south and north exits. It is a secondary weapon: E swaps the pistol
  for it. It is as accurate as the pistol and hits much harder: one shot to the head kills up to about 30 m, three to the body up to 44 m. But it has only 7 rounds in the magazine
  and 21 more, and fires more slowly. A pad has a new one 30 s later
- A shock hammer floats over the pad on the harbour quay. It is a melee weapon: E swaps the katana for it. The swing lands about 0.12 s after the
  click and kills everybody in front within 2.2 m; the next is ready after 0.7 s. With the crosshair on an enemy within about 4 m you lunge at them, up to 3 m, on top of whatever you are doing (running, sliding, dodging, in the air), at no stamina; the shockwave around the impact takes a third of full health off every enemy within 7.5 m in the open and
  throws them away. It has 5 charges, one per swing that comes down, hit or miss; switching weapons before the impact saves it.
  After the last one it burns out, but stays in its slot like an empty gun: walk over another hammer to charge it, or swap it for a katana. The pad has a new one 45 s later
- Whoever dies drops both guns with the rounds left in them, a hammer with its charges, and about one time in three the katana, for 20 s. Walk over a gun you carry too to take its rounds
- Male and female avatar, cyan and amber teams, 15 bots at three skill levels
- One map with three lanes: harbour, street and cliff

## Where to change things

Tuning files are `.tres` resources: open them in the Godot inspector, where each value has a tooltip.

| what | file |
|---|---|
| Bots: aim, reaction, aggression, how often they push and jump over cover | `game/bots/bot_tuning.tres` |
| Weapons: damage, rate, spread, recoil, ammo, position on screen, iron sights (zoom, spread, walking speed, raise and lower time) | `game/weapons/defs/*.tres` |
| Weapons on the ground: time until a pad has the next one, how long dropped ones lie there and how many at most, reach, how long you cannot take back the one you just swapped away, whether it goes straight into the hands, look | `game/pickups/pickup_tuning.tres` |
| Hammer: reach, arc, time to the blow and to the next swing, lunge, damage, shockwave radius and damage, how hard it throws, charges | `game/weapons/defs/hammer.tres` |
| Health that the killed leave: how much each size heals, how likely each is, how much the victim's kills and deaths matter, how long it lies there, look, and `enabled` to turn it off | `game/pickups/health_drop_tuning.tres` |
| How often a weapon drops when its owner dies | `death_drop_chance` in `game/weapons/defs/*.tres` (katana 0.35, all others 1) |
| Which weapon floats where, and how long until the next one | `pickups` and `pickup_respawn_sec` on the root of `game/maps/arena/arena.tscn` and `game/maps/rooftops/rooftops.tscn` |
| Movement: speeds, sprint stamina (pool, drain, refill, lock-out), crouch slide (friction, slopes, cooldown, camera tilt), dodge roll (distance, time, cost), friction, jump, crouch, top speed when thrown and how long a throw counts for a kill | `game/tuning/movement.tres` |
| Default sensitivity, field of view, sway, how still the weapon is in the sights | `game/tuning/view.tres` |
| Controller: trigger point, full tilt, width of the aim assist, vibration strengths | `game/tuning/pad.tres` |
| Which controller button does what | `game/core/pad_layout.gd` |
| Match defaults, respawn delay | `game/core/match_config.gd` |
| Options offered in the setup menu | `CHOICES` in `game/match/app.gd` |

`docs/ARCHITECTURE.md` explains the code, including how to add maps, modes and bot behaviours.

### Add a weapon to a slot

1. Copy a file in `game/weapons/defs/`. Set a new `id`, the `slot` (1 primary, 2 secondary, 3 melee) and the `slot_order` within it.
2. Point `model` at a GLB with its grip at the origin, the barrel along +Z and an empty called `muzzle`.
   Then adjust `viewmodel_offset`.
3. Place the first-person hands: `left_hand_offset` is the point the left palm holds, in metres from the
   right-hand grip (barrel along -Z), and `magazine_hand_offset` is where it goes in a reload. The rotation and curl
   fields next to them fine-tune the grip. To look at it:
   `godot --path . res://game/visuals/viewer.tscn --resolution 1280x720 -- --autotest --viewer=arms`
   (add a new weapon's id to the list in `_arms()` in `viewer.gd`).
4. Line up the iron sights, or set `can_aim = false`: `sight_rear` and `sight_front` (the top edge of the front post) are the two
   points to look along, `sight_eye_distance` is how close the eye is. Nothing is cut out of the model, so its
   sights must be open by their shape (`test_nothing_covers_the_target` in `tests/test_aim.gd` measures that; add the weapon there). Look at it with `--viewer=aim` (list in `_aim()`).
   For a telescopic sight set `scope = true` instead: the scope picture replaces the weapon on the screen.
5. Add the file to `game/weapons/default_loadout.tres`, or, for a weapon to be found on the map, to `pickups` in `arena.tscn`.

For a weapon with a shockwave set the Shockwave group (`shockwave_radius` above 0) and copy the rest from `hammer.tres`.

Pressing the slot number again steps through several weapons in one slot.

## FPS counter

**Settings > FPS COUNTER** (from the main menu or the pause menu), or start with `--fps` (`godot --path . -- --fps`). The top left corner then shows the
frame rate and the 1 % low, the rate of the slowest 1 % of the frames of the last 5 seconds, which is where hitches show.

## Performance report

Is the game too slow on your computer? Take the **dev build**: the download with `-dev-` in its name, whose version ends in `.dev`. It is the same game, just as fast, plays with everybody else, and can measure where the time goes.
It measures when asked: with one of the options below, with **Esc > PERFORMANCE REPORT > TIMING ON SCREEN** or **MEASURE EVERY MATCH**, or from the moment you open that screen. It shows the frame rate, what limits it
and what costs the most. COPY puts the whole report on the clipboard to paste into a message or an issue; OPEN FOLDER shows the saved files, one for each of the last 10 measured matches. It has
neutral facts only: number of cores, clock while playing, power source, system, settings. It names neither you nor your computer nor the models of its parts. Nothing is sent anywhere.

The normal build has no instrumentation. Its report has frame rate, frame times, drawing and memory, and says for the rest that you need the dev build. The FPS counter works in both.

For a run that can be repeated, start the download from a terminal in its folder. A bot plays for you for 60 seconds with your own settings, always the same match, then the game prints a
summary and the place of the full report, and closes:

```
./neon-arena.x86_64 -- --perf-run --perf-label=laptop-battery                               # Linux
.\neon-arena.exe -- --perf-run --perf-label=laptop-battery                                  # Windows; prints nothing, the report is in %APPDATA%\Godot\app_userdata\Neon Arena\perf
"Neon Arena.app/Contents/MacOS/Neon Arena" -- --perf-run --perf-label=laptop-battery        # macOS
godot --path . -- --perf-run --perf-label=laptop-battery                                    # from this folder
```

`--perf-label` is what you call this machine or run. `--perf-run=30` measures for 30 seconds, `--map=rooftops` on the other map, `--perf-seed=2` another match (0: a different one every time).

| add this | and you get |
|---|---|
| `--perf-tour` instead of `--perf-run` | the same stretch again and again, each time without one thing (HUD, shadows, characters, poses, effects, sound, sky, map, ...): what each of them costs. About 5 minutes; `--perf-tour=hud,sky` for less |
| `--perf-overlay=1`, `2`, `3` | on the screen: numbers and the dearest zones; bars against the time there is; the last frames as a graph. Also under PERFORMANCE REPORT, TIMING ON SCREEN |
| `--perf-levels=slow` | frames over 33 ms (`--perf-slow-ms=20`) with everything that was in them, in the report and as `*_slow.json` |
| `--perf-trace=10@20` | 10 seconds from second 20 on as `*_trace.json`, up to 30 MB: open it at ui.perfetto.dev or speedscope.app (both read it on your computer) |

Two versions side by side, three runs each: `tools/perf_compare.py --before a1.json a2.json a3.json --after b1.json b2.json b3.json` with the `.json` files beside the reports.

## Developer tools

For trying things out without playing a match until the right moment comes up. Switch them on under Settings > DEVELOPER TOOLS; they are off by default,
and nothing of them exists then. They add

- **SANDBOX** in the main menu: a small test map without match rules.
- **G**: the developer menu. Give yourself weapons, add bots and tell them what to do, lay out pickups, slow or freeze time, look around with a free camera,
  show hitboxes, reach, damage, speed and distance, load and save recipes. Also in the pause menu.
- **`** (the key left of 1): the console, for typing the same things. Tab completes, Up and Down bring back earlier lines, Escape or the same key closes it.
  Whatever the menu does appears there as a line to copy.
- **Tab** in the sandbox: hides and shows the notes of the recipe.

In a normal match the cheats need `cheats 1` first (the menu asks); that ends with the match.

A *recipe* is a saved situation: where you start, with what, which bots do what, and notes on what to try. They are the JSON files in `sandbox/recipes/`:
`dummy_range`, `iron_sights`, `smg_range`, `sniper_range`, `heavy_pistol`, `pickups_drops`, `health_drops`, `weapon_juggle`, `slide_dodge`, `stamina`, `vault_cover`, `hammer_blast`, `hammer_spent`, `hammer_ledge`, `hammer_walk_in`, `hammer_power`, `katana_roll`, `controller`, `volt_rifle`, `shotgun`, `sea_edges`. Open one from the menu, or directly, also with
the developer tools off:

```
godot --path . -- --sandbox=hammer_ledge             # --sandbox alone: the empty map
```

| commands (`help <command>` explains one) | |
|---|---|
| you | `give`, `ammo`, `health`, `god`, `noclip`, `infinite_ammo`, `infinite_stamina`, `hammer`, `smg_old`, `tp`, `reset` |
| bots | `bot_add`, `bot_dummy`, `bot_do`, `bot_god`, `bot_kick`, `bot_list`, `directives` |
| weapons on the ground | `pickup`, `pad`, `pickup_clear` |
| world | `timescale`, `pause`, `step`, `freecam`, `show`, `damage_reset`, `respawn_at`, `respawn_delay` |
| recipes | `recipe_load`, `recipe_save`, `recipe_list`, `notes`, `map` |
| console | `help`, `clear`, `cheats`, `perf`, `perf_level`, `perf_tour`, `fps` |

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), section Sandbox, has the details, the format of recipes and how to add commands.

## Rebuild the art and sound

Models come from Blender scripts in the companion repo
[neon-arena-blender](https://github.com/soniccyclone/neon-arena-blender), which is also the workspace
this game was built from. Check it out next to this folder (or set `NEON_ARENA_DIR` to this
folder) and run them from there:

```
blender -b --python scenes/arena.py -- --no-render    # map; writes assets/maps/arena.glb here
blender -b --python scenes/weapons.py                 # weapon models
blender -b --python scenes/avatar_anims.py            # avatar animations
```

Then, in this folder:

```
godot --headless --path . --import
godot --headless --path . -s tools/bake_arena_nav.gd  # only after changing the map or the character's size
godot --headless --path . -s tools/bake_rooftops_nav.gd  # the same for the rooftop map
python tools/gen_audio.py                             # sound effects (needs numpy)
```

## Test

```
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . --fixed-fps 64 res://tests/e2e/e2e.tscn -- --scripted
python3 tools/net_test.py
```

The second command plays the whole game through simulated keyboard and mouse input, from the menu to a rematch, and then a match by simulated gamepad. The third one starts a host and two
clients without windows on this machine and compares what they saw of each other, first among people only, then with bots on both maps.

## Credits

- Models, map, animations, sound effects and code were made for this project.
- Menu and match music: (c) 2018 Christian Fernando Perucchi, CC-BY 3.0, from Godot's third-person shooter demo.
- `icon.png`: (c) 2018 Juan Linietsky, Fernando Miguel Calabró, CC-BY 3.0, from the same demo.
  Its licence is in `demo/LICENSE.md`; the rest of the demo has been removed.
- PT Sans: SIL Open Font License, `assets/fonts/OFL.txt`.

## Builds and releases

Downloads are attached to the GitHub releases, each as a normal and a dev build. There are two ways to make a release, both started by hand only:

- **The `Release` workflow** (`.github/workflows/release.yml`), for full releases with Windows, Linux and macOS: the "Run workflow" button on the Actions page, or
  `gh workflow run release.yml`. It runs the tests and creates the release; its options switch each part off (`-f tests=false`, `-f downloads=false`) or name the
  release (`-f tag=v0.2`). The macOS build is not signed with an Apple developer account.
- **`tools/release_local.sh`**, for quick Windows and Linux builds: the same steps in a podman container on the own machine, from a commit that is on GitHub. It leaves the zips in
  `build/release-local/`; only with `--publish` does it create the release. There is no macOS download in those.

[docs/HARNESS.md](docs/HARNESS.md#releases) has the details.

## Several changes at once

Tickets are built in parallel, each in its own git worktree, and can be played before they are merged: `tools/play.sh` lists those waiting for review,
`tools/play.sh <issue>` starts one. [docs/HARNESS.md](docs/HARNESS.md) describes how it works.

## Licence

MIT, see `LICENSE`. Three third-party files keep their own licences; see `NOTICE.md`.
