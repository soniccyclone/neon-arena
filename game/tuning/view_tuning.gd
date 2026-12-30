class_name ViewTuning
extends Resource
## First-person camera and viewmodel numbers. A settings menu may change `mouse_sensitivity`,
## `invert_y` and `camera_fov` on the shared resource at runtime; they are read every frame.

@export_group("Look")
@export var mouse_sensitivity: float = 2.5
## Degrees per mouse count at sensitivity 1.
@export var degrees_per_count: float = 0.022
@export var invert_y: bool = false

@export_group("Camera")
## Vertical field of view, degrees (74 vertical ~ 106 horizontal at 16:9).
@export var camera_fov: float = 74.0
@export var hurt_roll_deg: float = 1.6
@export var death_roll_deg: float = 32.0

## Nod of the camera when your own shockwave goes off, degrees down, and how fast it is over (1/s). The aim does not move.
@export var slam_kick_deg: float = 1.8
@export var slam_kick_return: float = 11.0

@export_group("Third person")
## Of the camera from the eye: right, up and back along the aim, metres. The shoulder keeps the avatar off the aim point.
@export var third_person_offset: Vector3 = Vector3(0.65, 0.3, 2.7)
## Shots cross the middle of the picture this far out. Nearer or further away the reticle is a little beside it, where the shot lands.
@export var third_person_cross: float = 20.0
## How fast the camera comes in when a corner gets near, and goes back out when there is room again (1/s). It never waits to leave a wall.
@export var third_person_in_rate: float = 18.0
@export var third_person_out_rate: float = 6.0

@export_group("Viewmodel")
@export var viewmodel_fov: float = 54.0
## Depth compression that stops the weapon clipping into walls (1 = off).
@export var viewmodel_depth_scale: float = 0.1
@export var sway_per_radian: float = 0.09
@export var sway_max: float = 0.035
@export var sway_return: float = 11.0
@export var bob_amount: float = 0.007
@export var bob_frequency: float = 1.45
@export var draw_dip: float = 0.32
@export var kick_return: float = 16.0
## Shares of sway, bob, landing dip and muzzle flip, and of the muzzle flash, left in the iron sights.
@export_range(0.0, 1.0) var aim_motion_scale: float = 0.15
@export_range(0.0, 1.0) var aim_kick_scale: float = 0.4
@export_range(0.0, 1.0) var aim_flash_scale: float = 0.25
