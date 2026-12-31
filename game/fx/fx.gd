extends Node3D
## Autoload `Fx`: pooled, fire-and-forget tracers, impacts, muzzle flashes and sounds.
## Everything is procedural; nothing here affects gameplay.

const SHOCKWAVE: Shader = preload("res://game/fx/shockwave.gdshader")
const HALO: Shader = preload("res://game/fx/halo.gdshader")
const TRACER_POOL: int = 48
const TRACER_SPEED: float = 260.0
const TRACER_LENGTH: float = 5.0
const TRACER_WIDTH: float = 0.018
## A trail that began `held` stays on the muzzle for this long. Then it clears from there at this speed, in m/s, so that no loose
## end floats beside a gun that has moved on.
const TRAIL_HANG_SEC: float = 0.1
const TRAIL_CLEAR_SPEED: float = 60.0
const IMPACT_POOL: int = 32
const FLASH_POOL: int = 12
const FLASH_SEC: float = 0.045
const FLASH_BRIGHTNESS: float = 2.4

const SHOCKWAVE_POOL: int = 4
## The ring is out at the full radius after the first time, and stays there, fading, until the second.
const SHOCKWAVE_GROW_SEC: float = 0.26
const SHOCKWAVE_SEC: float = 0.6
const SHOCKWAVE_WALL: float = 0.55
## Wall and flash are this high and wide for a shockwave of this radius, and grow and shrink with it.
const SHOCKWAVE_SIZED_FOR: float = 5.0
const SHOCKWAVE_FLASH: float = 3.4
const SHOCKWAVE_FLASH_SEC: float = 0.16
## Above the ground, which is not quite even.
const SHOCKWAVE_LIFT: float = 0.1

const SPLASH_POOL: int = 3
const LIGHTNING_POOL: int = 12
const CELL_POOL: int = 10
const CELL_SEC: float = 0.9
const CELL_GRAVITY: float = 14.0
## A thrown cell flares up as it breaks its contacts and burns out over this time, down to this share of its glow.
const CELL_FADE_SEC: float = 0.5
const CELL_BURNT_GLOW: float = 0.1

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted

## Positional and flat voice pools (game/audio/world_audio.gd).
var sounds: WorldAudio = WorldAudio.new()

var _tracers: Array[Tracer] = []
var _flashes: Array[Flash] = []
var _impacts: Array[GPUParticles3D] = []
var _shockwaves: Array[Shockwave] = []
var _bolts: Array[LightningBolt] = []
var _cells: Array[Cell] = []
var _splashes: Array[Splash] = []
var _next_shockwave: int = 0
var _next_bolt: int = 0
var _next_cell: int = 0
var _next_splash: int = 0
var _next_tracer: int = 0
var _next_flash: int = 0
var _next_impact: int = 0


class Tracer:
	## Counts its uses, for those who hold on to a pooled effect.
	var serial: int = 0
	## Not to move before it has been drawn once.
	var held: bool
	## It began that way.
	var hangs: bool
	var mesh: MeshInstance3D
	var material: StandardMaterial3D
	var from: Vector3
	var direction: Vector3
	var length: float
	var travelled: float
	var width: float
	var color: Color
	## Seconds the whole path stays visible, and how many are left. 0 = only a short piece flies along it.
	var trail_sec: float
	var trail_left: float


class Flash:
	var serial: int = 0
	var mesh: MeshInstance3D
	var time_left: float


## A spent power cell on its way to the ground: a mesh on an arc, nothing solid.
class Cell:
	var mesh: MeshInstance3D
	var glow: StandardMaterial3D
	var velocity: Vector3
	var axis: Vector3
	var spin: float
	var floor_y: float
	var size: float
	var color: Color
	var age: float


class Shockwave:
	var root: Node3D
	## Flat on the ground, as wide as the radius, and a low wall that moves outwards with its front.
	var ring: ShaderMaterial
	var wall: MeshInstance3D
	var wall_material: ShaderMaterial
	var flash: MeshInstance3D
	var age: float


func _ready() -> void:
	# Nodes here move per rendered frame, so physics interpolation must stay off.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i: int in TRACER_POOL:
		_tracers.append(_make_tracer())
	for i: int in FLASH_POOL:
		_flashes.append(_make_flash())
	for i: int in IMPACT_POOL:
		_impacts.append(_make_impact())
	for i: int in SHOCKWAVE_POOL:
		_shockwaves.append(_make_shockwave())
	for i: int in LIGHTNING_POOL:
		_bolts.append(LightningBolt.new())
		add_child(_bolts[i])
	for i: int in CELL_POOL:
		_cells.append(_make_cell())
	for i: int in SPLASH_POOL:
		_splashes.append(Splash.new())
		add_child(_splashes[i])
	add_child(sounds)


