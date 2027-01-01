# Neon Arena — shared brief (read this first)

A single-player arena FPS against bots, built in Godot 4.7.1 (GDScript, Compatibility renderer), in
`~/code-stuff/godot/neon-arena`. Several agents work on it in stages; this file is the
shared contract. `docs/ARCHITECTURE.md` (written by the core-gameplay agent) documents the real
code APIs once they exist — read it too if it is there.

## What the player must be able to do

Launch the game → main menu → match setup (kill limit, time limit, bot difficulty) → pick a
character (male or female avatar) → play 16-player team deathmatch (8 v 8, the player plus 15
bots) on the lighthouse arena → match ends at the kill limit or the time limit → results screen →
back to menu or rematch. Pause menu with resume / quit to menu. Everything navigable by mouse.

## Feel

It should feel like a Source-engine shooter (think Half-Life 2 deathmatch / Left 4 Dead 2), by
mechanics only. Do not copy any names, art, sounds, maps, logos or HUD artwork from those games.

- Source-style movement: ground acceleration + friction with stop-speed, air acceleration with a
  small wish-speed cap so air-strafing works, instant-feel jump, crouch, sprint on Shift, step-up
  on small ledges, no head-bob sickness, no input smoothing, raw mouse look.
- Crisp hitscan guns with tracers, impact puffs, punchy recoil that recovers, hit markers, damage
  direction indicator, headshot multiplier, kill feed, low time-to-kill but not instant.
