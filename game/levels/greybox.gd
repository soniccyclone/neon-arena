class_name Greybox
extends NavigationRegion3D
## Code-built 40 x 40 m test level: walls, cover, a ramp, stairs, a crouch tunnel. The navigation
## mesh is baked from the static colliders when the scene loads. Not the shipping map.

## [centre, size, rotation in degrees]
const BOXES: Array[Array] = [
	[Vector3(0, -0.5, 0), Vector3(40, 1, 40), Vector3.ZERO],
	[Vector3(0, 2, -20.5), Vector3(42, 5, 1), Vector3.ZERO],
	[Vector3(0, 2, 20.5), Vector3(42, 5, 1), Vector3.ZERO],
	[Vector3(-20.5, 2, 0), Vector3(1, 5, 40), Vector3.ZERO],
	[Vector3(20.5, 2, 0), Vector3(1, 5, 40), Vector3.ZERO],
	# cover: waist-high (jumpable) and head-high
	[Vector3(-5, 0.5, 4), Vector3(2, 1, 1), Vector3.ZERO],
	[Vector3(5, 0.5, -3), Vector3(1, 1, 2.4), Vector3.ZERO],
	[Vector3(-3, 1.1, -7), Vector3(2.4, 2.2, 1), Vector3.ZERO],
	[Vector3(9, 1.1, 7), Vector3(1, 2.2, 3), Vector3.ZERO],
	[Vector3(-11, 1.1, -2), Vector3(1, 2.2, 3), Vector3.ZERO],
	# platform with a ramp on one side and stairs on the other
	[Vector3(-14, 0.75, -15), Vector3(8, 1.5, 6), Vector3.ZERO],
	[Vector3(-7.55, 0.6, -15), Vector3(5.6, 0.3, 4), Vector3(0, 0, -16.2)],
	[Vector3(-14, 0.15, -10.2), Vector3(3, 0.3, 0.4), Vector3.ZERO],
	[Vector3(-14, 0.3, -10.6), Vector3(3, 0.6, 0.4), Vector3.ZERO],
	[Vector3(-14, 0.45, -11.0), Vector3(3, 0.9, 0.4), Vector3.ZERO],
	[Vector3(-14, 0.6, -11.4), Vector3(3, 1.2, 0.4), Vector3.ZERO],
	[Vector3(-14, 0.75, -11.8), Vector3(3, 1.5, 0.4), Vector3.ZERO],
	# crouch tunnel: 1.55 m of headroom
	[Vector3(14, 0.775, -9), Vector3(0.6, 1.55, 5), Vector3.ZERO],
	[Vector3(17, 0.775, -9), Vector3(0.6, 1.55, 5), Vector3.ZERO],
	[Vector3(15.5, 1.75, -9), Vector3(3.6, 0.4, 5), Vector3.ZERO],
]


func _ready() -> void:
	var material: StandardMaterial3D = _make_grid_material()
	for spec: Array in BOXES:
		_add_box(spec[0], spec[1], spec[2], material)
	navigation_mesh = NavigationMesh.new()
	navigation_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navigation_mesh.geometry_collision_mask = Layers.WORLD
	navigation_mesh.cell_size = 0.25
	navigation_mesh.cell_height = 0.25
	navigation_mesh.agent_radius = 0.5
	navigation_mesh.agent_height = 2.0
	navigation_mesh.agent_max_climb = 0.5
	bake_navigation_mesh(false)


func _add_box(at: Vector3, size: Vector3, turn: Vector3, material: Material) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	body.position = at
	body.rotation_degrees = turn
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	box.material = material
	mesh.mesh = box
	body.add_child(mesh)
	add_child(body)


func _make_grid_material() -> StandardMaterial3D:
	var image: Image = Image.create(128, 128, true, Image.FORMAT_RGB8)
	image.fill(Color(0.17, 0.19, 0.23))
	for i: int in 128:
		for line: int in 2:
			image.set_pixel(i, line, Color(0.32, 0.42, 0.5))
			image.set_pixel(line, i, Color(0.32, 0.42, 0.5))
	image.generate_mipmaps()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.uv1_triplanar = true
	material.uv1_world_triplanar = true
	material.roughness = 0.85
	return material
