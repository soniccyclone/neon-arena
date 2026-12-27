class_name TwoBoneIK
extends RefCounted
## Analytic two-bone IK, positions only. All vectors share one space.

## Fraction of the full length a limb may reach, so that it never locks straight.
const MAX_STRETCH: float = 0.97


## Where the shoulder has to be for `target` to be in reach: `root`, moved towards it if necessary.
static func reach(root: Vector3, target: Vector3, upper: float, lower: float) -> Vector3:
	return target + (root - target).limit_length((upper + lower) * MAX_STRETCH)


## The middle joint. It bends towards `pole` (a direction). `target` must be in reach.
static func solve(root: Vector3, target: Vector3, upper: float, lower: float, pole: Vector3) -> Vector3:
	var line: Vector3 = target - root
	var distance: float = clampf(line.length(), absf(upper - lower) + 0.001, upper + lower)
	var along: Vector3 = line.normalized() if line.length_squared() > 0.000001 else Vector3.FORWARD
	var forward: float = (distance * distance + upper * upper - lower * lower) / (2.0 * distance)
	var side: float = sqrt(maxf(0.0, upper * upper - forward * forward))
	return root + along * forward + bend_direction(along, pole) * side


## `pole` made perpendicular to the unit vector `along`.
static func bend_direction(along: Vector3, pole: Vector3) -> Vector3:
	var out: Vector3 = pole.slide(along)
	if out.length_squared() < 0.0001:
		out = Vector3.DOWN.slide(along) if absf(along.y) < 0.9 else Vector3.RIGHT.slide(along)
	return out.normalized()
