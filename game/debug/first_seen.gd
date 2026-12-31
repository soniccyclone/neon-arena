class_name FirstSeen
extends RefCounted
## Tells which piece of the map comes into the picture for the first time, because the driver may have to compile its shader then. Only while slow frames are
## kept or a trace is made: with the whole map unseen it looks at every piece in every frame.

## [piece, middle, radius]
var _unseen: Array[Array] = []


func _init(level: Node) -> void:
	for node: Node in level.find_children("*", "GeometryInstance3D", true, false):
		var piece: GeometryInstance3D = node as GeometryInstance3D
		var box: AABB = piece.global_transform * piece.get_aabb()
		_unseen.append([piece, box.get_center(), box.size.length() * 0.5])


## Names of what is in this picture and was in none before. Call after the camera has been placed.
func look(viewport: Viewport) -> PackedStringArray:
	var found: PackedStringArray = []
	if viewport.get_camera_3d() == null:
		return found
	for i: int in range(_unseen.size() - 1, -1, -1):
		var piece: Array = _unseen[i]
		if not is_instance_valid(piece[0]):
			_unseen.remove_at(i)
		elif InView.has_ball(viewport, piece[1], piece[2]) and (piece[0] as Node3D).is_visible_in_tree():
			found.append(str((piece[0] as Node).name))
			_unseen.remove_at(i)
	return found
