class_name SandboxMap
extends NavigationRegion3D
## The test map: 46 x 102 m of open floor with things to try. Everything is built here from the tables below into one mesh with one
## material, lit in its vertex colours like the arena, and one body. The navigation mesh is baked from that body on loading.
## -Z is "down the lane". Add a marker in MARKERS to give recipes a new name for a place.

const FLOOR_COLOR: Color = Color(0.50, 0.56, 0.68)
const WALL_COLOR: Color = Color(0.40, 0.44, 0.62)
const LOW_COLOR: Color = Color(0.30, 0.72, 0.66)
const MIDDLE_COLOR: Color = Color(0.88, 0.62, 0.28)
const HIGH_COLOR: Color = Color(0.84, 0.38, 0.40)
const STEP_COLOR: Color = Color(0.62, 0.56, 0.78)
const DANGER_COLOR: Color = Color(0.95, 0.30, 0.16)
const PAINT_COLOR: Color = Color(1.0, 0.95, 0.75)

## Outer edge: x, z of the corners. Walls 3 m high; what is solid goes on above them, so that nobody is thrown out.
const EDGE: Rect2 = Rect2(-10, -92, 46, 102)
const EDGE_HEIGHT: float = 3.0
const EDGE_SOLID_HEIGHT: float = 14.0
const DEPTH: float = 10.0
## x, z of the hole in the floor.
const PIT: Rect2 = Rect2(16, -62, 16, 16)
const KILL_TOP: float = -4.0

## [from corner, to corner, colour]
const BOXES: Array[Array] = [
	# the floor around the pit, as deep as the pit
	[Vector3(-10, -DEPTH, -92), Vector3(16, 0, 10), FLOOR_COLOR],
	[Vector3(32, -DEPTH, -92), Vector3(36, 0, 10), FLOOR_COLOR],
	[Vector3(16, -DEPTH, -46), Vector3(32, 0, 10), FLOOR_COLOR],
	[Vector3(16, -DEPTH, -92), Vector3(32, 0, -62), FLOOR_COLOR],
	[Vector3(16, -DEPTH, -62), Vector3(32, 1 - DEPTH, -46), DANGER_COLOR],
	# cover: low cover of the arena, just above a jump, the limit of a crouch-jump
	[Vector3(9, 0, -8.25), Vector3(12, 1.35, -7.75), LOW_COLOR],
	[Vector3(13.5, 0, -8.25), Vector3(16.5, 1.6, -7.75), MIDDLE_COLOR],
	[Vector3(18, 0, -8.25), Vector3(21, 2.05, -7.75), HIGH_COLOR],
	# platform, 2.4 m, with stairs; the ramp is in RAMP
	[Vector3(25, 0, -20), Vector3(35, 2.4, -12), STEP_COLOR],
	[Vector3(31, 0, -12), Vector3(34, 2.1, -11.55), STEP_COLOR],
	[Vector3(31, 0, -12), Vector3(34, 1.8, -11.1), STEP_COLOR],
	[Vector3(31, 0, -12), Vector3(34, 1.5, -10.65), STEP_COLOR],
	[Vector3(31, 0, -12), Vector3(34, 1.2, -10.2), STEP_COLOR],
	[Vector3(31, 0, -12), Vector3(34, 0.9, -9.75), STEP_COLOR],
	[Vector3(31, 0, -12), Vector3(34, 0.6, -9.3), STEP_COLOR],
	[Vector3(31, 0, -12), Vector3(34, 0.3, -8.85), STEP_COLOR],
	# low ceiling: 1.5 m, only crouched
	[Vector3(12, 0, -34), Vector3(12.4, 1.5, -26), WALL_COLOR],
	[Vector3(15.6, 0, -34), Vector3(16, 1.5, -26), WALL_COLOR],
	[Vector3(12, 1.5, -34), Vector3(16, 1.9, -26), MIDDLE_COLOR],
]
## Low end, high end (middle of the edges), width.
const RAMP: Array = [Vector3(27.75, 0, -7), Vector3(27.75, 2.4, -12), 3.5]
## Lines across the lane, metres from `lane_0`.
const DISTANCES: Array[int] = [5, 10, 25, 50, 80]
const LANE_HALF: float = 6.0
const LANE_LENGTH: float = 85.0
## [text, position, yaw]: painted on things.
const LABELS: Array[Array] = [
	["1.35", Vector3(10.5, 0.7, -7.74), 0.0], ["1.6", Vector3(15, 0.8, -7.74), 0.0], ["2.05", Vector3(19.5, 1.0, -7.74), 0.0],
	["1.5", Vector3(14, 1.7, -25.99), 0.0],
]
## name -> [position, yaw in degrees]. 0 looks down the lane.
const MARKERS: Dictionary[String, Array] = {
	"start": [Vector3(3, 0, 6), 0.0],
	"lane_0": [Vector3(0, 0, 0), 0.0], "lane_5": [Vector3(0, 0, -5), 180.0], "lane_10": [Vector3(0, 0, -10), 180.0],
	"lane_25": [Vector3(0, 0, -25), 180.0], "lane_50": [Vector3(0, 0, -50), 180.0], "lane_80": [Vector3(0, 0, -80), 180.0],
	"cover": [Vector3(10.5, 0, -9), 180.0], "cover_front": [Vector3(10.5, 0, -5), 0.0],
	"cover_160": [Vector3(15, 0, -5), 0.0], "cover_205": [Vector3(19.5, 0, -5), 0.0],
	"ramp_bottom": [Vector3(27.75, 0, -5), 0.0], "ramp_top": [Vector3(27.75, 2.4, -14), 180.0],
	"stairs_bottom": [Vector3(32.5, 0, -6), 0.0], "low_ceiling": [Vector3(14, 0, -23), 0.0],
	"open_floor": [Vector3(24, 0, -30), 0.0],
	"ledge": [Vector3(24, 0, -45), 0.0], "ledge_far": [Vector3(24, 0, -64), 180.0],
}
const SPAWNS: Dictionary[StringName, Array] = {
	&"spawn_team0": [Vector3(-6, 0, 7), Vector3(-2, 0, 8), Vector3(7, 0, 7), Vector3(12, 0, 8)],
	&"spawn_team1": [Vector3(-6, 0, -88), Vector3(0, 0, -89), Vector3(6, 0, -88), Vector3(12, 0, -89)],
}
## Where bots with a brain like to go.
const COVER_POINTS: Array[Vector3] = [
	Vector3(10.5, 0, -9.2), Vector3(15, 0, -9.2), Vector3(19.5, 0, -9.2), Vector3(15, 0, -6.6), Vector3(24, 0, -16),
	Vector3(30, 0, -22), Vector3(10.8, 0, -30), Vector3(17.4, 0, -30), Vector3(14, 0, -36), Vector3(24, 0, -34), Vector3(-8, 0, -20),
	Vector3(-8, 0, -40), Vector3(8, 0, -46), Vector3(-8, 0, -62), Vector3(12, 0, -56), Vector3(24, 0, -66), Vector3(6, 0, -70), Vector3(20, 0, -80),
]

