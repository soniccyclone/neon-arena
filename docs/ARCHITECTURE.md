# Architecture

This describes the code as it is. `BRIEF.md` is the original brief.

## Layout

```
project.godot             input map, layers, autoloads, Jolt, 64 ticks/s, physics interpolation on
game/core/                cmd_args.gd (autoload CmdArgs), game.gd (autoload Game), match_config.gd,
                          layers.gd, spawn_points.gd, kill_zone.gd, mouse_capture.gd (the only code that captures the mouse),
                          input_device.gd (autoload InputDevice), pad_layout.gd (the gamepad's buttons), bindings.gd (what the player rebinds). See Input
game/tuning/              movement.tres, view.tres and their scripts (all documented numbers)
game/character/           character.tscn/.gd, character_motor.gd (movement), character_stamina.gd, character_slide.gd, character_intent.gd,
                          hitbox.gd, character_visual.gd (base class), placeholder_visual.*
game/weapons/             weapon_def.gd, defs/*.tres, loadout_def.gd, default_loadout.tres,
                          weapon_instance.gd (ammo), weapon_handler.gd (runtime), weapon_aim.gd (iron sights), hitscan.gd, shot_result.gd
game/pickups/             weapon_pickup.gd, pickup_tuning.gd/.tres (weapons lying on the map), health_drop.gd, health_drop_tuning.gd/.tres (health left by the killed)
game/player/              player_rig.tscn = player_controller.gd + camera + viewmodel.gd + HUD,
                          first_person_arms.gd + two_bone_ik.gd (the player's arms), weapon_selector.gd (state machine), placeholder_weapons.gd
game/ui/hud/              hud.tscn and one script per widget, hud_style.gd (colours, panel, text)
game/fx/                  fx.gd (autoload Fx: pooled tracers, sparks, flashes, sounds), character_fx.gd
game/levels/              greybox.* (code-built test level), test_range.* (weapon range, open by path), dummy_brain.gd
game/net/                 net.gd (autoload Net) and the rest of multiplayer. See Networking
game/bots, match, maps, visuals, ui, audio, debug    see the sections below
game/sandbox/             developer tools: test map, bot directives, recipes, console, menu, overlays. See Sandbox
game/native/              native.gd, the way to the C++ part; bin/ holds its libraries (built, not committed)
native/                   the C++ part itself. See The C++ part
sandbox/recipes/          saved test situations, one JSON file each
assets/audio, assets/fonts   sounds (tools/gen_audio.py), music, , PT Sans (OFL)
tests/                    run_tests.gd, test_base.gd (helpers), test_*.gd, e2e/ (scripted playthrough), net/ (one machine of tools/net_test.py)
```

Autoloads: `CmdArgs`, `Game`, `Fx`, `Audio`, `UserSettings`, `InputDevice`, `Net`.

## Physics layers (`Layers` constants)

| # | name | who | collides with |
|---|---|---|---|
| 1 | World | level geometry | |
| 2 / 3 | Team0Bodies / Team1Bodies | character hulls | World + the *other* team |
| 4 | Hitboxes | head and body `Hitbox` areas | hitscan rays only |
| 5 | Triggers | `KillZone` | monitors 2 and 3 |

In a net match the characters of other machines (puppets) have no body layer: see Networking. Teammates walk through each other, and bullets pass through teammates. Corpses have no layer.

## Character

`game/character/character.tscn`, `class_name Character extends CharacterBody3D`. Origin at the feet.
The body turns with yaw, so `-global_basis.z` is forward. Yaw 0 looks along -Z.

Set `team`, `avatar_id` (`&"male"` / `&"female"`) and `display_name` before `add_child`. Then call
`respawn(transform, protection_sec)` to place it (it also works on living characters).

**Intent.** A controller is any node (normally a child of the Character) with
`process_physics_priority = -10` that writes `character.intent` in `_physics_process`:

- held: `move: Vector2` (x right, y forward, relative to yaw), `yaw`, `pitch` (radians), `jump`, `crouch`, `sprint`, `fire`, `aim`
- one-shot, cleared every tick: `fire_pressed`, `reload`, `dodge`, `use`, `select_weapon: StringName`, `select_last`
- helpers: `look_at_point(from, to)`, `move_towards(world_direction, amount)`, `clear()`

Jump and semi-auto fire trigger on the press, so release them between uses. A shorter `move` is
a proportionally slower walk on the ground. Set `yaw` before calling `move_towards`. Dead characters ignore intent.

**Methods**: `respawn`, `kill(killer, weapon_id)`, `take_damage(amount, attacker, weapon_id, headshot) -> dealt`,
`get_eye_position`, `get_aim_direction` (includes recoil), `get_aim_point` (chest), `get_head_position`,
`has_line_of_sight(point)` (world only), `get_hull_height`, `can_stand`, `get_horizontal_speed`, `is_spawn_protected`.
**State**: `health`, `alive`, `seat`, `life` (net matches only), `puppet`, `on_ground` (use it instead of `is_on_floor()` for anything seen or heard, a puppet never touches the floor), `yaw`, `pitch`, `crouching`, `sprinting`, `wants_sprint`, `sliding`, `dodging`, `dodge_direction`, `dodge_cut_short`, `stamina`, `kills`, `deaths`, `velocity`, `weapons`, `visual`.

**Signals**: `damaged(amount, attacker, from_position, headshot)`, `died(killer, weapon_id, headshot)`,
`respawned`, `health_changed(health)`, `identity_changed`, `hit_landed(victim, amount, headshot, killed)`,
`weapon_changed(weapon, previous)`, `fired(weapon, shot)`, `dry_fired(weapon)`, `melee_swung(weapon)`,
`melee_landed(weapon, shot)`, `weapon_picked_up(weapon)`, `ammo_picked_up(weapon, rounds)`, `reload_started(weapon)`, `reload_finished(weapon)`, `crouch_changed(crouching)`, `slide_changed(sliding)`, `dodge_changed(dodging)`, `lunged(target, distance)`,
`jumped`, `landed(fall_speed)`, `footstep`, `shockwave_released(weapon, centre, victims)`, `knocked_back(by)`. `killer` / `attacker` may be null; `weapon` is a `WeaponInstance`.

**Movement** (`CharacterMotor`): friction with stop speed, acceleration towards wish speed, air
acceleration with a 0.76 m/s wish cap (air-strafing works), a landing-tick jump skips friction, crouching in
the air lifts the feet, 0.45 m step up and down, sprint only with forward input. The hull is a cylinder with zero
margin; do not swap in a capsule, stepping depends on the sharp rim. There is no fall damage.

