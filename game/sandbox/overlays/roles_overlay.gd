extends Node3D
## The tactics of the bots, through walls: over each bot its role, what it is doing and the lane it goes by, and at each vantage point its
## name and which bot of which team has it. Several labels at once would hide what one looks at, so those near the crosshair go away.

const REFRESH_SEC: float = 0.25
const HEIGHT: float = 2.35
const FREE_COLOR: Color = Color(0.75, 0.75, 0.75, 0.6)
## Half the angle around the crosshair that stays free, in degrees.
const CLEAR_DEG: float = 3.0
const DOING: Dictionary[String, String] = {
	"roam": "on its way", "perch": "at a vantage point", "grab": "fetches a weapon", "hunt": "follows somebody", "fight": "fights",
	"cover": "takes cover", "idle": "",
}

## Character -> its label.
var labels: Dictionary[Character, Label3D] = {}
## Marker -> its label.
var points: Dictionary[StringName, Label3D] = {}

var _tools: SandboxTools
var _brains: Dictionary[Character, BotBrain] = {}
var _next: float = 0.0


func _init(of: SandboxTools) -> void:
	_tools = of
	Game.character_unregistered.connect(_forget)


func _process(delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = REFRESH_SEC
		_refresh()
	var camera: Camera3D = get_viewport().get_camera_3d()
	for c: Character in labels:
		labels[c].global_position = c.get_global_transform_interpolated().origin + Vector3.UP * HEIGHT
		labels[c].visible = c.alive and _is_clear(camera, labels[c].global_position)
	for point: StringName in points:
		points[point].visible = _is_clear(camera, points[point].global_position)


## What the label of a bot says.
static func describe(brain: BotBrain) -> String:
	var line: String = BotRole.NAMES[brain.role].to_upper()
	var doing: String = DOING.get(brain.get_state_name(), "")
	if brain.world == null:
		return line
	var point: int = brain.world.vantages.get_claimed(brain.character.team, brain.id)
	if point >= 0:
		line += "  %s" % brain.world.vantages.names[point]
		if brain.get_state_name() == "perch" and not brain.perch.is_holding():
			doing = "on its way there"
	elif brain.get_state_name() != "idle":
		line += "  lane %d" % brain.lane
	return "%s\n%s" % [line, doing]


func _refresh() -> void:
	for c: Character in Game.characters:
		if not _brains.has(c) or not is_instance_valid(_brains[c]):
			_brains.erase(c)
			for node: Node in c.get_children():
				if node is BotBrain:
					_brains[c] = node as BotBrain
	var world: BotWorld = null
	for c: Character in _brains:
		if not labels.has(c):
			labels[c] = _make_label(Game.team_color(c.team))
		labels[c].text = describe(_brains[c])
		if _brains[c].world != null:
			world = _brains[c].world
	if world == null:
		return
	for i: int in world.vantages.points.size():
		var label: StringName = world.vantages.names[i]
		if not points.has(label):
			points[label] = _make_label(FREE_COLOR)
			points[label].global_position = world.vantages.points[i] + Vector3.UP * 0.4
		var text: String = label
		var color: Color = FREE_COLOR
		for c: Character in _brains:
			if world.vantages.get_claimed(c.team, _brains[c].id) == i:
				text += "\n" + c.display_name
				color = Game.team_color(c.team)
		points[label].text = text
		points[label].modulate = color


func _make_label(color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0012
	label.font_size = 22
	label.outline_size = 8
	label.no_depth_test = true
	label.modulate = color
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(label)
	return label


func _forget(c: Character) -> void:
	_brains.erase(c)
	if labels.has(c):
		labels[c].queue_free()
		labels.erase(c)


func _is_clear(camera: Camera3D, at: Vector3) -> bool:
	if camera == null:
		return true
	return (-camera.global_basis.z).angle_to(at - camera.global_position) > deg_to_rad(CLEAR_DEG)
