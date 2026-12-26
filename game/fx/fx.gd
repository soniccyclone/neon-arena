extends Node3D
## Autoload `Fx`: pooled, fire-and-forget tracers, impacts, muzzle flashes and sounds.
## Everything is procedural; nothing here affects gameplay.

const TRACER_POOL: int = 48
const TRACER_SPEED: float = 260.0
const TRACER_LENGTH: float = 5.0
const TRACER_WIDTH: float = 0.018
const IMPACT_POOL: int = 32
const FLASH_POOL: int = 12
const FLASH_SEC: float = 0.045
const VOICES_3D: int = 40
const VOICES_2D: int = 10

var _tracers: Array[Tracer] = []
var _flashes: Array[Flash] = []
var _impacts: Array[GPUParticles3D] = []
var _voices_3d: Array[AudioStreamPlayer3D] = []
var _voices_2d: Array[AudioStreamPlayer] = []
var _next_tracer: int = 0
var _next_flash: int = 0
var _next_impact: int = 0
var _next_3d: int = 0
var _next_2d: int = 0


class Tracer:
	var mesh: MeshInstance3D
	var material: StandardMaterial3D
	var from: Vector3
	var direction: Vector3
	var length: float
	var travelled: float


class Flash:
	var mesh: MeshInstance3D
	var light: OmniLight3D
	var time_left: float


func _ready() -> void:
	# Nodes here move per rendered frame, so physics interpolation must stay off.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i: int in TRACER_POOL:
		_tracers.append(_make_tracer())
	for i: int in FLASH_POOL:
		_flashes.append(_make_flash())
	for i: int in IMPACT_POOL:
		_impacts.append(_make_impact())
	for i: int in VOICES_3D:
		var voice: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
		voice.bus = &"SFX"
		voice.unit_size = 9.0
		voice.max_distance = 90.0
		add_child(voice)
		_voices_3d.append(voice)
	for i: int in VOICES_2D:
		var voice: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(voice)
		_voices_2d.append(voice)


func _process(delta: float) -> void:
	for t: Tracer in _tracers:
		if t.mesh.visible:
			_advance_tracer(t, delta)
	for f: Flash in _flashes:
		if f.time_left > 0.0:
			f.time_left -= delta
			if f.time_left <= 0.0:
				f.mesh.visible = false
				f.light.visible = false


func tracer(from: Vector3, to: Vector3, color: Color) -> void:
	var length: float = from.distance_to(to)
	if length < 1.0:
		return
	var t: Tracer = _tracers[_next_tracer]
	_next_tracer = (_next_tracer + 1) % TRACER_POOL
	t.from = from
	t.length = length
	t.direction = (to - from) / length
	t.travelled = 0.0
	t.material.albedo_color = color.lerp(Color.WHITE, 0.35)
	var up: Vector3 = Vector3.UP if absf(t.direction.y) < 0.99 else Vector3.RIGHT
	t.mesh.basis = Basis.looking_at(t.direction, up)
	t.mesh.visible = true
	_advance_tracer(t, 0.0)


## Burst of sparks. `normal` is the surface normal, `scale_factor` grows the burst.
func impact(at: Vector3, normal: Vector3, color: Color, scale_factor: float = 1.0) -> void:
	var p: GPUParticles3D = _impacts[_next_impact]
	_next_impact = (_next_impact + 1) % IMPACT_POOL
	var up: Vector3 = Vector3.UP if absf(normal.y) < 0.99 else Vector3.RIGHT
	p.global_transform = Transform3D(Basis.looking_at(normal, up), at + normal * 0.02)
	var material: ParticleProcessMaterial = p.process_material as ParticleProcessMaterial
	material.color = color
	material.scale_min = 0.6 * scale_factor
	material.scale_max = 1.4 * scale_factor
	p.restart()


