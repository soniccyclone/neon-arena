# Architecture (stage 1: core gameplay)

Read `BRIEF.md` first. This describes the code as it is.

## Layout

```
project.godot             input map, layers, autoloads, Jolt, 64 ticks/s, physics interpolation on
game/core/                cmd_args.gd (autoload CmdArgs), game.gd (autoload Game), match_config.gd,
                          layers.gd, spawn_points.gd, kill_zone.gd
game/tuning/              movement.tres, view.tres and their scripts (all documented numbers)
game/character/           character.tscn/.gd, character_motor.gd (movement), character_intent.gd,
                          hitbox.gd, character_visual.gd (base class), placeholder_visual.*
game/weapons/             weapon_def.gd, defs/*.tres, loadout_def.gd, default_loadout.tres,
                          weapon_instance.gd (ammo), weapon_handler.gd (runtime), hitscan.gd, shot_result.gd
game/player/              player_rig.tscn = player_controller.gd + camera + viewmodel.gd + HUD,
                          weapon_selector.gd (state machine), placeholder_weapons.gd
game/ui/hud/              hud.tscn and one script per widget, hud_style.gd (colours, panel, text)
game/fx/                  fx.gd (autoload Fx: pooled tracers, sparks, flashes, sounds), character_fx.gd
game/levels/              greybox.* (code-built test level), test_range.* (current main scene), dummy_brain.gd
assets/audio, assets/fonts   sounds (tools/gen_audio.py + three demo sounds), PT Sans (OFL)
tests/                    run_tests.gd, test_base.gd (helpers), test_*.gd
```

Autoload order: `CmdArgs`, `Game`, `Fx`.

## Physics layers (`Layers` constants)

| # | name | who | collides with |
|---|---|---|---|
| 1 | World | level geometry | |
| 2 / 3 | Team0Bodies / Team1Bodies | character hulls | World + the *other* team |
| 4 | Hitboxes | head and body `Hitbox` areas | hitscan rays only |
| 5 | Triggers | `KillZone` | monitors 2 and 3 |

Teammates walk through each other, and bullets pass through teammates. Corpses have no layer.

## Character

`game/character/character.tscn`, `class_name Character extends CharacterBody3D`. Origin at the feet.
The body turns with yaw, so `-global_basis.z` is forward. Yaw 0 looks along -Z.

Set `team`, `avatar_id` (`&"male"` / `&"female"`) and `display_name` before `add_child`. Then call
`respawn(transform, protection_sec)` to place it (it also works on living characters).

**Intent.** A controller is any node (normally a child of the Character) with
`process_physics_priority = -10` that writes `character.intent` in `_physics_process`:

- held: `move: Vector2` (x right, y forward, relative to yaw), `yaw`, `pitch` (radians), `jump`, `crouch`, `sprint`, `fire`
- one-shot, cleared every tick: `fire_pressed`, `reload`, `select_weapon: StringName`, `select_last`
- helpers: `look_at_point(from, to)`, `move_towards(world_direction, amount)`, `clear()`

Jump and semi-auto fire trigger on the press, so release them between uses. A `move` length under
about 0.25 loses to friction. Set `yaw` before calling `move_towards`. Dead characters ignore intent.

**Methods**: `respawn`, `kill(killer, weapon_id)`, `take_damage(amount, attacker, weapon_id, headshot) -> dealt`,
`get_eye_position`, `get_aim_direction` (includes recoil), `get_aim_point` (chest), `get_head_position`,
`has_line_of_sight(point)` (world only), `get_hull_height`, `get_horizontal_speed`, `is_spawn_protected`.
**State**: `health`, `alive`, `yaw`, `pitch`, `crouching`, `kills`, `deaths`, `velocity`, `weapons`, `visual`.

**Signals**: `damaged(amount, attacker, from_position, headshot)`, `died(killer, weapon_id, headshot)`,
`respawned`, `health_changed(health)`, `identity_changed`, `hit_landed(victim, amount, headshot, killed)`,
`weapon_changed(weapon, previous)`, `fired(weapon, shot)`, `dry_fired(weapon)`, `melee_swung(weapon)`,
`melee_landed(weapon, shot)`, `reload_started(weapon)`, `reload_finished(weapon)`, `crouch_changed(crouching)`,
`jumped`, `landed(fall_speed)`, `footstep`. `killer` / `attacker` may be null; `weapon` is a `WeaponInstance`.

