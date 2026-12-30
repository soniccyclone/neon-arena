class_name PlayerInfo
extends RefCounted
## Who sits in a seat: what changes rarely, sent once and not with every snapshot.

var seat: int = 0
var name: String = ""
var avatar: StringName = &"male"
var bot: bool = false
var kills: int = 0
var deaths: int = 0
var headshots: int = 0


func _init(in_seat: int = 0, player_name: String = "", with_avatar: StringName = &"male") -> void:
	seat = in_seat
	name = player_name
	avatar = with_avatar


func get_team() -> int:
	return NetSeats.team_of(seat)
