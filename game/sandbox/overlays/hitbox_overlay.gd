extends Node3D
## Outlines of the shapes that bullets hit: head yellow, body white. Seen through everything. The lines turn with the camera so that they run
## along the edge of each shape and never across its middle, where one aims. Two small shared meshes; only transforms change.

const HEAD_COLOR: Color = Color(1.0, 0.9, 0.2)
const BODY_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)
const SEGMENTS: int = 32

## Character -> [head, body], MeshInstance3Ds.
var outlines: Dictionary[Character, Array] = {}

var _tools: SandboxTools
var _circle: ArrayMesh
var _can: ArrayMesh
var _head_material: StandardMaterial3D = SandboxOverlays.make_material(HEAD_COLOR, true)
var _body_material: StandardMaterial3D = SandboxOverlays.make_material(BODY_COLOR, true)


func _init(of: SandboxTools) -> void:
	_tools = of
	var ring: PackedVector3Array = SandboxOverlays.make_arc(1.0, 0.0, TAU, SEGMENTS)
	var circle: PackedVector3Array = []
	var can: PackedVector3Array = []
	for i: int in SEGMENTS:
		for point: Vector3 in [ring[i], ring[i + 1]]:
			circle.append(Vector3(point.x, point.z, 0.0))
			can.append(point + Vector3.UP * 0.5)
		for point: Vector3 in [ring[i], ring[i + 1]]:
			can.append(point + Vector3.DOWN * 0.5)
	for x: float in [-1.0, 1.0]:
		can.append_array([Vector3(x, -0.5, 0.0), Vector3(x, 0.5, 0.0)])
	_circle = _make_lines(circle)
	_can = _make_lines(can)
	Game.character_unregistered.connect(_forget)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	for c: Character in Game.characters:
		if not outlines.has(c):
			outlines[c] = [SandboxOverlays.make_instance(_circle, _head_material), SandboxOverlays.make_instance(_can, _body_material)]
			add_child(outlines[c][0])
			add_child(outlines[c][1])
		_place(c, camera, outlines[c][0], outlines[c][1])


func _place(c: Character, camera: Camera3D, head: MeshInstance3D, body: MeshInstance3D) -> void:
	# From inside their own the player would see only lines all around.
	var seen: bool = c.alive and (c != _tools.player or _tools.session.controller.third_person)
	head.visible = seen
	body.visible = seen
	if not seen:
		return
	var at: Transform3D = c.get_global_transform_interpolated()
	var sphere: SphereShape3D = (c.head_hitbox.get_node("Shape") as CollisionShape3D).shape as SphereShape3D
	var cylinder: CylinderShape3D = (c.body_hitbox.get_node("Shape") as CollisionShape3D).shape as CylinderShape3D
	var middle: Vector3 = at * c.head_hitbox.position
	var to_camera: Vector3 = camera.global_position - middle
	if to_camera.length() > 0.01 and absf(to_camera.normalized().y) < 0.999:
		head.global_transform = Transform3D(Basis.looking_at(to_camera).scaled(Vector3.ONE * sphere.radius), middle)
	middle = at * c.body_hitbox.position
	to_camera = camera.global_position - middle
	var turn: Basis = Basis(Vector3.UP, atan2(to_camera.x, to_camera.z))
	body.global_transform = Transform3D(turn.scaled(Vector3(cylinder.radius, cylinder.height, cylinder.radius)), middle)


func _forget(c: Character) -> void:
	if outlines.has(c):
		for node: Node in outlines[c]:
			node.queue_free()
		outlines.erase(c)


static func _make_lines(points: PackedVector3Array) -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return mesh