**Movement** (`CharacterMotor`): friction with stop speed, acceleration towards wish speed, air
acceleration with a 0.76 m/s wish cap (air-strafing works), a landing-tick jump skips friction, crouching in
the air lifts the feet, 0.45 m step up and down, sprint only with forward input. The hull is a cylinder with zero
margin; do not swap in a capsule, stepping depends on the sharp rim. There is no fall damage.

## Weapons

`WeaponDef` (.tres) is pure data; `WeaponInstance` adds ammo; `WeaponHandler` (`character.weapons`) runs them.

Handler: `current`, `last`, `weapons` (sorted by slot), `get_slot(n)`, `get_weapon(id)`, `equip(id)`,
`is_reloading()`, `get_reload_progress()`, `is_ready_to_fire()`, `get_spread_deg()`, `recoil`.
Recoil offsets the real aim for everyone and decays; the camera shows the same offset.
An empty magazine reloads by itself.

| id | slot | damage | head | interval | magazine / reserve |
|---|---|---|---|---|---|
| `katana` | 1 | 65 (no headshots) | | 0.45 s | |
| `pistol` | 2 | 24 | x2.5 | 0.15 s semi | 15 / infinite |
| `smg` | 3 | 12 | x2 | 0.08 s auto | 40 / 200, refilled on respawn |

**Add a weapon**: copy a file in `game/weapons/defs/`, give it a new `id`, `slot` and `slot_order`, and
add it to `default_loadout.tres`. Several weapons per slot work. For a slot number above 3, also add an input
action, extend `PlayerController.SLOT_ACTIONS` and raise `SelectorView.SLOT_COUNT`.
Give a new behaviour (shotgun, projectile) its own `WeaponDef.Kind` and branch in `WeaponHandler._tick_trigger`.

## Game autoload

- `config: MatchConfig`: `kill_limit`, `time_limit_sec` (0 = none), `bot_count`, `difficulty`, `player_team`,
  `player_avatar`, `respawn_delay_sec`, `spawn_protection_sec`
- `start_match()`, `end_match()`, `reset_match()`; `state` is `IDLE`, `PLAYING` or `ENDED`; `scores`, `time_left`, `time_elapsed`
- `characters` (all, maintained by Character itself), `local_player`, `get_team(t)`, `get_living_enemies(team)`
- `report_kill(...)` is called by Character. Do not call it yourself.
- `TEAM_COLORS`, `TEAM_NAMES`, `team_color(t)`: 0 cyan, 1 amber
- signals: `kill_reported(killer, victim, weapon_id, headshot)`, `score_changed(team, score)`,
  `match_state_changed(state)`, `match_ended(winning_team)` (-1 = draw), `character_registered`, `character_unregistered`

Reaching the kill limit or the time limit ends the match. Kills after that do not score.
`SpawnPoints.pick(tree, team)` returns a free spawn far from enemies, from groups `spawn_team0` / `spawn_team1`.

## Player rig and HUD

Add `player_rig.tscn` as a child of a Character **that is already in the tree**; it creates camera, viewmodel and HUD.
`input_enabled = false` freezes the player; `spectate = true` leaves `intent` to someone else while the camera follows;
`set_mouse_captured(bool)` is the only place that should capture the mouse (it refuses during `--autotest`).

HUD widgets are full-screen Controls bound by `Hud.bind(controller)`. They read the Character, `controller.selector`
and `Game.kill_reported`. Hide everything with `controller.hud.visible = false`. New widgets: use `HudStyle`.

Selector: the wheel or 1/2/3 opens it and moves the highlight, the same number steps through a slot, fire confirms (that click
does not shoot), it closes after `WeaponSelector.timeout_sec` (1.6), Q swaps to the last weapon.

## Tunables

`game/tuning/movement.tres` (speeds, friction, jump, hull, steps), `game/tuning/view.tres` (sensitivity, fov, sway, bob),
`game/weapons/defs/*.tres` (everything about a weapon), `game/core/match_config.gd` (match defaults),
`Character.MAX_HEALTH`, constants at the top of `fx.gd`, `viewmodel.gd` and each HUD script.
A `.tres` lists only some values; the rest come from the defaults in its script.

## Run and test

