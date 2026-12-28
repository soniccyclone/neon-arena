class_name CheapMaterials
extends RefCounted
## Swaps imported materials for the cheap ones of docs/ART_STYLE.md. The assets need no special
## shaders and are never changed: everything here is a cached override per surface.
##
## - `apply_world`: unlit, texture x baked vertex colour. A surface without baked light (`COLOR_0`)
##   gets the per-vertex sun instead, so it never looks flat.
## - `apply_lit`: per-vertex sun plus team colour, for characters, weapons and first-person arms.
## - Materials named `M_Glow*` become plain unlit team colour; other emissive ones unlit in their own.

const BAKED: Shader = preload("res://game/visuals/baked.gdshader")
const LIT: Shader = preload("res://game/visuals/lit.gdshader")
const LIT_VIEWMODEL: Shader = preload("res://game/visuals/lit_viewmodel.gdshader")
const LIT_VIEWMODEL_SIGHTS: Shader = preload("res://game/visuals/lit_viewmodel_sights.gdshader")
const GLOW_PREFIX: String = "M_Glow"
## Neon is the team colour pushed this far towards white, so that it reads as a light.
const GLOW_WHITEN: float = 0.18
## Material name prefix -> [team paint, gloss]. First match wins; the last entry is the default.
const FINISH: Array[Array] = [
	["M_Visor", 0.0, 0.9], ["M_Armor_Weapon", 0.0, 0.5], ["M_Armor", 0.8, 0.45], ["M_Suit", 0.18, 0.12], ["", 0.0, 0.1],
]
const CHARACTER_RIM: float = 0.75
const CHARACTER_FAR: float = 0.7

## Shared by everything with the same source and settings, and kept for the whole run: per-match
## copies would pile up over rematches.
static var _cache: Dictionary[Array, Material] = {}


static func apply_world(root: Node) -> void:
	for mesh: MeshInstance3D in _meshes(root):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i: int in mesh.mesh.get_surface_count():
			var source: BaseMaterial3D = mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if source == null:
				continue
			var baked: bool = _has_baked_light(mesh.mesh, i)
			var key: Array = [source, &"world", baked]
			if not _cache.has(key):
				if source.emission_enabled:
					_cache[key] = _glow(source, source.emission, source.albedo_texture)
				elif baked:
					_cache[key] = _shaded(source, BAKED)
				else:
					_cache[key] = _lit(source, Color.BLACK, false, null)
			mesh.set_surface_override_material(i, _cache[key])


## `figure`: a whole character seen by others, with the team rim that grows over distance.
## `view`: set for first-person models, which use their own field of view.
static func apply_lit(root: Node, team: Color, figure: bool = false, view: ViewTuning = null) -> void:
	for mesh: MeshInstance3D in _meshes(root):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i: int in mesh.mesh.get_surface_count():
			var source: BaseMaterial3D = mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if source == null:
				continue
			var key: Array = [source, team, figure, view]
			if not _cache.has(key):
				if source.resource_name.begins_with(GLOW_PREFIX):
					_cache[key] = _glow(source, glow_color(team))
					if view != null:
						apply_view(_cache[key] as BaseMaterial3D, view)
				elif source.emission_enabled:
					_cache[key] = _glow(source, source.emission, source.albedo_texture)
				else:
					_cache[key] = _lit(source, team, figure, view)
			mesh.set_surface_override_material(i, _cache[key])


## Makes the sights of a first-person weapon usable: `sight_opening` is cut out around `sight_post`, whose tip lights
## up, as the `aim` parameter of the returned materials goes to 1. At 0 the weapon looks as `apply_lit` leaves it.
static func apply_sights(root: Node3D, def: WeaponDef, team: Color, view: ViewTuning) -> Array[ShaderMaterial]:
	var materials: Array[ShaderMaterial] = []
	if not def.can_aim or def.sight_opening == Vector2.ZERO:
		return materials
	var pose: Transform3D = def.get_sight_pose()
	var post: AABB = pose * def.sight_post
	for mesh: MeshInstance3D in _meshes(root):
		var to_sights: Transform3D = pose * root.global_transform.affine_inverse() * mesh.global_transform
		for i: int in mesh.mesh.get_surface_count():
			var source: BaseMaterial3D = mesh.mesh.surface_get_material(i) as BaseMaterial3D
			if source == null:
				continue
			var material: ShaderMaterial = _lit(source, team, false, view)
			material.shader = LIT_VIEWMODEL_SIGHTS
			material.set_shader_parameter(&"neon", source.resource_name.begins_with(GLOW_PREFIX))
			material.set_shader_parameter(&"neon_color", glow_color(team))
			material.set_shader_parameter(&"to_sights", to_sights)
			material.set_shader_parameter(&"opening", def.sight_opening)
			material.set_shader_parameter(&"post_min", post.position)
			material.set_shader_parameter(&"post_max", post.end)
			material.set_shader_parameter(&"bead", def.sight_bead)
			mesh.set_surface_override_material(i, material)
			materials.append(material)
	return materials


static func glow_color(team: Color) -> Color:
	return team.lerp(Color.WHITE, GLOW_WHITEN)


static func apply_view(material: BaseMaterial3D, view: ViewTuning) -> BaseMaterial3D:
	material.use_z_clip_scale = true
	material.z_clip_scale = view.viewmodel_depth_scale
	material.use_fov_override = true
	material.fov_override = view.viewmodel_fov
	material.disable_fog = true
	return material


## Every asset marks its materials double-sided (a Blender default), which would draw all the hidden
## back faces, so culling is always on.
static func _shaded(source: BaseMaterial3D, shader: Shader) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.resource_name = source.resource_name
	material.shader = shader
	material.set_shader_parameter(&"base_color", source.albedo_color)
	if source.albedo_texture != null:
		material.set_shader_parameter(&"base_texture", source.albedo_texture)
	return material


static func _glow(source: BaseMaterial3D, color: Color, texture: Texture2D = null) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.resource_name = source.resource_name
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color, 1.0) if texture == null else Color.WHITE
	material.albedo_texture = texture
	return material


static func _lit(source: BaseMaterial3D, team: Color, figure: bool, view: ViewTuning) -> ShaderMaterial:
	var material: ShaderMaterial = _shaded(source, LIT if view == null else LIT_VIEWMODEL)
	material.set_shader_parameter(&"team_color", team)
	for finish: Array in FINISH:
		if source.resource_name.begins_with(finish[0]):
			material.set_shader_parameter(&"team_paint", finish[1])
			material.set_shader_parameter(&"gloss", finish[2])
			break
	if figure:
		material.set_shader_parameter(&"team_rim", CHARACTER_RIM)
		material.set_shader_parameter(&"team_far", CHARACTER_FAR)
	if view != null:
		material.set_shader_parameter(&"fov", view.viewmodel_fov)
		material.set_shader_parameter(&"depth_scale", view.viewmodel_depth_scale)
	return material


static func _has_baked_light(mesh: Mesh, surface: int) -> bool:
	var array_mesh: ArrayMesh = mesh as ArrayMesh
	return array_mesh != null and array_mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR != 0


static func _meshes(root: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		found.append(root)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).mesh != null:
			found.append(node)
	return found
