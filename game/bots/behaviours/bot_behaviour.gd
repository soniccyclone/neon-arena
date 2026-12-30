class_name BotBehaviour
extends RefCounted
## One thing a bot can be doing. The brain runs the behaviour with the highest score.
## Behaviours steer through `brain.move`, `brain.sprint`, `brain.crouch`, `brain.aim`, `brain.nav`
## and `brain.gun`; they never touch the Character.

var brain: BotBrain


func _init(owner: BotBrain) -> void:
	brain = owner


func get_label() -> String:
	return "?"


## Called on every think. 0 = not applicable; the highest wins.
func score() -> float:
	return 0.0


func enter() -> void:
	pass


func exit() -> void:
	pass


## Nothing in it is urgent, so it is enough to think half as often as in a fight.
func is_calm() -> bool:
	return false


## A few times per second, while active: decisions, searches, path requests.
func think() -> void:
	pass


## Every physics tick, while active. Keep it cheap.
func tick(_delta: float) -> void:
	pass
