extends TestBase
## Not part of the suite: what test_runner.gd gives to the runner, to see what it makes of it.


func setup() -> void:
	pass


func _break() -> void:
	var nobody: Node = null
	nobody.queue_free()
	check(false, "never gets here")


func test_good() -> void:
	check(true, "fine")


func test_wrong() -> void:
	check(false, "a check that fails")


func test_silent() -> void:
	pass


func test_stops_half_way() -> void:
	check(true, "fine so far")
	var nobody: Node = null
	nobody.queue_free()
	check(false, "never gets here")


func test_stops_after_a_wait() -> void:
	check(true, "fine so far")
	await get_tree().physics_frame
	var nobody: Node = null
	nobody.queue_free()
	check(false, "never gets here")


## The error is in something the test calls: the test itself goes on to its end.
func test_calls_what_breaks() -> void:
	_break()
	check(true, "fine")


func test_warnings_are_no_errors() -> void:
	push_warning("on purpose")
	push_error("on purpose")
	check(true, "fine")


func test_good_after_the_others() -> void:
	check(true, "nothing is left of the errors before")
