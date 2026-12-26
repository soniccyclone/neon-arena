class_name TeamRim
extends RefCounted
## Puts the shared team-coloured rim overlay on every mesh under a node.

const SHADER: Shader = preload("res://game/visuals/team_rim.gdshader")

static var _cache: Dictionary[Color, ShaderMaterial] = {}


static func apply(root: Node, color: Color) -> void:
	if not _cache.has(color):
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = SHADER
		material.set_shader_parameter(&"color", color)
		_cache[color] = material
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).material_overlay = _cache[color]
