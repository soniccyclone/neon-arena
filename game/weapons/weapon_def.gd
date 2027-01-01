class_name WeaponDef
extends Resource
## Data for one weapon. Add a weapon: new .tres in `defs/`, then list it in a LoadoutDef.

enum Kind { HITSCAN, MELEE }
## A character carries one weapon in each; taking another one for the same slot replaces it.
enum Slot { PRIMARY = 1, SECONDARY = 2, MELEE = 3 }

## Clear space between the centre of the screen and the front post below it, as a share of the distance from
## the eye: 1.6 pixels in a picture 720 high.
const SIGHT_GAP: float = 0.0022

@export var id: StringName = &""
@export var display_name: String = ""
## 1 = primary, 2 = secondary, 3 = melee. Also the number key. `slot_order` sorts a loadout with several in one slot.
@export var slot: Slot = Slot.PRIMARY
@export var slot_order: int = 0
@export var kind: Kind = Kind.HITSCAN

@export_group("Damage")
@export var damage: float = 10.0
@export var headshot_multiplier: float = 2.0
@export var max_range: float = 200.0
## Full damage up to `falloff_start`, scaling down to `falloff_min` (fraction) at `falloff_end`.
@export var falloff_start: float = 30.0
@export var falloff_end: float = 80.0
@export_range(0.0, 1.0) var falloff_min: float = 1.0

@export_group("Pellets")
## More than 1: a shot is that many at once, in a fixed pattern (`PelletPattern`) that fills the spread cone. `damage`, the falloff and
## `headshot_multiplier` count for each of them; everybody it hits is hurt once, by the sum.
@export_range(1, 16) var pellets: int = 1
## How far a pellet may be off its place in the pattern, as a share of the radius of the cone. 0 = every shot is the same.
@export_range(0.0, 1.0) var pellet_jitter: float = 0.0

@export_group("Firing")
@export var fire_interval: float = 0.1
## true: keeps firing while held. false: one shot per press.
@export var automatic: bool = false
@export var draw_time: float = 0.35

@export_group("Ammo")
## 0 = uses no ammo. A melee weapon with a magazine uses one round (a "charge") per swing, hit or miss.
@export var magazine_size: int = 30
@export var reserve_ammo: int = 90
## Rounds from weapons on the ground fill the reserve up to this. 0 = up to `reserve_ammo`. If that is 0 too, the
## weapon has no reserve and they go into the magazine.
@export var max_reserve: int = 0
@export var infinite_reserve: bool = false
@export var reload_time: float = 1.6
## The rounds go in one at a time, `reload_time` for each, and firing ends the reload at once with what is loaded so far.
@export var reload_per_round: bool = false
## With `reload_per_round`: so many rounds go in together, in `reload_time`. They are one cell, and one of the `round_nodes`, which
## flies off the weapon with the last of them.
@export_range(1, 20) var rounds_per_cell: int = 1
## How often it falls to the ground when its owner dies, if there is anything left in it. A weapon swapped for another always does.
@export_range(0.0, 1.0) var death_drop_chance: float = 1.0

@export_group("Spread (cone half-angle, degrees)")
@export var spread_base: float = 0.5
@export var spread_per_shot: float = 0.3
@export var spread_max: float = 4.0
## Degrees per second the shot-accumulated spread shrinks.
@export var spread_recovery: float = 8.0
## Added at full run speed, scaled by actual speed.
@export var spread_moving: float = 0.6
@export var spread_airborne: float = 2.0
@export var spread_crouch_scale: float = 0.65

@export_group("Iron sights")
## false: the aim button does nothing (melee).
@export var can_aim: bool = true
## Seconds to raise and to lower the sights.
@export var aim_in_time: float = 0.14
@export var aim_out_time: float = 0.1
## Magnification: things look this much larger, and the mouse turns this much slower to match.
@export_range(1.0, 8.0) var aim_zoom: float = 1.3
## Times the whole spread cone.
@export_range(0.0, 1.0) var aim_spread_scale: float = 0.45
## Times the part of the cone that shots have built up (`spread_per_shot`), in place of `aim_spread_scale`. Below 0 = the same as that.
@export var aim_bloom_scale: float = -1.0
## Added to the cone in the sights and not scaled: at full run speed (by actual speed), and in the air.
@export var aim_spread_moving: float = 0.0
@export var aim_spread_airborne: float = 0.0
## Top speed on the ground, as a share of the run speed. A crouch walk is slower than this anyway.
@export_range(0.0, 1.0) var aim_speed_scale: float = 0.8
## A telescopic sight: once up, the HUD draws a scope picture (`ScopeOverlay`) in place of the weapon.
## `sight_rear` and `sight_front` are then the two ends of the tube.
@export var scope: bool = false
## Bots shoot it one aimed shot at a time from the sights and put it away up close. Other guns they fire from the hip.
@export var bots_aim: bool = false
@export_subgroup("Sight picture")
## Weapon space (barrel -Z, up +Y, origin at the right-hand grip). The line from the rear sight to the top edge
## of the front post becomes the line of sight, lowered by SIGHT_GAP so that the post ends just below the aim.
@export var sight_rear: Vector3 = Vector3(0, 0.06, 0)
@export var sight_front: Vector3 = Vector3(0, 0.06, -0.2)
## Eye to `sight_rear`, metres. Anything of the weapon behind the eye must be out of the picture.
@export var sight_eye_distance: float = 0.3
@export_subgroup("")