func _process(delta: float) -> void:
	if perf_on: perf_core.enter(PerfZones.Id.FX)
	for t: Tracer in _tracers:
		if t.mesh.visible:
			_advance_tracer(t, delta)
	for f: Flash in _flashes:
		if f.time_left > 0.0:
			f.time_left -= delta
			if f.time_left <= 0.0:
				f.mesh.visible = false
	for s: Shockwave in _shockwaves:
		if s.root.visible:
			_advance_shockwave(s, delta)
	for c: Cell in _cells:
		if c.mesh.visible:
			_advance_cell(c, delta)
	if perf_on: perf_core.leave()


## `width_scale` thickens it. With `trail_sec` the path stays behind it for that long, fading. With `held` its first picture is the one
## at the start, not where it has got to one frame later. Null if it would be too short to see.
func tracer(from: Vector3, to: Vector3, color: Color, width_scale: float = 1.0, trail_sec: float = 0.0,
		held: bool = false) -> Tracer:
	var length: float = from.distance_to(to)
	if length < 1.0:
		return null
	var t: Tracer = _tracers[_next_tracer]
	_next_tracer = (_next_tracer + 1) % TRACER_POOL
	t.serial += 1
	t.held = held
	t.hangs = held
	t.from = from
	t.length = length
	t.direction = (to - from) / length
	t.travelled = 0.0
	t.width = TRACER_WIDTH * width_scale
	t.color = color.lerp(Color.WHITE, 0.35)
	t.trail_sec = trail_sec
	t.trail_left = trail_sec
	t.material.albedo_color = t.color
	_turn_tracer(t)
	t.mesh.visible = true
	_place_tracer(t)
	return t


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


func muzzle_flash(at: Vector3, color: Color, size: float = 1.0) -> Flash:
	var f: Flash = _flashes[_next_flash]
	_next_flash = (_next_flash + 1) % FLASH_POOL
	f.serial += 1
	f.time_left = FLASH_SEC
	f.mesh.global_position = at
	f.mesh.scale = Vector3.ONE * randf_range(0.8, 1.25) * size
	f.mesh.visible = true
	(f.mesh.material_override as StandardMaterial3D).albedo_color = flash_color(color)
	return f


## Moves the near end of a tracer, flash or bolt to `muzzle`; the far end stays where the shot landed. False once it is over or,
## for a tracer, on its own way.
func hang(effect: Variant, muzzle: Vector3) -> bool:
	if effect is Flash:
		(effect as Flash).mesh.global_position = muzzle
		return (effect as Flash).time_left > 0.0
	if effect is LightningBolt:
		(effect as LightningBolt).move_start(muzzle)
		return (effect as LightningBolt).visible
	var t: Tracer = effect
	var end: Vector3 = t.from + t.direction * t.length
	if muzzle.distance_to(end) > 0.1:
		t.from = muzzle
		t.length = muzzle.distance_to(end)
		t.direction = (end - muzzle) / t.length
		_turn_tracer(t)
		_place_tracer(t)
	return t.trail_sec > 0.0 and t.trail_sec - t.trail_left < TRAIL_HANG_SEC


## A ring running outwards over the ground to `radius`, with a flash in the middle.
func shockwave(at: Vector3, radius: float, color: Color) -> void:
	var s: Shockwave = _shockwaves[_next_shockwave]
	_next_shockwave = (_next_shockwave + 1) % SHOCKWAVE_POOL
	s.age = 0.0
	s.root.position = at + Vector3.UP * SHOCKWAVE_LIFT
	s.root.scale = Vector3(radius, radius / SHOCKWAVE_SIZED_FOR, radius)
	var hot: Color = color.lerp(Color.WHITE, 0.25)
	s.ring.set_shader_parameter(&"color", hot)
	s.wall_material.set_shader_parameter(&"color", hot)
	(s.flash.material_override as StandardMaterial3D).albedo_color = flash_color(color)
	s.root.visible = true
	_advance_shockwave(s, 0.0)
	impact(at, Vector3.UP, hot, 3.0)


## A jagged flash between two points that lasts `seconds`. See `LightningBolt.strike`.
func lightning(from: Vector3, to: Vector3, color: Color, seconds: float, width: float, swerve: float,
		narrow: float = 1.0) -> LightningBolt:
	var bolt: LightningBolt = _bolts[_next_bolt]
	_next_bolt = (_next_bolt + 1) % LIGHTNING_POOL
	bolt.strike(from, to, color, seconds, width, swerve, narrow)
	return bolt


