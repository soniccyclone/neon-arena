class_name CellRack
extends RefCounted
## The cells of a weapon as they stand in its model (`WeaponDef.round_nodes`), each good for `WeaponDef.rounds_per_cell` rounds: lit
## while full, dimmed from its first shot on, gone as soon as the bolt has thrown it off after its last. Works on any instance of the model, in the hands of the player, of others and on the ground.

## Share of the glow left in a dimmed one.
const DIM_GLOW: float = 0.4

var rounds: Array[MeshInstance3D] = []
## Weapon space.
var places: Array[Transform3D] = []

var _glow: Color
## Per round: [mesh surface, its lit material, its dim one] of every glowing surface. Materials with a `neon_color` are their own.
var _surfaces: Array[Array] = []
var _shown: Array[int] = []

enum Look { GONE, DIM, LIVE }


## Null if the model shows no rounds. Call after its materials have been set. `glow`: the colour of a live round.
static func of(model: Node3D, def: WeaponDef, glow: Color) -> CellRack:
	if def.round_nodes.is_empty():
		return null
	var rack: CellRack = CellRack.new()
	rack._glow = glow
	for i: int in ceili(float(def.magazine_size) / def.rounds_per_cell):
		var node: MeshInstance3D = model.find_child("%s%d" % [def.round_nodes, i + 1], true, false) as MeshInstance3D
		if node == null:
			return null
		rack._add(node, get_place(node, model))
	return rack


## A single cell outside a model, for the hand.
static func of_cell(node: MeshInstance3D, glow: Color) -> CellRack:
	var rack: CellRack = CellRack.new()
	rack._glow = glow
	rack._add(node, Transform3D.IDENTITY)
	return rack


func _add(node: MeshInstance3D, place: Transform3D) -> void:
	rounds.append(node)
	places.append(place)
	_shown.append(Look.LIVE)
	_surfaces.append(_find_glow(node))


## Of `node` in `model`, which need not be in the tree.
static func get_place(node: Node3D, model: Node3D) -> Transform3D:
	var place: Transform3D = node.transform
	var parent: Node3D = node.get_parent() as Node3D
	while parent != null and parent != model:
		place = parent.transform * place
		parent = parent.get_parent() as Node3D
	return place


## The state of `weapon`.
func show_weapon(weapon: WeaponInstance) -> void:
	for slot: int in rounds.size():
		show_round(slot, get_look(weapon, slot))


static func get_look(weapon: WeaponInstance, slot: int) -> Look:
	return Look.DIM if slot == weapon.spent_slot and slot >= weapon.get_open_slot() else get_look_of(weapon.def, weapon.magazine, slot)


## With so many rounds in the magazine and nothing waiting to be thrown off.
static func get_look_of(def: WeaponDef, magazine: int, slot: int) -> Look:
	var left: int = magazine - slot * def.rounds_per_cell
	if left <= 0:
		return Look.GONE
	return Look.LIVE if left >= def.rounds_per_cell else Look.DIM


func get_shown(slot: int) -> Look:
	return _shown[slot] as Look


func show_round(slot: int, look: Look) -> void:
	if _shown[slot] == look:
		return
	_shown[slot] = look
	var node: MeshInstance3D = rounds[slot]
	node.visible = look != Look.GONE
	for entry: Array in _surfaces[slot]:
		var own: ShaderMaterial = entry[1] as ShaderMaterial
		if own != null:
			own.set_shader_parameter(&"neon_color", _glow if look == Look.LIVE else get_dim_color(_glow))
		else:
			node.set_surface_override_material(entry[0], entry[1] if look == Look.LIVE else entry[2])


static func get_dim_color(glow: Color) -> Color:
	return Color(glow * DIM_GLOW, 1.0)


func _find_glow(node: MeshInstance3D) -> Array:
	var found: Array = []
	for i: int in node.mesh.get_surface_count():
		var source: Material = node.mesh.surface_get_material(i)
		if source == null or not source.resource_name.begins_with(CheapMaterials.GLOW_PREFIX):
			continue
		var lit: Material = node.get_active_material(i)
		found.append([i, lit, null if lit is ShaderMaterial else _darken(lit as BaseMaterial3D)])
	return found


## One dimmed copy per lit material, for all rounds of all weapons.
static var _dark: Dictionary[Material, Material] = {}


static func _darken(lit: BaseMaterial3D) -> Material:
	if not _dark.has(lit):
		var copy: BaseMaterial3D = lit.duplicate() as BaseMaterial3D
		copy.albedo_color = get_dim_color(lit.albedo_color)
		_dark[lit] = copy
	return _dark[lit]