func muzzle_flash(at: Vector3, color: Color, show_mesh: bool = true) -> void:
	var f: Flash = _flashes[_next_flash]
	_next_flash = (_next_flash + 1) % FLASH_POOL
	f.time_left = FLASH_SEC
	f.mesh.global_position = at
	f.mesh.scale = Vector3.ONE * randf_range(0.8, 1.25)
	f.mesh.visible = show_mesh
	(f.mesh.material_override as StandardMaterial3D).albedo_color = color.lerp(Color.WHITE, 0.4)
	f.light.global_position = at
	f.light.light_color = color
	f.light.visible = true


func play_at(stream: AudioStream, at: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.05) -> void:
	if stream == null:
		return
	var voice: AudioStreamPlayer3D = _voices_3d[_next_3d]
	_next_3d = (_next_3d + 1) % VOICES_3D
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	voice.global_position = at
	voice.play()


## Non-positional: the local player's own sounds and interface sounds.
func play_flat(stream: AudioStream, volume_db: float = 0.0, bus: StringName = &"SFX", pitch_jitter: float = 0.0) -> void:
	if stream == null:
		return
	var voice: AudioStreamPlayer = _voices_2d[_next_2d]
	_next_2d = (_next_2d + 1) % VOICES_2D
	voice.stream = stream
	voice.bus = bus
	voice.volume_db = volume_db
	voice.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	voice.play()


## Additive, unshaded, soft round glow. Shared look for every flash.
static func make_glow_material(color: Color) -> StandardMaterial3D:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.18, 0.45, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0)])
	var texture: GradientTexture2D = GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	var material: StandardMaterial3D = make_additive_material()
	material.albedo_texture = texture
	material.albedo_color = color
	return material


static func make_additive_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	return material


func _advance_tracer(t: Tracer, delta: float) -> void:
	t.travelled += TRACER_SPEED * delta
	var head: float = minf(t.travelled + TRACER_LENGTH, t.length)
	if t.travelled >= t.length:
		t.mesh.visible = false
		return
	t.mesh.global_position = t.from + t.direction * (t.travelled + head) * 0.5
	t.mesh.scale = Vector3(TRACER_WIDTH, TRACER_WIDTH, head - t.travelled)


func _make_tracer() -> Tracer:
	var t: Tracer = Tracer.new()
	t.material = make_additive_material()
	t.mesh = MeshInstance3D.new()
	t.mesh.mesh = BoxMesh.new()
	t.mesh.material_override = t.material
	t.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.mesh.visible = false
	add_child(t.mesh)
	return t


func _make_flash() -> Flash:
	var f: Flash = Flash.new()
	f.mesh = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.4, 0.4)
	f.mesh.mesh = quad
	var material: StandardMaterial3D = make_glow_material(Color.WHITE)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	f.mesh.material_override = material
	f.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.mesh.visible = false
	f.light = OmniLight3D.new()
	f.light.omni_range = 5.0
	f.light.light_energy = 1.6
	f.light.visible = false
	add_child(f.mesh)
	add_child(f.light)
	return f


func _make_impact() -> GPUParticles3D:
	var p: GPUParticles3D = GPUParticles3D.new()
	p.amount = 10
	p.lifetime = 0.35
	p.one_shot = true
	p.explosiveness = 1.0
	p.emitting = false
	p.visibility_aabb = AABB(Vector3.ONE * -2.0, Vector3.ONE * 4.0)
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY
	var process: ParticleProcessMaterial = ParticleProcessMaterial.new()
	process.direction = Vector3(0, 0, -1)
	process.spread = 55.0
	process.initial_velocity_min = 1.5
	process.initial_velocity_max = 5.5
	process.gravity = Vector3(0, -11, 0)
	var shrink: Curve = Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	var shrink_texture: CurveTexture = CurveTexture.new()
	shrink_texture.curve = shrink
	process.scale_curve = shrink_texture
	p.process_material = process
	var spark: BoxMesh = BoxMesh.new()
	spark.size = Vector3(0.012, 0.075, 0.012)
	var material: StandardMaterial3D = make_additive_material()
	material.vertex_color_use_as_albedo = true
	spark.material = material
	p.draw_pass_1 = spark
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p
