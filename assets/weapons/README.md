# Weapons

Source: `neon-arena-blender/scenes/weapons.py` (run `blender -b --python scenes/weapons.py`).

| file | size (length x height x width, m) | triangles | empty | empty position in Godot |
|---|---|---|---|---|
| `smg.glb` | 0.55 x 0.28 x 0.044 | 1044 | `muzzle` | (0, 0.078, 0.330) |
| `pistol.glb` | 0.20 x 0.16 x 0.031 | 488 | `muzzle` | (0, 0.058, 0.158) |
| `katana.glb` | 1.01 x 0.09 x 0.074 | 1250 | `tip` | (0, 0.042, 0.785) |

- Origin = centre of the right-hand grip. After import the barrel/blade points along **+Z**, up is +Y
  (the same facing as the avatars). The katana's cutting edge faces -Y. For a first-person view model
  under a camera (which looks along -Z), rotate the weapon 180° about Y.
- Node layout: `<scene root>/<weapon mesh>/<empty>`, so find the empty with `find_child("muzzle", true, false)`.
- Left-hand grip points: smg foregrip (0, -0.004, 0.211), katana hilt (0, 0, -0.145).
- Materials: `M_Armor_Weapon`, `M_Grip_Weapon`, `M_Glow_Weapon` (emissive, meant to be recoloured).
- The smg magazine is part of the single mesh; it does not come off.

## Attaching to an avatar

Add a `BoneAttachment3D` for bone `weapon_r`, put the weapon scene under it, and set its local transform
(position is zero for all three, same for both avatars):

```gdscript
# smg, pistol: rotation_degrees = (0, 90, 0)
const ATTACH_GUN := Transform3D(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3.ZERO)
# katana: rotation_degrees = (-70, 90, 0)
const ATTACH_KATANA := Transform3D(Vector3(0, 0, -1), Vector3(-0.939693, 0.342020, 0), Vector3(0.342020, 0.939693, 0), Vector3.ZERO)
```

Checked in Godot 4.7.1: with these, the gun's +Z is the character's forward and +Y is up in
`idle`, `hold_rifle` and `hold_pistol`; the katana points up and forward in `hold_melee`.
Do not use identity: the bone's own axes follow the T-pose, not the grip.
