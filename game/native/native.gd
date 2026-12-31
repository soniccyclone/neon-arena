class_name Native
## The way from the scripts to the C++ part of the game (native/, built by tools/native_build.sh). The library may be missing: in a fresh
## clone, on a platform it was not built for, or because of `--no-native`. So no script ever names a class of it, which would not compile
## without it. A script asks for an object here and keeps it, and does the work itself when there is none:
##     var _fast: RefCounted = Native.make(&"NeonThing")     # null: do it in script
## Both ways have to come to the same result, and a test compares them.

## Has to be the one in native/src/neon_native.h. A library with another one, left over from before a pull, is not used.
const INTERFACE: int = 3
## Only the check below; what the game runs on gets classes of its own.
const PROBE: StringName = &"NeonNative"

## Not from CmdArgs: that would keep every script which uses this from compiling before the autoloads are there, as in `godot -s`.
static var off: bool = "--no-native" in OS.get_cmdline_user_args()


static var _fits: bool = ClassDB.class_exists(PROBE) and ClassDB.class_call_static(PROBE, &"get_interface") == INTERFACE


static func is_available() -> bool:
	return _fits and not off


## An object of a C++ class, or null if the scripts have to do without.
static func make(type: StringName) -> RefCounted:
	return ClassDB.instantiate(type) as RefCounted if is_available() and ClassDB.class_exists(type) else null


## The same for a C++ class that is a node.
static func make_node(type: StringName) -> Node:
	return ClassDB.instantiate(type) as Node if is_available() and ClassDB.class_exists(type) else null


static func sum(points: PackedVector3Array) -> Vector3:
	var probe: RefCounted = make(PROBE)
	return probe.call(&"sum", points) if probe != null else sum_in_script(points)


static func sum_in_script(points: PackedVector3Array) -> Vector3:
	var total: Vector3 = Vector3.ZERO
	for point: Vector3 in points:
		total += point
	return total


## For the log and the performance report: which library runs, after a sum to see that it does.
static func describe() -> String:
	if not is_available():
		if off:
			return "off (--no-native)"
		return "out of date, scripts only: tools/native_build.sh" if ClassDB.class_exists(PROBE) else "not built, scripts only"
	var points: PackedVector3Array = [Vector3(1.5, -2.0, 3.25), Vector3(0.25, 4.0, -1.0), Vector3(-0.75, 0.5, 8.0)]
	var total: Vector3 = sum(points)
	return "%s, %s" % [make(PROBE).call(&"get_build"), "works" if total == Vector3(1.0, 2.5, 10.25) else "WRONG SUM %s" % total]
