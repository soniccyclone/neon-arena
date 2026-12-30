class_name LightningBolt
extends MeshInstance3D
## A jagged flash from one point to another, for the volt rifle: one ribbon of 56 triangles with an unlit additive shader, no
## light. Its two ends are exactly where they were asked for; between them it swerves a little to the sides, and it takes a new
## shape a few times while it fades. Only a picture: what it stands for is decided elsewhere.

const SHADER: Shader = preload("res://game/fx/lightning.gdshader")
## As many as the shader has room for.
const POINTS: int = 29
## Full brightness for this long, then it fades.
const FLASH_SEC: float = 0.045
const BRIGHTNESS: float = 1.5
## New shapes after these shares of its life.
const REROLL_AT: Array[float] = [0.3, 0.62]
## Farthest swerve in metres, however long the bolt is.
const WOBBLE_MAX: float = 0.32

static var _ribbon: ArrayMesh = null

## Model space, like `points`.
var from: Vector3
var to: Vector3
var points: PackedVector3Array = PackedVector3Array()
## Counts the strikes, for those who hold on to a pooled bolt.
var serial: int = 0
var life: float = 0.0
var age: float = 0.0
var wobble: float = 0.0

var _material: ShaderMaterial = ShaderMaterial.new()
var _rerolls: int = 0
var _narrow: float = 1.0


func _init() -> void:
	if _ribbon == null:
		_ribbon = _make_ribbon()
	mesh = _ribbon
	_material.shader = SHADER
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	points.resize(POINTS)
	visible = false


## Draws it with the field of view of the first-person weapon, for one that is a child of the weapon.
func use_weapon_view(view: ViewTuning) -> void:
	_material.set_shader_parameter(&"weapon_fov", view.viewmodel_fov)
	_material.set_shader_parameter(&"depth_scale", view.viewmodel_depth_scale)


## `width`: half, in metres. `swerve`: to the sides, in metres, at most WOBBLE_MAX. `narrow`: swerves by at most this share
## of the way from the start, for whoever looks along it.
func strike(start: Vector3, end: Vector3, color: Color, seconds: float, width: float, swerve: float,
		narrow: float = 1.0) -> void:
	serial += 1
	from = start
	to = end
	life = maxf(seconds, 0.02)
	age = 0.0
	wobble = minf(swerve, WOBBLE_MAX)
	_narrow = narrow
	_rerolls = 0
	_material.set_shader_parameter(&"color", color)
	_material.set_shader_parameter(&"width", width)
	custom_aabb = AABB(from, Vector3.ZERO).expand(to).grow(WOBBLE_MAX + width)
	visible = true
	_roll()
	advance(0.0)


## Moves the near end, with the shape as it is: for a gun that moves on meanwhile.
func move_start(start: Vector3) -> void:
	var shift: Vector3 = start - from
	from = start
	for i: int in POINTS:
		points[i] += shift * (1.0 - float(i) / (POINTS - 1))
	points[POINTS - 1] = to
	_material.set_shader_parameter(&"points", points)
	custom_aabb = custom_aabb.expand(from)


func _process(delta: float) -> void:
	if visible:
		advance(delta)


func advance(delta: float) -> void:
	age += delta
	if age >= life:
		visible = false
		return
	if _rerolls < REROLL_AT.size() and age >= REROLL_AT[_rerolls] * life:
		_rerolls += 1
		_roll()
	_material.set_shader_parameter(&"strength", get_strength())


## 1.5 in the flash, then falling to 0.
func get_strength() -> float:
	if age <= FLASH_SEC:
		return BRIGHTNESS
	var left: float = 1.0 - (age - FLASH_SEC) / maxf(0.001, life - FLASH_SEC)
	return left * left


## A new shape between the same two ends.
func _roll() -> void:
	var along: Vector3 = to - from
	var direction: Vector3 = along.normalized() if along.length() > 0.001 else Vector3.FORWARD
	var side: Vector3 = direction.cross(Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT).normalized()
	var up: Vector3 = side.cross(direction)
	var turn: float = randf() * TAU
	for i: int in POINTS:
		var share: float = float(i) / (POINTS - 1)
		if i > 0 and i < POINTS - 1:
			share += randf_range(-0.3, 0.3) / (POINTS - 1)
		# Shorter pieces near the start, where the shooter sees them long.
		share = lerpf(share, share * share, 0.55)
		# To the other side at every point, more or less: that is what makes it jagged. Nothing at both ends.
		turn += PI + randf_range(-1.0, 1.0)
		var most: float = minf(wobble, along.length() * share * _narrow)
		var off: float = most * randf_range(0.45, 1.0) * minf(1.0, sin(PI * share) * 2.5)
		points[i] = from + along * share + (side * cos(turn) + up * sin(turn)) * off
	points[0] = from
	points[POINTS - 1] = to
	_material.set_shader_parameter(&"points", points)


static func _make_ribbon() -> ArrayMesh:
	var vertices: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var index: PackedInt32Array = PackedInt32Array()
	for i: int in POINTS:
		for side: int in 2:
			vertices.append(Vector3(i, side * 2 - 1, 0))
			uvs.append(Vector2(side, float(i) / (POINTS - 1)))
		if i > 0:
			var n: int = i * 2
			index.append_array([n - 2, n - 1, n, n, n - 1, n + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	var ribbon: ArrayMesh = ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return ribbon
