# Weapons

Source: `neon-arena-blender/scenes/weapons.py` (run `blender -b --python scenes/weapons.py`).

| file | size (length x height x width, m) | triangles | empty | empty position in Godot |
|---|---|---|---|---|
| `smg.glb` | 0.55 x 0.28 x 0.044 | 1104 | `muzzle` | (0, 0.078, 0.330) |
| `pistol.glb` | 0.20 x 0.17 x 0.036 | 560 | `muzzle` | (0, 0.058, 0.158) |
| `katana.glb` | 1.01 x 0.09 x 0.074 | 1250 | `tip` | (0, 0.042, 0.785) |
| `sniper.glb` | 1.15 x 0.27 x 0.077 | 1296 | `muzzle` | (0, 0.074, 0.875) |
| `heavy_pistol.glb` | 0.30 x 0.20 x 0.044 | 820 | `muzzle` | (0, 0.059, 0.228) |
| `hammer.glb` | 1.16 x 0.38 x 0.22 | 1108 | `tip` | (0, -0.190, 0.620) |
| `volt_rifle.glb` | 0.97 x 0.23 x 0.10 | 1376 | `muzzle` | (0, 0.074, 0.735) |
| `shotgun.glb` | 0.81 x 0.23 x 0.083 | 1040, pump 184, shells 6 x 108 | `muzzle` | (0, 0.084, 0.564) |

- Origin = centre of the right-hand grip. After import the barrel/blade points along **+Z**, up is +Y
  (the same facing as the avatars). The katana's cutting edge and the hammer's striking face look along -Y. For a first-person view model
  under a camera (which looks along -Z), rotate the weapon 180° about Y.
- Node layout: `<scene root>/<weapon mesh>/<empty>`, so find the empty with `find_child("muzzle", true, false)`.
- Left-hand grip points: smg foregrip (0, -0.004, 0.211), katana hilt (0, 0, -0.145), hammer haft (0, 0, -0.280),
  sniper fore-end keel (0, -0.004, 0.211), the same place as on the smg so that `hold_rifle` fits both.
- Materials: `M_Armor_Weapon`, `M_Grip_Weapon`, `M_Glow_Weapon` (emissive, meant to be recoloured).
- The grip of the heavy pistol sits where the pistol's does, so `hold_pistol` and its reload fit both.
- The smg and sniper magazines are part of the single mesh; they do not come off.

## Iron sights

The game cuts nothing out of a model, so the sights are open by their shape: two posts joined by a base that starts inside the gun, their tops below
the line of sight, and a front blade in one piece from inside the gun to its lit tip, 2.8 mm wide. Heights in metres, `SMG_SIGHT_Z` and so on in the script; the
same numbers stand in `sight_rear` and `sight_front` of the `WeaponDef`.

| gun | line of sight | tops of the rear posts | free space between them |
|---|---|---|---|
| smg | 0.143 | 0.1385 | 24 mm |
| pistol | 0.095 | 0.090 | 27 mm |
| heavy_pistol | 0.108 | 0.103 | 28 mm |
| volt_rifle | 0.160 | 0.154 | 22 mm |
| shotgun | 0.158 | 0.1525 | 26 mm |

The slides of both pistols fall away towards the muzzle, or their front ends would stand in the picture.

## Sniper scope

The scope is a real open tube (no lenses) along Z, straight above the bore. Points in the model's own space, like
the table above (barrel +Z); a `WeaponDef` uses weapon space (barrel -Z), so negate X and Z there.

| point | position | inner radius |
|---|---|---|
| eyepiece centre (rear opening) | (0, 0.164, -0.050) | 0.0215 |
| narrowest part of the tube | (0, 0.164, 0.130) | 0.020 |
| objective centre (front opening) | (0, 0.164, 0.210) | 0.0305 |

- The outside is 0.0275 in radius at the eyepiece and 0.034 at the objective. The tube has 12 sides, so the clear
  radius is 3 % less than listed.