## As in lit.gdshaderinc, scaled to stay within what vertex colours can hold.
const TO_SUN: Vector3 = Vector3(-0.4096, 0.5736, 0.7094)
const SUN: Vector3 = Vector3(1.0, 0.80, 0.58)
const SKY: Vector3 = Vector3(0.50, 0.50, 0.66)
const GROUND: Vector3 = Vector3(0.30, 0.25, 0.24)
const LIGHT_SCALE: float = 0.9
## More sky light than in the arena: nothing here should be hard to see.
const AMBIENT_SCALE: float = 1.45
## Faces get darker towards the ground they stand on.
const FOOT_SHADE: float = 0.72
const TILE_METRES: float = 2.0

var _tool: SurfaceTool = SurfaceTool.new()
var _body: StaticBody3D = StaticBody3D.new()


func _ready() -> void:
	_body.collision_layer = Layers.WORLD
	_body.collision_mask = 0
	add_child(_body)
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for box: Array in BOXES:
		var size: Vector3 = box[1] - box[0]
		_add_box(Transform3D(Basis.IDENTITY, (box[0] + box[1]) * 0.5), size, box[2])
	_add_ramp()
	_add_edge()
	_add_paint()
	var visual: MeshInstance3D = MeshInstance3D.new()
	visual.mesh = _tool.commit()
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.material_override = _make_material()
	add_child(visual)
	for label: Array in LABELS:
		_add_label(label[0], Transform3D(Basis(Vector3.UP, deg_to_rad(label[2])), label[1]), 0.006)
	_add_kill_zone()
	_add_markers()
	_bake()