@export_group("Recoil (degrees)")
@export var recoil_pitch: float = 0.5
@export var recoil_yaw: float = 0.2
@export var recoil_max: float = 5.0
## Higher = view returns faster (1/s).
@export var recoil_recovery: float = 8.0

@export_group("Melee")
@export var melee_range: float = 1.9
@export var melee_arc_deg: float = 90.0
## Delay between the swing starting and the blade connecting.
@export var melee_hit_delay: float = 0.09
## Everyone the swing itself hits dies, whatever their health.
@export var melee_lethal: bool = false

@export_group("Lunge")
## A swing aimed at an enemy (their body under the crosshair, in sight, within `lunge_reach`) begins with a surge of up to this many metres towards
## them, on top of the wielder's own movement and over by the time the swing lands. Less if they are nearer: it ends where the two would touch.
## 0 = none. It costs no stamina; without a charge there is no swing and so no lunge.
@export var lunge_distance: float = 0.0
## From the eye along the crosshair to their body, metres.
@export var lunge_reach: float = 4.0
## How far beside their body the crosshair may pass, metres. 0 = exactly on it, as for a bullet without spread.
@export var lunge_tolerance: float = 0.0

@export_group("Shockwave")
## Metres. 0 = none. Released at the moment a swing lands, hit or miss, at a point on the ground in front of the wielder. It
## hits enemies in the open that the swing itself did not hit.
@export var shockwave_radius: float = 0.0
@export var shockwave_damage: float = 0.0
## From the wielder's feet to that point, and how far below the feet the ground may be. Without ground
## (high in the air) the shockwave starts level with the feet.
@export var shockwave_ahead: float = 0.85
@export var shockwave_ground_reach: float = 2.0
## Speed of those thrown away from the centre, m/s, horizontal and upwards, for a victim right at the centre.
@export var knockback_speed: float = 11.0
@export var knockback_lift: float = 5.5
## Share of both that is left at the edge of the radius.
@export_range(0.0, 1.0) var knockback_at_edge: float = 0.5
## Push on the wielder, m/s: x = backwards, y = up. Zero = none.
@export var shockwave_self_push: Vector2 = Vector2.ZERO

@export_group("Sounds")
@export var fire_sound: AudioStream
@export var hit_sound: AudioStream
## Melee only: blade against level geometry.
@export var wall_sound: AudioStream
## The shockwave, heard from its centre.
@export var shockwave_sound: AudioStream
## Put away without a round left, in place of `holster_sound`. Empty = that one.
@export var spent_sound: AudioStream
@export var dry_sound: AudioStream
@export var reload_start_sound: AudioStream
@export var reload_end_sound: AudioStream
## Magazine seated, partway through the reload.
@export var reload_mid_sound: AudioStream
## Working the bolt, `cycle_at` of the way from one shot to the next. Empty = no bolt.
@export var cycle_sound: AudioStream
@export_range(0.0, 1.0) var cycle_at: float = 0.3
## A spent cell flies off (`round_nodes`).
@export var eject_sound: AudioStream
@export var draw_sound: AudioStream
@export var holster_sound: AudioStream
@export var fire_volume_db: float = 0.0

