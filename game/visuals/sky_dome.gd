class_name SkyDome
extends MeshInstance3D
## Builds the sky: a dome of about 400 triangles, Gouraud-shaded from the dusk colours below and
## warmer towards the sun, plus an additive halo where the sun is.

const SHADER: Shader = preload("res://game/visuals/sky_dome.gdshader")
const CLOUDS: Texture2D = preload("res://game/visuals/textures/clouds.png")
## Must stay inside the player camera's far plane (600 m).
const RADIUS: float = 480.0
const SEGMENTS: int = 20
## Turn of the sun around the sky; the same as `TO_SUN` in lit.gdshaderinc.
const SUN_DIRECTION: Vector3 = Vector3(-0.5, 0.0, 0.866)
## [elevation in degrees, colour, colour towards the sun, cloud amount]
const RINGS: Array[Array] = [
	[-90.0, Color(0.72, 0.47, 0.46), Color(0.72, 0.47, 0.46), 0.0],
	[0.0, Color(0.72, 0.47, 0.46), Color(0.72, 0.47, 0.46), 0.0],
	[4.0, Color(0.78, 0.48, 0.47), Color(1.0, 0.66, 0.42), 0.15],
	[11.0, Color(0.66, 0.41, 0.52), Color(0.98, 0.60, 0.42), 0.55],
	[22.0, Color(0.42, 0.33, 0.56), Color(0.72, 0.45, 0.52), 0.6],
	[38.0, Color(0.23, 0.26, 0.52), Color(0.38, 0.32, 0.56), 0.3],
	[60.0, Color(0.14, 0.19, 0.43), Color(0.17, 0.21, 0.46), 0.0],
	[90.0, Color(0.11, 0.16, 0.38), Color(0.11, 0.16, 0.38), 0.0],
]


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _build()
	# It follows the camera in the shader, so its real bounds mean nothing.
	custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"clouds", CLOUDS)
	material_override = material


func _build() -> ArrayMesh:
	var tool: SurfaceTool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: Array in RINGS:
		var elevation: float = deg_to_rad(ring[0])
		for i: int in SEGMENTS + 1:
			var turn: float = TAU * i / SEGMENTS
			var flat: Vector3 = Vector3(cos(turn), 0.0, sin(turn))
			var warmth: float = pow(maxf(0.0, flat.dot(SUN_DIRECTION)), 1.5)
			var color: Color = (ring[1] as Color).lerp(ring[2], warmth)
			tool.set_color(Color(color, ring[3]))
			tool.set_uv(Vector2(2.0 * i / SEGMENTS, 1.0 - clampf(float(ring[0]) / 45.0, 0.0, 1.0)))
			tool.add_vertex((flat * cos(elevation) + Vector3.UP * sin(elevation)) * RADIUS)
	for row: int in RINGS.size() - 1:
		for i: int in SEGMENTS:
			var a: int = row * (SEGMENTS + 1) + i
			var b: int = a + SEGMENTS + 1
			for index: int in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(index)
	return tool.commit()
