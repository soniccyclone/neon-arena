class_name BlobShadow
extends MeshInstance3D
## A soft dark disc on the ground under a character. Follows slopes, fades and shrinks with height.

const SHADER: Shader = preload("res://game/visuals/blob_shadow.gdshader")
const TEXTURE: Texture2D = preload("res://game/visuals/textures/blob.png")
const SIZE: float = 1.25
const STRENGTH: float = 0.62
## Gone at this height above the ground.
const FADE_HEIGHT: float = 3.0
## Not worth a ray and a draw call beyond this.
const MAX_DISTANCE: float = 60.0
## The ray starts this far above the feet, so that uneven ground is not missed.
const RAY_LIFT: float = 0.5
const SAME_GROUND_FRAMES: int = 30

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted

static var _quad: PlaneMesh

var _character: Character
var _material: ShaderMaterial = ShaderMaterial.new()
## Where the feet were at the last ray, and for how many frames its answer may still be used: whoever stands still stands on the same ground.
var _feet: Vector3 = Vector3.INF
var _good_for: int = 0
var _query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func _init(character: Character) -> void:
	_character = character
	process_priority = InView.AFTER_CAMERA + 1
	if _quad == null:
		_quad = PlaneMesh.new()
		_quad.size = Vector2.ONE * SIZE
	mesh = _quad
	_material.shader = SHADER
	_material.set_shader_parameter(&"disc", TEXTURE)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_query.collision_mask = Layers.WORLD


func _process(_delta: float) -> void:
	if perf_on: # Once more, as a zone.
		perf_on = false
		perf_core.enter(PerfZones.Id.SHADOW)
		_process(_delta)
		perf_core.leave()
		perf_on = true
		return
	var feet: Vector3 = _character.get_global_transform_interpolated().origin
	var viewport: Viewport = get_viewport()
	if PerfSwitches.pose_only_seen and not InView.has_ball(viewport, feet + Vector3.DOWN * (FADE_HEIGHT * 0.5), FADE_HEIGHT * 0.5 + SIZE):
		visible = false
		_good_for = 0
		return
	var camera: Camera3D = viewport.get_camera_3d()
	if camera != null and camera.get_global_position().distance_squared_to(feet) > MAX_DISTANCE * MAX_DISTANCE:
		visible = false
		_good_for = 0
		return
	if feet == _feet and _good_for > 0:
		_good_for -= 1
		return
	_feet = feet
	_good_for = SAME_GROUND_FRAMES
	visible = false
	_query.from = feet + Vector3.UP * RAY_LIFT
	_query.to = feet + Vector3.DOWN * FADE_HEIGHT
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_SHADOW)
	var hit: Dictionary = get_world_3d().get_direct_space_state().intersect_ray(_query)
	if perf_asks: perf_core.leave()
	if hit.is_empty():
		return
	var ground: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var near: float = 1.0 - clampf((feet.y - ground.y) / FADE_HEIGHT, 0.0, 1.0)
	var side: Vector3 = normal.cross(Vector3.BACK).normalized()
	global_transform = Transform3D(Basis(side, normal, side.cross(normal)) * lerpf(0.6, 1.0, near), ground + normal * 0.02)
	_material.set_shader_parameter(&"strength", STRENGTH * near)
	visible = true