@export_group("Presentation")
## Scene shown in the first-person view and in third-person hands. Empty = placeholder boxes.
@export var model: PackedScene
## Turns the model so its barrel or blade points along -Z. The GLBs in assets/weapons face +Z.
@export var model_rotation_deg: Vector3 = Vector3(0, 180, 0)
## Node inside `model` marking the barrel or blade tip.
@export var muzzle_node: String = "muzzle"
@export var viewmodel_offset: Vector3 = Vector3(0.16, -0.17, -0.38)
@export var viewmodel_rotation_deg: Vector3 = Vector3.ZERO
## Tip position (barrel along -Z) when there is no model or no `muzzle_node` in it.
@export var muzzle_offset: Vector3 = Vector3(0, 0.03, -0.35)
## Backwards travel (m) and upward tilt (deg) of the viewmodel per shot.
@export var viewmodel_kick: float = 0.05
@export var viewmodel_kick_deg: float = 3.0
## Muzzle flash and tracer thickness, 1 = like the machine gun.
@export var flash_scale: float = 1.0
@export var tracer_scale: float = 1.0
## Clips of the avatar, seen by others: `hold_<pose>`, and what a melee weapon swings with. Empty = by kind and slot.
@export_enum("rifle", "pistol", "melee", "hammer") var hold_pose: String = ""
@export_enum("melee_swing", "hammer_swing") var swing_clip: String = "melee_swing"
## First person: an overhead smash with both hands on the weapon, over `melee_hit_delay` and `swing_sec`, in place of the
## one-handed cuts.
@export var viewmodel_smash: bool = false
@export var swing_sec: float = 0.36
## How fast the avatar's swing clip plays for others, so its impact matches `melee_hit_delay`.
@export var swing_clip_speed: float = 1.0
## Seconds that the whole path of a shot stays visible, fading. 0 = a passing tracer only.
@export var trail_sec: float = 0.0
## The shot is drawn as a flash of lightning that lasts `trail_sec` (`LightningBolt`). The shot itself is as straight as any.
@export var lightning: bool = false
## The nodes `<name>1`, `<name>2`, ... in `model` are the rounds of the magazine: lit while they are live, and thrown off
## by the shot that uses them up. Empty = the model shows no rounds. See `CellRack`.
@export var round_nodes: String = ""
@export_subgroup("First-person hands")
## Palm centres in weapon space: barrel or blade along -Z, up +Y, origin at the right-hand grip.
## A rotation of zero is a fist around an upright grip: fingers forward, thumb up, palm on the side.
@export var right_hand_offset: Vector3 = Vector3.ZERO
@export var right_hand_rotation_deg: Vector3 = Vector3.ZERO
## Finger curl: x = index, y = other fingers, z = thumb. 0 = straight, 1 = closed fist.
@export var right_hand_curl: Vector3 = Vector3(0.42, 1.0, 1.0)
@export var left_hand_offset: Vector3 = Vector3(0, 0, -0.2)
@export var left_hand_rotation_deg: Vector3 = Vector3(0, -38, 0)
@export var left_hand_curl: Vector3 = Vector3(1.0, 1.0, 1.0)
## Where the left hand grabs the magazine during a reload.
@export var magazine_hand_offset: Vector3 = Vector3(0, -0.12, -0.1)
@export var magazine_hand_rotation_deg: Vector3 = Vector3(0, -38, 0)
## Where the right palm goes to work the bolt, for weapons with a `cycle_sound`.
@export var bolt_hand_offset: Vector3 = Vector3.ZERO
@export var bolt_hand_rotation_deg: Vector3 = Vector3.ZERO
@export var bolt_hand_curl: Vector3 = Vector3(0.9, 1.0, 0.8)
## With a `cycle_sound`: this node of `model` slides back and forth, so many metres, and the left hand on it, in place of the right hand at a bolt.
@export var pump_node: String = ""
@export var pump_travel: float = 0.06
@export_subgroup("")
## Selector silhouette in a 100 x 40 box.
@export var icon_polygon: PackedVector2Array = PackedVector2Array()


## The weapon with that id, whether anyone carries it or not. Null if there is none (deaths by the world).
static func find(weapon_id: StringName) -> WeaponDef:
	var path: String = "res://game/weapons/defs/%s.tres" % weapon_id
	return load(path) as WeaponDef if ResourceLoader.exists(path) else null


## `model` in a wrapper that points along -Z with the origin at the grip, or box placeholders.
func instantiate_model() -> Node3D:
	if model == null:
		return PlaceholderWeapons.build(self)
	var wrapper: Node3D = Node3D.new()
	var instance: Node3D = model.instantiate() as Node3D
	instance.rotation_degrees = model_rotation_deg
	wrapper.add_child(instance)
	return wrapper


## Where the weapon is held in view space to look through its sights.
func get_sight_pose() -> Transform3D:
	var turn: Basis = Basis(Quaternion((sight_front - sight_rear).normalized(), Vector3.FORWARD))
	var gap: float = SIGHT_GAP * (sight_eye_distance + sight_front.distance_to(sight_rear))
	return Transform3D(turn, Vector3(0, -gap, -sight_eye_distance) - turn * sight_rear)


func get_max_reserve() -> int:
	return max_reserve if max_reserve > 0 else reserve_ammo


func uses_ammo() -> bool:
	return magazine_size > 0


## Only what is in the magazine, so no reloading.
func has_reserve() -> bool:
	return infinite_reserve or get_max_reserve() > 0


func get_hold_pose() -> String:
	if not hold_pose.is_empty():
		return hold_pose
	if kind == Kind.MELEE:
		return "melee"
	return "pistol" if slot == Slot.SECONDARY else "rifle"


func get_damage_at(distance: float) -> float:
	if falloff_end <= falloff_start:
		return damage
	return damage * lerpf(1.0, falloff_min, clampf(inverse_lerp(falloff_start, falloff_end, distance), 0.0, 1.0))