```
godot --path .                                                 # test range: Esc frees the mouse, click recaptures
godot --headless --path . --import
godot --headless --path . -s tests/run_tests.gd                # add  -- --only=selector  to filter
godot --path . --resolution 1280x720 -- --autotest --screenshot=docs/shots/x.png --frames=140
```

Test-range extras after `--`: `--weapon=katana|pistol|smg`, `--selector`. Unknown args land in `CmdArgs.extra`.
Tests: extend `TestBase`, name methods `test_*`. `step([chars], ticks)` runs characters by hand without real time.
`--check-only` cannot resolve the autoloads; `test_all_scripts_compile` checks all of `game/` instead.

## For the bot AI agent

Owns `game/bots/**`.
- Write a brain node like `game/levels/dummy_brain.gd`: child of a Character, priority -10, writes `intent` only.
- Sense with `Game.get_living_enemies(team)`, `has_line_of_sight(enemy.get_aim_point())`, `damaged`, `fired`.
- Difficulty: `Game.config.difficulty`. Aim errors belong in your yaw/pitch; spread and recoil already apply.
- Weapons: `intent.select_weapon = &"katana"`, `intent.reload`, `weapons.current.is_depleted()`. Pulse `fire` for the pistol.
- Navigation: `Greybox/Geometry` bakes a navmesh on load, so you can work without the arena. A NavigationAgent3D under the Character works.
- Reset your state on `respawned`. Do not respawn characters yourself.
- Teammates do not collide, so spread them out in your steering or they will overlap.

## For the match-flow/menu agent

Owns `game/match/**`, `game/ui/menus/**`, and `run/main_scene` in `project.godot`.
- `game/levels/test_range.gd` shows the whole minimum: spawn characters, attach the rig, `Game.start_match()`, respawn after `died`.
- Fill `Game.config`, listen to `match_ended`, then set `controller.input_enabled = false` and `set_mouse_captured(false)`.
- Respawning is yours: wait `respawn_delay_sec`, then `character.respawn(SpawnPoints.pick(...), spawn_protection_sec)`.
  The HUD's countdown assumes that delay.
- Pause with `get_tree().paused`; the game, HUD and match clock stop with it. Your menus need `PROCESS_MODE_ALWAYS`.
- Actions `pause`, `scoreboard` and `toggle_fullscreen` (F11) are bound but only the test range uses `pause`. Score and clock HUD are yours.
- Settings: change `mouse_sensitivity`, `invert_y`, `camera_fov` on `load("res://game/tuning/view.tres")`; they apply at once. Saving them is yours.
- `demo/menu` expects an autoload called `Settings`, which is not registered. Audio buses: `SFX`, `UI`, `Music`.
- `CmdArgs.autotest`: skip menus, start a match, give the player's Character a bot and set `spectate = true` on the rig.

## For the visual-integration agent

Owns `game/visuals/**`, `game/maps/**`.
- Avatars: extend `CharacterVisual`, override `_on_bound`, `get_muzzle_position` and, if needed, `set_first_person`; assign the scene
  to `visual_scene` in `character.tscn`. Pick the model from `character.avatar_id`, recolour on `identity_changed`,
  animate from the signals and `velocity` / `pitch` / `crouching`. The node already faces -Z with the character.
- Weapons: set `model` in each `defs/*.tres`. `model_rotation_deg` (default 180 about Y) and `muzzle_node` already
  match the GLBs in `assets/weapons`; the same `instantiate_model()` serves first and third person. Then tune `viewmodel_offset`.
- First-person arms: add under `Viewmodel` and call `prepare_model(node)`, which sets the viewmodel fov and depth scale.
  It only handles `BaseMaterial3D`, not custom shaders.
- Swing keys are in `Viewmodel.SWING_KEYS`; the hit lands `melee_hit_delay` (0.09 s) after the swing starts.
- Hitboxes are fixed shapes: head centre 0.16 m below the hull top (1.8 standing, 1.4 crouched). Keep poses close to
  that, or move `head_hitbox`, which is overwritten when the stance changes.
- Crouching in mid-air moves the origin up 0.4 m within one tick; ease the model if that looks abrupt.
- Maps: a scene with solid geometry on layer 1, Marker3Ds in `spawn_team0`, `spawn_team1`, `cover_point` (-Z = facing), a baked
  NavigationRegion3D and `KillZone`s where falling out is possible.
