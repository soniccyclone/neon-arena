class_name PlaceholderWeapons
extends RefCounted
## Box-built stand-ins used until `WeaponDef.model` is set. Barrel along -Z, origin at the grip.


static func build(def: WeaponDef) -> Node3D:
	var root: Node3D = Node3D.new()
	var dark: StandardMaterial3D = _material(Color(0.2, 0.22, 0.27), 0.0)
	var glow: StandardMaterial3D = _material(Color(0.1, 0.9, 1.0), 1.8)
	match def.id:
		&"katana":
			_box(root, Vector3(0.028, 0.034, 0.24), Vector3(0, 0, 0.05), dark)
			_box(root, Vector3(0.075, 0.075, 0.012), Vector3(0, 0, -0.08), glow)
			_box(root, Vector3(0.008, 0.032, 0.72), Vector3(0, 0, -0.45), dark)
			_box(root, Vector3(0.01, 0.006, 0.72), Vector3(0, -0.018, -0.45), glow)
		&"pistol":
			_box(root, Vector3(0.032, 0.042, 0.2), Vector3(0, 0.03, -0.05), dark)
			_box(root, Vector3(0.03, 0.1, 0.045), Vector3(0, -0.035, 0.03), dark, Vector3(-12, 0, 0))
			_box(root, Vector3(0.034, 0.006, 0.17), Vector3(0, 0.02, -0.05), glow)
		_:
			_box(root, Vector3(0.045, 0.06, 0.34), Vector3(0, 0.03, -0.08), dark)
			_box(root, Vector3(0.022, 0.022, 0.12), Vector3(0, 0.03, -0.3), dark)
			_box(root, Vector3(0.034, 0.1, 0.045), Vector3(0, -0.04, 0.04), dark, Vector3(-14, 0, 0))
			_box(root, Vector3(0.03, 0.13, 0.05), Vector3(0, -0.055, -0.1), dark, Vector3(8, 0, 0))
			_box(root, Vector3(0.05, 0.007, 0.3), Vector3(0, 0.035, -0.08), glow)
			_box(root, Vector3(0.012, 0.02, 0.05), Vector3(0, 0.07, -0.1), glow)
	return root


static func _material(color: Color, emission: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.15
	material.roughness = 0.4
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	return material


static func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material, turn: Vector3 = Vector3.ZERO) -> void:
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	box.material = material
	mesh.mesh = box
	mesh.position = at
	mesh.rotation_degrees = turn
	parent.add_child(mesh)