*Who moves the body.* The rules exist twice, in script (`CharacterMotor`, `CharacterDodge`, `CharacterSlide`, `CharacterStamina`) and in C++ (`NeonMotor`), and give the same to the last
bit. Where the library is there the C++ runs (`native_motor`): one call per tick, then the script side has only the signals and what others read (`sprinting`, `crouching`, `stamina.value`,
`dodge_direction`, ...). **Change a rule in both**; `tests/test_native_motor.gd` compares them. To look at the motor's own variables use `motor.show()`, which fetches them.
With `native_characters` the rest of the tick is in that call too (`NeonMotor.run`, neon_motor_run.cpp): the view, eye height, a weapon that is only held, the sea. The script is called for what is rare: a trigger, a
reload, a change of weapon, sights, taking something from the ground.
With `native_mover` (on; off, `perf_switch native_mover 0`, is the engine's mover) the body is not moved by `move_and_slide` either, as long as nothing is in the way (`NeonMover`):

1. The straight move is tried once, 2 mm above the floor it stands on, along that floor. In the air that is all.
2. A ray asks whether the floor goes on in the same plane; if not, one contact test finds the next. The hull is put down onto it, at the distance `move_and_slide` keeps.
3. If something is in the way it is tried once more 15 mm higher, for the bumps of a meadow.
4. Anything else is left to `move_and_slide` and the step rules, as ever: a wall, a step, an edge, a landing, a take-off, a steep place, somebody's head, a body put somewhere.

A step-up that fails is tried once more 5 mm lower, but not at a plain wall. Whoever skips a try to save time: play some hundred matches that make it all the same and see that it never leads anywhere. On slopes and at round edges it does.

The questions are asked with `body_test_motion`, not `cast_motion`: that one ignores whatever the hull already touches, and a map is a few large bodies.
A jump is 1.5 m high (`jump_height`) and lasts 0.77 s on level ground. So a plain jump gets over or onto anything up to 1.5 m, which includes the
low cover of the arena (1.35 to 1.5 m), and a crouch-jump, which pulls the feet up by another 0.55 m, up to 2.05 m. That is on purpose, also at
bunny-hopping speed: clearing cover costs no speed (`test_vault.gd`).

**Stamina** (`CharacterStamina`, `character.stamina`; the same for player and bots). The motor sets `character.sprinting`
when the body really moves faster than a run with sprint allowed, and drains the pool while that happens on the ground: standing,
crouching, strafing or pushing against a wall with sprint held costs nothing. Stamina pays for actions (sprinting on the ground, a
dodge), never for speed: a jump out of a sprint stays `sprinting` until it lands or slows down, but nothing drains in the air, and
jumping, walking and running never delay the refill. Refill starts `stamina_refill_delay` after the last cost. At zero the pool is
`exhausted`: no sprinting or spending until `stamina_recover_min` is back. `respawn` refills it.

- Query: `value`, `get_fraction()`, `exhausted`, `can_spend(amount)`. Signal: `exhausted_changed(exhausted)`.
- Pay for a move: `if character.stamina.spend(cost): start it`. It returns false and takes nothing if the character
  cannot afford it, restarts the refill delay, and may exhaust. Put the cost in `MovementTuning`.

**Knockback** (`character.apply_knockback(impulse, by, weapon_id)`, usable by any attack or map part; numbers in the Knockback group of `movement.tres`).

- *The throw*: `impulse` is a velocity in m/s. Speed the body already has in that direction adds to it, speed against it is lost, together at most
  `knockback_max_speed` (20). It takes the body off the ground and ends a slide or a roll; a roll leaves only the speed it was started with.
  It costs no stamina.
- *The throw wins*: for `knockback_hold_sec` (0.6, 0 = off) the victim's own movement cannot take away the speed the throw gave it, and for
  `knockback_fade_sec` (0.3) after that only part of it, less and less protected. `CharacterMotor._keep_throw(before)` gives back what the walking and air acceleration or
  a dodge just took along the throw. Every action still starts on its tick: strafing bends the flight, movement along it adds as always, a jump on the landing tick
  keeps the speed, and a dodge adds its roll across the throw, but one back towards the blast is spent without stopping it (`knockback_dodge_escapes` = true lets it).
  The total never gets faster than the body was or the move alone would have made it, so resisting gains no speed. Friction, slides and walls are not held back: once the
  throw has been stopped, control is complete, also before the time is up. The same for players and bots; without a throw the function returns at once.
- *The speed limit*: until the body touches the ground or dodges, its limit is the speed of the throw where that is above `max_horizontal_speed`, and only
  ever falls. So a throw is not cut short, and steering gains nothing above the normal limit. On the ground the normal limit is back: a hop out of a throw
  goes on with 14 m/s at most.
- *Credit*: `knocked_by` / `knocked_with` remember the attack for `knockback_credit_sec` (6), or until the victim has stood on the ground for
  `knockback_recover_sec` (1.5). `kill_by_world()`, which `KillZone` calls, gives that attacker the kill, with their weapon in the feed.

**The sea.** The arena has no walls at its edges. Its `KillZone` (`is_sea`) kills on the first touch, up to 0.3 m above the surface, with the cause `sea`: a kill for
whoever threw the victim, else a suicide (waves in the feed, one death more, no score). `KillZone.sea_level` is the height of the surface, or -INF on maps without one.
Going below it sets `character.in_sea` and emits `splashed(at)`, also for the dead (`Fx.splash`, `SoundBank.SPLASH`); bodies float (`CharacterMotor.tick_afloat`, never more than `MAX_DIVE` deep:
nothing is drawn under the water, so no camera goes there, the third-person one included), weapons
dropped into it are gone, as are those dropped below the `drop_level` of a map without water. A zone ignores what the physics server still reports about the place a character has just been moved away from (`placed_at_frame`): without that,
everybody whose body was still inside a zone (always in the sea, for 1.2 s below the roofs) died once more on respawning (`test_falls.gd`). The map script guarantees that nothing between the shore and the open sea can be stood on (`shore_check` in `arena.py`, `test_sea.gd`).

**Crouch slide** (`CharacterSlide`, owned by the motor; `character.sliding`; the same for player and bots; numbers in the Slide group
of `movement.tres`). While it is active the motor calls its `apply()` instead of walking friction and acceleration. The dodge
roll is a sibling class used the same way.

- *Start*: a fresh crouch press while `sprinting`, on the ground, at `slide_start_speed` or faster, with some movement input, off
  cooldown. It costs no stamina. Otherwise the press is a plain crouch. Pressed in the air and still held, it starts on landing.
  Jump pressed on the same tick wins.
- *During*: crouched hull, lower eye, constant friction, slope pull. Only the strafe keys steer, relative to the direction of
  travel, so looking around never bends the path. Forward and sprint do nothing.
- *End*: below `slide_end_speed`; or crouch let go, after `slide_min_time` and with headroom; or jumping, dodging or leaving the ground.
  Then the normal crouch rules apply: crouched while crouch is wanted or the ceiling is low, else standing.
- *Speed*: on level ground a slide only loses speed. A slope adds speed up to `slide_max_speed`; faster speed brought in is kept, not raised.
  Jumping keeps all of it, and speed in the air costs no stamina. So bunny-hopping is untouched and slides add nothing to it
  (`test_chained_slides_do_not_build_speed` prints the comparison).
- *Accuracy*: the spread of sprinting at the same speed, without the crouch bonus.
- *Bots* never ask for it: they crouch only when standing still, which is a plain crouch even at sprint speed. An intent with
  movement and crouch at sprint speed does slide. Bots hear a slide like running steps.

**Dodge roll** (`CharacterDodge`, owned by the motor; `character.dodging`; the same for player and bots; numbers in the Dodge group of
`movement.tres`). Covers `dodge_distance` in `dodge_time`, starting fast and easing out. The average must stay well above `sprint_speed`.

- *Start*: `intent.dodge` with stamina to `spend`, on the ground, in the air, out of a slide (which ends at once) or during another roll.
  Together with a jump both happen: a normal roll, but through the air. The direction is `move` at the press, relative to yaw, or
  backwards; nothing bends it later.
- *No waiting*: a press acts on the tick it arrives or does nothing. There is no cooldown and no input buffer, on purpose; do not add one.
  Stamina is the only limit, three rolls from a full pool however fast they are pressed.
- *Cancelling*: a press during a roll replaces it with a fresh full one in the new direction, at the full price. The speed brought in stays
  that of the roll that was cut short. `dodge_changed(true)` is emitted again. Without the stamina the roll goes on.
- *Bullet jump*: a jump pressed during a roll, on the ground, ends the roll and is a normal full jump, along the roll. It keeps the speed the
  roll has at that moment (falling from 20 to 7 m/s), cut to `max_horizontal_speed` (14 m/s, so the first half of the roll gives all of
  it), and never less than *End* gives. This is the one way in which a dodge adds lasting speed, on purpose. Only a press on the ground
  during the roll counts: one that is still in the jump buffer when the roll starts or lands does not.
- *Chaining*: a roll that starts within `CHAIN_SEC` of the end of another brings in the speed that one ended with, not what friction left.
- *During*: crouched hull (and no standing up under a low ceiling), lower eye, full damage. Walls stop or deflect it, slopes and steps are
  followed. In the air only the horizontal part is replaced: vertical speed is kept and gravity acts as usual, so dodges cannot hold or
  gain height, and jump does nothing. The roll alone may exceed `max_horizontal_speed`.
- *End*: the speed is the larger of the speed at its start and the normal maximum of the stance (sprint, run or crouch), along the dodge
  direction. So it keeps a bunny hop going, even round a corner, and, but for the bullet jump, adds nothing lasting (`test_dodge_chains_do_not_build_speed` prints the
  comparison). Speed in the air costs no stamina, as always.
- *Weapons*: guns cannot fire. Melee can: the katana cuts during a roll on the press, a cut under way carries through, and its viewmodel stays up. A reload pauses and goes on afterwards. Switching works, and the draw time runs on.
- *View*: camera lean and weapon dip follow `get_interpolated_dodge_progress()` and are back at zero when shooting is possible again
  (0.1 s later after a bullet jump). A cancel eases over from the current lean, and in third person the body tumbles on from where it is in the clip.
- *Bots*: `brain.roll(direction)` refuses walls and ledges. `BotFight` calls it sideways while being hit, at `dodge_rolls_per_sec` (0 on easy), never chained, and never jumps out of one.
  Bots hear a roll like running steps.

**Crouch keys** (`PlayerController`): Ctrl crouches while held. C toggles; C again, a jump, or *starting* to sprint clears it (sprint that
was already held does not, so C out of a sprint slides and leaves you crouched). Clearing it during a slide ends the slide.

## Weapons

`WeaponDef` (.tres) is pure data; `WeaponInstance` adds ammo; `WeaponHandler` (`character.weapons`) runs them.

Handler: `current`, `last`, `weapons` (sorted by slot), `get_slot(n)`, `get_weapon(id)`, `equip(id)`,
`is_reloading()`, `get_reload_progress()`, `is_ready_to_fire()`, `get_spread_deg()`, `recoil`.
Recoil offsets the real aim for everyone and decays; the camera shows the same offset.
An empty magazine reloads by itself.

| id | slot | damage | head | interval | magazine / reserve |
|---|---|---|---|---|---|
| `katana` | 3 | 65 (no headshots) | | 0.45 s | |
| `pistol` | 2 | 24 | x2.5 | 0.15 s semi | 15 / 60 |
| `smg` | 1 | 12 up to 15 m, falling to 4.8 at 40 m | x2 | 0.08 s auto | 40 / 200, refilled on respawn |
| `sniper` | 1, from the map | 90 | x2 | 0.6 s semi | 4 / 8 |
| `heavy_pistol` ("BREAKER") | 2, from the map | 40 | x2.6 | 0.35 s semi | 7 / 21 |
| `hammer` | 3, from the map | kills; shockwave 34 | | 0.7 s, hits at 0.12 s, with a lunge of up to 3 m | 5 / 0 |
| `volt_rifle` | 1, from the map | 32 up to 40 m, falling to 25.6 at 70 m | x3.5 | 0.45 s semi | 10 / 30, loaded two at a time |
| `shotgun` | 1, from the map | 8 pellets of 16 up to 10 m, falling to 9.6 at 30 m | x1.25 | 0.85 s semi | 6 / 12, loaded one at a time |

**Volt rifle** (again all `WeaponDef` data). One hit in the head kills up to 56 m; the body takes four at any distance. Hip spread 0.6 degrees standing, 1.0 running, 1.5 in a
running jump; aimed 0, and 0.3 in the air. No bloom, no recoil to the side: the kick is always 2.4 degrees up and gone before the next shot. Nothing else moves the gun or the hands between two shots.

- `reload_per_round`: `reload_time` is for one cell of `rounds_per_cell` rounds (2 here, 1 by default). At the end of it a fresh one is in its place (`round_loaded(weapon, slot)`), and so on until the magazine is full or the reserve empty. A press of fire ends it on its tick with whatever is loaded, if the
  last shot was `fire_interval` ago. The sights are down in a reload like in any other, so that shot comes from the hip.
- With an odd number of rounds the first step swaps the half-used cell for a full one: it takes only the one missing round from the reserve, and the old cell flies off in the same tick (`round_ejected`),
  so breaking off before that changes nothing. If the reserve has only one round for an empty place, the cell that goes in is a dimmed one. Rounds are never made or lost (`WeaponInstance.get_next_rounds()`).
- A cell changes on the tick of the shot: the first dims it, the last round of it throws it off (`round_ejected(weapon, slot)`, `eject_sound`).
- `round_nodes`: the nodes `cell_1`.. of the model are the cells (`CellRack`): lit = full, dimmed = one round fired, hidden = empty place. In the hands of the player and of others and
  on the ground alike. The thrown one is `Fx.eject_cell()`: a pooled mesh on an arc, no body and no light, gone after 0.9 s.
- `lightning`: `Fx.lightning()` (`LightningBolt`, `lightning.gdshader`) in place of a tracer, for `trail_sec`: one camera-facing ribbon of 56 triangles through 29 points, new shape twice
  while it fades. Both ends are exact; in between it swerves up to 0.32 m. The shooter looks along it, so their own swerves by a small angle only. It
  starts at the muzzle as the viewmodel draws it, at the hip and in the sights alike, there right below the line of sight.
- `bots_aim`: bots shoot it from the sights, see Bots.

**Shotgun** (again all `WeaponDef` data). `pellets` above 1 makes every shot that many rays at once.

- *Pattern* (`PelletPattern`): one pellet in the middle, the others in a ring just inside the spread cone, the first straight up. `pellet_jitter` (0.08) moves each of them by at most that share of the radius, and the
  ring is drawn in by the same, so nothing ever leaves the cone and the crosshair tells the truth. 0 makes every shot the same. The cone is 2.5 degrees whatever its owner does, 1.8 in the sights (`aim_spread_scale`).
- *Damage*: falloff and `headshot_multiplier` count per pellet. Everybody hit is hurt once, by the sum (`ShotResult.get_damage_to`): one `take_damage`, one hit marker, one claim in a net match. It is a head shot if at
  least half of the pellets that hit them went to the head.
- *The shot* (`ShotResult`): `pellets` has one result per pellet, empty for all other weapons. The fields of the shot itself are those of the first pellet that hit somebody, else of the one in the middle, so whoever only
  wants to know "a shot, from there to there" needs no change. `get_victims()`, `get_hits(who)` and `is_headshot_on(who)` work for every weapon. `Hitscan.shoot_pellets()` places the hitboxes once for all rays.
- *Shots to kill* aimed at the middle of the chest from the hip: one up to 7 m, two or three from 10 to 15 m, many beyond 18 m, where only the middle pellet hits: the ring is empty inside. In the sights one shot kills up to about 10 m. `test_shotgun.gd` prints the table, also for an aim 10 to 30 cm off.
- *Shells*: `reload_per_round` with one round to a cell, see the volt rifle. The nodes `shell_1`.. on the left of the model are what is in the magazine.
- *Pump*: with `pump_node` the time of the bolt (`cycle_sound`, `cycle_at`) moves that node back by `pump_travel` and the left hand with it, in first person. Seen from outside the body only plays `fire_rifle`.
- Eight thin tracers, and sparks only for pellets at least 20 cm apart (`CharacterFx.PELLET_SPARKS_APART`).

**Heavy pistol**: the default pistol with more damage, fewer rounds and a slower rate. Spread, falloff (full to 25 m, 70 % at 60 m) and sights are the same values, and
`test_heavy_pistol.gd` compares the two files, so change both together. One head shot kills up to 29.5 m, three body shots up to 44 m, never two.

**Hammer** (everything is `WeaponDef` data, so another weapon can use any of it). `melee_lethal`: the swing kills everybody in reach and arc.
`shockwave_radius` above 0: the hit also releases a shockwave `shockwave_ahead` in front, on the ground up to `shockwave_ground_reach` below, otherwise at the
height of the wielder's feet. `Hitscan.blast()` finds the enemies in radius and line of sight. Those not hit directly take `shockwave_damage`
and are thrown away from the centre with `knockback_speed` and `knockback_lift`, falling to `knockback_at_edge` at the rim. Teammates are never
touched, nor the wielder unless `shockwave_self_push` is set.
A blow reaches 2.2 m (`melee_range`, to the near side of the body) in an arc of 100 degrees (`melee_arc_deg`). Whole ticks of 1/64 s make it 8 from the click to the blow (0.125 s) and 45 to the next swing (0.703 s).
`swing_sec` (first person) and `swing_clip_speed` (as others see it) are set so that the head comes down on that tick: change them with `melee_hit_delay`.
One swing per press. The charge leaves the magazine at the hit, whether anyone is there or not; a swing stopped before that (weapon switch, swap,
death) costs nothing. Without a charge it is what an empty gun is: when the last swing is over the first other weapon by slot that can attack comes up, the hammer
stays in its slot, and a press with it in hand only clicks (`dry_fired`). Putting it away spent sounds like burning out (`spent_sound`, in place of `holster_sound`).
Another hammer on the ground or a pad fills it up by walking over it.

**Lunge** (`WeaponDef`, group Lunge; `lunge_distance` 0 = none, as for all but the hammer). A swing begun with the crosshair on a living enemy within `lunge_reach` (4 m from the eye to the body), in sight, takes the
wielder up to `lunge_distance` (3 m) towards them until the blow lands. Any other swing is a plain one. `find_lunge_target()` asks what a bullet would hit (`Hitscan.shoot`), so walls, team-mates, the dead and the protected count as for a shot.
`lunge_tolerance` is how far beside the body the crosshair may be, in metres; 0, because a body is as wide for this as it is for a bullet. It costs no stamina, needs a charge, and starts on the tick of the click.

- *How far*: so that the two meet as the blow lands if both go on as they do (`_get_lunge`), `LUNGE_GAP` (0.1 m) short of touching. Who runs at them already gets less of it, so it never carries anyone past or round the target.
  Its direction is set at the click. A target that moves away, dies or leaves changes nothing: the lunge goes on where it was going, and the blow asks who is in reach of the place it got to.
- *How it moves*: `CharacterMotor.lunge(surge, ticks)` lays a speed over the body's own for that many moves (`_move_lunging`) and never mixes the two. Walking, steering, friction, the speed limit, a jump, a slide, a roll go on
  underneath as without it, `velocity` between two ticks is the body's own, and nothing of the lunge is left afterwards. So it never costs speed and cannot be saved up. On the ground only the flat part counts;
  in the air it goes up or down to the target as well, and the jump's own rise and fall goes on. Walls, steps and ledges are met as by anybody that fast.
- *What ends it*: the blow, a throw (`knock_back`), a weapon switch (which cancels the swing too), death.
- Signal `lunged(target, distance)` on the character. In a net match it needs no message: the wielder's machine moves its own body, its states say where, and the blow is a claim like any other.

**Spent weapons** (`WeaponInstance.is_depleted()`, on the ground `WeaponPickup.is_spent()`). No weapon ever leaves the inventory by itself. A spent one stays until its owner swaps
it for one on the ground (where it is left like any other, and the prompt says "(EMPTY)" behind its name), dies (then it is gone) or starts a new life.

**Empty slot**: happens only with a loadout that has nothing for a slot (sandbox). `get_in_slot()` is then null, so check it. Its number key does nothing, the wheel passes it, the
selector shows a dim box with only the number, Q leads to another weapon still carried, and `use` takes a weapon for it without leaving one. A respawn brings the whole loadout back.

**Iron sights** (`WeaponAim`, `character.weapons.aim`: `active`, `progress` 0..1, `weapon`; numbers per weapon in `WeaponDef`, group
"Iron sights"). `can_aim` is true by default; the katana and the hammer set it false.

| | zoom | field of view at 74 | spread | ground speed | up / down |
|---|---|---|---|---|---|
| `smg` | 1.35 | 58.3 | x0.45, what spraying adds x0.75 | x0.75 of a run | 0.15 / 0.10 s |
| `pistol` | 1.25 | 62.2 | x0.40 | x0.85 of a run | 0.12 / 0.08 s |
| `heavy_pistol` | as the pistol | | | | |
| `sniper` | 4 | 21.3 | 0, see Scope | x0.50 of a run | 0.22 / 0.12 s |
| `volt_rifle` | 1.6 | 50.4 | 0, in the air 0.3 | x0.80 of a run | 0.14 / 0.09 s |
| `shotgun` | 1.2 | 64.3 | x0.72 | x0.80 of a run | 0.12 / 0.09 s |

- *Start*: `intent.aim` acts on its tick: no delay, no buffer. Everything blends linearly with `progress`, and shooting is allowed throughout.
- *Lowered by*: `wants_sprint` (on the ground, asking to sprint and able to), a dodge roll, a reload, a weapon switch, death. While `intent.aim`
  is held they come back by themselves. Not by jumping, crouching or sliding. After a switch the old sights go down before the new ones come up.
- *Spread* (`WeaponHandler.get_spread_deg`, half-angle in degrees). At the hip: `spread_base` + what shots have built up + `spread_moving` by speed, and
  `spread_airborne` in the air, or all of it x `spread_crouch_scale` when crouched on the ground (not in a slide or roll). Each shot adds `spread_per_shot` up to `spread_max`, and it
  shrinks by `spread_recovery` a second all the time, so a held machine gun gains 0.07 a shot and ends its magazine at 2.8. In the sights that sum counts x `aim_spread_scale`, plus
  `aim_spread_moving` and `aim_spread_airborne`. With an `aim_bloom_scale` (the machine gun: 0.75) the built-up part counts by that instead: bursts stay tight, a held trigger
  opens up. Below 0, the default, it is the same as `aim_spread_scale`, and nothing changes for that weapon.
- *Speed*: `get_aimed_speed()` limits walking on the ground only. Air, slides, rolls, exit speeds and sprinting never see it, and a crouch walk is
  no slower. `wants_sprint` is false on the ticks of a landing and a jump, so a bunny hop with sprint held keeps the sights up.
- *View*: zoom is a magnification, so it works with any field of view setting: tan(fov / 2) and the mouse sensitivity are both divided by it, which keeps the
  picture moving across the screen at the same rate. The crosshair fades out, the hit marker stays. Sway, bob and muzzle flip shrink by `view.tres` `aim_*`.
- *Sight picture*: the centre of the screen is where shots go, at the hip and aimed, and the target sits on top of the front post.
  `WeaponDef.get_sight_pose()` lays the line from `sight_rear` to `sight_front` (the top edge of the post) along the view axis and `SIGHT_GAP` below it, 1.6 pixels at
  720p. The game cuts nothing out of a model: every gun's sights are open by their shape. The rear notch is wide and stays below the line of
  sight, whatever lies in front of it is low enough to show an enemy at 10 m down to the waist, and the front blade is one piece from inside the gun up to
  its lit tip, 2.8 mm wide (`Kit.sights` in the Blender script `weapons.py`). Muzzle flip and
  sway tilt the weapon but never lift the post (`Viewmodel._apply_pose`). The stock of the machine gun ends up behind the eye, below the picture.
  `test_aim.gd` checks that nothing covers the centre or the target, and that the near plane cuts nothing inside the picture.
- *Toggle*: `UserSettings.aim_toggle`, handled in `PlayerController`; whatever lowers the sights also ends the toggle.
- *Bots* set `intent.aim` only for a weapon with a `scope` or `bots_aim`; the other guns they shoot with the spread of the hip. Other players see no difference in the pose.

**Scope** (`WeaponDef.scope`): the same aim system with a picture on the HUD instead of sights. (In third person too, see Third-person view.) `ScopeOverlay` closes to a dark ring while the
rifle comes up, the rifle and arms are hidden once it covers them, and it opens like an iris as `progress` reaches 1. It draws one ring mesh and
a few lines, no second camera. The reticle leaves the centre free; its four accent ticks stand at the edge of the current spread and never closer than
`TICK_GAP`. Aimed spread is `spread x aim_spread_scale` (0 for the rifle) plus `aim_spread_moving` by speed plus `aim_spread_airborne`:
0 standing, about 0.35 degrees walking, 0.6 in the air, against 4 at the hip. After a shot the bolt cycles (`cycle_sound`, `cycle_at`, `bolt_hand_*`)
within `fire_interval`; the scope stays up.

**Slots** (`WeaponDef.Slot`: PRIMARY 1, SECONDARY 2, MELEE 3). `get_in_slot(slot)` is the one weapon there. `take(def, magazine, reserve)` puts another one
in its place and returns the old one; it goes into the hands if they held the old one, or unless they are busy (fire or aim held, a shot in the
last `busy_after_shot_sec`, a reload) or `auto_switch` is off. A loadout may still list several weapons for a slot; `take` then replaces the one in hand,
else the first. When the last round of a weapon is fired and its `fire_interval` is over, the first other weapon by slot that can attack comes up. The
empty one stays in its slot and can be drawn and restocked.

**Weapons on the ground** (`WeaponPickup`, `game/pickups/`; numbers in `pickup_tuning.tres`). Any `WeaponDef` can be one. `arena.gd` maps marker names to
weapons (`pickups` in `arena.tscn`) and calls `WeaponPickup.place(marker, def)`. There is no physics area: every pickup compares distances with
`Game.characters` each tick. `WeaponPickup.all` lists the ones in the level, `get_drops()` the dropped ones, oldest first.

- *Reach*: two checks. `is_in_reach` (for `use`, the prompt and bots) is a straight line of `reach` (1.5 m) in any direction, height included,
  from the feet to the pickup's origin on the floor; walls are not checked. `is_underfoot` (rounds taken without a key) is a cylinder:
  `walk_over_reach` (1.1 m) around and `walk_over_height` (1.3 m) up or down.
- *Rounds*: whoever walks over a weapon they carry gets its rounds into the reserve, up to `WeaponDef.get_max_reserve()` (`max_reserve`, or
  `reserve_ammo` if that is 0: machine gun 200, pistol 60, rifle 8). A weapon without any reserve takes them into the magazine (hammer: 5 charges). What does not fit stays. A weapon with an endless reserve (none at present) takes none. Signal `ammo_picked_up(weapon, rounds)`.
- *Swapping*: only by `intent.use` (E), on its tick, with no buffer: `WeaponPickup.use(character)` takes `find_usable(character)`, the weapon in reach of another kind
  than the one carried that is nearest to the centre of the view, and leaves the old one at the feet with its rounds.
  A default melee weapon in place of a better one that is not spent is only offered if nothing else is in reach. Signal `weapon_picked_up(weapon)`.
- *No juggling*: the one who left a weapon in a swap cannot take that same one back for `retake_delay_sec` (1 s; 0 turns it off). `is_held_back(character)` says so;
  `find_usable` skips it, and with it E, the prompt and the bots, and `BotGrab` does not go for it. Another weapon in reach can be taken meanwhile, and everybody
  else can take the one left at once. Weapons of the dead are never held back. For the local player the weapon lies still and without its glow until the wait is over.
  With E on every tick two weapons get ahead at about `reach / retake_delay_sec`, far below running speed; without the wait it is full sprinting speed.
- *Death*: `WeaponPickup.drop_all(character)` lays out `weapons.death_drops`, which `roll_death_drops()` decides once per death: every weapon
  with something left in it, with the chance `WeaponDef.death_drop_chance` (katana 0.35, all others 1). Weapons left in a swap always drop.
- *Spent weapons*: left in a swap like any other, wait and lifetime included. The dead leave none, nor does somebody who leaves a net match. Bots never fetch one.
- *Lifetime*: drops go after `dropped_life_sec`, and the oldest goes when there are more than `max_drops`. A pad is full again `respawn_sec` (or its own time from
  `pickup_respawn_sec` in `arena.tscn`: 45 s for the hammer, 30 s for the heavy pistol) after its weapon was
  taken, or after the first of its rounds were.

**Health on the ground** (`HealthDrop`, `game/pickups/`; every number in `health_drop_tuning.tres`). The only way to get health back in a life. There are no health pads.

- *When*: `Character._die` calls `HealthDrop.on_death(victim, killer)` once the kill is counted. Only an enemy's kill leaves anything: no fall without somebody who threw them, no own doing.
  `tuning.pick(kills, deaths, draw)` turns one number from `HealthDrop.dice` into a tier or nothing. `dice` is a stream of its own; seed it with the others (`TestBase.seed_chance`, `BotSim`).
- *Odds*: 30, 15 and 5 % for a victim with as many kills as deaths. The victim's score of this match (`Character.kills`, `deaths`, this death included) shifts them: ratio = (kills + 3) / (deaths + 3),
  held between 1/3 and 3; medium counts times ratio ^ 0.5, large times ratio, and the three are scaled back to the same sum. So every second kill leaves something whoever dies; who does well leaves
  better health. At ratio 3 it is 21, 18, 11 %, at 1/3 37, 11, 2 %.
- *Where*: `find_place`: on the ground below, 0.7 m in front of the body if that is the same floor. Nothing over the sea, below `KillZone.drop_level` or where there is no ground.
- *Who*: anybody hurt, of either team, by walking over it: the cylinder of `is_underfoot` above (`PickupTuning.walk_over_reach`, `walk_over_height`). Nobody at full health, and never above it. `Character.heal(amount)`, signal `healed(amount)`.
- *How long*: `life_sec` (20 s). More than `max_drops` (32), and the oldest goes; a match has one or two at a time, seven at most in 8 of 4 minutes.
- *Look*: a neon cross in a dark one, made in code (48 triangles), and a halo: green, white and pink, 0.32, 0.48 and 0.7 m.
- *Off*: `enabled = false`. In the sandbox `drop_health` (`HealthDrop.mode`).
- *Watched* by the same `NeonPickupWatch` as weapons, which needs `time_left`, `available`, `_retake_left`, `_tick_clocks` and `_look_underfoot` of its parent and nothing else, or by `_physics_process`.

**Add a weapon**: copy a file in `game/weapons/defs/`, give it a new `id`, `slot` and `slot_order`, and
add it to `default_loadout.tres`. Several weapons per slot work. For a slot number above 3, also add an input
action, extend `PlayerController.SLOT_ACTIONS` and raise `SelectorView.SLOT_COUNT`.
Set the hand grips too (see First-person arms).
Give a new behaviour (shotgun, projectile) its own `WeaponDef.Kind` and branch in `WeaponHandler._tick_trigger`.

## Game autoload

- `config: MatchConfig`: `kill_limit`, `time_limit_sec` (0 = none), `bot_count`, `difficulty`, `player_team`,
  `player_avatar`, `respawn_delay_sec`, `spawn_protection_sec`
- `start_match()`, `end_match()`, `reset_match()`; `state` is `IDLE`, `PLAYING` or `ENDED`; `scores`, `time_left`, `time_elapsed`
- `authority`: false on a client of a net match, see Networking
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
`set_mouse_captured(bool)` goes through `MouseCapture`, which only pretends in automated and headless runs. A click while
the mouse is free during play recaptures it and does not fire.

**Third-person view** (P, console `third_person`; `controller.third_person`). Only the picture changes: shots come from the eye along the aim as ever, and movement and input never look at the view.

- *Key*: the action `toggle_third_person` in `project.godot`, the one line to change; menus and the console help read it from there. Not on the pad.
- *Camera* (`ThirdPersonCamera`; numbers in `view.tres`, Third person): over the right shoulder, fixed to the eye without lag and without the leans of the first-person one. A ball is swept to the shoulder, up and back, so it
  is never in a wall: with a wall at the shoulder it goes over the head, with one behind it comes in. Only coming back out is eased, plus an early pull at corners, in front of a window and where a house would hide the body.
- *Reticle*: `get_reticle_position()` is the spot a shot without spread would hit (`aim_spot`, a ray from the eye every frame), so it moves a little off the centre by distance; it is in the centre at `third_person_cross` (20 m). `Crosshair`
  draws it and the hit marker there, also while aiming: `aim` only zooms. Aim assist measures from the eye and so fits it.
- *Scope*: a weapon with `scope` goes to the eye once `ScopeOverlay` covers the picture, and back out afterwards. `outside` tells which one is drawn now.
- *Effects*: `CharacterFx.outside` takes the muzzle of the body. A shot is fired in a physics tick, before the body has its pose for the frame, so `follow_muzzle` (on `CharacterVisual.posed`) puts tracer, flash and lightning on the
  muzzle as it is drawn. Flash and lightning stay on it, a trail for 0.1 s. The first picture of an own tracer starts at the muzzle (`held`). First person and other characters are drawn as before.

**First-person arms** (`FirstPersonArms`, child of the viewmodel): the `SM_*_Arms` mesh of the player's own avatar on its
own skeleton, posed once per frame after the weapon has its final transform. The hands are placed on the weapon and
`TwoBoneIK` fills in the elbows, so sway, recoil, swings, reloads and draws need no arm animation. A shoulder out of
reach slides towards its hand, below the picture. During a reload the left hand goes to the magazine, out of view and
back; during a cut it lets go of the hilt. Grips are numbers in `WeaponDef`, group "First-person hands", in weapon space
(barrel -Z, up +Y, origin at the right-hand grip; same for both avatars, as they place the palm and not the wrist):

| field | meaning |
|---|---|
| `right_hand_offset`, `left_hand_offset` | palm centre |
| `*_hand_rotation_deg` | zero = fist around an upright grip: fingers forward, thumb up; -38 about Y turns the left hand onto a foregrip |
| `*_hand_curl` | x index, y other fingers, z thumb; 0 straight, 1 fist |
| `magazine_hand_offset`, `magazine_hand_rotation_deg` | where the left hand goes in a reload |
| `bolt_hand_offset`, `bolt_hand_rotation_deg`, `bolt_hand_curl` | where the right hand goes after a shot, for weapons with a `cycle_sound` |

Shoulders, elbow directions and the reload path are constants at the top of `first_person_arms.gd`. The mesh has a
`custom_aabb` around the camera: without it the Compatibility renderer culled the arms.

HUD widgets are full-screen Controls bound by `Hud.bind(controller)`. They read the Character, `controller.selector`
and `Game.kill_reported`. Hide everything with `controller.hud.visible = false`. New widgets: use `HudStyle`.
`StaminaBar` (bottom centre, between health and ammo) polls `character.stamina`: hidden when full, fades out over 0.5 s, and red and
flashing while exhausted, with a notch at the level where sprinting returns.

`ScopeOverlay` is the first child, below all others. `PickupNotice` (above the ammo) names a weapon just picked up, or the
rounds gained ("+24"). `UsePrompt` (below the crosshair) shows "E  SWAP FOR ..." ("X" with a pad) (or "TAKE ..." for an empty slot) while `intent.use` would take something.

Selector: the wheel or 1/2/3 opens it and moves the highlight, the same number steps through a slot, fire confirms (that click
does not shoot), it closes after `WeaponSelector.timeout_sec` (1.6), Q swaps to the last weapon.

## Input

Keys and mouse are in the input map of `project.godot`. The gamepad is one table, `PadLayout` (`game/core/pad_layout.gd`), which `InputDevice` adds to the input map
at startup: where a button means the same as a key it is another event of the same action, so everything behind it is shared. Buttons go by position, with the letters of an Xbox pad.

Both are the defaults; what the player changes goes through `Bindings` (below).

| pad | action | |
|---|---|---|
| left / right stick (swapped with `pad_southpaw`) | | `PadInput.get_move()` / `get_turn()`; the sticks are read directly, not through actions |
| RT / LT | `fire` / `aim` | `PadLayout.TRIGGERS` |
| A, B, Y, LB | `jump`, `crouch_toggle`, `last_weapon`, `dodge` | the same as Space, C, Q, V |
| X | `pad_use_or_reload` | takes the weapon if `WeaponPickup.find_usable` has one, which is what the prompt asks too; else reloads |
| L3 | `pad_sprint` | toggle or hold |
| RB, D-pad left / up / right | `pad_next_weapon`, `pad_slot_1` / `_2` / `_3` | drawn at once, without the selector. If the selector is open (wheel, 1 2 3), RT confirms |
| Start, Back | `pause`, `scoreboard` | |
| A, B | `ui_accept`, `ui_cancel` | Godot moves the focus with D-pad and left stick |

- **`Bindings`** (`game/core/bindings.gd`) is the only code that changes the input map after the start. A binding is a text: `key:86` (physical position), `mouse:4`, `button:2`, `axis:5` (a trigger), `""` for none; one per action and
  device. `read_defaults()` takes them from the input map at startup, `apply(keys, pad)` brings the map to the defaults plus `UserSettings.key_bindings` / `pad_bindings`, which hold only what differs, and touches only actions whose binding
  becomes another: without saved bindings the map is exactly that of `project.godot` and `PadLayout`. Unknown actions in the file are ignored, nonsense falls back to the default. `InputDevice` applies them on `UserSettings.changed`.
  `why_not` has the rules: Escape, F11 and Start are never given away, the wheel not to what must be held, and the developer keys not to a key that works the menus. `pause` and the `ui_*` actions are not in `ACTIONS`, so they cannot be rebound.
- **`ControlsPage`** waits for the key in `_input` (`Bindings.capturing` keeps `DevUi` out meanwhile) and binds it when it is *let go*: Godot remembers held actions by the place of the event in the map, so changing the map under a held key would
  leave its old action pressed. That is only in the menu; in play a binding is an ordinary event of the input map and nothing is delayed.
- **X on the pad** is one action, `pad_use_or_reload`, and moves as one. `use` and `reload` can each have a pad button as well, or instead, which splits them. `PadLayout.get_label` prefers the button of its own.
- **Texts** that name keys: `InputDevice.get_prompt(action)`, read again on `changed`. In recipe notes and console help write `{dodge}` for the player's own key or button, `{pad:dodge}` for the button (`InputDevice.fill_keys`).
- **`InputDevice`** (autoload) has `using_pad`, `pad_id`, `get_prompt(action)` ("E" or "X") and the signals `changed` (another device, or another binding) and `pad_lost`. A pressed button, a pulled trigger or a stick
  beyond `STICK_WAKE` makes the pad the device in use; a key, a click or `MOUSE_WAKE` counts of mouse travel within 0.3 s take it back. It only decides what is *shown* (prompts, heading of the list of
  controls) and whether the pad vibrates; the focus frame in menus always shows: both devices always work. Unplugging the pad in use pauses the match.
- **Triggers** send a stream of positions, and `is_action_pressed` would be true for each. `InputDevice` sends one `InputEventAction` when a trigger crosses `trigger_press` and one below
  `trigger_release`, within the same flush of events, so it counts on the tick of the crossing. Do not bind trigger axes in the input map; which action a trigger presses is in `Bindings.triggers`. What only a pad has therefore also comes as an `InputEventAction` (`PlayerController._press_pad`).
- **Walking**: round dead zone, the rest is spread evenly over 0..1. Keys win if both ask. `CharacterMotor` lowers the wished speed by the tilt, but not the grip; keys always ask for 1.
- **Looking**: a speed in degrees per second at full tilt, applied every rendered frame by real time (the time scale of the sandbox does not count), after dead zone and curve (`tilt ^ pad_curve`), divided by the zoom
  of the sights as the mouse is.
- **Aim assist** (`PadInput.get_closeness`) multiplies that speed by 1 - `pad_aim_assist` with the crosshair on a visible enemy, fading out over `assist_margin_deg` beside one. It never turns the view,
  bends no bullets, and the mouse does not pass through it. 0 skips it altogether.
- **Sprint toggle**: a click starts it while the stick points forward; it ends with another click, `sprint_release_sec` without forward *on the ground*, or LT. Time in the air, in a slide or in a roll does not count, so
  the combinations that work with Shift held work here. The later of LT and L3 wins. A click while crouched stands up and sprints.
- **Vibration**: `PadRumble` listens to the character and calls `InputDevice.rumble`, which drops it unless the pad is in use and the setting is on. A gun's strength follows its `recoil_pitch`.
- **Menus**: every `MenuScreen` focuses its first control on opening, with the frame hidden unless the pad is in use (`grab_focus(true)`); an arrow key shows it. `_link_rows` keeps left and right within a row.
  B is back in every menu, but not in a match, and on the results only once their buttons are armed.
- **Developer tools** are for keyboard and mouse: `DevUi` swallows the pad while open, and B or Start closes it.
- **Settings** are in `UserSettings` (`pad_*`, with their defaults), everything else in `game/tuning/pad.tres`.
- An unmapped pad: Godot (SDL) knows most pads, and any that report themselves as a gamepad. For another one it passes the raw numbers through, so buttons can end up in the wrong places. `Input.add_joy_mapping`
  or the environment variable `SDL_GAMECONTROLLERCONFIG` teaches it one.

**Add an action to both devices**: the action with its key in `project.godot`; a line in `PadLayout.BUTTONS`; its handling in `PlayerController._unhandled_input` (or its polling in `_physics_process`), which
sees no difference; a line in `Bindings.ACTIONS` for each device and a row in `ControlsPage.ROWS`, which make it rebindable (`test_bindings.gd` checks that every action has a row). If the pad must do something else, name it `pad_...`, add it to `PAD_VERSIONS` for the prompts and handle it in `PlayerController._press_pad`.

**Tests** make real pad events: `ControllerTestBase`, `test_controller*.gd`, and `tests/e2e/pad_session.gd` for a whole match. `tools/heavy.sh` hides real pads, or whoever plays meanwhile would steer the tests.

## Tunables

`game/tuning/movement.tres` (speeds, stamina, slide, dodge, friction, jump, hull, steps), `game/tuning/view.tres` (sensitivity, fov, sway, bob), `game/tuning/pad.tres` (gamepad),
`game/weapons/defs/*.tres` (everything about a weapon), `game/core/match_config.gd` (match defaults),
`Character.MAX_HEALTH`, constants at the top of `fx.gd`, `viewmodel.gd` and each HUD script.
A `.tres` lists only some values; the rest come from the defaults in its script.

## Run and test

```
godot --path .                                                 # the game
godot --headless --path . --import
godot --headless --path . -s tests/run_tests.gd                # add  -- --only=selector  to filter
godot --path . --resolution 1280x720 -- --autotest --screenshot=docs/shots/x.png --frames=140
```

Test-range extras after `--`: `--weapon=katana|pistol|smg`, `--selector`. Unknown args land in `CmdArgs.extra`.
Tests: extend `TestBase`, name methods `test_*`. `step([chars], ticks)` runs characters by hand without real time.
A test fails on a failed check, without any check, and on a script error logged while it runs (`tests/test_runner.gd` tests the runner itself).
Tests with bots are repeatable: the runner calls `TestBase.seed_chance`, which seeds every brain, the spread of every weapon, the spawn choice and Godot's
own random numbers, in matches that the game sets up too. A test that failed fails again: `--only=` it. `-- --seed=N` (default 1) gives other dice: run a new test
with bots over some dozens of seeds, because any change to the bots makes another match of the same seed. If it fails for some, arrange the situation instead of
looking for a better seed. For a network port use `find_free_port()`, never a random number.
`--check-only` cannot resolve the autoloads; `test_all_scripts_compile` checks all of `game/` instead.

## Visuals and maps

**Look** (rules in `ART_STYLE.md`). The renderer is Compatibility everywhere. The arena has no Light3D, shadow map,
post-processing or MSAA. All materials are swapped at runtime by `CheapMaterials` (cached overrides; the GLBs stay plain):

| call | used for | result |
|---|---|---|
| `apply_world(root)` | the map | `baked.gdshader`: texture x `COLOR_0`. A surface without `COLOR_0` gets `lit.gdshader` instead |
| `apply_lit(root, team, true)` | avatars and the weapons they hold | `lit.gdshader`: sun and ambient per vertex, armour painted in the team colour, team rim that covers the figure by 35 m |
| `apply_lit(root, team, false, view_tuning)` | first-person arms and weapons | `lit_viewmodel.gdshader`: the same with its own field of view and depth |

`M_Glow*` becomes unlit team colour, other emissive materials unlit in their own colour or texture. Paint and gloss per
material name are in `CheapMaterials.FINISH`. Sun and ambient are the global shader parameters `world_to_sun`, `world_sun`, `world_sky` and `world_ground`
(`project.godot`: the evening of the lighthouse map); a map with another light sets them while it is in the tree (`Rooftops.LIGHT`). The sun direction must match
the light baked into the map. In this renderer shaders see display (sRGB) colours, while glTF `COLOR_0` is linear, so
the shaders convert it. Culling is forced on because the GLBs mark everything double-sided.

- `BlobShadow` (child of every `AvatarVisual`): one ray down per frame while it is in the picture and the feet move, a disc on the ground's slope, faded by height.
- `Fx.make_halo(size, color)`: additive camera-facing glow (`halo.gdshader`), used by the lighthouse lamp in `beacon.gd`.
- `Fx.shockwave(at, radius, color)`: a flash and a ring that runs out to `radius` (`shockwave.gdshader`; the height of its wall and the size of the flash grow with the radius), from a pool of four, without lights.
- `Fx.splash(at)`: a burst of drops and a ring on the water (`splash.gd`), from a pool of three, two draw calls each.
- `SkyDome`: vertex-coloured dome with one drifting cloud texture. `sea.gdshader`: one wave texture scrolled twice.
  Both meet the fog at the same horizon colour; change `fog_light_color`, `background_color` and `SkyDome.RINGS` together.
- `tools/gen_visual_textures.py` makes the textures in `game/visuals/textures/`.
- Render scale: `UserSettings.render_height` (480, 720, 0 = native, the default) sets the window's `scaling_3d_scale`; the
  HUD stays native. `--render-height=N` overrides it for one run.

**Avatars** (`game/visuals/`). `AvatarVisual` (the `visual_scene` of `character.tscn`) picks the GLB from `avatar_id`.
`AvatarAnimTree` sets loop flags, strips leg tracks from the upper-body clips and builds this tree:
idle <-> 4-way directional blend <-> sprint (both time-scaled to ground speed) -> crouch idle/walk -> slide -> jump = body;
hold_rifle / hold_pistol / hold_melee / hold_hammer (by weapon) -> fire / swing / reload one-shots = upper body, bone-filtered over the body
(`parameters/upper/blend_amount` must be 1: a Blend2 starts at 0, which hides the holds and freezes the one-shots, though they report `active`);
roll = full body over both, at the position in the clip that matches the progress of the dodge;
`melee_swing` and `hammer_swing` (`SWINGS`) a second time, on the arms only (suffix `OVER_ROLL`) = over the roll, so that a cut shows in it;
a final alive / death_back / death_forward switch (chosen from where the last hit came from).
`AimPitchModifier` then bends `spine_02/03` by the look pitch, and `StrideModifier` lengthens steps so that feet keep up with
the body (the `run` clip is a jog at 2.9 m/s, the game runs at 5.6). The `sprint` clip is made for the 9.5 m/s of the game and needs no longer steps. The weapon hangs on
`weapon_r`; in first person the body is not drawn. The `slide` clip leans back at the hips and `AvatarVisual.SLIDE_LEAN` bends the spine
forward by as much, to keep the gun on the aim. The `roll` clip is a forward roll: the model
turns to face the roll, and for one to the rear it turns away and the clip runs backwards. The tree stops once a corpse has settled.

**Sprint** (`SprintPose`, one per `AvatarVisual` and one in the `Viewmodel`). It reads `character.sprinting`, which bots, the player and remote players (`NetState.SPRINTING`) all have, and gives two weights and a turn:
`legs` = `parameters/gait/blend_amount`, the `sprint` clip over the directional blend; `arms` = 1 - `parameters/upper/blend_amount`, how far the hold clips give way to the arms and spine of the sprint clip; `turn` = the whole model faces where it runs, for a diagonal sprint. The arms go back to the weapon for a shot (0.45 s), a swing, a reload, the sights, in the air, and count only after 0.1 s
on the ground, so a bunny hop looks as without a sprint. Meanwhile `AvatarVisual.SPRINT_LEAN` levels the gun over the leaning hips. `run` and `sprint` are equally long and begin with the same foot; `AvatarAnimTree.start_sprint` puts the
second at the step of the first when a sprint begins, and no weight goes beyond `SprintPose.FULL` (0.98), because a clip at weight 0 stands still and would be out of step afterwards. Who does not sprint pays for no clip more.
How the weapon is carried follows from how it is held standing: `AvatarAnimTree.SPRINTS` has a clip for each `WeaponDef.get_hold_pose()`. Pistols are in the right hand and the arms pump (`sprint`); rifles are at port arms, the hammer
and the katana are up at the right shoulder, all in both hands (`sprint_rifle`, `sprint_hammer`, `sprint_melee`). Legs and lean are the same in all four, and only one is played at a time, chosen by the transition `carry`.
It is a picture only: shots start at the eye, hitboxes hang on the character, not on bones. So the clip sits 0.15 m back (`SPRINT_BACK` in avatar_anims.py), which keeps the leading helmet at the head hitbox (0.10 m off, 0.08 in a run). `tools/pose_dump.tscn` writes the poses of the tree to a file and prints how much feet slide; `scenes/sprint_strip.py` in the Blender repo draws them.

**Add a weapon model**: a GLB with its origin at the grip, barrel +Z and an empty named `muzzle` (or set `muzzle_node`).
Set `model` in the `.tres`, then tune `viewmodel_offset` / `viewmodel_rotation_deg`. Third person picks the grip by `kind`
(melee vs gun) and the hold pose by kind and slot (slot 2 = pistol), unless `hold_pose` / `swing_clip` name others. Glow parts need a material named `M_Glow*`.

**Arena** (`game/maps/arena/arena.tscn`). `arena.gd` turns the GLB empties into `Marker3D`s in `spawn_team0/1`, `cover_point`, `pickup_point` and `vantage_point`,
hides the flat sea, converts the materials (`CheapMaterials.apply_world`) and sets the navigation map cell size (0.2 / 0.125, restored on exit). The navmesh syncs a few physics
frames after loading. After changing the GLB or movement hull, run `godot --headless --path . -s tools/bake_arena_nav.gd`.

**Rooftops** (`game/maps/rooftops/`, layout and numbers in `assets/maps/README.md`). `rooftops.gd` does the same for its GLB, makes markers of the `spot_*` empties
(places worth climbing to, e.g. `tp spot_crane_jib`), hangs blinking halos on the `halo_*` ones and sets the moonlight. One `KillZone` lies under the whole city, its top at
`Rooftops.KILL_TOP`: nothing outside the roofs can be stood on above it. Far below, the street and the neighbours' roofs are solid (`City/BelowBody`,
left out by `bake_rooftops_nav.gd`): the dead come to rest there. It is an `is_drop` zone: bots look out for it, but there is no water, and the cause is `world`. `night_sky.gd` is its `SkyDome`. After changing the GLB run `tools/bake_rooftops_nav.gd`. Pictures and draw calls:
`godot --path . res://game/maps/rooftops/rooftops_shots.tscn --resolution 1280x720 -- --autotest` (writes `docs/shots/rooftops_*.png`; `--shot=NAME`, `--empty`, `--shot-dir=DIR`).

