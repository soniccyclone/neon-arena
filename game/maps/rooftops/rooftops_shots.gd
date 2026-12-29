extends Node3D
## Pictures of the rooftop map, with a few figures for scale, and what each view costs. Saves docs/shots/rooftops_<name>.png and quits.
##   godot --path . res://game/maps/rooftops/rooftops_shots.tscn --resolution 1280x720 -- --autotest [--shot=NAME] [--shot-dir=PATH]
## `--at=x,y,z --look=x,y,z` takes one picture (`custom`) from there; `--map=arena` does it on another map.

const CHARACTER: PackedScene = preload("res://game/character/character.tscn")
## [name, camera position, look target]
const SHOTS: Array[Array] = [
	["overview", Vector3(-58, 38, 62), Vector3(4, 2, -2)],
	["home", Vector3(-51, 8.2, 14), Vector3(-36, 7.5, -4)],
	["high_roof", Vector3(-18.6, 10.3, -15.8), Vector3(-29, 11.4, -29)],
	["helipad", Vector3(6.8, 10.6, -17.0), Vector3(-3, 9.6, -29)],
	["middle", Vector3(-29.5, 7.8, 6.8), Vector3(-10, 7.2, -2)],
	["hotel", Vector3(-7.4, 7.7, 8.4), Vector3(2.5, 9.6, -2)],
	["low_roof", Vector3(-12.4, 6.0, 31.2), Vector3(-26, 5.2, 18)],
	["site", Vector3(-12.2, 6.2, 15.6), Vector3(2, 7.6, 27)],
	["crane", Vector3(0, 16.2, 34.5), Vector3(0, 11.0, -20)],
	["water_tower", Vector3(-27, 16.6, -27.4), Vector3(8, 6, 4)],
	["long_lane", Vector3(-33.0, 6.7, 19.2), Vector3(31, 5.2, 18.6)],
	["drop", Vector3(12.6, 7.7, -8.6), Vector3(9.5, -20, -12.5)],
]
const CAST: Array[Vector3] = [Vector3(-40.5, 6.1, 3), Vector3(-24, 8.6, -20), Vector3(-3, 8.6, -18.5), Vector3(-21, 6.1, 1.2), Vector3(-5.5, 6.1, 3.0),
		Vector3(-20, 4.1, 18), Vector3(4.5, 4.1, 18.5), Vector3(3.5, 7.3, 25), Vector3(9.5, 4.1, 17.6), Vector3(24, 4.1, 17.4)]

var _camera: Camera3D = Camera3D.new()


func _ready() -> void:
	var map: StringName = StringName(CmdArgs.extra.get("map", "rooftops"))
	add_child((load(MapList.get_path_of(map)) as PackedScene).instantiate())
	add_child(_camera)
	_camera.fov = 74.0
	_camera.far = 600.0
	get_tree().create_timer(40.0).timeout.connect(get_tree().quit)
	await get_tree().create_timer(0.5).timeout
	if map == &"rooftops":
		for i: int in CAST.size():
			var c: Character = CHARACTER.instantiate() as Character
			c.team = i % 2
			c.avatar_id = &"male" if i % 3 else &"female"
			var at: Transform3D = Transform3D(Basis(Vector3.UP, PI * 0.5 + 0.7 * i), CAST[i])
			c.transform = at
			add_child(c)
			c.respawn(at)
	await get_tree().create_timer(0.6).timeout
	if CmdArgs.extra.has("at"):
		await _take("custom", _point("at"), _point("look"))
	else:
		for shot: Array in SHOTS:
			if CmdArgs.extra.get("shot", shot[0]) == shot[0]:
				await _take(shot[0], shot[1], shot[2])
	get_tree().quit()


func _point(key: String) -> Vector3:
	var parts: PackedFloat64Array = CmdArgs.extra[key].split_floats(",")
	return Vector3(parts[0], parts[1], parts[2])


func _take(label: String, from: Vector3, at: Vector3) -> void:
	_camera.look_at_from_position(from, at)
	_camera.make_current()
	for i: int in 3:
		await get_tree().process_frame
	CmdArgs.save_screenshot("%s/rooftops_%s.png" % [CmdArgs.extra.get("shot-dir", "docs/shots"), label])
	print("PERF %s: %d draw calls, %d triangles" % [label, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
