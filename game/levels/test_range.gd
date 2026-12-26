extends Node3D
## Test range: the greybox with the player and a few dummies. Shows the minimum a match needs:
## spawn characters, attach a controller, respawn them after death.
## Esc frees the mouse, clicking captures it again.

const CHARACTER: PackedScene = preload("res://game/character/character.tscn")
const PLAYER_RIG: PackedScene = preload("res://game/player/player_rig.tscn")
const DUMMIES: Array[Dictionary] = [
	{"at": Vector3(0, 0, 4), "mode": DummyBrain.Mode.IDLE, "name": "Dummy Close"},
	{"at": Vector3(3.5, 0, -1), "mode": DummyBrain.Mode.IDLE, "name": "Dummy Right"},
	{"at": Vector3(-6, 0, -3), "mode": DummyBrain.Mode.STRAFE, "name": "Dummy Strafe"},
	{"at": Vector3(8, 0, -12), "mode": DummyBrain.Mode.SHOOTER, "name": "Dummy Shooter"},
]

var _player: Character
var _controller: PlayerController
var _script_time: float = 0.0


func _ready() -> void:
	_player = _spawn("Player", 0, Transform3D(Basis.IDENTITY, Vector3(0, 0, 10)))
	_controller = PLAYER_RIG.instantiate() as PlayerController
	_controller.spectate = CmdArgs.autotest
	_player.add_child(_controller)
	for spec: Dictionary in DUMMIES:
		var dummy: Character = _spawn(spec.name, 1, Transform3D(Basis(Vector3.UP, PI), spec.at))
		var brain: DummyBrain = DummyBrain.new()
		brain.mode = spec.mode
		dummy.add_child(brain)
	Game.start_match()
	_controller.set_mouse_captured(true)


func _input(event: InputEvent) -> void:
	if CmdArgs.autotest:
		return
	if event.is_action_pressed(&"pause"):
		_controller.set_mouse_captured(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED)
	elif event is InputEventMouseButton and event.is_pressed() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_controller.set_mouse_captured(true)
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if CmdArgs.autotest:
		_run_script(delta)


func _spawn(character_name: String, team: int, at: Transform3D) -> Character:
	var character: Character = CHARACTER.instantiate() as Character
	character.display_name = character_name
	character.team = team
	add_child(character)
	character.respawn(at)
	character.died.connect(func(_k: Character, _w: StringName, _h: bool) -> void: _respawn_later(character))
	return character


func _respawn_later(character: Character) -> void:
	await get_tree().create_timer(Game.config.respawn_delay_sec, false, true).timeout
	if is_instance_valid(character) and is_inside_tree():
		character.respawn(SpawnPoints.pick(get_tree(), character.team), Game.config.spawn_protection_sec)


## Autotest: shoot the close dummy, then the right one, with the selector open.
## `--weapon=ID` picks the weapon, `--selector` keeps the selector row open.
func _run_script(delta: float) -> void:
	_script_time += delta
	var intent: CharacterIntent = _player.intent
	var weapon: String = CmdArgs.extra.get("weapon", "smg")
	if _script_time < 0.1:
		intent.select_weapon = StringName(weapon)
	var target: Character = null
	for enemy: Character in Game.get_living_enemies(0):
		if target == null or enemy.global_position.distance_to(_player.global_position) < target.global_position.distance_to(_player.global_position):
			target = enemy
	if target != null:
		intent.look_at_point(_player.get_eye_position(), target.get_aim_point())
	intent.fire = target != null and _script_time > 0.6 and fmod(_script_time, 0.3) < 0.24
	if CmdArgs.extra.has("selector") and _script_time > 0.5 and not _controller.selector.is_open:
		_controller.selector.press_slot(2)