**Which map a match is on** is `MatchConfig.map`, a name in `MapList.SCENES` (`game/maps/map_list.gd`); the MAP row of the match setup sets it, or `--map=rooftops` on the command line.

**Add a map**: a line in `MapList` (its header names the three other places that list maps), collision on layer 1 (`-col` / `-colonly` suffixes), Marker3Ds in the groups of `Arena.GROUPS` (-Z = facing), a baked
`NavigationRegion3D`, and `KillZone`s. One below open edges gets `is_drop` (or `is_sea`, with water) and the height of its top as `surface`, else bots walk off. Keep KillZones below y = -0.5 around the world origin: a new Character sits at the
origin until `respawn()` moves it.

**Add vantage points**: a line in `VANTAGES` of the map's Blender script (name, place, heading as seen by the west team); it makes a mirrored pair of `vantage_NN` empties. Choose places that overlook ground 12 to 45 m away, with
cover in front if possible, reachable without a jump, at least four per team and some on each side of the map. The script reports an ERROR for one without room to stand or with too little in view, `test_vantage_markers` checks that
bots can walk there. No navmesh bake is needed, and nothing in the game names a map. A map without them works: its LONG bots roam. They are placed by hand because the best view is often a bad place (a bare edge, a spawn).

**Tunables**: exports on `AvatarVisual` (clip ground speeds, playback caps, and so on), fog in `arena.tscn`, `sea.gdshader`
uniforms, `beacon.gd` exports, sky colours in `sky_dome.gd`, sun and ambient in `project.godot` (`shader_globals`), finishes in `cheap_materials.gd`.

