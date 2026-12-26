class_name ShotResult
extends RefCounted
## What a bullet or blade hit.

var from: Vector3
var end: Vector3
var normal: Vector3 = Vector3.UP
## Character struck, or null.
var victim: Character = null
var headshot: bool = false
## Struck level geometry.
var hit_world: bool = false


func hit_anything() -> bool:
	return victim != null or hit_world
