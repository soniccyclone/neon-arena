class_name MatchConfig
extends Resource
## What the match-setup menu fills in before a match starts.

enum Difficulty { EASY, NORMAL, HARD }

@export var kill_limit: int = 50
## 0 = no time limit.
@export var time_limit_sec: float = 600.0
@export var bot_count: int = 15
@export var difficulty: Difficulty = Difficulty.NORMAL
@export var player_team: int = 0
@export var player_avatar: StringName = &"male"
@export var respawn_delay_sec: float = 3.0
@export var spawn_protection_sec: float = 1.0