- Weapon slots, exactly three, with one weapon in each. A weapon from the ground replaces the one in its slot, which is left there:
  - slot 1, primary: machine gun (full-auto SMG/rifle, spread grows while firing, also in the sights; full damage to 15 m, 40 % from 40 m on), or the sniper rifle from the map
    (hitscan, one shot to the head, two to the body, 4x scope, inaccurate from the hip, few rounds), or the volt rifle from the map (one shot per click, iron sights, one shot to the head up
    to about 56 m or four to the body, exact in the sights on the ground, ten rounds in five cells loaded one by one), or the shotgun from the map (pump, eight pellets in a fixed pattern, one shot up close, next to nothing beyond 20 m, no spread for moving, six shells loaded one by one)
  - slot 2, secondary: pistol (semi-auto, accurate), or the heavy pistol from the map (as accurate, much more damage, slower, few rounds)
  - slot 3, melee: katana (fast swing, high damage, short range), or the shock hammer from the map (the power weapon: an overhead smash that kills
    whoever it hits, wider and longer than the katana's cut and with a lunge of up to 3 m at an enemy under the crosshair, shockwave of 7.5 m that takes a third of full health and throws enemies away, 5 charges; spent it stays in its slot like an empty gun)
- The dead drop their guns with the rounds left (and a hammer with its charges; the katana only about one time in three). Walking over a gun you carry takes its rounds;
  swapping takes a press of E. Dropped weapons vanish after a while. No weapon ever leaves the inventory by itself, spent ones included.
- A kill may leave health where the victim died, in three sizes (20, 40, 75), the better the rarer. Victims with many kills for their deaths leave the larger ones more often. Whoever is hurt takes it by walking over it.
- Weapon selection works like HL2 deathmatch: a selector row at the top of the screen showing the
  slots; mouse wheel or number keys move the highlight and open the selector, primary fire
  confirms, it auto-closes after a short timeout. Q swaps to the last weapon.
- Iron sights on every gun, not on melee: zoom, tighter spread, slower walking. They start on the tick of the
  press and never cost speed in the air. Sprinting wins over aiming. Bots only use the sniper scope and the sights of the volt rifle.
- No grenades.

Controls: WASD move, mouse look, Space jump, C toggles crouch (Ctrl holds it), Shift sprint, either crouch key while sprinting slides, V dodge-rolls along the held direction (backwards without one; also in the air, out of a slide, and cancelling another roll; jump during a roll on the ground = bullet jump with the speed of the roll), LMB fire, RMB hold for iron sights (guns only; optional toggle in the settings), R reload,
1/2/3 + wheel selector, E swaps for the weapon on the ground, Q last weapon, P third-person view, Tab scoreboard (hold), Esc pause.
A gamepad works next to that; its layout is in `ARCHITECTURE.md`, section Input.

## Teams and characters

Two teams: team 0 = CYAN, team 1 = AMBER. The two avatar models (male, female) are the selectable
characters; bots get a random model. The avatar's glow material is recoloured at runtime to the
team colour, so team is readable at a glance regardless of model. No friendly fire.

## Assets (made in Blender, source in `~/code-stuff/blender-mcp`)

- `assets/avatars/avatar_male.glb`, `assets/avatars/avatar_female.glb` — skinned, 63-bone skeleton
  (pelvis, spine_01..03, neck_01, head, clavicle/upperarm/lowerarm/hand _l/_r, fingers,
  thigh/calf/foot/ball _l/_r, sockets `camera_socket`, `weapon_r`, `weapon_l`). Three meshes each:
  `SM_<Name>_Body`, `SM_<Name>_Arms`, `SM_<Name>_Head`. Materials `M_Suit`, `M_Armor`, `M_Visor`,
  `M_Glow_*`. Rest pose is a T-pose, character faces -Y in Blender (so -Z... check on import).
  Animations are baked into the GLB by the animation agent; see `assets/avatars/README.md`.
- `assets/weapons/*.glb` — katana, pistol, smg, sniper, hammer, heavy_pistol, volt_rifle, shotgun; see `assets/weapons/README.md`.
- `assets/maps/arena.glb` — the lighthouse arena; `assets/maps/rooftops.glb` — city rooftops at night; see `assets/maps/README.md`.

## Map conventions (Blender → Godot)

Objects in `arena.glb` follow Godot's import suffixes: visual meshes that should also be solid end
in `-col` (trimesh static collider generated on import) or have separate simple `-colonly` boxes.
Empties mark gameplay points, named:

- `spawn_t0_01` … (at least 10 per team), `spawn_t1_01` … — on the ground, +Y up, facing into the map
- `cover_01` … — good cover positions for bots (40+)
- `pickup_01` … `pickup_06`, `pickup_13` … `pickup_18` — weapon pickups, on the pad (01 and 02 sniper rifle, 03 hammer, 04 and 13 to 16 heavy pistol, 05 and 06 volt rifle, 17 and 18 shotgun)
- `vantage_01` … — places with a view for bots with long-range weapons, facing the view (group `vantage_point`)
- `lighthouse_top`, `map_center` — reference points
- the rooftops have `pickup_07` … `pickup_12`, `pickup_19` and `pickup_20` (07 and 08 sniper rifle, 09 hammer, 10 heavy pistol, 11 and 12 volt rifle, 19 and 20 shotgun), `spot_*` (high places) and `halo_*` (red lights)

In Godot the map scene exposes them as Marker3D nodes in groups `spawn_team0`, `spawn_team1`,
`cover_point`, `pickup_point`, and contains one baked `NavigationRegion3D`. 1 Blender unit = 1 m. Player is about
1.8 m tall, 0.4 m radius; doorways ≥ 1.4 m wide, ≥ 2.4 m tall; steps ≤ 0.3 m or ramps ≤ 35°.

## Engineering rules

- Godot 4.7.1 at `/usr/bin/godot`. No addons, no C#. Rules and decisions in GDScript; what runs for everybody in every tick may be C++
  (`native/`, see "The C++ part" in `ARCHITECTURE.md`), and the game has to run without it too.
- The demo this project started from lives in `demo/` (CC-BY assets, MIT code — keep
  `demo/LICENSE.md`). Reuse its menu styling, audio and effects where useful; move what you use
  into `game/` or `assets/` and delete what ends up unused only if you own that area.
- Typed GDScript, scripts under ~350 lines, scenes written as text where practical.
- All tunable numbers (speeds, damage, fire rates, bot skill) in one place per area, as exported
  resources or a tuning script — the owner will tweak them.
- Only edit files in the area your task brief assigns to you. If you need a change in someone
  else's file, make the smallest possible edit and list it in your final report.
- Do not run git commands that change history or the index (no commit, add, checkout, stash,
  reset). The lead commits between stages.

## Running and testing

```
godot --headless --path . --import                         # after adding/changing assets
godot --headless --path . --check-only -s path/to/file.gd  # lint a script
godot --headless --path . -s tests/run_tests.gd            # headless tests, exit code 0 = pass
```

Filter shutdown noise: `2>&1 | grep -vE 'leaked|Leaked|PagedAllocator|RID alloc|still in use|^\s+at: '`

There is no virtual display on this machine: a non-headless run opens a real window on the
owner's desktop. Keep such runs rare, short (auto-quit within ~15 s via a `--frames=N` user arg),
windowed at 1280x720, and never capture the mouse in them. The game must support
`godot --path . --resolution 1280x720 -- --autotest --screenshot=docs/shots/NAME.png --frames=N`
style user args (after `--`) for scripted, self-quitting runs; `--autotest` means "skip menus,
start a match with the human replaced by a bot (or idle), never capture the mouse".

Blender work must be headless (`blender -b ... --python script.py`). Never connect to the live
Blender session or TCP port 9876, and never overwrite `scenes/avatars.blend`, `scenes/avatars.py`,
`scenes/lighthouse.blend` or `scenes/lighthouse.py` in the blender-mcp repo — add new files.
