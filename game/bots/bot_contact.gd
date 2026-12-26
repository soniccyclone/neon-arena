class_name BotContact
extends RefCounted
## What one bot knows about one enemy. `position` is only refreshed by sight or sound.

var who: Character
## Which of its lives this knowledge is about (see BotWorld).
var life: int = 0
var position: Vector3
## In view right now, whether or not the bot has reacted yet.
var visible: bool = false
## Only the head is exposed.
var head_only: bool = false
## The reaction delay has passed: the bot may act on it.
var noticed: bool = false
var notice_at: float = 0.0
var last_seen: float = -100.0
## Last time it was seen or heard.
var last_known: float = -100.0
var last_hurt_me: float = -100.0


func is_engageable() -> bool:
	return visible and noticed and who.alive