**Screenshots**: `godot --path . res://game/visuals/viewer.tscn --resolution 1280x720 -- --autotest --viewer=arena|avatars|fp|all`
writes `docs/shots/vis_*.png`. `--viewer=shadows` checks the blob shadows, `--viewer=slide` writes `slide_tp.png` and `slide_fp.png`, `--viewer=roll` `roll_tp.png` and `roll_fp.png`,
`--viewer=swing --avatar=male|female` `swing_<avatar>_<front|behind|crouch|run|roll>.png` (strips of one katana cut as others see it; one avatar per run),
`--viewer=sniper [--avatar=female]` `sniper_*.png` (hip, raising, scope at 40 m, bolt, reload, third person), `--viewer=pickup` `pickup_*.png` and `death_drops.png`,
`--viewer=volt [--avatar=female]` `volt_*.png` (hip, both shots from a cell at the hip, shots in the sights, reload from an odd count and from empty, third person, pad; add `--fixed-fps 60` for exact moments),
`--viewer=sea` `sea_*.png` (the open edges, somebody falling in, the view of the fallen),
`--viewer=hammer [--part=fp|tp|impact|blast|pad] [--avatar=female]` `hammer_*.png` (idle, a smash as a strip, both avatars, the shockwave, the pad),
`--viewer=third [--part=fire|aim|stance|walls|scope]` `third_*.png` (the third-person view; run it with `--fixed-fps 60`),
`--viewer=aim [--avatar=female] [--weapon=pistol]` `aim_*.png` (in the sights with an enemy at 10, 15, 30 and 40 m, on the way up and down, firing, reloading, and at the hip). `--viewer=arms [--avatar=female] [--weapon=pistol]` writes `arms_*.png` of every weapon idle,
firing, reloading, swinging and switching; `--shot-dir=/tmp/x` keeps trial shots out of the repo.

## Match flow and menus

`run/main_scene` is `game/match/app.tscn`. Autoload added: `UserSettings` (`game/match/user_settings.gd`).
`test_range.tscn` still runs if opened by path.

| file (`game/...`) | role |
|---|---|
| `match/app.gd` (`App`) | screen router; every button ends in `do_action(name)`; owns the one `MatchSession` |
| `match/match_session.gd` (`MatchSession`) | level, 16 characters, player rig, bots, warm-up, respawns, headshot stats, rows |
| `match/spawn_selector.gd` | spawn choice (free, unseen, far from enemies); used instead of `SpawnPoints` |
| `match/callsigns.gd`, `match/audio_hook.gd` | bot names; safe calls into the optional `Audio` autoload |
| `ui/menus/*` | `MenuScreen` base, main, setup, character select (`AvatarPreview`), settings (tabs; `ControlsPage` lists and changes the controls), loading, `MenuStyle` |
| `ui/match/*` | `MatchHud` = `ScoreBar` (score, clock, notices, countdown), `TeammateMarkers`, `DeathOverlay`, `Scoreboard`; `PauseMenu`, `ResultsScreen` |

**Signals.** `MenuScreen.action(name)` and `option_chosen(key, value)` go to `App`. `MatchSession.finished(winning_team)`
follows `Game.match_ended`. Rules and scores stay in `Game`.

**Lifetime.** A match is one `MatchSession` node (PAUSABLE, under the ALWAYS `App`). `App.end_session()` removes it,
unpauses and calls `Game.reset_match()`. Anything per-match belongs under the session; respawn timers are plain
numbers in it, not SceneTree timers.

**Loading.** `App` shows the loading screen, adds the session and calls `MatchSession.finish_loading()` before the first frame of the match. What may cost a long frame belongs there:

- `WarmUp.draw_all` (`game/visuals/warm_up.gd`) draws everything a match can show once, in the game's own view but without putting the picture on the screen. In the Compatibility renderer a shader is got ready
  in the frame that first draws something with it, also when it comes from the cache on the disk, and that frame is long. Drawn is all that is in the tree, hidden or not (the map, everybody, the pools of `Fx`),
  plus samples of what is made only later. **A new weapon goes into `WarmUp.WEAPONS`; a new effect that is not in a pool of `Fx` into `WarmUp.add_samples`.** `tests/test_warm_up.gd` fails when a weapon, a shader or a
  kind of material is missing. Off with the switch `draw_ahead`, from the next match on.
- The bots' chart of the ground (`BotGround.begin`) is begun on its worker thread as soon as the level is there. Only a seeded match (`--perf-run`, the tour) waits for it, behind the loading screen; otherwise it gets done during the countdown.
  The rest of what bots know about the map (`BotWorld.prepare`) is gathered in the first ticks of the countdown.

**Optional pieces, picked up by path:** the scene of the chosen map (else `levels/greybox.tscn`),
`game/bots/bot_brain.gd` (else a standing `DummyBrain` shooter), `Audio` autoload (else silent),
`assets/avatars/*.glb` previews (else text cards). Spawn characters at their position *before* `add_child`,
or the arena's sea `KillZone` sees them at the origin.

**Net matches** go the same way with a `NetSession`: see Networking.

**Add a setup option:** values in `App.CHOICES`, default in `App.options`, a row in `SetupMenu.ROWS` (`"hosting": true` for one that only HOST A MATCH has), apply it in
`App._apply_config` (add a `MatchConfig` field if the match needs it).

**Add a game mode:** subclass `MatchSession` (override `_spawn_everyone`, `_on_died` or end conditions), add a
`mode` setup option, and instantiate that class in `App.start_match`. Scoring other than team kills goes through
`Game.report_kill`, which is core.

**Scripted runs** (after `--`): `--autotest`, `--map=arena|rooftops`, `--difficulty=easy|normal|hard`, `--kill-limit=N`, `--time-limit=SEC`, `--warmup=SEC`, `--scoreboard`,
`--menu-shot=main|setup|settings|character|loading|pause|perf|results`. `--fps` shows the FPS counter. `--max-seconds=N` (default 90)
kills an automated run that does not end. `--scripted` marks a run as driven by simulated input: no mouse capture, no saved settings.
`--watch=fp@6,action@12,street@20` saves pictures of a running match (`game/debug/match_watch.gd`), `--perf-run=60` measures one, see Performance report.
With `--watch`, `--stamina=0.5` holds the player's stamina at that share (below the recovery mark it shows as exhausted).

**End to end:** `tests/e2e/` plays menus, all weapons, pause, death, respawn, results and rematch through simulated input:
`godot --headless --path . --fixed-fps 64 res://tests/e2e/e2e.tscn -- --scripted`. In a window, drop `--headless --fixed-fps 64`
and add `--shots` to refresh `docs/shots/final_*.png`.

The weapon selector row moved down (`SelectorView.TOP` = 62) to clear the score bar.

## Performance report

There are two builds of the game, and only one of them can measure:

| | normal build | dev build |
|---|---|---|
| for | playing | finding out where the time goes, on any machine |
| version | `v1.2` | `v1.2.dev`, in the main menu and in every report |
| download | `neon-arena-v1.2-linux.zip` | `neon-arena-v1.2-dev-linux.zip` |
| C++ part | without a single recording call: `NEON_ZONE` and the like (`native/src/neon_metrics.h`) are nothing there | with them, and with the classes that work the records out |
| scripts | the same; each zone is one look at a flag that nothing can set | the same; the flag is off until something asks for measuring |
| what it can tell | frame rate and frame times, the driver's and the graphics card's time, draw calls, ticks a frame, memory, settings. To everything else it says "this build has no instrumentation, use the dev build" | everything below |

Both are optimised release builds. They play the same match to the last bit and can play together: what has to be the same in a net match is `NetCodec.PROTOCOL`, which both have; the version is never compared.
From this folder it is the dev build, unless `tools/native_build.sh linux both normal` was run (`tools/native_build.sh list dev|normal` goes from one to the other without building).

**When it measures.** Not in a match that is simply played. `App.wants_perf` says yes for `--perf-run`, `--perf-tour`, `--perf-levels`, `--perf-trace`, timing on the screen, `--perf`, `perf_record 1` in the console, MEASURE EVERY MATCH
on the report's screen (`UserSettings.measure_matches`, off), and from the moment the report's screen is opened in a match to the end of that match. Otherwise the dev build reads no clock, counts nothing, and has no node and no thread for it (`tests/test_perf_off.gd`).

**Fire and forget.** While it measures, the game's thread only writes 16 bytes for whatever begins or ends into a ring that was reserved beforehand (`NeonPerfFeed`, 131072 records, 2 MB), and never waits. A thread of its own, `neon-perf`, takes
them out and does all the rest: the tree, histograms, slow frames, the table, the trace, the text of the display, reading the clock speed and the power supply (`NeonPerfTally`, `NeonPerf`). If it does not get its turn and the ring is full, records are dropped to the end of a frame, counted, and
said in the report and on the screen; the match goes on the same. The report also says what the thread took of its core.

| file | role |
|---|---|
| `game/perf/perf.gd` (`Perf`) | the one place that times things: what is on, the switches, how to write a zone |
| `game/perf/perf_zones.gd` (`PerfZones`), `native/src/neon_zones.h` | every zone and counter by number, name and level; `test_perf_zones.gd` compares the two lists |
| `game/perf/perf_sites.gd` (`PerfSites`) | the classes with zones in them, which get their flags from here |
| `native/src/neon_metrics.h` | the macros for zones in C++, and the only place that decides whether they are there |
| `native/src/neon_perf_feed.h` | the game's side: the flags, the ring, writing a record |
| `native/src/neon_perf_tally.cpp`, `neon_perf.cpp` (`NeonPerf`), `neon_perf_nodes.cpp` | the helper's side: what the records add up to; the thread and what scripts can ask; the nodes that mark the parts of a tick and a frame |
| `game/debug/perf_basic.gd` (`PerfBasic`) | the little a build without instrumentation can tell |
| `game/perf/perf_tree.gd`, `perf_costs.gd`, `perf_report_zones.gd`, `perf_live.gd` | the sums as a tree with its `no name` lines; counters and what measuring took; their text; the same for the screen |
| `game/debug/perf_recorder.gd` (`PerfRecorder`, `App.perf`) | runs all that during a match and takes the times of every frame; `snapshot()` gives them as a dictionary |
| `game/debug/perf_events.gd`, `first_seen.gd`, `match_print.gd` | what had just happened before a long frame; what of the map is seen for the first time; the fingerprint of a match |
| `game/debug/perf_stats.gd` (`PerfStats`) | sums and histograms: averages, percentiles, 1 % low |
| `game/debug/perf_hardware.gd` (`PerfHardware`) | neutral facts about the machine, settings. **Nothing in it may name a person, a computer or the model of a part**; `test_perf.gd` looks for them |
| `game/debug/perf_report.gd` (`PerfReport`) | what limits the frame rate, the text, and the files in `user://perf/` (the last 10): `perf_*.txt`, `.json` with the same as data, and where switched on `_slow.json`, `_trace.json`, `_frames.tsv` |
| `game/debug/perf_tour.gd`, `perf_tour_items.gd` | the tour: one thing off at a time, `tour_*.txt` and `.json` |
| `game/ui/menus/perf_screen.gd`, `game/debug/perf_overlay.gd`, `perf_panel.gd` | the screen behind PERFORMANCE REPORT (pause, results, settings); the FPS counter, the timing on screen, its bars and strip |
| `game/debug/fps_window.gd` (`FpsWindow`) | the frame times of the last 5 s, for the counter's 1 % low |
| `tools/perf_compare.py`, `tools/perf_overhead.gd` | two sets of reports side by side; what measuring costs, seen from outside |