## Somebody falls into the sea at `at`, a point on its surface.
func splash(at: Vector3) -> void:
	_splashes[_next_splash].burst(at)
	_next_splash = (_next_splash + 1) % SPLASH_POOL


## Throws the spent cell `source` of a weapon model out from `at`, dimmed as it was in the rack. It tumbles, goes dark and is gone within a second.
func eject_cell(source: MeshInstance3D, at: Transform3D, velocity: Vector3, team: Color) -> void:
	var c: Cell = _cells[_next_cell]
	_next_cell = (_next_cell + 1) % CELL_POOL
	c.mesh.mesh = source.mesh
	CheapMaterials.apply_lit(c.mesh, team)
	c.color = CellRack.get_dim_color(CheapMaterials.glow_color(team))
	for i: int in source.mesh.get_surface_count():
		if source.mesh.surface_get_material(i).resource_name.begins_with(CheapMaterials.GLOW_PREFIX):
			c.mesh.set_surface_override_material(i, c.glow)
	c.size = at.basis.get_scale().x
	c.mesh.global_transform = at
	c.velocity = velocity
	c.axis = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1) + 0.01).normalized()
	c.spin = randf_range(11.0, 17.0)
	var below: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at.origin, at.origin + Vector3.DOWN * 4.0, Layers.WORLD)
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_CELL)
	var ground: Dictionary = get_world_3d().direct_space_state.intersect_ray(below)
	if perf_asks: perf_core.leave()
	c.floor_y = ground.position.y + 0.03 if not ground.is_empty() else -INF
	c.age = 0.0
	c.mesh.visible = true
	_advance_cell(c, 0.0)
	impact(at.origin, velocity.normalized(), CheapMaterials.glow_color(team), 0.45)


func play_at(stream: AudioStream, at: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.05) -> void:
	sounds.play_at(stream, at, volume_db, pitch_jitter)


## Non-positional: the local player's own sounds and interface sounds.
func play_flat(stream: AudioStream, volume_db: float = 0.0, bus: StringName = &"SFX", pitch_jitter: float = 0.0) -> void:
	sounds.play_flat(stream, volume_db, bus, pitch_jitter)


## Over-bright, so the middle of the flash clips to white and reads against sunlit walls.
static func flash_color(color: Color) -> Color:
	var hot: Color = color.lerp(Color.WHITE, 0.3) * FLASH_BRIGHTNESS
	hot.a = 1.0
	return hot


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


## A steady camera-facing glow around a light source. The alpha of `color` is its strength.
static func make_halo(size: float, color: Color) -> MeshInstance3D:
	var halo: MeshInstance3D = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * size
	halo.mesh = quad
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = HALO
	material.set_shader_parameter(&"color", color)
	material.set_shader_parameter(&"strength", color.a)
	halo.material_override = material
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return halo


static func make_additive_material() -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	return material


func _turn_tracer(t: Tracer) -> void:
	var up: Vector3 = Vector3.UP if absf(t.direction.y) < 0.99 else Vector3.RIGHT
	t.mesh.basis = Basis.looking_at(t.direction, up)


func _place_tracer(t: Tracer) -> void:
	var held: bool = t.held
	t.held = false
	_advance_tracer(t, 0.0)
	t.held = held


func _advance_tracer(t: Tracer, delta: float) -> void:
	if t.held:
		t.held = false
		return
	t.travelled += TRACER_SPEED * delta
	if t.trail_sec > 0.0:
		_advance_trail(t, delta)
		return
	var head: float = minf(t.travelled + TRACER_LENGTH, t.length)
	if t.travelled >= t.length:
		t.mesh.visible = false
		return
	t.mesh.global_position = t.from + t.direction * (t.travelled + head) * 0.5
	t.mesh.scale = Vector3(t.width, t.width, head - t.travelled)


func _advance_trail(t: Tracer, delta: float) -> void:
	t.trail_left -= delta
	if t.trail_left <= 0.0:
		t.mesh.visible = false
		return
	var head: float = minf(t.travelled + TRACER_LENGTH, t.length)
	var left: float = t.trail_left / t.trail_sec
	var tail: float = maxf(0.0, t.trail_sec - t.trail_left - TRAIL_HANG_SEC) * TRAIL_CLEAR_SPEED if t.hangs else 0.0
	if tail >= head:
		t.mesh.visible = false
		return
	t.mesh.global_position = t.from + t.direction * (tail + head) * 0.5
	t.mesh.scale = Vector3(t.width, t.width, head - tail)
	t.material.albedo_color = Color(t.color, left * left)


