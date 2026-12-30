class_name KillZone
extends Area3D
## Kills every Character that enters (water, pits). Add CollisionShape3D children.

## The feet of the living touch the water this far above its surface; reach up to there with the shapes of a sea.
const SPLASH_HEIGHT: float = 0.3
const PLACED_TICKS: int = 3

## Height of the surface of the sea around the map, or -INF without one. Whoever gets below it makes a splash,
## the dead float on it, and weapons that fall in are gone.
static var sea_level: float = -INF
## Where there is no ground above this height, a step over the edge is the end: the sea, or the street below the roofs. -INF on
## maps without such edges. Bots look out for it (`BotNav.keep_ashore`).
static var drop_level: float = -INF
## The zone that set them: the next map may arrive before the last one has left.
static var _edge: KillZone = null

@export var cause: StringName = &"world"
## The zone lies below the open edges of its map, with its top at `surface` (global height).
@export var is_drop: bool = false
## The same with water in it: splashes, and bodies that float at `surface`.
@export var is_sea: bool = false
@export var surface: float = 0.0


func _enter_tree() -> void:
	if is_sea or is_drop:
		sea_level = surface if is_sea else -INF
		drop_level = surface
		_edge = self


func _exit_tree() -> void:
	if _edge == self:
		sea_level = -INF
		drop_level = -INF
		_edge = null


func _ready() -> void:
	collision_layer = Layers.TRIGGERS
	collision_mask = Layers.ALL_BODIES
	monitorable = false
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	var character: Character = body as Character
	if character == null:
		return
	if Engine.get_physics_frames() - character.placed_at_frame <= PLACED_TICKS:
		# Respawned or teleported just now: this may still be about the place it came from, say from the bottom of this very sea.
		for i: int in PLACED_TICKS:
			await get_tree().physics_frame
		if not is_instance_valid(character) or not overlaps_body(character):
			return
	character.kill_by_world.call_deferred(cause)