**Ways in.** The report of a match longer than 5 s is written when it ends or is left (not for the sandbox, headless or scripted runs), and whenever the screen is opened.
`-- --perf-run[=60] [--map=rooftops] [--perf-seed=1] [--perf-label=NAME]` plays a match with a bot in the player's place and the player's saved settings, writes the report, prints its
first part and quits; `--render-height=480` tries another resolution.

**The benchmark match** is seeded (`MatchSession.seed_value`, `MatchDice`): everybody who throws dice has their own, and the match begins only when the bots know the ground, because a thread finds that out. It is always the
same number of ticks. The report prints a fingerprint; equal ones played the same match, whatever the frame rate. With and without the C++ part it is another match. `--perf-seed=0` leaves it to chance.

**Levels.** Coarse is what every measured match has: about 20 marks cut every tick and frame, and zones inside them are timed and questions counted in one tick and frame of `Perf.EVERY` (31). Closer ones are switches (`--perf-levels=NAME,...|all`, `perf_level NAME 1`
in the console). Each of them times the zones of every tick. `--no-perf` measures nothing, whatever the settings say. `slow` can stay on while playing: what it costs is in the table of [OBSERVABILITY.md](research/performance/OBSERVABILITY.md).

| switch | adds |
|---|---|
| `detail` | zones inside zones: squad, scores, path, vault, a step up |
| `queries` | every question to the physics and navigation engine by itself, by place in the code. Which zone asks how often is in every report |
| `slow` | the 8 longest frames over `--perf-slow-ms` (33.3) or with a tick over `--perf-slow-tick-ms` (8), each with the 3 before it, all their zones and what had just happened |
| `frames` | every zone of every frame in `*_frames.tsv`, about 9 MB a minute, 12 with all levels, at most 4 million lines |
| `trace` | `--perf-trace[=SEC[@FROM]]`, 10 s by default: Chrome trace event format for ui.perfetto.dev or speedscope.app. 2 MB a second with this alone, 3 with all; at most 600000 zones (57 MB) |

**On screen.** `perf 0..3` in the console, `--perf-overlay=N`, or TIMING ON SCREEN on the report's screen (pause, results, settings): 1 frame time and the dearest zones; 2 also bars for each group of a tick (of 15.6 ms) and a
frame (of one picture of the screen), a stroke for the worst of the last 2 s, `no name` in its own colour; 3 also the last 288 frames. The last line of the text is what the display itself takes (zone `display`).

**The tour.** `--perf-tour[=long][,6s][,ITEM,...]` or `perf_tour` plays one seeded stretch for every item of `PerfTourItems` (and any name of `PerfSwitches`), with everything on before and after every three, twice over. The way there runs at
four times the speed with ticks as long as ever. Vsync and the frame limit are off meanwhile and put back. Whether the match stayed the same without a thing is seen from its fingerprint and said. Refused in a net match.

**Net matches.** Everything but the tour works there: it only reads, on this machine, and sends nothing.

**A new zone:** a line in `PerfZones` and in `neon_zones.h`, then in a script
```
static var perf_on: bool = false      # perf_deep for Level.DEEP. The class has to be named in PerfSites, which sets them
static var perf_core: RefCounted
...
if perf_on: perf_core.enter(PerfZones.Id.SENSE)
...
if perf_on: perf_core.leave()         # on every way out
```
A question to the engine: `if perf_counting: perf_core.ask(PerfZones.Id.ASK_SIGHT)` before and `if perf_asks: perf_core.leave()` after. In C++ `NEON_ZONE(ZONE_X);`, `NEON_PARTS`/`NEON_NEXT` and `NEON_ASK`, which close by themselves; never `NeonPerfFeed` directly.
The flags belong to each class because a script reads its own variable in 9 ns and one of `Perf` in 50. That is what a zone costs in a normal build and in a dev build that does not measure; in C++ it is nothing and one branch. While it is timed a zone
costs 0.17 to 0.18 µs in a script and 0.04 µs in C++. **Nothing in the game may ask `Perf` for anything**: `test_perf_match.gd` plays the same match with all levels and with none and compares every tick.

The test suite runs with whatever library is there: `tools/native_build.sh list dev` or `list normal` before it, or `-- --no-native` behind it. What only the dev build can do is not tested in the other two.

**FPS counter.** `UserSettings.fps_counter` (off; FPS COUNTER on the first settings page), `fps 1` in the console, or `--fps` for one run. One line in the
top left corner, `144 fps   1% low 97`, in matches, the sandbox and net matches, not in menus. The first number is frames over time for the last half
second. The 1 % low is the frame rate of the slowest 1 % of the frames of the last 5 s: 1000 / their mean time in ms, at least one frame, as in the
report. Frame times are the recorder's (paused frames do not count), and the text is written at most twice a second, when a number changes. With the
live numbers on too they are the lines under it, without their own frame rate; alone they are where they always were. While the counter shows,
`HudStyle.corner_taken` is the bottom of the two, and the host's address line (`NetSession`) moves below it.

**How a frame is cut up.** The recorder runs first in every frame and tick (lowest priority number), and marks (`NeonPerfMark`) stand at known points after it: before the bot brains, the sound and particle pools of `Fx`, the session,
what a net match sends; before the player, the HUD, the others, avatars, animation; last of all. With `RenderingServer.frame_pre_draw` and `frame_post_draw` and calls that are put off to the end of a tick that gives parts that add up to
the whole. A frame goes from one `_process` to the next. Brains have `process_physics_priority` -5 and less, characters 0, a net match sends at 100; keep it so, or time lands in the wrong part. `Performance.TIME_PROCESS` and `TIME_PHYSICS_PROCESS`
are not used: they are the worst value of the last second, and the first includes drawing. `waiting` is the time in which this thread did not work, by its own clock (Linux and macOS).

The first 5 s are kept apart, because shaders are compiled when something is first seen. The longest frames say what happened within 6 ticks before them
(spawn, death, shockwave; `*` = the first shot or swing of a weapon, the first death). Paused frames are left out.

**Cost.** Everything is reserved beforehand, nothing is allocated per frame and nothing written during a match. On a desktop the coarse level takes about 10 µs of a tick with its frame (0.9 %), any closer one or all of them together 82 to 89 (7.5 to 8 %), a dev build that does not measure about 3 more than the game without all this. The report prints an empty
zone and how many there were, which is less than the whole. The table is in [research/performance/OBSERVABILITY.md](research/performance/OBSERVABILITY.md).

**What cannot be measured** says "not available":

| what | where not |
|---|---|
| graphics card time | headless, and wherever OpenGL runs without timer queries (OpenGL ES, so probably macOS, not tried) |
| waiting for the screen | where it happens depends on the system: on Wayland outside drawing, elsewhere it may be inside it. Both parts are in the table |
| the engine's memory count, orphan nodes | release builds. The peak of the whole process is there on Linux |
| power supply, processor speed (what it could do, and once a second what it really does on the core of the game) and governor, cores, all graphics cards, process memory | everywhere but Linux, where they are read from `/proc` and `/sys` |
| loading of sounds and other files during a match | not tagged |

**Version.** `application/config/version` is `source` in the repository; the Release workflow writes the tag and the commit into it before it exports, `v1.2 (abc1234)` or `v1.2.dev (abc1234)`.

## Where the time of a tick goes

64 times a second everything of a match is worked out: 16 bodies, 15 bots, weapons, pickups. On a slow processor that is what the frame rate hangs on, so it is
kept cheap. Bots-only match of 16, milliseconds per tick, headless on a desktop processor, mean of three seeds (dearest 5 % of the ticks behind the stroke):

| | arena, before #64 | arena, before #71 | rooftops, before #64 | rooftops, before #71 |
|---|---|---|---|---|
| bot brains | 0.50 / 0.93 | 0.41 / 0.69 | 0.53 / 1.09 | 0.42 / 0.77 |
| characters, weapons, pickups | 1.11 / 1.46 | 0.88 / 1.13 | 0.94 / 1.26 | 0.72 / 0.96 |
| physics engine, navigation | 0.19 / 0.23 | 0.07 / 0.08 | 0.20 / 0.23 | 0.07 / 0.08 |
| whole tick | 1.80 / 2.35 | 1.35 / 1.75 | 1.66 / 2.31 | 1.21 / 1.63 |

