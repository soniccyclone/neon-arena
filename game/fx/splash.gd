class_name Splash
extends Node3D
## Water thrown up where somebody falls into the sea: one burst of drops and one ring running out over the surface.
## Two draw calls, no lights; hidden and idle in between. `Fx.splash` keeps a few and reuses them.

const SECONDS: float = 1.1
const DROPS: int = 40
const RING_RADIUS: float = 2.6
## Above the flat water, which has no waves in its geometry.
const LIFT: float = 0.04
const FOAM: Color = Color(0.78, 0.90, 0.95)

var _age: float = SECONDS
var _drops: GPUParticles3D = GPUParticles3D.new()
var _ring: MeshInstance3D = MeshInstance3D.new()
var _ring_material: ShaderMaterial = ShaderMaterial.new()


func _ready() -> void:
	visible = false
	set_process(false)
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2.ONE * 2.0 * RING_RADIUS
	_ring.mesh = plane
	_ring.position.y = LIFT
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_material.shader = preload("res://game/fx/shockwave.gdshader")
	_ring_material.set_shader_parameter(&"color", FOAM)
	_ring.material_override = _ring_material
	add_child(_ring)
	_make_drops()
	add_child(_drops)


func burst(at: Vector3) -> void:
	global_position = at
	_age = 0.0
	visible = true
	set_process(true)
	_drops.restart()
	_process(0.0)


func _process(delta: float) -> void:
	_age += delta
	if _age >= SECONDS:
		visible = false
		set_process(false)
		return
	var out: float = _age / SECONDS
	_ring_material.set_shader_parameter(&"front", maxf(0.08, 1.0 - (1.0 - out) * (1.0 - out)))
	_ring_material.set_shader_parameter(&"strength", 0.45 * (1.0 - out))


func _make_drops() -> void:
	_drops.amount = DROPS
	_drops.lifetime = SECONDS * 0.9
	_drops.one_shot = true
	_drops.explosiveness = 1.0
	_drops.emitting = false
	_drops.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 6, 8))
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process: ParticleProcessMaterial = ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.35
	process.direction = Vector3.UP
	process.spread = 32.0
	process.initial_velocity_min = 2.5
	process.initial_velocity_max = 7.5
	process.gravity = Vector3(0, -14, 0)
	process.scale_min = 0.6
	process.scale_max = 1.6
	var shrink: Curve = Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(0.6, 0.8))
	shrink.add_point(Vector2(1, 0))
	var shrink_texture: CurveTexture = CurveTexture.new()
	shrink_texture.curve = shrink
	process.scale_curve = shrink_texture
	_drops.process_material = process
	var drop: QuadMesh = QuadMesh.new()
	drop.size = Vector2(0.1, 0.1)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.albedo_color = FOAM
	drop.material = material
	_drops.draw_pass_1 = drop
