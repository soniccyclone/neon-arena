# Avatars

`avatar_male.glb`, `avatar_female.glb`: 63-bone skeleton, meshes `SM_<Name>_Body/_Arms/_Head`, and
animations with the same names, lengths and tracked bones on both.
Source: `neon-arena-blender/scenes/avatars.py` (meshes, skeleton, weights) then `scenes/avatar_anims.py`
(animations; rewrites both GLBs). Both run headless: `blender -b --python scenes/<script>.py`.

| triangles | Body | Arms | Head | total |
|---|---|---|---|---|
| male | 1,480 | 1,154 | 318 | 2,952 |
| female | 1,470 | 1,154 | 320 | 2,944 |

- `_Arms` serves both third person and the first-person hands, so its fingers are still separate.
- `COLOR_0` is baked ambient occlusion (linear, white = unoccluded, floor 0.35; glow surfaces are pure
  white). Multiply it into the lit colour of `M_Suit`, `M_Armor` and `M_Visor`.
- Normals are smooth around the limbs and hard only at plate edges, for per-vertex lighting.

## Skeleton facts

- **Faces +Z after import** (Godot forward is -Z): put the model under a node rotated 180° about Y.
- Origin on the floor between the feet, 1 unit = 1 m. Male eye height 1.70, female 1.58.
- Rest pose is a T-pose. There is no rest/T-pose animation. `root` never moves; nothing has root motion.
- Node path `SK_Male/Skeleton3D` (or `SK_Female/Skeleton3D`), `AnimationPlayer` beside `SK_*`.
- `camera_socket` (child of `head`) is the eye point. `weapon_r` / `weapon_l` are in the palms; see
  `../weapons/README.md` for the attach transform.
- The animations key 33 bones (23 in the upper-body ones). `*_02` and `*_03` finger bones have no tracks:
  in third person the first joint closes the whole finger, like a mitten. First-person code poses all three.
- `ik_*` bones are not animated and stay at their rest position. Do not read hand positions from them.
- Glow material: `M_Glow_Cyan` (male), `M_Glow_Amber` (female). Match on the prefix `M_Glow`.

## Animations (30 fps)

| name | length s | loop | bones | use |
|---|---|---|---|---|
| `idle` | 2.000 | yes | full | standing, rifle hold |
| `run` | 0.667 | yes | full | forward; feet match the ground at 2.9 m/s |
| `sprint` | 0.667 | yes | full | all-out, a pistol in the right hand, arms pumping; feet match the ground at 6.33 m/s (the game plays it 1.5 times as fast at 9.5 m/s); hips lean forward 12°. Same length and first foot as `run`, to blend in step |
| `sprint_rifle` | 0.667 | yes | full | the legs and lean of `sprint`, both hands on the rifle: port arms, across the chest, muzzle up to the left |
| `sprint_melee` | 0.667 | yes | full | the same with the katana: both hands, blade up outside the right shoulder |
| `sprint_hammer` | 0.667 | yes | full | the same with the hammer: both hands, head up outside the right shoulder |
| `run_back` | 0.667 | yes | full | backpedal; 2.0 m/s |
| `strafe_left` / `strafe_right` | 0.600 | yes | full | the character's own left / right; 1.8 m/s |
| `crouch_idle` | 2.000 | yes | full | kneeling, right knee low, helmet top about 1.20 m (male), 4-5 cm more under the upright holds; must stay under the 1.25 m crouch hull |
| `crouch_walk` | 0.933 | yes | full | forward; 0.95 m/s |
| `slide` | 0.667 | yes | full | crouch slide, left leg in front; hips lean back 14°, so bend the spine forward by that when a hold is layered over it |
| `roll` | 0.500 | no | full | dodge: one forward roll over the right shoulder, in place; starts and ends in the crouch pose. Played backwards it is a roll to the rear |
| `jump` | 0.667 | yes | full | airborne hold, feet tucked (no take-off or landing) |
| `hold_rifle` | 2.000 | yes | upper | smg |
| `hold_pistol` | 2.000 | yes | upper | pistol, two hands |
| `hold_melee` | 2.000 | yes | upper | katana guard, two hands |
| `fire_rifle` | 0.133 | no | upper | starts and ends on `hold_rifle` frame 0 |
| `fire_pistol` | 0.200 | no | upper | starts and ends on `hold_pistol` frame 0 |
| `melee_swing` | 0.467 | no | upper | starts and ends on `hold_melee`; wide cut from over the right shoulder (0.07 s) across the front (0.10 s, when the hit lands) to the left hip (0.20-0.27 s) |
| `hold_hammer` | 2.000 | yes | upper | hammer, two hands: head up outside the right shoulder, left hand low |
| `hammer_swing` | 0.900 | no | upper | starts and ends on `hold_hammer`; overhead smash: lift until the head hangs behind the helmet (0.23-0.30 s), upright at 0.33 s, on the ground in front at 0.40 s (when the hit lands), stays there until 0.57 s, then back up |
| `reload` | 1.500 | no | upper | authored on the smg; left hand on the magazine at 0.33 s and 1.13 s |
| `death_back` | 1.000 | no | full | falls away from its facing direction, ends face up |
| `death_forward` | 1.000 | no | full | drops to the knees, ends face down |

At the impact of `hammer_swing` the striking face is 0.87 m (male) or 0.83 m (female) in front of the origin and its
lowest edge within about 5 cm of the floor. That is for standing: the clip cannot move the pelvis, so over a crouch or
a slide the head goes into the ground.

Ground speeds are for the male; multiply by 0.93 for the female. For faster movement raise the
playback speed (`speed_scale = velocity / ground speed`); above about 1.7x some foot sliding looks
better than faster legs.

## Two things to do after import

1. **Loop flags**: glTF cannot store them, so every animation imports with looping off.
2. **Leg tracks**: the upper-body animations have no pelvis or leg channels in the GLB, but Godot's
   importer adds one-key rest-pose tracks for them. Played over a locomotion clip they would freeze
   the legs. Either use a bone filter on the `AnimationNodeBlend2` / `OneShot`, or strip them:

```gdscript
const LOOPS: Array[String] = ["idle", "run", "sprint", "sprint_rifle", "sprint_melee", "sprint_hammer", "run_back", "strafe_left", "strafe_right", "crouch_idle",
	"crouch_walk", "slide", "jump", "hold_rifle", "hold_pistol", "hold_melee",
	"hold_hammer"]
const UPPER: Array[String] = ["hold_rifle", "hold_pistol", "hold_melee", "fire_rifle", "fire_pistol",
	"melee_swing", "hold_hammer", "hammer_swing", "reload"]
const LEGS: Array[String] = ["pelvis", "thigh", "calf", "foot", "ball"]

static func prepare(ap: AnimationPlayer) -> void:
	for n: String in LOOPS:
		ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	for n: String in UPPER:
		var a: Animation = ap.get_animation(n)
		for i: int in range(a.get_track_count() - 1, -1, -1):
			var bone: String = a.track_get_path(i).get_concatenated_subnames()
			if LEGS.any(func(p: String) -> bool: return bone.begins_with(p)):
				a.remove_track(i)
```

The upper-body set is `spine_01..03`, `neck_01`, `head`, and clavicle / arm / hand / first finger-joint
bones of both sides. Aim pitch: rotate `spine_01..03` after the animation is applied. The holds twist the
spine (28° for the rifle), so rotate about the character's sideways axis in skeleton space, not the
bone's local X. Holds aim level; under `run` the pelvis moves the barrel by a few degrees.
