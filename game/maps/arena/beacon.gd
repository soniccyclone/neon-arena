extends Node3D
## The lighthouse lamp: a soft additive halo and two slowly turning cones of light. Purely cosmetic.

const BEAM: Shader = preload("res://game/maps/arena/beam.gdshader")

@export var turn_speed_deg: float = 25.0
@export var length: float = 45.0
@export var end_radius: float = 4.5
@export var color: Color = Color(1.0, 0.85, 0.55)
@export var beam_strength: float = 0.28
@export var halo_size: float = 11.0
@export var halo_strength: float = 0.75


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = BEAM
	material.set_shader_parameter(&"color", color)
	material.set_shader_parameter(&"strength", beam_strength)
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.7
	cone.bottom_radius = end_radius
	cone.height = length
	cone.radial_segments = 16
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	cone.material = material
	for side: float in [1.0, -1.0]:
		var beam: MeshInstance3D = MeshInstance3D.new()
		beam.mesh = cone
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The cylinder's +Y end (narrow) sits at the lamp.
		beam.rotation.x = -side * PI * 0.5
		beam.position.z = side * (length * 0.5 + 1.2)
		add_child(beam)
	add_child(Fx.make_halo(halo_size, Color(color, halo_strength)))


func _process(delta: float) -> void:
	rotate_y(deg_to_rad(turn_speed_deg) * delta)
