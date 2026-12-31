class_name SandboxOverlays
extends Node
## Draws the overlays that are switched on in `SandboxTools`. Each is a node of its own that exists only while its flag is set. They run in
## a frozen game too. Nothing they put on the screen touches the crosshair: see `keep_clear`.

const CLASSES: Dictionary[StringName, GDScript] = {
	&"show_hitboxes": preload("res://game/sandbox/overlays/hitbox_overlay.gd"),
	&"show_reach": preload("res://game/sandbox/overlays/reach_overlay.gd"),
	&"show_damage_numbers": preload("res://game/sandbox/overlays/damage_overlay.gd"),
	&"show_speed": preload("res://game/sandbox/overlays/speed_overlay.gd"),
	&"show_distance": preload("res://game/sandbox/overlays/distance_overlay.gd"),
	&"show_roles": preload("res://game/sandbox/overlays/roles_overlay.gd"),
	&"show_swings": preload("res://game/sandbox/overlays/swing_overlay.gd"),
}
## Half the size of the square in the middle of the screen that stays free, in pixels of a screen 720 high.
const CLEAR: float = 34.0

var tools: SandboxTools
## The nodes of the flags that are on.
var active: Dictionary[StringName, Node] = {}

var _layer: CanvasLayer


func _init(of: SandboxTools) -> void:
	tools = of
	name = "SandboxOverlays"
	process_mode = Node.PROCESS_MODE_ALWAYS
	tools.overlay_changed.connect(_on_changed)


func _on_changed(flag: StringName, on: bool) -> void:
	if not on:
		if active.has(flag):
			active[flag].queue_free()
			active[flag].get_parent().remove_child(active[flag])
			active.erase(flag)
		return
	if active.has(flag):
		return
	var node: Node = CLASSES[flag].new(tools)
	active[flag] = node
	if node is Control:
		if _layer == null:
			_layer = CanvasLayer.new()
			_layer.layer = 6 # Above the HUD and its scope, below the menus.
			add_child(_layer)
		(node as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(node)
	else:
		add_child(node)


## `rect` moved out of the middle of the screen, if it reaches into it: up, or to the right.
static func keep_clear(rect: Rect2, view: Vector2, upwards: bool) -> Rect2:
	var middle: Rect2 = Rect2(view * 0.5 - Vector2.ONE * CLEAR, Vector2.ONE * CLEAR * 2.0)
	if rect.intersects(middle):
		if upwards:
			rect.position.y = middle.position.y - rect.size.y
		else:
			rect.position.x = middle.end.x
	return rect


## A bright unlit material. `on_top` shows through everything.
static func make_material(color: Color, on_top: bool) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	material.no_depth_test = on_top
	material.albedo_color = color
	return material


static func make_instance(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # They are placed anew in every frame.
	return node


## Flat stripes on the ground, `width` metres wide, each along a row of points.
static func make_stripes(lines: Array[PackedVector3Array], width: float) -> ArrayMesh:
	var corners: PackedVector3Array = []
	for points: PackedVector3Array in lines:
		for i: int in points.size() - 1:
			var side: Vector3 = (points[i + 1] - points[i]).normalized().cross(Vector3.UP) * width * 0.5
			corners.append_array([points[i] - side, points[i] + side, points[i + 1] + side, points[i] - side, points[i + 1] + side, points[i + 1] - side])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Points on a circle around the origin, from one angle to another. 0 is -Z, positive turns left.
static func make_arc(radius: float, from: float, to: float, pieces: int) -> PackedVector3Array:
	var points: PackedVector3Array = []
	for i: int in pieces + 1:
		points.append(Vector3.FORWARD.rotated(Vector3.UP, lerpf(from, to, float(i) / pieces)) * radius)
	return points