func _add_box(at: Transform3D, size: Vector3, color: Color, solid: bool = true) -> void:
	if solid:
		_add_shape(at, size)
	var half: Vector3 = size * 0.5
	for axis: int in 3:
		for side: float in [-1.0, 1.0]:
			var normal: Vector3 = Vector3.ZERO
			normal[axis] = side
			var up: Vector3 = Vector3.UP if axis != 1 else Vector3.FORWARD
			var right: Vector3 = up.cross(normal)
			var corners: Array[Vector3] = []
			for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]:
				corners.append(at * ((normal + right * corner.x + up * corner.y) * half))
			_add_quad(corners, at.basis * normal, color)


## Corners clockwise as seen from the front.
func _add_quad(corners: Array[Vector3], normal: Vector3, color: Color) -> void:
	var ambient: Vector3 = GROUND.lerp(SKY, normal.y * 0.5 + 0.5) * (AMBIENT_SCALE if normal.y < 0.7 else 1.0)
	var light: Vector3 = (ambient + SUN * maxf(0.0, normal.dot(TO_SUN))) * LIGHT_SCALE
	var axis: int = normal.abs().max_axis_index()
	for i: int in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = corners[i]
		var shade: float = FOOT_SHADE if axis != Vector3.AXIS_Y and p.y < 0.01 else 1.0
		var lit: Color = Color(color.r * light.x, color.g * light.y, color.b * light.z) * shade
		_tool.set_color(Color(lit.clamp(), 1.0).srgb_to_linear()) # The shader expects linear light, as from glTF.
		var uv: Vector2 = Vector2(p.x, p.z) if axis == Vector3.AXIS_Y else (Vector2(p.z, -p.y) if axis == Vector3.AXIS_X else Vector2(p.x, -p.y))
		_tool.set_uv(uv / TILE_METRES)
		_tool.set_normal(normal)
		_tool.add_vertex(p)


func _add_shape(at: Transform3D, size: Vector3) -> void:
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = box
	shape.transform = at
	_body.add_child(shape)


func _add_ramp() -> void:
	var low: Vector3 = RAMP[0]
	var high: Vector3 = RAMP[1]
	var along: Vector3 = high - low
	var turn: Basis = Basis(Vector3.RIGHT, atan2(along.y, -along.z))
	var thickness: float = 0.4
	_add_box(Transform3D(turn, (low + high) * 0.5 - turn.y * thickness * 0.5), Vector3(RAMP[2], thickness, along.length()), STEP_COLOR)


## Walls around the map: 3 m to see, more to bump into.
func _add_edge() -> void:
	var middle: Vector2 = EDGE.get_center()
	for spec: Array in [[Vector3(middle.x, 0, EDGE.position.y - 0.5), Vector3(EDGE.size.x + 2, 0, 1)],
			[Vector3(middle.x, 0, EDGE.end.y + 0.5), Vector3(EDGE.size.x + 2, 0, 1)],
			[Vector3(EDGE.position.x - 0.5, 0, middle.y), Vector3(1, 0, EDGE.size.y)],
			[Vector3(EDGE.end.x + 0.5, 0, middle.y), Vector3(1, 0, EDGE.size.y)]]:
		var at: Vector3 = spec[0]
		var size: Vector3 = spec[1]
		_add_box(Transform3D(Basis.IDENTITY, at + Vector3.UP * EDGE_HEIGHT * 0.5), size + Vector3.UP * EDGE_HEIGHT, WALL_COLOR, false)
		_add_shape(Transform3D(Basis.IDENTITY, at + Vector3.UP * EDGE_SOLID_HEIGHT * 0.5), size + Vector3.UP * EDGE_SOLID_HEIGHT)


