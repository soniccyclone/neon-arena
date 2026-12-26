class_name Arena
extends Node3D
## The lighthouse arena. Turns the GLB's empties into grouped Marker3Ds as soon as the scene enters
## the tree, so `SpawnPoints` and bots can query them right after `add_child`.

## Must match the baked navmesh (tools/bake_arena_nav.gd).
const NAV_CELL_SIZE: float = 0.2
const NAV_CELL_HEIGHT: float = 0.125
## Markers sit this far above the authored empty so a hull never starts inside the uneven ground.
const SPAWN_LIFT: float = 0.08
const GROUPS: Dictionary[String, StringName] = {
	"spawn_t0_": &"spawn_team0", "spawn_t1_": &"spawn_team1", "cover_": &"cover_point",
}

## Lamp glass glow multiplier.
@export var lamp_energy: float = 4.0

var _old_cell: Vector2 = Vector2.ZERO


func _enter_tree() -> void:
	var map: RID = get_world_3d().navigation_map
	_old_cell = Vector2(NavigationServer3D.map_get_cell_size(map), NavigationServer3D.map_get_cell_height(map))
	NavigationServer3D.map_set_cell_size(map, NAV_CELL_SIZE)
	NavigationServer3D.map_set_cell_height(map, NAV_CELL_HEIGHT)


func _exit_tree() -> void:
	var map: RID = get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, _old_cell.x)
	NavigationServer3D.map_set_cell_height(map, _old_cell.y)


func _ready() -> void:
	var glb: Node3D = $Map as Node3D
	var markers: Node3D = Node3D.new()
	markers.name = "Markers"
	add_child(markers)
	for child: Node in glb.get_children():
		var empty: Node3D = child as Node3D
		if empty == null:
			continue
		for prefix: String in GROUPS:
			if String(empty.name).begins_with(prefix):
				_add_marker(markers, empty, GROUPS[prefix])
	# The animated sea replaces the flat one.
	(glb.get_node("Sea") as Node3D).visible = false
	_boost_lamp(glb.get_node("Landmark") as MeshInstance3D)


func _add_marker(parent: Node3D, empty: Node3D, group: StringName) -> void:
	var marker: Marker3D = Marker3D.new()
	marker.name = empty.name
	parent.add_child(marker)
	marker.global_transform = empty.global_transform.orthonormalized()
	if group != &"cover_point":
		marker.global_position.y += SPAWN_LIFT
	marker.add_to_group(group)


func _boost_lamp(landmark: MeshInstance3D) -> void:
	for i: int in landmark.mesh.get_surface_count():
		var material: BaseMaterial3D = landmark.get_active_material(i) as BaseMaterial3D
		if material != null and material.resource_name == "M_LampGlass":
			var bright: BaseMaterial3D = material.duplicate() as BaseMaterial3D
			bright.emission_energy_multiplier = lamp_energy
			landmark.set_surface_override_material(i, bright)