func _advance_cell(c: Cell, delta: float) -> void:
	c.age += delta
	if c.age >= CELL_SEC:
		c.mesh.visible = false
		return
	c.velocity.y -= CELL_GRAVITY * delta
	var at: Vector3 = c.mesh.global_position + c.velocity * delta
	if at.y < c.floor_y and c.velocity.y < 0.0:
		at.y = c.floor_y
		c.velocity = Vector3(c.velocity.x * 0.5, -c.velocity.y * 0.35, c.velocity.z * 0.5)
		c.spin *= 0.5
	var turned: Basis = c.mesh.global_basis.orthonormalized().rotated(c.axis, c.spin * delta)
	# From the size it had on screen to its own, and away to nothing at the end.
	var size: float = lerpf(c.size, 1.0, minf(1.0, c.age / 0.3)) * (1.0 - smoothstep(CELL_SEC - 0.15, CELL_SEC, c.age))
	c.mesh.global_transform = Transform3D(turned.scaled(Vector3.ONE * maxf(size, 0.01)), at)
	c.glow.albedo_color = Color(c.color * lerpf(1.0, CELL_BURNT_GLOW, minf(1.0, c.age / CELL_FADE_SEC)), 1.0)


func _advance_shockwave(s: Shockwave, delta: float) -> void:
	s.age += delta
	if s.age >= SHOCKWAVE_SEC:
		s.root.visible = false
		return
	var out: float = clampf(s.age / SHOCKWAVE_GROW_SEC, 0.0, 1.0)
	var front: float = maxf(0.05, 1.0 - (1.0 - out) * (1.0 - out))
	var left: float = 1.0 - smoothstep(SHOCKWAVE_GROW_SEC * 0.8, SHOCKWAVE_SEC, s.age)
	s.ring.set_shader_parameter(&"front", front)
	s.ring.set_shader_parameter(&"strength", left)
	s.wall.scale = Vector3(front, 1.0, front)
	s.wall_material.set_shader_parameter(&"front", front)
	s.wall_material.set_shader_parameter(&"strength", left * left)
	var flash: float = 1.0 - s.age / SHOCKWAVE_FLASH_SEC
	s.flash.visible = flash > 0.0
	var size: float = SHOCKWAVE_FLASH * (1.0 - flash * flash * 0.5)
	s.flash.scale = Vector3.ONE * size * s.root.scale.y / s.root.scale
	(s.flash.material_override as StandardMaterial3D).albedo_color.a = maxf(0.0, flash)


func _make_cell() -> Cell:
	var c: Cell = Cell.new()
	c.mesh = MeshInstance3D.new()
	c.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	c.mesh.visible = false
	c.glow = StandardMaterial3D.new()
	c.glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add_child(c.mesh)
	return c


func _make_shockwave() -> Shockwave:
	var s: Shockwave = Shockwave.new()
	s.root = Node3D.new()
	s.root.visible = false
	var ring: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(2, 2)
	ring.mesh = plane
	s.ring = _make_shockwave_material(false)
	ring.material_override = s.ring
	s.wall = MeshInstance3D.new()
	var tube: CylinderMesh = CylinderMesh.new()
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = SHOCKWAVE_WALL
	tube.radial_segments = 40
	tube.rings = 0
	tube.cap_top = false
	tube.cap_bottom = false
	s.wall.mesh = tube
	s.wall.position.y = SHOCKWAVE_WALL * 0.5 - SHOCKWAVE_LIFT
	s.wall_material = _make_shockwave_material(true)
	s.wall.material_override = s.wall_material
	s.flash = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	s.flash.mesh = quad
	var material: StandardMaterial3D = make_glow_material(Color.WHITE)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	s.flash.material_override = material
	s.flash.position.y = 0.4
	for mesh: MeshInstance3D in [ring, s.wall, s.flash]:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.root.add_child(mesh)
	add_child(s.root)
	return s


func _make_shockwave_material(upright: bool) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHOCKWAVE
	material.set_shader_parameter(&"upright", upright)
	return material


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
	quad.size = Vector2(0.7, 0.7)
	f.mesh.mesh = quad
	var material: StandardMaterial3D = make_glow_material(Color.WHITE)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	f.mesh.material_override = material
	f.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.mesh.visible = false
	add_child(f.mesh)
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
