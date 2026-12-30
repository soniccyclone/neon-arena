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
	"pickup_": &"pickup_point", "vantage_": &"vantage_point",
}

## Which weapon lies at which `pickup_NN` empty of the map. A spot without an entry stays empty.
@export var pickups: Dictionary[StringName, WeaponDef] = {}
## Seconds until the weapon at a spot is back, where that is not the usual time (`PickupTuning.respawn_sec`).
@export var pickup_respawn_sec: Dictionary[StringName, float] = {}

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
	for node: Node in markers.get_children():
		if node.is_in_group(&"pickup_point") and pickups.get(node.name) != null:
			WeaponPickup.place(node as Node3D, pickups[node.name],
					pickup_respawn_sec.get(node.name, WeaponPickup.TUNING.respawn_sec))
	# The animated sea replaces the flat one.
	(glb.get_node("Sea") as Node3D).visible = false
	CheapMaterials.apply_world(glb)


func _add_marker(parent: Node3D, empty: Node3D, group: StringName) -> void:
	var marker: Marker3D = Marker3D.new()
	marker.name = empty.name
	parent.add_child(marker)
	marker.global_transform = empty.global_transform.orthonormalized()
	if group in [&"spawn_team0", &"spawn_team1"]:
		marker.global_position.y += SPAWN_LIFT
	marker.add_to_group(group)
