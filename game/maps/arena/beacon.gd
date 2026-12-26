extends Node3D
## Slowly turning lighthouse beam: two soft additive cones. Purely cosmetic.

@export var turn_speed_deg: float = 25.0
@export var length: float = 45.0
@export var end_radius: float = 3.5
@export var color: Color = Color(1.0, 0.85, 0.55, 0.06)


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.5])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0, 1)
	var material: StandardMaterial3D = Fx.make_additive_material()
	material.albedo_color = color
	material.albedo_texture = texture
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.4
	cone.bottom_radius = end_radius
	cone.height = length
	cone.cap_top = false
	cone.cap_bottom = false
	cone.material = material
	for side: float in [1.0, -1.0]:
		var beam: MeshInstance3D = MeshInstance3D.new()
		beam.mesh = cone
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# The cylinder's +Y end (narrow) sits at the lamp.
		beam.rotation.x = side * PI * 0.5
		beam.position.z = side * (length * 0.5 + 1.2)
		add_child(beam)


func _process(delta: float) -> void:
	rotate_y(deg_to_rad(turn_speed_deg) * delta)
