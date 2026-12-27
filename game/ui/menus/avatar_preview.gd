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
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 30.0
	camera.position = Vector3(0, 0.95, 3.9)
	viewport.add_child(camera)
	viewport.add_child(_pivot)
	var scene: PackedScene = load(PATHS[avatar]) as PackedScene if is_available(avatar) else null
	if scene == null:
		return
	var model: Node3D = scene.instantiate() as Node3D
	_pivot.add_child(model)
	_add_weapon(model)
	CheapMaterials.apply_lit(model, color, true)
	_play_idle(model)


func _process(delta: float) -> void:
	_pivot.rotation.y = wrapf(_pivot.rotation.y + delta * TURN_RATE, -PI, PI)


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
