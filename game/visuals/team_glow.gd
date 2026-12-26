class_name TeamGlow
extends RefCounted
## Recolours every `M_Glow*` surface under a node with per-instance override materials, so the
## imported (shared) materials are never touched.

const PREFIX: String = "M_Glow"
## On a recoloured material: the material it was copied from.
const META: StringName = &"team_glow_source"

## Shared by everything with the same source, colour and energy: cheaper, and never churned.
static var _cache: Dictionary = {}


static func apply(root: Node, color: Color, energy: float = 2.2) -> void:
	var nodes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		nodes.append(root)
	for node: Node in nodes:
		var mesh: MeshInstance3D = node as MeshInstance3D
		for i: int in mesh.mesh.get_surface_count():
			var material: BaseMaterial3D = mesh.get_active_material(i) as BaseMaterial3D
			if material != null and material.resource_name.begins_with(PREFIX):
				mesh.set_surface_override_material(i, _tinted(material, color, energy))


static func _tinted(material: BaseMaterial3D, color: Color, energy: float) -> BaseMaterial3D:
	var source: BaseMaterial3D = material.get_meta(META, material) as BaseMaterial3D
	var key: Array = [source, color, energy]
	if not _cache.has(key):
		var tinted: BaseMaterial3D = source.duplicate() as BaseMaterial3D
		tinted.set_meta(META, source)
		tinted.albedo_color = color
		tinted.emission_enabled = true
		tinted.emission = color
		tinted.emission_energy_multiplier = energy
		_cache[key] = tinted
	return _cache[key]