Since the first two stages of #71 the whole tick is 1.22 / 1.60 on the arena and 1.10 / 1.46 on the rooftops (measured against 1.38 / 1.78 and 1.23 / 1.66 on the same day).
With moving in C++ (stage 4 of #71, `native_motor` and `native_mover`) it is 0.82 / 1.20 and 0.85 / 1.25 (against 1.28 / 1.67 and 1.16 / 1.55 on that day); characters, weapons and pickups are 0.38 and 0.39 of it, the bots' brains as much again.
With the rest of the tick in C++ (stage 5, against 0.75 / 1.06 on both maps on that day) it is 0.63 / 0.91 and 0.62 / 0.92: bots 0.25, characters, weapons and pickups 0.31, the physics engine 0.07.

A small laptop on battery takes about five times as long.

**What is left.** `move_and_slide` costs 25 to 40 µs a body on the maps, most of it the engine trying the hull against the map; with `native_mover` on 96 to 97 of 100 moves do without it (see Movement). A ray
or an overlap test costs 1 to 2 µs, a function call in GDScript 0.1 µs, a path 50 to 150 µs. The dearest single calls of bots are measuring a jump
over cover (up to about 0.5 ms, cut into pieces) and picking a place to go (up to 0.4 ms); no two of them come in the same tick (`BotTurns`).

**Switches.** Whatever was done for speed and somebody might see or feel has a switch in `game/perf/perf_switches.gd`: `-- --perf-off=NAME,NAME --perf-on=NAME` (or `all`) on the
command line, `perf_switch NAME 0|1` in the console, at any time and without a restart. The performance report names those that are not as they come. What each does, saves and changes, and what was
done without a switch because it changes nothing: [research/performance/CHANGELOG.md](research/performance/CHANGELOG.md).

**What keeps it cheap.**

- In code that runs per tick or frame, engine properties are read through their getters (`get_global_position()`, `get_velocity()`) and once per function. By name (`global_position`) a read costs two to four times as much.
- A body that stands still is not tried against the map again (`CharacterMotor._is_at_rest`): after two moves that left it exactly as it was, with no enemy within 1.6 m, and for at most
  half a second, then it is tried once more. Any speed, a new place, another hull (`wake()`) ends it. Dead bodies too.
- A body out of the picture, or the own one in first person, is not animated (`AvatarVisual._is_seen`, `InView`). What happens to it meanwhile is kept (`_request`) and caught up with in the
  frame that shows it again. So whatever starts something in the animation tree has to go through `_request`, `visual.posed` is not emitted for a body nobody sees, and code that asks `InView` runs after the camera
  (`process_priority` of at least `InView.AFTER_CAMERA`).

- Bots think and look at random moments (`BotBrain._activate`), so that they do not all do it in the same tick. Anything new that is dear goes there, not into `tick()`.
- Ask first whether anybody wants the answer, then work it out: `BotVault.is_due`, `BotGrab._find`, `WeaponPickup._physics_process`.
- Query objects (`PhysicsRayQueryParameters3D`) are made once and used again. Setting the size of a shape makes the engine build it anew, so only do that on a change.
- `threading/worker_pool/max_threads` is 2. With a thread for every core the physics engine woke them all in every tick, for work too small to share.
- Nothing that is only seen or heard is worked out per tick, apart from starting sounds and effects on the tick they belong to. Poses, HUD, camera run once per frame, and
  the HUD draws a part again only when it has changed.

**Late frames.** A frame that took long is followed by one with several ticks, to catch up. `physics/common/max_physics_steps_per_frame` is 3: with 8, the engine's default, those
ticks made that frame late as well, and so on. Down to 21 frames a second the game runs at full speed. Below that, and in a single frame longer than 47 ms, the time beyond
is let go: the game runs slower for that moment. In a net match every machine runs its own player: after a hitch of 100 ms its player is about 50 ms behind where they would have
been, which the others see as a moment of slower movement (`SnapshotBuffer` follows the sender's clock). If the machine of the host is too slow, the clock of the match and all
bots run slower for everybody.

**Measuring.**

```
godot --headless --path . -- --perf-run=30 --perf-levels=detail,queries --map=arena|rooftops --perf-seed=1
godot --headless --path . --fixed-fps 64 -s tools/perf_overhead.gd -- --rounds=5
godot --headless --path . -s tools/lag_trace.gd -- --slow=4.4 --frame-ms=11 --hitch-ms=100 --limit=3
```

`tools/match_fingerprint.gd` plays seeded matches and prints hashes over everything that happens, sounds and looks in them; `tools/move_compare.gd` compares every move of a player and
`tools/ledge_compare.gd` steps, ledges, gaps and seams, with other switches or another version. Use them to prove that a change changes nothing.

The first says what each zone costs per tick and per frame, and who asks the engine what. Three such runs before and three after a change, then `tools/perf_compare.py --before ... --after ...` says what is more than noise. The second says what the measuring costs. The third pretends
to be a slow processor, holds up a frame now and then and shows the frames that follow. A change that is to lose nothing must leave the fingerprint of the match as it is, for several seeds and on both maps.
`tools/hammer_bench.gd` times the hammer as it was, as it is and the katana: ticks, reach, arc, a fight with one and with a crowd, and what a lunge adds to each move.

For the mover in C++: `tools/mover_proof.gd` plays the same inputs with both movers and sets everything a player could notice side by side, `tools/mover_soak.gd` lets a crowd do anything at
all for as long as asked and looks for whoever is in or through the map, `tools/move_bench.gd` gives time and questions to the engine per situation.
`tests/test_tick_cost.gd` counts what the bots ask of the engine, `tests/test_movement_record.gd` compares every move of a player with a recording.

## The C++ part

`native/` holds C++ classes that the scripts use through Godot's extension interface (GDExtension). It is for what runs for everybody in every tick.
The engine is the official one and is not rebuilt.

```
tools/native_build.sh                         # linux, debug and release, dev: to play, measure and test here
tools/native_build.sh linux both normal       # the same as players have it, without the instrumentation (see Performance report)
tools/native_build.sh windows release both    # or all, macos (only on a Mac), clean (back to the scripts alone)
tools/native_build.sh list normal             # builds nothing: the game loads the other flavour from now on
godot --headless --path . -s tools/native_bench.gd
```

| where | what |
|---|---|
| `native/src/` | the classes; `register_types.cpp` lists them |
| `native/godot-cpp.version` | the C++ bindings (godot-cpp), pinned to a commit. Fetched into the cache, not a submodule: every worktree and clone would have to fetch it again |
| `native/build_profile.json` | the engine classes that C++ may use. Few of them keep a first build at seconds |
| `native/Containerfile` | compilers for a machine without them, and for the release |
| `game/native/native.gd` | `Native`: the only way from the scripts to the classes |
| `game/native/bin/` | the libraries and the list of them for Godot. Ignored by git |
| `~/.cache/neon-arena-native/` | what is downloaded and compiled, shared by all worktrees. May be deleted |

**The game runs without it.** The library is missing in a fresh clone, or where nobody built it. So no script names a C++ class, which would not
compile then; it calls `Native.make(&"NeonThing")` once, keeps the object, and does the work itself when that is null. `--no-native` turns the library off,
to compare. The build writes `neon_native.gdextension` with only the libraries that are there, because Godot logs an error for one that is listed and missing;
without a build there is no such file and no error. The first line of the game's log and the performance report say what runs: `C++ part: linux release, normal, works`.
The build looks into each library: one of the normal flavour with the name of a recording class in it, or a dev one without, is an error.

**Libraries are built, not committed.** Every change would add some 1.5 MB to the history, two tickets with C++ would conflict in files that cannot be merged, and the
one for macOS cannot be made here. `ticket.sh start`, `play` and `merge` build (nothing changed: 0.05 s); in the main folder run the script after a pull. A library left over from
before a pull is not used if `INTERFACE` has gone up.

**A new class**

1. `native/src/neon_thing.h/.cpp`, `GDCLASS(NeonThing, godot::RefCounted)`, methods bound in `_bind_methods`; one line in `register_types.cpp`.
2. An include `godot_cpp/classes/x.hpp` that is not found: add the class to `native/build_profile.json`.
3. Methods added, removed or changed: `INTERFACE` up by one, in `neon_native.h` and `native.gd`.
4. In script `Native.make(&"NeonThing")` and the same thing in script for null.
5. A test that compares both (`tests/test_native.gd`, `tests/test_native_motor.gd`, `tests/test_native_match.gd`). A script's `float` is a `double`, the parts of a `Vector3` are single: keep that in C++ and the results are the
   same to the last bit, as the profile's fingerprint wants them. `-ffp-contract=off` is set for that reason.
6. `tools/native_build.sh`, then the tests, also after `tools/native_build.sh linux both normal` and after `clean`.

**What it gains** (desktop, release build; the same to the last bit; `tools/native_bench.gd`)

| | script | C++ |
|---|---|---|
| friction, acceleration, limit for 16 characters | 1.94 µs | 0.19 µs |
| a ray, `intersect_ray` | 1.10 µs | 1.09 µs |
| the same with a `RayCast3D` | 0.67 µs | 0.65 µs |
| a hull tried against the map, `body_test_motion` | 0.91 µs | 0.89 µs |

A call from a script into C++ costs 0.05 µs (0.1 in `godot` itself), one from C++ to the engine under 0.01. So sums gain ten times and questions to the engine nothing: C++ pays
where it saves questions or does much between them, with one call for everybody instead of one each.

**What runs in C++.** The state stays in the scripts, so that everybody finds it where it always was; C++ reads and writes it by name (`NeonNames` holds the names ready made) and calls the script for what is rare,
before it has changed anything. So each can be turned over in the middle of a match (`PerfSwitches`). A name that changes in a script has to change in `neon_names.h`.

| class | does | instead of | switch |
|---|---|---|---|
| `NeonMotor` | moving; with `run` the whole tick of a living character | `CharacterMotor` and its parts; `Character._physics_process` | `native_motor`, `native_characters` |
| `NeonMover` | moves a body that meets nothing new | the engine's `move_and_slide` | `native_mover` |
| `NeonBot` | the ordinary tick of a bot: roaming, following its way, turning its view, keeping off edges and team mates, which enemies are worth a look | `BotBrain._physics_process`, `BotRoam.tick`, `BotNav.follow`, `adjust` and `keep_ashore`, `BotAim.tick`, the loop of `BotSenses.tick` | `native_bots` |
| `NeonPickupWatch` | a node in each `WeaponPickup` and `HealthDrop`: its clocks, and whether anybody is near | `_physics_process` of both | `native_pickups` |
| `NeonStride` | longer steps for runners, per drawn frame | `StrideModifier` | `native_stride` |

**Change one, change the other.** `tests/test_native_match.gd` plays the same match in C++, in script, and changing over all the time, and wants the same to the last bit; `tools/match_fingerprint.gd` does it for longer
(`--perf-off=native_bots`, `--flip=native_bots`). Decisions of bots (`_think`, `score`, all behaviours but roaming) are in script alone. A bot's skill and tuning are read at the start of a life and once a second.
Two traps: `[]` on a packed array that is not `const` makes a copy of it, so read with `ptr()`; and random numbers have to be drawn in the same order, which C++ does not promise within one expression.

**The release workflow** builds Linux and Windows in the container (an old system, so that the library runs on others: one built here wants a glibc as new as here), macOS on a Mac in a job of
its own, and puts all three into `game/native/bin` before the import. It stops if one is missing from a download or was not signed.

## Networking

Multiplayer over ENet (UDP 24680), on one network or over the internet, desktop only. Done: 1 people join a running match and see each other move, 2 shooting, death, respawn and score between them, 3 bots in the
empty seats, 4 weapons on the map, drops and the hammer, 5 playing over the internet: names, addresses, bad connections, and whatever strangers may send. Not there: opening the port on the router (issue #86).

**Who decides what.** Every machine loads the level and plays its own character with the usual code: no input delay, no prediction, no corrections. All others are *puppets* that show what their
owner's machine reported a moment ago. Nothing is protected against cheating.

| what | who |
|---|---|
| movement, weapon timing, ammo, recoil, spread, reloads, weapon in hand | the machine of that player |
| whether a shot or a cut hit, and with what damage (distance, head) | the machine of the shooter, on what it saw |
| whether that hit counts (team, protection, dead already, earlier life), health, death, a lethal blow | host |
| having fallen into the sea or a pit, and who had thrown them there | the machine of that player reports it, the host makes it a death |
| the weapons on the map: pads, their timers, what lies on the ground, who gets one | host |
| health on the ground: whether a kill leaves some, which size, who gets it | host |
| what the dead leave, and with how many rounds | the machine of that player says it, the host lays it down |
| a throw by the hammer: whom and how hard | the machine of the wielder; the host checks it as a hit; the machine of the thrown one flies |
| respawn: when, where, how long protected | host |
| kills, score, clock, end of the match, another match | host |
| the bots: brains, movement, whether their shots hit, who has which seat | host |

`Game.authority` is false on a client. Then `take_damage` changes nothing and emits `Game.damage_claimed`, `kill_by_world` emits `Game.world_death_claimed`, `report_kill` counts for the scoreboard and feed only, and
neither it nor the clock ends the match. On the host puppets are hurt and killed like anybody.

| file (`game/net/`) | role |
|---|---|
| `net.gd` (autoload `Net`) | connection, joining, seats, roster (`PlayerInfo` by seat), time-outs, ping. Knows nothing of characters. `_create_peer` is the only place that names ENet |
| `net_codec.gd` (`NetCodec`) | every message as bytes, `PROTOCOL` |
| `net_address.gd` (`NetAddress`) | an address as a player types it: IPv4, IPv6, host name, port |
| `net_gate.gd` (`NetGate`) | host: how much one connection may send, and how long it may take for each step |
| `net_state.gd` (`NetState`) | one character at one moment |
| `net_seats.gd` (`NetSeats`) | 16 seats, 0..7 cyan, 8..15 amber |
| `snapshot_buffer.gd` | the last states of one puppet, read `delay` seconds back |
| `character_puppet.gd` | puts a Character where the buffer says; stance, steps, jumps, landings, rolls, and its shots and reloads at their moment |
| `net_messages.gd` (`NetMessages`) | the reliable messages about the fight, one class each |
| `net_combat.gd` (`NetCombat`) | sends and acts on them: actions, claims, throws, damage, deaths, respawns, end of the match |
| `net_item_messages.gd` (`NetItemMessages`), `net_items.gd` (`NetItems`) | the same for the weapons on the map |
| `net_health.gd` (`NetHealth`) | the same for the health that the killed leave, messages included |
| `net_session.gd` (`NetSession extends MatchSession`) | the match: makes puppets and the host's bots, sends and takes in states, begins lives |
| `lan_beacon.gd` (`LanBeacon`) | finding matches on the local network: see Discovery |

**Messages.** Reliable ones go through one RPC, the first byte is the `NetCodec.Kind`. The two frequent ones have an RPC and a channel each, unreliable and ordered.

| message | from, to | when | content |
|---|---|---|---|
| `HELLO` | client, host | connected | protocol number, name, team wish, avatar |
| `REFUSED` | host, client | | reason: other protocol number, match full |
| `WELCOME` | host, client | after HELLO, and again for every new match | seat, map, rules and bot skill, roster without whoever is in that seat now |
| `LOADED` | client, host | the map is up | |
| `PLAYER`, `LEFT` | host, clients | somebody, human or bot, takes a seat (another name than before: in place of the bot there); a human leaves one | `PlayerInfo`; seat |
| `BATCH` | both ways | end of a tick with more than one of the following | those messages, each with its length |
| `ACTION` | owner, host, other clients | a shot, swing, landed cut, dry click, reload begun or over, cell out or in, shockwave, weapon or rounds taken | seat, tick of the owner, weapon, magazine and reserve, reloading; for a shot or shockwave its end, normal, victim; for a shot also its pellets, 8 bytes each (place, victim, head, world), none for most weapons |
| `CLAIM` | client, host | own shot or cut hit somebody | victim, their life, damage, weapon, head, how many pellets hit and how many of them the head, place. One for all pellets of a shot |
| `WORLD_DEATH` | client, host | own character fell into the sea | life, cause, who had thrown it (the credit of `apply_knockback`, by the clock of that machine) and with what |
| `KNOCK` | client, host; host, owner of the victim | a shockwave throws somebody whom another machine moves | victim, life, by, weapon, impulse (17 bytes) |
| `DAMAGE` | host, clients | a hit counted | victim, life, attacker, damage, health left, head |
| `DEATH` | host, clients | | victim, life, killer, weapon or cause, head, whether the world finished it, the score after it |
| `RESPAWN` | host, clients | also the first life of who has just joined | seat, new life, place, protection |
| `MATCH` | host, clients | to who has just joined; to all at the end | phase, clock, score |
| `ITEM` | host, clients | a pickup changed: taken, back, fewer rounds, new on the ground. All of them to who has just joined | number, weapon, there or not, rounds, clock, who left it and their wait; for a dropped one the place (13 bytes, dropped 25) |
| `ITEM_GONE` | host, clients | a dropped weapon was taken or its time is over | number (3 bytes) |
| `ASK` | client, host | `use`, or standing on rounds that fit | number of the question, life, pickup, rounds wanted; for a weapon what is left in its place and where (23 bytes, rounds 7) |
| `ANSWER` | host, who asked | always | number of the question, granted or not, the rounds in it (7 bytes) |
| `DROPS` | client, host | own character died | life, weapons with rounds and places (3 bytes and 16 each) |
| `HEALTH_DROP` | host, clients | a kill has left health; all of them to who has just joined | number, tier, clock, place (18 bytes) |
| `HEALTH_GONE` | host, clients | it was taken or its time is over | number (3 bytes) |
| `HEALTH_ASK` | client, host | own character is hurt and stands on it | number, life (4 bytes) |
| `HEAL` | host, clients; a no only to who asked | somebody has taken it | number, seat, life, how much (0 = no), health after it (13 bytes) |
| own state | client, host | every tick (64 Hz) | one `NetState`, 36 bytes |
| snapshot | host, clients | every 2nd tick | tick, phase, clock, a `NetState` for everybody (590 bytes with 16), with health, alive and protected as the host has them |

- A changed layout needs a new `PROTOCOL` (the discovery packets are apart, see below). Do not add RPCs to `Net`: Godot numbers them by name, so builds of different age could no longer refuse each other properly. Add a `Kind`.
- `NetState.stamp` is the tick of the *owner's* clock, and the host passes states on as they came. So each buffer runs on the clock of the character's owner, and uneven packets between client and host do
  not show on a third machine.
- `Net.post(bytes)` queues a message about the match (client: to the host, host: to all who play), `Net.flush()` sends one packet per machine at the end of the tick. Everything that must keep its order is on this one channel.
- `Character.life` / `NetState.life` counts the lives, by the host's orders only. States, claims and falls from another life are dropped: a late packet neither drags anybody back to their grave nor hurts them after the respawn.
- Delay: `NetSession.CLIENT_DELAY` 80 ms, `HOST_DELAY` 40 ms, and on a bad connection more, see The internet. Too low shows in `net_stats` (console) or `--net-stats` as `missed`: ticks in which the next state had not come. Then a puppet moves on for
  `EXTRAPOLATE_SEC` and waits.

**A hit.** `WeaponHandler` calls `take_damage` on whom it hit, as always. On the host that is all. On a client the claim goes to the host in the packet of that tick, `NetCombat._on_claim` calls `take_damage` there with the shooter's
puppet as the attacker, and `damaged` is sent on to everybody: the victim's machine lowers the health and shows the direction, the shooter's emits `hit_landed`. So the hit marker is the host's word and never lies; on a LAN it comes
a round trip and a tick or two after the shot (10 to 35 ms in the test). A claim of a shooter who died meanwhile counts: they fired before they knew, so two people can kill each other.
Whether a shot was good is not asked. Only for a weapon with pellets the host looks at what it can do at all (`NetCombat._is_possible`): no more pellets than it fires, and no more damage than those can do from where the two stand, less `CLAIM_SLACK` (10 m).

**A death.** Only `DEATH` kills, on every machine at once, with the killer for the feed and the overlay. Everybody counts the same kills from the same messages; the score comes along. `lie_dead` is for the dead whom a client meets on joining, or whose
state overtook the message: it shows the body, and nothing is counted. The host's `MatchSession` clock calls them back: `NetSession._respawn` picks the place with `SpawnSelector`, raises `life`, tells everybody, and
`begin_life` does the same thing on every machine: puppet emptied (`restart`), `Character.respawn`. A client that waits for the order only counts down. One fall is one death: the host ignores reports from the dead and from an earlier
life, and `KillZone`'s own guard (`placed_at_frame`) works on the machine where the body is.

**Shots of others.** `NetCombat.announce(character)` listens to the signals of a character that is moved here. An `ACTION` waits in the puppet until it is where its owner was at that tick, then the puppet emits the usual signal (`fired`, `reload_started`, ...), and
`CharacterFx`, `CharacterAudio` and `AvatarVisual` do the rest; so a tracer starts at the drawn muzzle. Damage and deaths are not delayed. What was still waiting when somebody dies is shown first. The weapon in hand and the sights come with the states;
`WeaponHandler.tick_remote` only runs their clock.

**Puppets.** `Character.follow(puppet)`: no motor, no firing, no intent; `_physics_process` only asks the puppet. `apply_knockback` on one goes to its owner's machine. Its body is **not solid**: being put
somewhere without a move pushes others away (4.4 m in the test), and what is in the way would be in the past anyway. Hitboxes stay, so shots find it. In a net match people therefore run through enemies.

**Bots and seats.** There are always 16 characters, 8 per team: `NetSession._add_bot(seat)` puts an ordinary character with the usual brain into every seat without a human, `_enlist(c)` has its hits and deaths told, `combat.announce(c)` its shots,
`_send_snapshot` writes its state with that of the others, and the roster has it with `PlayerInfo.bot`. On a client it is a puppet like anybody; nothing thinks there. BOTS OFF in HOST A MATCH (`App.options.bots`, saved as `UserSettings.host_bots`; `--no-bots` and `--bots` set it for a run) makes `MatchConfig.bot_count` 0 and leaves the seats empty. The single-player setup has no such row and always has its bots. The discovery reply does not say which kind a match is: its layout has no room left for it.

- *Joining*: the seat is given out with HELLO (`Net.seat_rank`, set by the session): the team wished for (the other one if 8 people are on it), without a wish the one with fewer people, and there the bot with the fewest kills, of those the most deaths, of those one that is dead. That bot plays on until
  LOADED; then it is gone and the human starts with a fresh life at a spawn point and nothing on their account. What the bot scored stays with the team.
- *Leaving* or timing out: LEFT, then PLAYER with a new bot of another name, respawned, with nothing on its account. Not on the results. Whoever goes while still loading changes nothing.
- *Another match*: everybody but the host starts out of the roster, so bots hold their seats until each has loaded it.
- *Lives count on in a seat* (`_last_lives`), whoever sits there, so that late packets about the one before do not touch the next. A client therefore takes the first order to its own character whatever its number (`called_in`).
- *What bots notice of people*: the puppet on the host, 40 ms and the way through the network behind. Sight, hearing (its shots are played there), leading and who hit them work on it as on anybody.
- *Bodies*: puppets are not solid, so `BotNav.keep_apart` stands in for that: no step into an enemy puppet nearer than 0.9 m, and a step away from one who has run into the bot. From inside each other neither could hit with a gun. The host's own player and
  its bots are solid to each other, as in a match alone.
- *Roles*: the living people of the team count in `BotSquad`, by the weapon they carry and the lane they are in. The rest follows from the weapons on the map as in a match alone.
- *Cost*: a tick of the host's scripts takes as long as in a match alone, 1.8 ms on average with 0 to 3 friends (`net_probe.tscn -- --autotest --probe-cost=30`, with and without `--host`).

**Discovery** (`LanBeacon`, desktop only). Query and reply over plain UDP, beside ENet. The JOIN screen (and `--join` without an address, for `FIND_SEC`) broadcasts a query every second to
255.255.255.255, to 127.0.0.1 and to `x.y.z.255` of every local network (Godot does not tell netmasks, so /24 is assumed), on the discovery port 24681 and the seven after it. A host
(`Net.beacon`, from `host` to `close`) binds the first free of those eight, so several hosts on one computer are all found, and answers the sender only. Hosts are silent unless asked, and
nothing runs while neither is the case. Not a periodic broadcast by the host: that would need every friend to bind the same port, which only one program per computer can.

| packet | bytes |
|---|---|
| query | `NAQ1`, zeros up to 160 |
| reply | `NAR1`, u16 protocol, u16 game port, u8 humans, u8 seats, u8 phase (warm-up, playing, results), u8 length + player name of the host (UTF-8), u8 length + map id. At most 144 |

The layout stays for good: it is how builds of another `PROTOCOL` show up as "different version". `humans` are people only: a match full of bots shows 1/16 and can be joined. A reply holds nothing else, and the address in the list is where it came from. Limits:
packets are checked for exact size and content, names cleaned and cut to 24 characters, 16 entries, gone 3.5 s after the last answer. A query is longer than any reply, so a host cannot be
used to flood somebody; it answers only private and VPN-style IPv4 addresses (`is_local_network`), at most 8 a frame. A host does not answer between two matches. The ping shown is question to
answer and includes a frame or so of each side. A host reachable over two networks at once is listed twice. A friend whose firewall drops answers to broadcasts sees an empty list: the address
field remains.

**The internet.** The same connection, only slower and with holes in it. Nothing about the own character changes: no delay, no buffer, no correction.

- *Others* are shown between two states that have both arrived, `delay` back (as in Quake 3, 50 ms, and Source, 100 ms). `SnapshotBuffer._learn` follows the delay that would have been enough for 97 % of the states, by how late each came and how
  many before it were lost, and `delay` goes there, 5 % of real time, so nobody jumps. On a LAN it stays at 80 and 40 ms, and with 5 % loss too, which those and moving on for 60 ms cover; it grows on lines that hang for 0.1 s and more again and again. **`SnapshotBuffer.MOST_EXTRA` (0.1 s) is the tunable: how much may be added at most. 0 switches it off.** More delay
  means less stutter, and hits after the victim has reached cover come a bit later still. The machines do not agree on anything for this: each puppet has its own delay.
- *States* are never sent twice: the next one is better than an old one. All that must arrive is reliable, and ENet repeats it after about a round trip and a half. States can overtake it: somebody who is dead by the states, while the
  `DEATH` is still under way, stands still for up to `CharacterPuppet.DEATH_WAIT_SEC` (0.6 s), so that they die of the shot that killed them, instead of just lying there.
- *Connecting*: `Net.join` takes an IP address or a name (`NetAddress`). A name is looked up in the background, then its IPv4 address is tried, then the IPv6 one, `CONNECT_SEC` (6 s) each. The server listens on both kinds. After that
  the host has `WELCOME_SEC` to call us in, since it may be loading.
- *The end*: `Net.closed(reason)`. Nothing heard for `SILENCE_SEC` before it: the line was cut, otherwise the host has left. While connecting it leads back to JOIN, in a match to `DisconnectedScreen` (JOIN AGAIN, MAIN MENU). Before that, after 1.5 s of silence,
  `NetSession` shows a red line, as everybody else stands still.
- *Names*: `UserSettings.player_name`, asked for in HOST and JOIN, `--name` for one run. The host makes them unique. `NetCodec.clean_name` cuts them to 24 characters without control characters, on both ends. Who comes and goes is a line in the kill feed (`KillFeed.add_note`).

**What strangers may send.** Movement and hits are taken on trust by design, so this is for friends; nothing here is against cheating. But nobody who finds the port may stop the match:

- `NetGate`: a message of more than 4096 bytes, more than 2000 messages at once or 400 a second on average, no HELLO within 10 s, no LOADED within 120 s: the connection is closed (`Net._kick`). Four more connections than seats are taken in, so that the 17th hears that the match is full.
- Every `unpack` gives null for what is cut off or makes no sense: places more than 10 km away or no numbers, unknown weapons, text that is not UTF-8, more than 16 dropped weapons. Throws are cut to 60 m/s. Ids that end up in the name of a file are letters, digits and `_` only (`NetCodec.get_id`).
  A new message needs the same care, and a sample in `test_net_internet.gd`, which feeds all of them to a host and to a client cut off, spoiled and as noise.
- What stays open: the engine reads the packets before we do, and puts long ones together in memory (ENet, 32 MB a connection at most). A flood of plain UDP fills the line of the host whatever the game does.

**Weapons on the map.** `WeaponPickup` is the same class as alone. `WeaponPickup.net` (`NetItems`, null outside net matches) is told of every change on the host and sends it; on a client (`is_shown_only()`) a pickup does nothing by itself:
its clock brings nothing back and removes nothing, and only the host's `ITEM` and `ITEM_GONE` do. Pads have the numbers 0.. in the order of their marker names, the same on every machine since all have the same map; dropped weapons count from 256.
Snapshots do not carry any of it. Joining costs one message per pickup, about 150 bytes on the arena.

- *Who gets it*: the host, first come, first served, in the order in which the questions arrive; its own player and its bots take theirs at once. As in Quake 3 (`Touch_Item`) and Half-Life 2 deathmatch (`DefaultTouch` is server code). It does not ask whether the one who asks is near enough: that is known best where they are moved.
- *A press of `use` acts on its tick* on a client too, as Quake 3 predicts pickups (`CG_TouchItem`): `WeaponHandler.take_on_trial` puts the weapon into the hands, the pickup hides, and ASK goes out in the same tick. On a no `undo` gives the old weapon back with its
  rounds, its reload and its readiness, and `weapon_refused` takes the notice off the HUD. No shot can come from a weapon that is taken back as long as the answer is faster than its `draw_time` (0.25 s and more). Until the answer nothing else can be taken. What is left in the
  old one's place appears with the answer. On a yes the rounds are those the host found in it.
- *Rounds* under the feet come with the answer, without a guess: nobody presses a key for them. One question at a time.
- *Retake delay*: the host refuses the one who left it for `retake_delay_sec`, their own machine does not offer it for that long after the news.
- *Death*: only the machine of the dead knows the rounds, so it sends DROPS, after an open question has been answered, or a weapon could lie there twice. The host takes one per life. Whether a katana falls is drawn from seat and life, alike on all machines, since the others hide it from the hand of the body.
- *Leaving*: whoever leaves alive leaves the weapon in their hands, unless everybody starts with one (Quake 3 does the same). A bot that makes room for a human leaves nothing.
- *What others see*: the weapon in hand comes with the states. TOOK_WEAPON brings its rounds, the sound, and what is not in the hands (`BotSquad` counts the rifles of people). That a hammer is spent they know from its last SHOCKWAVE, which says 0 charges; it stays on the back of the puppet.

**Health on the ground.** `HealthDrop.net` (`NetHealth`) does for it what `NetItems` does for weapons: drops on a client are pictures of the host's. Whoever is hurt and walks over one sees it taken and gets the health
on that tick (`ask_for`), and HEALTH_ASK goes out. The host gives it to the first who asks, is alive in that life and is hurt there; HEAL tells everybody, with the health after it, which is final. On a no the drop is back,
the health is what the host says, and `heal_refused` takes the notice off the HUD. Damage and healing are on the same channel, so everybody sees them in the host's order.

**The hammer.** The wielder's machine finds whom the wave reaches, on what it sees, as with a shot. `apply_knockback` on a puppet only emits `Game.knock_claimed`; `NetCombat` sends KNOCK. The host refuses it for team-mates, the protected and earlier lives, throws its own people itself and passes the
others on; there `apply_knockback` runs on the tick on which it arrives, before the character moves, so hold and fade are those of `movement.tres`. The damage is a CLAIM as for any hit. Everybody shows the wave at the wielder's moment (`ACTION`), so the thrown one flies up to `CLIENT_DELAY` before seeing it.
A fall into the sea is credited by the thrown one's machine, which knows whether the throw is over; DEATH then says `fell`, and the one who threw gets the hit marker that no DAMAGE has brought.

**Flow.** `App.net_role` is `&"host"`, `&"join"` or empty. The host's `launch_match` opens the port and starts a `NetSession`; REMATCH and RESTART do the same with the connection kept, and `Net.open_match` sends everybody a WELCOME, which
makes their `App` load the match. The client's character enters its own match at once; the host gives it a place as soon as it says LOADED (`_admit`), and the other clients see it with the `RESPAWN` that follows.
A net match never pauses the tree: the menu holds the input (`InputHold`), and whoever has it open can be hurt and killed like anybody. Cheats are refused, orders to bots among them. A player counts as gone after 5 to 10 s without an answer, 40 s while loading a map. ENet's own throttle, which drops unreliable packets for
seconds after a pause such as loading, is switched off (`_set_timeout`).

**Frame rate.** Every machine draws at its own rate, with its own settings; a net match changes neither vsync nor the frame limit of a window that is played in. Everything on the wire goes by the 64 Hz physics tick:
sending the own state and the snapshots, and moving the puppets. At 30 fps a machine still runs 64 ticks a second, two or three per picture, so it sends just as many states, in small bunches that the buffers
of the others even out; at 300 fps it sends no more than that, and the engine draws the puppets in between ticks like everything else.
Only while the window has no focus (`UserSettings.run_in_background`) is the wait for vsync lifted, since a covered window can wait for ever and would stop its ticks. Meanwhile it is limited to
the refresh rate of its screen (64 at least), or it would take the graphics card from the window in front. On focus the player's settings are back at once. With vsync off in the settings nothing is touched at all.

**Test.** `test_net.gd`, `test_net_combat.gd`, `test_net_items.gd` and `test_net_bots.gd` have the parts without a network, `test_net_internet.gd` addresses, names, the delay and hostile messages. `tools/heavy.sh python3 tools/net_test.py` (about 90 s, in real time, so not in the suite; a merge runs it) starts a host and clients without windows, played by
bots, on a random port, and compares where everybody was with where the others saw them. Then four machines fight, one of them with its pause menu open and one leaving, and must agree on every hit, health, death, score and the winner. Then two reach for every weapon on the map in the same moment, one throws the other with the hammer, and one comes late; all must agree on what lies where. Last a host with 15 bots and two friends, one of whom leaves, on both maps at once: 16 characters all the time, and again one story everywhere. `--keep` keeps logs and reports. At its end it runs `tools/lan_test.py`: two hosts and three who look for them, over the list. `tools/heavy.sh python3 tools/net_link_test.py` (not part of a merge) does it over a bad connection, made by the UDP proxy `tools/bad_net.py`, and prints how well others are seen, how long answers take and what each machine sends: `--all` for a table from 40 ms to 200 ms, `--friends` for the traffic with 1 and 7 friends, `--cut` for a line that goes dead. By hand, with a bot as the friend: `godot --headless --path . -- --autotest --join=127.0.0.1`.

User args: `--host`, `--no-announce`, `--join` (first match found) or `--join=ADDRESS[:PORT]` (IP or host name; IPv6 with a port as `[::1]:24680`), `--port=N`, `--discovery-port=N`, `--name=NAME`, `--team=cyan|amber`, `--net-stats`; they work with `--autotest`, `--map`, `--difficulty`, `--kill-limit`, `--time-limit`. For the host also `--no-bots` and `--bots`.

## Sandbox

`game/sandbox/`: a level without match rules, tools to set situations up, recipes that describe them, a developer console and a menu on top of it.
With the option off none of it exists in a normal match. With it on a match has the console and the menu, and the tools only after `cheats 1`.

**The switch** is the saved option Settings > DEVELOPER TOOLS (`UserSettings.developer_tools`, in `user://settings.cfg`, off by default). `DevTools.is_enabled()` is the only place that reads it. On: the main menu has SANDBOX, and `App.console` and `App.dev_ui` exist. A recipe can also be opened
directly, whatever the option says; that opens the sandbox and its console until it is left and never changes the option:

```
godot --path . -- --sandbox=hammer_ledge        # --sandbox alone: the empty map
godot --path . --resolution 1280x720 -- --autotest --sandbox=hammer_ledge --frames=150 --screenshot=docs/shots/x.png
```

An unknown or broken recipe opens the empty map, shows what is wrong on the screen and prints it. RESTART MATCH in the pause menu reads the file again.

| file | role |
|---|---|
| `dev_tools.gd` | the switch, and the recipe asked for by argument or link |
| `sandbox_session.gd` | `SandboxSession extends MatchSession`: no clock, limits, countdown or bots; respawns at once |
| `sandbox_tools.gd` | `SandboxTools`, the API. `SandboxTools.of(session)`; a `SandboxSession` has it as `tools` |
| `sandbox_bots.gd`, `sandbox_director.gd`, `sandbox_directives.gd` | `tools.bots`; the node that carries out the orders of one bot; the list of orders |
| `sandbox_cheats.gd`, `sandbox_clock.gd`, `sandbox_log.gd`, `sandbox_kit.gd` | `tools.cheats`, `tools.clock`, `tools.log`; what a character starts a life with |
| `sandbox_smg.gd` | `SandboxSmg`: the machine gun's old numbers, for comparison |
| `sandbox_recipe.gd`, `sandbox_snapshot.gd` | the file format and its checks; live state to recipe |
| `sandbox_map.*` | the map |
| `sandbox_notice.gd` | title and notes of the recipe (`tools.notice`): 10 s, then with Tab (the scoreboard action) or `notes` |
| `sandbox_freecam.gd` | `tools.freecam`: a detached camera |
| `overlays/` | `SandboxOverlays` and one script per overlay |
| `console/` | `DevConsole` (registry, executor, completion), `DevCommand`, `ConsoleCommands` |
| `ui/` | `DevUi` (keys, mouse, who has the input), `ConsoleScreen`, `DevMenu` and its `DevPanel`s, `InputHold` |

**Map.** Built from the tables at the top of `sandbox_map.gd` into one mesh with one material; -Z is down the lane. Markers: `start`, `lane_0`, `lane_5`, `lane_10`,
`lane_25`, `lane_50`, `lane_80` (metres from `lane_0`), `cover` (behind the 1.35 m wall), `cover_front`, `cover_160`, `cover_205` (in front of the 1.35, 1.6 and
2.05 m walls), `ramp_bottom`, `ramp_top`, `stairs_bottom`, `low_ceiling` (1.5 m), `open_floor`, `ledge`, `ledge_far` (the pit, deadly 4 m down), and the spawn and
cover points. On the arena the markers are those of its GLB (`spawn_t0_01`, `cover_05`, `pickup_01`, `lighthouse_top`), and `start` is `spawn_t0_01`; the rooftops add `spot_*`, the high places.

**API** (`SandboxTools`). A *place* is a marker name, `[x, y, z]`, a Vector3 or `"crosshair"`. What can fail returns an error text ("" = done), or null with the
reason in `last_error`.

- Player: `give_weapon(id)`, `set_loadout(weapons, hold)`, `refill_ammo()`, `set_health(v)`, `teleport(place)`, `reset_position()`, `respawn_at` ("death" = the last safe
  ground, "start" or a place), `cheats.god / infinite_ammo / infinite_stamina / noclip`. God mode takes hits, throws and reports as usual, but no health; the pit still kills.
- Bots: `bots.spawn(spec)` with the fields of a recipe's bot, `bots.remove(bot)`, `remove_all()`, `find(name)`, `get_all()`, `set_directives(bot, {...})`, `get_directives(bot)`, `set_god(bot, on)`.
  They return to their own spot after dying.
- World: `place_pickup(weapon, place, respawn_sec)` (0 = once), `place_health(tier, place)`, `remove_pickups()`, `clock.time_scale`, `clock.frozen`, `clock.step(ticks)`, `set_overlay(flag, on)`, signal `overlay_changed`.
- Overlay data: `log.damage_events`, `log.get_damage_taken(c)`, `log.last_shots`, `log.last_shockwave`, signals `damage_recorded`, `shockwave_recorded`, `cleared`.
- Free camera: `freecam.active`. It works in a frozen game (a paused tree) and at any time scale, moves only while the game has the mouse, and draws the player's body meanwhile.
  `get_look_origin()` / `get_look_direction()`, and so "crosshair", are then those of that camera.
- State: `apply(recipe)` (sandbox only, also changes the map), `to_recipe(id, title, notes)`, `find_place(place)`, `get_markers()`.

**Directives** are orders on top of the bot's brain, freely combined. `SandboxDirector` runs between brain and character and rewrites `intent`; a bot without orders has none, and a
brain with nothing left to decide is switched off.

| key | value |
|---|---|
| `dummy` | true: `move` still and `never_shoot`, unless those say otherwise |
| `move` | `brain`, `still`, `walk` (from `walk_from`, else its own spot, to `walk_to`; `sprint`), `strafe` (`strafe_width`, 4 m) |
| `vault` | true: jumps over low cover (up to a plain jump) in the way of its `walk`, and does not tire |
| `crouch`, `jump_every` | true; seconds |
| `never_shoot` | true: neither shoots nor swings, but for the timers |
| `fire_every`, `fire_at` | seconds; `player` (default) or a place. Endless ammo |
| `melee_every` | seconds |
| `attack` | whom the brain fights: `anyone`, `player` (it always knows where), `bots` (each other) |
| `only_weapon` | the only weapon it carries |
| `face` | `player` or a place |

Add one: a line in `TYPES` and `HELP` of `sandbox_directives.gd`, its effect in `SandboxDirector._physics_process`, a test. Recipes, console, completion and the BOTS tab of
the menu pick it up from there.

**Overlays.** `SandboxOverlays` makes the node of a flag when it is switched on and frees it when it is switched off; off costs nothing. Rule: nothing touches the crosshair.
Labels on the screen go through `SandboxOverlays.keep_clear`, and the hitbox outlines turn with the camera so that their lines run along the edge of a shape, never across it.

| flag | draws |
|---|---|
| `show_hitboxes` | the real shapes, through walls: head yellow, body white. The player's own only in the free camera or third person. Two shared line meshes, only transforms change |
| `show_reach` | on the ground: reach and arc of the melee weapon in hand (amber; to the near side of a body), the coming shockwave (cyan), the last one for 3 s (red) |
| `show_damage_numbers` | a number beside each hit (headshots yellow, with an H); over a `dummy` its last hit, total and count until `damage_reset` |
| `show_speed` | horizontal and vertical speed and stamina, above the stamina bar |
| `show_swings` | the last swing of the own melee weapon: when the blow came, when the next was ready, how far the lunge and the whole way went, kills. Counted in ticks |
| `show_distance` | metres to what a bullet would hit, its name, and whether it is the head |
| `show_roles` | over each bot its role, lane or vantage point and what it is doing; at each vantage point its name and who has it. Through walls, but never near the crosshair |

Add one: the flag in `SandboxRecipe.OVERLAYS` and `SECTIONS`, its word in `ConsoleCommands.OVERLAY_WORDS`, a Control or Node3D that takes the `SandboxTools`, and a line in `SandboxOverlays.CLASSES`.

**Recipes** are JSON: readable in a diff, writable by hand or by an agent without the engine, no resource ids or script paths. The
file name is the id. Everything is optional except `at` of bots and pickups and `weapon` of pickups. An unknown field, a wrong value or a marker that is not on the map is an error that names the
recipe and the field, and nothing is set up. The complete list of fields is `FIELDS` and `SECTIONS` in `sandbox_recipe.gd`. With everything in it:

```
{
	"title": "Example",
	"notes": ["What to try.", "What should happen."],
	"map": "sandbox",
	"player": {"at": "lane_0", "yaw": 0, "team": "cyan", "avatar": "male", "health": 100,
		"weapons": ["smg", "pistol", {"id": "hammer", "magazine": 2}], "hold": "hammer"},
	"cheats": {"god": false, "infinite_ammo": true, "infinite_stamina": false},
	"bots": [
		{"name": "Target", "at": "lane_10", "god": true, "directives": {"dummy": true, "crouch": true}},
		{"name": "Walker", "at": [4, 0, -20], "yaw": 90, "team": "amber", "avatar": "female", "weapon": "pistol", "difficulty": "hard",
			"health": 50, "directives": {"move": "walk", "walk_to": [-4, 0, -20], "never_shoot": true}}
	],
	"pickups": [{"weapon": "sniper", "at": "cover", "respawn_sec": 20}, {"weapon": "hammer", "at": [2, 0, -5]}],
	"world": {"time_scale": 1, "paused": false, "respawn": "death", "respawn_delay_sec": 0},
	"overlays": {"show_hitboxes": true, "show_reach": false, "show_damage_numbers": true, "show_speed": false, "show_distance": false, "show_roles": false, "show_swings": false},
	"commands": ["tp lane_5"]
}
```

`yaw` is in degrees, 0 looks down the lane, positive turns left; a bot without it faces the player. A bot's `weapon` replaces the one in its slot. A pickup without `respawn_sec` lies there once.
`weapons` may list several for a slot. `commands` are console lines, run last, for what the fields do not cover. `SandboxRecipe.save()` writes to `sandbox/recipes/` when run from the project
folder, to `user://sandbox/recipes/` in an export, and returns the path. Tests can use recipes: see `SandboxTestBase`.

To write one: set the situation up with the menu and save it on the RECIPES tab, or copy a file and edit it (START OVER reads it again). `notes`: one sentence a line, first what to do with which
key (written `{dodge}`, so that it names the player's own), then what should happen, in plain words and with the numbers to look for; at most three lines or so, since they have to end above the crosshair. Switch on the overlays that show it.
`test_shipped_recipes_set_up_what_they_say` and `test_notes_hide_and_return` check every file. In a file `"paused": true` runs 6 ticks first, so that everybody stands properly.

**Console** (`App.console`, a `DevConsole`). `execute(line) -> Result {ok, text}` runs a line, `complete(line)` lists what its last word can become, `complete_line(line)` completes it as far as
that is certain, `quote(word)` writes a word as it must be typed, signal `executed(line, result)` feeds the scrollback. `;` separates commands, double quotes hold words together. Commands marked C are cheats: free in the sandbox, refused in a match until `cheats 1`, which ends with the match;
`cheats 0` ends whatever was cheated. A name in *italics* is a variable: alone it prints its value.

| command | |
|---|---|
| `help [command]`, `directives`, `clear` | the commands; the orders for `bot_do`; empties the scrollback |
| *`cheats`* `0/1` | allows cheats in a match |
| `give <weapon>`, `ammo`, *`health`* `n` | C |
| `god [0/1]`, `noclip [0/1]` | C; without a value they switch over. No shooting in noclip |
| *`hammer`* `[recovery\|hit\|arc\|lunge\|reach\|tolerance\|all] [old\|new\|number]` (the shock hammer for everybody, against what it was before #100; back to the file with the match) | C |
| *`infinite_ammo`* `0/1`, *`infinite_stamina`* `0/1` | C |
| `smg_old [0/1]` | C; the machine gun of everybody with its falloff and aimed spread from before ticket #99, or today's (`SandboxSmg`); without a value it switches over |
| `tp <place>`, `reset` | C; a place is a marker, `x y z` or `crosshair` |
| `bot_add [team] [weapon] [difficulty] [avatar] [at <place>]` | C; any order, by default an enemy at the crosshair |
| `bot_dummy [place]`, `bot_kick <name/all>`, `bot_list` | C, but for the list |
| `bot_do <name/all> <directive...>` | C; `still`, `walk lane_0 lane_10`, `strafe`, `crouch`, `jump_every=2`, `melee`, `attack=player`; adds to earlier orders, `key=off` drops one, `clear` all. A place `crosshair` means where it is now |
| `bot_god <name/all> [0/1]` | C; hits cost it no health |
| `pickup <weapon> [place]`, `pad <weapon> <respawn_sec> [place]`, `pickup_clear` | C |
| `lay_health <small/medium/large> [place]` | C; stays until somebody hurt takes it |
| `drop_health [usual/off/always/small/medium/large]` | C; what the killed leave: by the odds, nothing, always something, or always that size |
| `score <me/name/all> [kills deaths]` | C; shows or sets them, and shows the odds of the health they leave |
| *`timescale`* `x`, `pause [0/1]`, `step [ticks]` | C |
| `net_stats` | in a net match: ping and how smoothly the others' states arrive; no cheat |
| *`perf`* `0..3`, *`fps`* `0/1` | timing on screen; the FPS counter; no cheat |
| `perf_level [name] [0/1]` | measures more closely (`Perf.Switch`); alone it lists the levels; no cheat |
| `perf_tour [list] [long] [6s] [name ...]` | what each thing costs, by leaving it out (`PerfTour`); ends the match; not in a net match; no cheat |
| `perf_switch [name] [0/1]` | what was done for speed and might show, one by one (`PerfSwitches`); alone it lists them; no cheat |
| `third_person [0/1]` | the view over the shoulder, like P; no cheat |
| `freecam [0/1]` | C; the movement keys fly, Space up, Ctrl down, Shift faster |
| `show <hitboxes/reach/damage/speed/distance/roles> [0/1]`, `damage_reset` | C |
| *`respawn_delay`* `sec`, `respawn_at [death/start/place]` | C |
| `map <sandbox/arena/rooftops>`, `recipe_list`, `recipe_load <id>` | open the sandbox |
| `recipe_save <id> [title] [note...]` | C, sandbox only; overwrites. Every further quoted text is a line of the notes |
| `notes [0/1]` | C; shows or hides the notes |

Add a command: `add` or `add_variable` in the fitting `_add_*` of `console_commands.gd`, with its arguments (`DevCommand.Arg`, with a function for the choices), help and flags. That is all:
the menu shows it under MORE on the tab of that section (`DevCommand.section`), a bool as a switch, choices as dropdowns, everything else as text fields. A switch that is no variable needs `state`,
a function that tells its present value. For a better place on the tab, add a `button`, `toggle`, `choice` or `slider` to `_build` of that panel; that takes it out of MORE.

**On the screen** (`App.dev_ui`, a child of the console, layer 20). Two input actions, `dev_console` (the key left of 1) and `dev_menu` (G), that only `DevUi` listens to. `open(DevUi.CONSOLE / DevUi.MENU)`,
`close()`; one at a time. While one is open the mouse is free, `controller.input_enabled` is false and the game runs on (also without focus); closing gives both back, unless a menu, the
countdown, the end of the match or the free camera says otherwise. `InputHold` does the counting: `hold(controller, reason)`, `release(controller, reason)`. Every other place that wants the mouse for the
game calls `App.take_mouse()`.

- `ConsoleScreen` shows every line that goes through `execute`, whoever ran it: typed, from the menu, from a recipe.
- `DevMenu` holds no logic. Its controls run console lines and read back `DevCommand.state` four times a second. Lists come from the arguments of the commands (`words_of("give")`), orders for
  bots from `SandboxDirectives`. Holding the right mouse button beside it turns the view, to aim the crosshair for whatever is to be put there.
- Scripted runs: `--dev-ui=console|player|bots|pickups|world|recipes` opens one, `--exec="give sniper; show speed 1"` runs lines first.

**Hooks outside the folder**: `App` (menu action, start, console and screen lifetime, `take_mouse`), the entry in `PauseMenu`, `MatchSession.spawn_at / adopt_bot / forget_character`, `Character.invulnerable`, the option and the menu entry.

## Bots

`game/bots/`. `BotBrain` (child of a Character, `difficulty` set before adding) owns the helpers and runs a
utility selector: at every decision the `BotBehaviour` with the highest `score()` wins, and its `tick()` steers each physics tick.

- **When a bot thinks.** Aiming, steering, pressing keys and shooting run in every tick; looking about every 0.11 s (`sense_interval`); decisions (`_think`) every 0.2 s (`think_interval`). A target that dies or
  goes out of sight makes it think in the same tick. With the switch `bots_think_when_due` (off) behaviours that say `is_calm()` decide every 0.4 s (`calm_think_interval`), and whatever happens to a bot calls
  `BotBrain.think_soon()`: an enemy noticed or heard, a hit, the goal reached or out of reach. A new kind of event has to call it too, or calm bots notice it up to 0.4 s late.
- **Turns** (`BotTurns`, one in `BotWorld`). At most 2 decisions per tick, and one dear search: a place to go to, cover, a jump over cover (24 hull tries per tick, so measuring a long line takes several ticks), a review of a squad. Whoever finds no
  room waits for the next tick, first come, first served. Only the answer to an enemy who has been noticed or lost waits for nobody (`BotBrain.react`), so reactions do not depend on how much the others think. It counts thoughts and not time, so a seeded match stays the same on every machine. Ask `brain.may_search()` before a new dear search and
  return if it says no: the brain decides again when it is its turn. Do not have a refused bot ask again only at its next ordinary decision: it loses its place in the queue, and with many waiting nobody gets anywhere.
- Switches: `bots_take_turns` (on), `bots_think_when_due` and `bots_share_sight` (off). `tools/bot_compare.gd` plays sets of seeded matches and compares how bots do in them: kills, hits, reactions, roles, weapons, stuck and still time.

| behaviour | score | when |
|---|---|---|
| `BotRoam` | 1 | default: holds its own half of its lane, now and then pushes into contested ground (`push_chance`). A CLOSE bot goes round by an outer lane when it is its turn |
| `BotPerch` | 1.2 | a LONG bot: takes a vantage point, watches, shoots from there, moves on |
| `BotGrab` | 1.5 | a weapon lies near that is better than its own, or has rounds it needs, and no teammate is on the way: go and take it |
| `BotHunt` | 2 | an enemy was seen or heard but is out of view: hold the angle, go there, search |
| `BotFight` | 3 | a noticed enemy is in view: strafe at the preferred range, or charge with the katana or the hammer; back off from an enemy with a hammer |
| `BotCover` | 4 | badly hurt or reloading under threat: run to a point that blocks the threat's line of sight |

- **Roles** (`BotRole`, given out by `BotSquad`, one per team in `BotWorld.squads`). One for each life, in every difficulty:

  | role | share | what it does |
  |---|---|---|
  | MID | the rest | holds a lane from cover, as described above |
  | LONG | `long_share` | fetches a volt rifle or sniper rifle from up to `role_pickup_range`, then goes from vantage point to vantage point. Without such a weapon it uses points farther back |
  | CLOSE | `close_share` | goes for the hammer; round by an outer lane to the enemy's side and in from there, lies in wait at some points, passes by enemies beyond `flank_ignore_range`, holds its fire at close ones who look elsewhere (`stalk_chance`), draws the blade from farther off |

  The squad looks 0.3 s after a spawn and every `squad_review_sec`. Free places go to the bots that have just spawned, by `BotPersonality.get_fit`. Whoever picks up the weapon of a role takes the role, up to
  one more than its share; without the weapon the extra one goes back to MID. On a map without any rifle nobody is LONG. In a net match people count in shares and lanes (see Networking), a player alone against bots does not. A bot in a team of one or two is MID. Weapons on the own side of `hold_line` that a teammate needs for its role are left to it (`is_spoken_for`).
- Lanes: a MID bot takes the lane with the fewest teammates, less what the enemies seen there call for; one at a time moves over when they are uneven. CLOSE bots alternate between the two outer lanes.
- Pace: only one bot per role and team at a time goes past `hold_line` (round the flank, or for a weapon in the middle), and the next one `raid_interval_sec` later. Holders let go of enemies who are back behind that line.
- **Vantage points** (`BotVantages`): the `vantage_point` markers, -Z = the view. One bot per team and point; after use or a death there the team stays away for `vantage_rest_sec`. A point that looks towards a team's own side is
  not for that team. A bot picks one that is near, high, unused lately, not beyond `vantage_depth`, with enemies seen in its view and none beside it. It leaves when shot at by somebody it does not see (after `relocate_sec` of the skill), when an
  enemy comes within `vantage_flank_range`, when hurt, after `vantage_idle_sec` without a target, and after `vantage_hold_min_sec` to `vantage_hold_max_sec` by its patience. It shifts and strafes on the point, so it can be seen.
- Difficulty scales `relocate_sec` and `stalk_chance` besides aim and reaction, not whether there are roles. `show roles 1` in the console shows role, lane and vantage point of every bot.
- Cost: roles and points only compare numbers, a few times a second; no ray and no navmesh query besides the usual path to the chosen point. The brains of 16 bots take as long as before, about 0.55 ms a tick.
- Helpers: `BotSenses` (view cone, line of sight, hearing; the only source of enemy knowledge), `BotAim`, `BotGun`,
  `BotNav` (NavigationAgent3D, separation, stuck recovery). `BotWorld` is shared by all bots: `cover_point` markers sorted
  into three lanes between the team spawns, claims, sightings. Maps with fewer than 16 cover points get random navmesh points.
- Numbers: `game/bots/bot_tuning.tres` (easy / normal / hard, plus shared values), documented in `bot_skill.gd` and
  `bot_tuning.gd`. `BotPersonality` varies each bot, seeded from its display name or `seed_value`.
- Weapons on the ground: bots take rounds by walking over them, and go out of their way only below `restock_below`. They swap, by `intent.use`, a
  default weapon for one that is not in the loadout, or an empty one for any with rounds (a spent hammer not for a katana, see below); never a rifle with rounds for a machine gun.
  Each time a pad fills up a bot decides once whether it cares (`pickup_interest`), then goes from within `pickup_range`, or
  `dropped_pickup_range` for a dropped one. `BotWorld` claims allow one bot per team.
- Health on the ground (`BotHeal`): with less than `heal_below` (0.7) of its health, nobody to fight and no hit for 2 s, a bot fetches the nearest drop within `heal_range` (12 m). One bot per team, by the same claims as
  weapons. It takes it by walking over it, as people do. With no drop on the map this is one look at an empty list per decision.
- Scoped weapon: used beyond `scope_min_range`, put away under `scope_give_up_range`; the bot backs off inside `scope_preferred_range`. Single
  shots after `scope_settle_sec` of aiming, `scope_pause_sec` apart, with the usual reaction and aim error times `scope_error_scale`.
- Volt rifle (`bots_aim`): used beyond `rifle_min_range`, put away under `rifle_give_up_range`, from around `rifle_preferred_range`. Single aimed shots like
  with a scope, with `rifle_settle_sec`, `rifle_pause_sec` and `rifle_error_scale`. The bot breaks off loading once `rifle_enough_rounds` (4, two cells) are in, or with any for an enemy nearer than `near_range`.
- Machine gun: from the hip, in bursts of `burst_near_sec` up to `near_range` (9 m) down to `burst_far_sec` from `far_range` (24 m) on, with `burst_pause_sec` between them (shorter when near). The
  scales of the sights do not touch it; its falloff does. Closer than `advance_range` a bot goes on to its `preferred_range`.
- Shotgun (any weapon with `pellets`): a bot that carries one with shells comes to `shotgun_preferred_range`, from however far off, almost straight and without standing still on the way, and draws it within `shotgun_range`; beyond `shotgun_give_up_range` it puts it away and does not fire it. The katana stays in while there are shells. From the hip, once the aim is right, also in
  the middle of loading. It is for no role: any bot takes it from a pad as `pickup_interest` has it, but a LONG one, who waits for a rifle.
- Sidearm from the map (any that is not in the loadout): comes before the machine gun for enemies between `sidearm_min_range` and `sidearm_max_range`, until its magazine is
  empty or the enemy is nearer than `sidearm_give_up_range`; out of a fight it is reloaded first. Shots are never closer together than its `fire_interval`. Aim error and
  `head_aim_chance` are those of every gun: about 3 % of the shots are head hits, as with the default pistol.
- Without a melee weapon, or with a spent one, bots fight with their guns. Out of a fight they take one that is in reach (`BotGun.pick_up_blade`), but make no detour for a katana.
- Hammer: drawn with the chance `hammer_use`, for an enemy within `hammer_range` or one within `hammer_ambush_range` who looks elsewhere. The bot runs in and swings when both will be
  in reach at the hit, or when a swing would be a lunge at its target, by the rule for everybody (`find_lunge_target`; asked only when that is near and roughly in front). After `hammer_patience_sec` the shockwave will do, then the guns are back. Enemies holding one are kept
  (`shockwave_ahead` + `shockwave_radius` + `hammer_fear_margin`) x `hammer_caution` away, so that follows the weapon's data. Thrown bots plan a new path once they land; they press on towards their goal in the air, which the motor overrules. They hear the impact like a gunshot.
- Stamina: roaming and hunting use `brain.sprint_to_travel()`, which stops at `stamina_reserve` (0.4) and resumes at `stamina_resume`
  (0.9), so there is something left to reach cover or charge. Those two set `brain.sprint` directly and may run dry.
- Jumping over cover (`BotVault`, owned by `BotNav`): the navmesh leads round cover and knows no jumps. While a bot follows a path, five times a second
  it compares the path ahead with the straight line to points on it, up to `vault_range` (12 m) away. If the line saves `vault_min_saving` (0.6 m) and crosses one
  obstacle no higher than `jump_height` - `vault_margin` (1.45 m), the bot runs along the line, jumps and plans a new path behind it. All of it is
  measured with the hull against the world layer, so it needs nothing from the map: there must be a run-up, headroom, navmesh behind the obstacle and
  ground as far as a sprint jump carries, at most 1 m lower. `BotSkill.vault_use` is the chance of taking such a jump (easy 0.15, normal 0.6, hard 1).
  Only bots on the way somewhere do it, never those that hold a position. They do not crouch-jump.
- Edges: `BotNav.keep_ashore` has the last word on every step, on maps with a `KillZone.drop_level` (the sea of the arena, the street below the rooftops). It looks where the bot is about
  to be (0.22 s ahead, or where a jump comes down) and, with no ground above that level, turns it back or along the edge. A run-up to a jump over cover that strays towards an edge is given up. Not while the bot
  flies from somebody's throw or rolls (`BotBrain.roll` checks the navmesh). A bot that a throw left on a boat jumps back to the pier. `BotGround`, a chart of the ground in half-metre squares, made once per match on a worker thread, begun while the match loads, from the navmesh and from the faces of the map that a ray from above meets, answers nearly everywhere; only at edges it takes a ray or two, and where there is floor for 3.5 m all around, the bot looks only every 0.1 s. Players are never held back.
- Add a behaviour: extend `BotBehaviour`, override `get_label`, `score`, `think` (a few times per second) and `tick`
  (write `brain.move`, `sprint`, `crouch`, call `brain.aim` / `gun` / `nav`), and list it in `BotBrain._set_up`.
- Debug: user arg `--bot-debug` prints state changes and shows state labels and paths.
- Balance: `godot --headless --path . --fixed-fps 64 res://game/bots/debug/bot_sim.tscn -- --minutes=3 [--per-team=8]
  [--difficulty=0|1|2] [--team1=0|1|2] [--map=res://...]` plays a bots-only match and prints kills, brain cost, time spent sprinting and exhausted, jumps over cover, shots, hits and kills per weapon, idle and stuck spots, and how the map is used (`BotCensus`: squares visited, crowding, time on high ground, in the middle and on vantage points, kill ranges, pads, kills and deaths per role).
  `--seed=N` makes a run repeatable, `--proxy` lets the first bot play like an average person, and
  `--set=normal.push_chance:0.09,chase_range:15` tries tuning values without editing files.
- "STILL" leaves out bots that hold a vantage point; those have a line of their own.
- Pace is set mainly by `raid_interval_sec`, `push_chance`, `hold_depth_*`, `chase_range` and `advance_range`, and by `respawn_delay_sec` in `MatchConfig`.
  Normal, bots only: 17 to 19 kills a minute in total since there are roles, 50 kills in 5 to 6 minutes (before: 11 to 12, and 7 to 9 minutes).