- With the eye on the axis 0.07 behind the eyepiece the hole shows about 4.5 degrees to each side, and no part of
  the rifle is in it: the muzzle brake stays just below. Further back the hole is smaller.
- The magazine is centred on (0, 0, 0.125) and ends at y = -0.036. The bolt handle is on the right (-X here), the
  side turret on the left. The butt ends at z = -0.274.

## Volt rifle

Points in the model's own space (negate X and Z for a `WeaponDef`):

| point | position |
|---|---|
| left-hand grip (foregrip) | (0, -0.004, 0.211), as on the smg |
| rear notch, top (two posts, 22 mm of free space between them, 6 mm below the line of sight) | (0, 0.154, -0.020) |
| front post, top (line of sight) | (0, 0.160, 0.400) |
| side handle, node `bolt` | (-0.036, 0.082, -0.010); does not move in the game. Its knob does not glow, or it would look like a loose cell |
| power cells, nodes `cell_1` to `cell_5` | (0.054, 0.086, 0.082 + 0.053 x (n - 1)), leaning 32 degrees out |

- The front blade is one piece, 2.8 mm wide at its lit tip.
- The cells stand in an open rack on the left and are meshes of their own (164 triangles each, one shared mesh), so that the game can dim, hide and throw them. `cell_1` is nearest to the shooter
  and the last one to be fired. In the game each is good for two shots. Constants `CELL_*` in the script; `CellRack` in the game finds them by name.

## Shotgun

Two fat tubes one above the other, a deep pump and a heavy stock. Points in the model's own space (negate X and Z for a `WeaponDef`):

| point | position |
|---|---|
| left-hand grip, middle of the node `pump` | (0, -0.004, 0.232) and (0, 0.027, 0.232). The game slides it back 0.06 along Z after a shot |
| rear notch, top | (0, 0.1525, -0.021) |
| front blade, top (line of sight) | (0, 0.158, 0.414) |
| shells, nodes `shell_1` to `shell_6` | (0.0395, 0.070, -0.058 + 0.0275 x (n - 1)), upright in a rack on the left |

- The shells are the magazine: lit while loaded, one leaves with every shot, `shell_6` first. One shared mesh, as with the cells of the volt rifle.

## Hammer

A two-handed energy maul: the haft runs along Z, the head lies across it along Y with the same lit emitter on both
ends. Points in the model's own space (negate X and Z for a `WeaponDef`):

| point | position |
|---|---|
| right-hand grip | (0, 0, 0); wrapped from z = -0.065 to 0.075 |
| left-hand grip | (0, 0, -0.280); wrapped from z = -0.345 to -0.215 |
| centre of the striking face (`tip`) | (0, -0.190, 0.620) |
| centre of the head | (0, 0, 0.620) |
| end of the haft | (0, 0, -0.420) |

- The head is 0.38 along Y (face to face), 0.25 along Z and 0.22 wide.

## Attaching to an avatar

Add a `BoneAttachment3D` for bone `weapon_r`, put the weapon scene under it, and set its local transform
(position is zero for all of them, same for both avatars):

```gdscript
# smg, pistol, heavy_pistol, sniper, volt_rifle, shotgun: rotation_degrees = (0, 90, 0)
const ATTACH_GUN := Transform3D(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3.ZERO)
# katana, hammer: rotation_degrees = (-70, 90, 0)
const ATTACH_KATANA := Transform3D(Vector3(0, 0, -1), Vector3(-0.939693, 0.342020, 0), Vector3(0.342020, 0.939693, 0), Vector3.ZERO)
```

Checked in Godot 4.7.1: with these, the gun's +Z is the character's forward and +Y is up in
`idle`, `hold_rifle` and `hold_pistol`; the katana points up and forward in `hold_melee`;
the hammer's head is up outside the right shoulder in `hold_hammer`.
Do not use identity: the bone's own axes follow the T-pose, not the grip.
