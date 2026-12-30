class_name Rooftops
extends Node3D
## The rooftop map. Turns the GLB's empties into Marker3Ds as `Arena` does, hangs halos on the red lights of masts and towers, and
## lights the characters by the moon and the city instead of the evening sun while it is in the tree.

## Reaches no higher than this; every roof lies above y = 4. The same as KILL_Z in the Blender script.
const KILL_TOP: float = -5.0
## Places worth climbing to: `spot_*` of the GLB become plain markers, for the console (`tp spot_crane_jib`) and the tests.
const SPOT_PREFIX: String = "spot_"
const HALO_PREFIX: String = "halo_"
## Display colours like those in project.godot. The moon stands where the baked light of the map has it (rooftops_bake.py).
const LIGHT: Dictionary[StringName, Vector3] = {
	&"world_to_sun": Vector3(0.4330, 0.7071, -0.5590),
	&"world_sun": Vector3(0.52, 0.60, 0.82),
	&"world_sky": Vector3(0.52, 0.52, 0.72),
	&"world_ground": Vector3(0.42, 0.32, 0.36),
}
const BLINK_SEC: float = 2.4

## Which weapon lies at which `pickup_NN` empty of the map.
@export var pickups: Dictionary[StringName, WeaponDef] = {}
## Seconds until the weapon at a spot is back, where that is not the usual time (`PickupTuning.respawn_sec`).
@export var pickup_respawn_sec: Dictionary[StringName, float] = {}

var _old_cell: Vector2 = Vector2.ZERO
var _halos: Array[MeshInstance3D] = []
var _clock: float = 0.0


func _enter_tree() -> void:
	var map: RID = get_world_3d().navigation_map
	_old_cell = Vector2(NavigationServer3D.map_get_cell_size(map), NavigationServer3D.map_get_cell_height(map))
	NavigationServer3D.map_set_cell_size(map, Arena.NAV_CELL_SIZE)
	NavigationServer3D.map_set_cell_height(map, Arena.NAV_CELL_HEIGHT)
	for key: StringName in LIGHT:
		RenderingServer.global_shader_parameter_set(key, LIGHT[key])


func _exit_tree() -> void:
	var map: RID = get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, _old_cell.x)
	NavigationServer3D.map_set_cell_height(map, _old_cell.y)
	for key: StringName in LIGHT: # Back to what the project says.
		RenderingServer.global_shader_parameter_set(key, ProjectSettings.get_setting("shader_globals/%s" % key)["value"])


func _ready() -> void:
	var glb: Node3D = $Map as Node3D
	var markers: Node3D = Node3D.new()
	markers.name = "Markers"
	add_child(markers)
	for child: Node in glb.get_children():
		var empty: Node3D = child as Node3D
		if empty == null:
			continue
		var label: String = String(empty.name)
		if label.begins_with(SPOT_PREFIX):
			_add_marker(markers, empty, &"")
		elif label.begins_with(HALO_PREFIX):
			_add_halo(empty.global_position)
		for prefix: String in Arena.GROUPS:
			if label.begins_with(prefix):
				_add_marker(markers, empty, Arena.GROUPS[prefix])
	for node: Node in markers.get_children():
		if node.is_in_group(&"pickup_point") and pickups.get(node.name) != null:
			WeaponPickup.place(node as Node3D, pickups[node.name], pickup_respawn_sec.get(node.name, WeaponPickup.TUNING.respawn_sec))
	CheapMaterials.apply_world(glb)


func _process(delta: float) -> void:
	_clock = fmod(_clock + delta, BLINK_SEC)
	for halo: MeshInstance3D in _halos:
		halo.visible = _clock < BLINK_SEC * 0.6


func _add_halo(at: Vector3) -> void:
	var halo: MeshInstance3D = Fx.make_halo(2.6, Color(1.0, 0.16, 0.12, 0.8))
	halo.position = at
	add_child(halo)
	_halos.append(halo)


func _add_marker(parent: Node3D, empty: Node3D, group: StringName) -> void:
	var marker: Marker3D = Marker3D.new()
	marker.name = empty.name
	parent.add_child(marker)
	marker.global_transform = empty.global_transform.orthonormalized()
	if group in [&"spawn_team0", &"spawn_team1"]:
		marker.global_position.y += Arena.SPAWN_LIFT
	if not group.is_empty():
		marker.add_to_group(group)
