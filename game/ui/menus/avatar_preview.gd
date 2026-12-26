class_name AvatarPreview
extends SubViewportContainer
## A slowly turning avatar model in its own 3D world, glow recoloured to the team.

const PATHS: Dictionary[StringName, String] = {
	&"male": "res://assets/avatars/avatar_male.glb",
	&"female": "res://assets/avatars/avatar_female.glb",
}
const WEAPON: WeaponDef = preload("res://game/weapons/defs/smg.tres")
const TURN_RATE: float = 0.6

var _pivot: Node3D = Node3D.new()


static func is_available(avatar: StringName) -> bool:
	return ResourceLoader.exists(PATHS[avatar])


func _init(avatar: StringName, color: Color, view_size: Vector2i) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = view_size
	var viewport: SubViewport = SubViewport.new()
	viewport.size = view_size
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 30.0
	camera.position = Vector3(0, 0.95, 3.9)
	viewport.add_child(camera)
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.45, 0.55, 0.75)
	environment.ambient_light_energy = 0.8
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	_add_light(viewport, Vector3(-35, 30, 0), Color(0.95, 0.97, 1.0), 1.6)
	_add_light(viewport, Vector3(-10, -140, 0), color, 1.8)
	viewport.add_child(_pivot)
	var scene: PackedScene = load(PATHS[avatar]) as PackedScene if is_available(avatar) else null
	if scene == null:
		return
	var model: Node3D = scene.instantiate() as Node3D
	_pivot.add_child(model)
	_add_weapon(model)
	TeamGlow.apply(model, color, 1.0)
	_play_idle(model)


func _process(delta: float) -> void:
	_pivot.rotation.y = wrapf(_pivot.rotation.y + delta * TURN_RATE, -PI, PI)


func _add_light(parent: Node, degrees: Vector3, color: Color, energy: float) -> void:
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = degrees
	light.light_color = color
	light.light_energy = energy
	parent.add_child(light)


func _add_weapon(model: Node3D) -> void:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var hand: BoneAttachment3D = BoneAttachment3D.new()
	hand.bone_name = "weapon_r"
	skeleton.add_child(hand)
	var weapon: Node3D = WEAPON.instantiate_model()
	weapon.basis = AvatarVisual.ATTACH_GUN * Basis(Vector3.UP, PI)
	hand.add_child(weapon)


func _play_idle(model: Node) -> void:
	var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return
	var player: AnimationPlayer = players[0] as AnimationPlayer
	if player.has_animation(&"idle"):
		player.get_animation(&"idle").loop_mode = Animation.LOOP_LINEAR
		player.play(&"idle")
