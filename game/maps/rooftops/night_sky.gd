class_name NightSky
extends MeshInstance3D
## The sky over the rooftops: a vertex-coloured dome with the glow of the city along the horizon, stars and a moon, all in one mesh.
## Uses the shader of `SkyDome`.

const RADIUS: float = 480.0
const SEGMENTS: int = 20
## The same as `world_to_sun` in rooftops.gd.
const TO_MOON: Vector3 = Vector3(0.4330, 0.7071, -0.5590)
const STARS: int = 170
## [elevation in degrees, colour, cloud amount]. The first two must match the fog in rooftops.tscn.
const RINGS: Array[Array] = [
	[-90.0, Color(0.27, 0.17, 0.33), 0.0],
	[0.0, Color(0.27, 0.17, 0.33), 0.0],
	[7.0, Color(0.33, 0.19, 0.36), 0.2],
	[18.0, Color(0.20, 0.14, 0.34), 0.55],
	[34.0, Color(0.10, 0.10, 0.27), 0.45],
	[58.0, Color(0.05, 0.07, 0.19), 0.1],
	[90.0, Color(0.03, 0.05, 0.14), 0.0],
]


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _build()
	# It follows the camera in the shader, so its real bounds mean nothing.
	custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SkyDome.SHADER
	material.set_shader_parameter(&"clouds", SkyDome.CLOUDS)
	material.set_shader_parameter(&"cloud_color", Color(0.40, 0.27, 0.46))
	material_override = material


func _build() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: Array in RINGS:
		var elevation: float = deg_to_rad(ring[0])
		for i: int in SEGMENTS + 1:
			var turn: float = TAU * i / SEGMENTS
			tool.set_color(Color(ring[1] as Color, ring[2]))
			tool.set_uv(Vector2(2.0 * i / SEGMENTS, 1.0 - clampf(float(ring[0]) / 45.0, 0.0, 1.0)))
			tool.add_vertex((Vector3(cos(turn), 0.0, sin(turn)) * cos(elevation) + Vector3.UP * sin(elevation)) * RADIUS)
	for row: int in RINGS.size() - 1:
		for i: int in SEGMENTS:
			var a: int = row * (SEGMENTS + 1) + i
			var b: int = a + SEGMENTS + 1
			for index: int in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(index)
	var next: int = RINGS.size() * (SEGMENTS + 1)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2001
	for i: int in STARS:
		var up: float = rng.randf_range(0.34, 0.99)
		var turn: float = rng.randf() * TAU
		var way: Vector3 = Vector3(cos(turn) * sqrt(1.0 - up * up), up, sin(turn) * sqrt(1.0 - up * up))
		if way.dot(TO_MOON) < 0.985:
			next = _add_disc(tool, next, way, rng.randf_range(0.5, 1.15), 4, Color(0.75, 0.80, 1.0) * rng.randf_range(0.45, 1.0))
	next = _add_disc(tool, next, TO_MOON, 27.0, 18, Color(0.16, 0.17, 0.32))
	_add_disc(tool, next, TO_MOON, 17.0, 18, Color(0.93, 0.92, 0.84))
	return tool.commit()


## Drawn later than what it lies on, so the order decides. Returns the next free index.
func _add_disc(tool: SurfaceTool, first: int, way: Vector3, size: float, corners: int, color: Color) -> int:
	var right: Vector3 = way.cross(Vector3.UP).normalized()
	var top: Vector3 = right.cross(way)
	for i: int in corners:
		var turn: float = TAU * i / corners
		tool.set_color(Color(color, 0.0))
		tool.set_uv(Vector2.ZERO)
		tool.add_vertex((way * RADIUS + (right * cos(turn) + top * sin(turn)) * size) * 0.98)
	for i: int in range(1, corners - 1):
		for index: int in [first, first + i, first + i + 1]:
			tool.add_index(index)
	return first + corners
