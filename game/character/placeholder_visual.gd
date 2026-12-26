class_name PlaceholderVisual
extends CharacterVisual
## Capsule stand-in: dark body with team-coloured glow, a visor, and a box for the weapon.

var _body: MeshInstance3D
var _head: Node3D
var _weapon: MeshInstance3D
var _glow: StandardMaterial3D = StandardMaterial3D.new()


func _on_bound() -> void:
	var dark: StandardMaterial3D = StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.11, 0.14)
	dark.metallic = 0.4
	dark.roughness = 0.45
	_glow.emission_enabled = true
	_glow.emission_energy_multiplier = 1.6
	_body = MeshInstance3D.new()
	var capsule: CapsuleMesh = CapsuleMesh.new()
	capsule.radius = 0.28
	capsule.height = 1.5
	_body.mesh = capsule
	_body.material_override = dark
	_body.position.y = 0.75
	add_child(_body)
	for height: float in [0.35, 0.8, 1.2]:
		var ring: MeshInstance3D = MeshInstance3D.new()
		var torus: TorusMesh = TorusMesh.new()
		torus.inner_radius = 0.265
		torus.outer_radius = 0.3
		ring.mesh = torus
		ring.material_override = _glow
		ring.position.y = height - 0.75
		_body.add_child(ring)
	_head = Node3D.new()
	add_child(_head)
	_add_box(_head, Vector3(0.26, 0.28, 0.28), Vector3.ZERO, dark)
	_add_box(_head, Vector3(0.22, 0.08, 0.02), Vector3(0, 0.02, -0.15), _glow)
	_weapon = _add_box(self, Vector3(0.05, 0.08, 0.55), Vector3.ZERO, _glow)
	character.identity_changed.connect(_refresh_identity)
	character.died.connect(_on_died)
	character.respawned.connect(_on_respawned)
	_refresh_identity()


func _process(_delta: float) -> void:
	if not character.alive:
		return
	var squash: float = character.get_hull_height() / character.tuning.stand_height
	_body.scale.y = squash
	_body.position.y = 0.75 * squash
	_head.position.y = character.head_hitbox.position.y
	_head.rotation.x = character.pitch
	_weapon.position = Vector3(0.28, _head.position.y - 0.32, -0.35)
	_weapon.rotation.x = character.pitch


func get_muzzle_position() -> Vector3:
	return _weapon.global_transform * Vector3(0, 0, -0.3)


func _refresh_identity() -> void:
	var color: Color = Game.team_color(character.team)
	_glow.albedo_color = color
	_glow.emission = color


func _on_died(_killer: Character, _weapon_id: StringName, _headshot: bool) -> void:
	rotation.x = PI * 0.5
	position.y = 0.3


func _on_respawned() -> void:
	rotation.x = 0.0
	position.y = 0.0


func _add_box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = at
	mesh.material_override = material
	parent.add_child(mesh)
	return mesh
