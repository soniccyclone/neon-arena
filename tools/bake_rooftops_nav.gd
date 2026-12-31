extends "res://tools/bake_arena_nav.gd"
## Bakes res://game/maps/rooftops/rooftops_navmesh.tres from the static colliders of the rooftop map, with the settings of the
## lighthouse arena, and drops every island that no spawn point stands on (hut roofs, tanks, the crane).
##   godot --headless --path . -s tools/bake_rooftops_nav.gd

const ROOFTOPS_OUT: String = "res://game/maps/rooftops/rooftops_navmesh.tres"
const ROOFTOPS_GLB: String = "res://assets/maps/rooftops.glb"


func _bake() -> void:
	await process_frame
	var movement: Resource = load("res://game/tuning/movement.tres")
	var map: Node3D = (load(ROOFTOPS_GLB) as PackedScene).instantiate() as Node3D
	root.add_child(map)
	# The street and the roofs of the neighbours, far below, where a fall ends. Nobody walks there, and the street alone is 840 m across.
	map.get_node("City/BelowBody").free()
	await physics_frame
	var mesh: NavigationMesh = NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.cell_size = CELL_SIZE
	mesh.cell_height = CELL_HEIGHT
	mesh.agent_radius = ceilf(movement.hull_radius / CELL_SIZE - 0.001) * CELL_SIZE
	mesh.agent_height = ceilf(movement.stand_height / CELL_HEIGHT - 0.001) * CELL_HEIGHT
	mesh.agent_max_climb = floorf(movement.step_height / CELL_HEIGHT + 0.001) * CELL_HEIGHT
	mesh.agent_max_slope = movement.max_slope_deg
	var source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(mesh, source, map)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)
	_keep_spawn_islands(mesh, map)
	print("save: ", error_string(ResourceSaver.save(mesh, ROOFTOPS_OUT)))
	quit()
