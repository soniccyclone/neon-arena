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

static var _quad: PlaneMesh

var _character: Character
var _material: ShaderMaterial = ShaderMaterial.new()
var _query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func _init(character: Character) -> void:
	_character = character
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
	var feet: Vector3 = _character.get_global_transform_interpolated().origin
	var camera: Camera3D = get_viewport().get_camera_3d()
	visible = false
	if camera != null and camera.get_global_position().distance_squared_to(feet) > MAX_DISTANCE * MAX_DISTANCE:
		return
	_query.from = feet + Vector3.UP * RAY_LIFT
	_query.to = feet + Vector3.DOWN * FADE_HEIGHT
	var hit: Dictionary = get_world_3d().get_direct_space_state().intersect_ray(_query)
	if hit.is_empty():
		return
	var ground: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var near: float = 1.0 - clampf((feet.y - ground.y) / FADE_HEIGHT, 0.0, 1.0)
	var side: Vector3 = normal.cross(Vector3.BACK).normalized()
	global_transform = Transform3D(Basis(side, normal, side.cross(normal)) * lerpf(0.6, 1.0, near), ground + normal * 0.02)
	_material.set_shader_parameter(&"strength", STRENGTH * near)
	visible = true
