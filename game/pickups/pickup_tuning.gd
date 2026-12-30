class_name PickupTuning
extends Resource
## Numbers and rules of the weapons that lie on the map and of those dropped. What each weapon holds is in its WeaponDef
## (`magazine_size`, `reserve_ammo`, `max_reserve`); which weapon lies where is in the map scene (`Arena.pickups`).

@export_group("Timing (seconds)")
## From being taken until a map pickup is back, unless the map sets another time for the spot (`Arena.pickup_respawn_sec`).
@export var respawn_sec: float = 30.0
## How long a dropped weapon stays, whether its owner died or swapped it.
@export var dropped_life_sec: float = 20.0

## More dropped weapons than this at a time, and the oldest go.
@export var max_drops: int = 24
## Weapons dropped by the same death lie this far apart, metres.
@export var drop_spacing: float = 0.8

@export_group("Taking")
## `use` (E) and its prompt, for any weapon on a pad or dropped: straight-line distance in any direction, height
## included, from the feet to the spot on the floor under the weapon, metres.
@export var reach: float = 1.5
## Rounds are taken without a key, by walking over: horizontal distance from the pickup to the middle of the body, metres.
@export var walk_over_reach: float = 1.1
## Walking over: feet at most this far above or below the pickup, so a jump across still takes it.
@export var walk_over_height: float = 1.3
## true: a new weapon goes straight into the hands, unless they are busy firing, aiming or reloading another one.
@export var auto_switch: bool = true
## Counts as firing for this long after a shot or a cut.
@export var busy_after_shot_sec: float = 0.5
## After a swap the one who left a weapon behind cannot take that same one back for this long, so that two weapons cannot
## be juggled across the map. Everybody else can, at once, and so can everybody after a death. 0 = no wait.
@export var retake_delay_sec: float = 1.0

@export_group("Look")
@export var hover_height: float = 1.0
@export var dropped_hover_height: float = 0.55
@export var turn_deg_per_sec: float = 50.0
@export var bob_height: float = 0.05
## Neither team's colour.
@export var color: Color = Color(1.0, 0.86, 0.45)
@export var halo_size: float = 2.4
@export_range(0.0, 1.0) var halo_strength: float = 0.6
@export var dropped_halo_size: float = 1.3
@export_range(0.0, 1.0) var dropped_halo_strength: float = 0.35
## Dropped weapons are not drawn beyond this, metres. 0 = always drawn.
@export var dropped_visible_range: float = 45.0
## Larger than in the hands, to be seen from afar.
@export var model_scale: float = 1.3
