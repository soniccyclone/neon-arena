class_name DummyBrain
extends Node
## Minimal test-range controller and an example of writing `Character.intent`. Not the bot AI.

enum Mode { IDLE, STRAFE, SHOOTER }

@export var mode: Mode = Mode.IDLE

var _time: float = 0.0

@onready var _character: Character = get_parent() as Character


func _ready() -> void:
	process_physics_priority = -10


func _physics_process(delta: float) -> void:
	_time += delta
	var intent: CharacterIntent = _character.intent
	intent.clear()
	if not _character.alive or mode == Mode.IDLE:
		return
	if mode == Mode.STRAFE:
		intent.move.x = 1.0 if fposmod(_time, 3.0) < 1.5 else -1.0
		return
	for enemy: Character in Game.get_living_enemies(_character.team):
		if _character.has_line_of_sight(enemy.get_aim_point()):
			intent.look_at_point(_character.get_eye_position(), enemy.get_aim_point())
			# Three-round bursts with long pauses.
			intent.fire = fposmod(_time, 2.5) < 0.2
			return
