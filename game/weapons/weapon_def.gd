class_name WeaponDef
extends Resource
## Data for one weapon. Add a weapon: new .tres in `defs/`, then list it in a LoadoutDef.

enum Kind { HITSCAN, MELEE }

@export var id: StringName = &""
@export var display_name: String = ""
## Selector slot, 1-based. Several weapons may share a slot; `slot_order` sorts them.
@export_range(1, 9) var slot: int = 1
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

@export_group("Firing")
@export var fire_interval: float = 0.1
## true: keeps firing while held. false: one shot per press.
@export var automatic: bool = false
@export var draw_time: float = 0.35

@export_group("Ammo")
## 0 = uses no ammo.
@export var magazine_size: int = 30
@export var reserve_ammo: int = 90
@export var infinite_reserve: bool = false
@export var reload_time: float = 1.6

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

@export_group("Sounds")
@export var fire_sound: AudioStream
@export var hit_sound: AudioStream
## Melee only: blade against level geometry.
@export var wall_sound: AudioStream
@export var dry_sound: AudioStream
@export var reload_start_sound: AudioStream
@export var reload_end_sound: AudioStream
## Magazine seated, partway through the reload.
@export var reload_mid_sound: AudioStream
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
@export_subgroup("")
## Selector silhouette in a 100 x 40 box.
@export var icon_polygon: PackedVector2Array = PackedVector2Array()


## `model` in a wrapper that points along -Z with the origin at the grip, or box placeholders.
func instantiate_model() -> Node3D:
	if model == null:
		return PlaceholderWeapons.build(self)
	var wrapper: Node3D = Node3D.new()
	var instance: Node3D = model.instantiate() as Node3D
	instance.rotation_degrees = model_rotation_deg
	wrapper.add_child(instance)
	return wrapper


func uses_ammo() -> bool:
	return magazine_size > 0


func get_damage_at(distance: float) -> float:
	if falloff_end <= falloff_start:
		return damage
	return damage * lerpf(1.0, falloff_min, clampf(inverse_lerp(falloff_start, falloff_end, distance), 0.0, 1.0))
