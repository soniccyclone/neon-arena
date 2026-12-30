extends TestBase
## The movement of a player, tick by tick, against a recording made before the ticks were made cheaper (ticket #64): 90 seconds of every move there is
## (`moves_run.gd`), with the engine's mover: how near `PerfSwitches.native_mover` stays to that one is in
## `test_native_motor.gd`. Whoever changes movement on purpose records it again: delete the file and run this test twice.

const MovesRun: GDScript = preload("res://tests/moves_run.gd")
const RECORD: String = "res://tests/data/moves.bin"
## Every how many ticks a place was kept.
const EVERY: int = 16
## Another processor may round differently, which adds up a little within the six seconds from one start to the next.
const TOLERANCE: float = 0.01


func test_every_move_goes_where_it_went_before() -> void:
	PerfSwitches.turn("native_mover", false)
	var way: PackedVector3Array = MovesRun.play(spawn(Vector3(0, 0, 15)), DT)
	PerfSwitches.turn("native_mover", PerfSwitches.LIST["native_mover"][0])
	if not FileAccess.file_exists(RECORD):
		var kept: PackedVector3Array = []
		for i: int in range(0, way.size(), EVERY * 2):
			kept.append(way[i])
		var to: FileAccess = FileAccess.open(RECORD, FileAccess.WRITE)
		to.store_var(kept)
		to.close()
		check(false, "there was no recording; it is made now")
		return
	var recorded: PackedVector3Array = FileAccess.open(RECORD, FileAccess.READ).get_var()
	check(recorded.size() == way.size() / (EVERY * 2), "as long as the recording")
	for i: int in recorded.size():
		var off: float = way[i * EVERY * 2].distance_to(recorded[i])
		if off > TOLERANCE:
			check(false, "after %.2f s it is %.3f m from where it was" % [i * EVERY * DT, off])
			return
	check(true, "all the way")