## Lane, distances and the edge of the pit. Paint has no thickness to stand on.
func _add_paint() -> void:
	for x: float in [-LANE_HALF, LANE_HALF]:
		_add_line(Rect2(x - 0.06, -LANE_LENGTH, 0.12, LANE_LENGTH), PAINT_COLOR)
	for z: int in range(0, int(LANE_LENGTH) + 1, 5):
		var marked: bool = z == 0 or DISTANCES.has(z)
		for x: float in ([-LANE_HALF] if marked else [-LANE_HALF, LANE_HALF - 0.8]):
			_add_line(Rect2(x, -z - 0.1, LANE_HALF * 2.0 if marked else 0.8, 0.2 if marked else 0.1), PAINT_COLOR)
	for z: int in DISTANCES:
		_add_label(str(z), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-4.4, 0.02, -z + 1.3)), 0.018)
		# A post next to the lane, readable from the other end.
		_add_box(Transform3D(Basis.IDENTITY, Vector3(-8, 0.9, -z)), Vector3(1.6, 1.8, 0.3), WALL_COLOR)
		_add_label(str(z), Transform3D(Basis.IDENTITY, Vector3(-8, 1.0, -z + 0.16)), 0.01)
	var rim: Rect2 = PIT.grow(0.4)
	_add_line(Rect2(rim.position, Vector2(rim.size.x, 0.4)), DANGER_COLOR)
	_add_line(Rect2(rim.position.x, PIT.end.y, rim.size.x, 0.4), DANGER_COLOR)
	_add_line(Rect2(rim.position.x, PIT.position.y, 0.4, PIT.size.y), DANGER_COLOR)
	_add_line(Rect2(PIT.end.x, PIT.position.y, 0.4, PIT.size.y), DANGER_COLOR)


func _add_line(area: Rect2, color: Color) -> void:
	var y: float = 0.015
	var corners: Array[Vector3] = [Vector3(area.position.x, y, area.end.y), Vector3(area.position.x, y, area.position.y),
			Vector3(area.end.x, y, area.position.y), Vector3(area.end.x, y, area.end.y)]
	_add_quad(corners, Vector3.UP, color)


func _add_label(text: String, at: Transform3D, pixel: float) -> void:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font = HudStyle.FONT
	label.font_size = 96
	label.outline_size = 0
	label.pixel_size = pixel
	label.modulate = PAINT_COLOR
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.double_sided = false
	label.transform = at
	add_child(label)


func _add_kill_zone() -> void:
	var zone: KillZone = KillZone.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(PIT.size.x, 4.0, PIT.size.y)
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = box
	zone.add_child(shape)
	zone.position = Vector3(PIT.get_center().x, KILL_TOP - 2.0, PIT.get_center().y)
	add_child(zone)


func _add_markers() -> void:
	for marker: String in MARKERS:
		_add_marker(marker, MARKERS[marker][0], MARKERS[marker][1])
	for group: StringName in SPAWNS:
		var team: int = 0 if group == &"spawn_team0" else 1
		for i: int in SPAWNS[group].size():
			_add_marker("spawn_t%d_%02d" % [team, i + 1], SPAWNS[group][i], 180.0 * team, group)
	for i: int in COVER_POINTS.size():
		_add_marker("point_%02d" % (i + 1), COVER_POINTS[i], 0.0, &"cover_point")


func _add_marker(marker_name: String, at: Vector3, yaw: float, group: StringName = &"") -> void:
	var marker: Marker3D = Marker3D.new()
	marker.name = marker_name
	marker.position = at
	marker.rotation_degrees.y = yaw
	add_child(marker)
	if not group.is_empty():
		marker.add_to_group(group)


func _bake() -> void:
	navigation_mesh = NavigationMesh.new()
	navigation_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	navigation_mesh.geometry_collision_mask = Layers.WORLD
	navigation_mesh.cell_size = 0.25
	navigation_mesh.cell_height = 0.25
	navigation_mesh.agent_radius = 0.5
	navigation_mesh.agent_height = 2.0
	navigation_mesh.agent_max_climb = 0.25
	bake_navigation_mesh(false)


## Concrete slabs of a metre, with darker joints: also a scale to measure by.
func _make_material() -> ShaderMaterial:
	var noise: RandomNumberGenerator = RandomNumberGenerator.new()
	noise.seed = 20
	var image: Image = Image.create(64, 64, true, Image.FORMAT_RGB8)
	for y: int in 64:
		for x: int in 64:
			var slab: float = 0.94 if (x / 32 + y / 32) % 2 == 0 else 1.0
			var joint: bool = x % 32 == 0 or y % 32 == 0
			var value: float = 0.68 if joint else slab - noise.randf() * 0.06
			image.set_pixel(x, y, Color(value, value, value))
	image.generate_mipmaps()
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = CheapMaterials.BAKED
	material.set_shader_parameter(&"base_texture", ImageTexture.create_from_image(image))
	return material
