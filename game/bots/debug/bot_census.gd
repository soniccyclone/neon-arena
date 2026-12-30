class_name BotCensus
extends RefCounted
## How the bots of a `BotSim` use the map: how much of it they visit, how crowded they are, how much time they spend on high ground,
## at what ranges they kill and which pads they empty. Fed twice a second. Knows nothing of a particular map: the ground is the
## navmesh as far as it can be reached from a spawn, and high ground is what lies `HIGH_ABOVE` over the median of it.

## Side of a square of the map, and the height of a storey (two floors above one another are two squares).
const CELL: float = 4.0
const STOREY: float = 3.0
const HIGH_ABOVE: float = 1.1
## Upper ends of the ranges that kills are sorted into, metres. The last is everything beyond.
const RANGES: Array[float] = [5.0, 12.0, 20.0, 30.0]
## The squares with the most bots, as a share of all: how much of the time is spent there says how much the bots cluster.
const BUSY_SHARE: float = 0.1
## Within this of a `vantage_point` marker counts as being on it.
const VANTAGE_REACH: float = 3.0
const SPOTS_SHOWN: int = 8

## Square -> its middle on the ground.
var ground: Dictionary[Vector3i, Vector3] = {}
var high_level: float = 0.0
## Share of the reachable ground that is high.
var high_ground_share: float = 0.0
## Square -> samples of living bots in it.
var visits: Dictionary[Vector3i, int] = {}
var samples: int = 0
var high_samples: int = 0
var kill_ranges: PackedInt32Array = [0, 0, 0, 0, 0]
## Weapon -> times it was taken from its pads.
var pads: Dictionary[StringName, int] = {}
## Samples in the own third of the way between the spawns, the middle and the enemy's.
var thirds: PackedInt32Array = [0, 0, 0]
var vantage_samples: int = 0
## Marker -> samples of bots on it.
var vantages: Dictionary[StringName, int] = {}
var _markers: Dictionary[StringName, Vector3] = {}
var _home: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Per role: samples, high ground, samples on a vantage point it holds, points left, kills, and why points were left.
var roles: Array[Dictionary] = [{}, {}, {}]
var left: Dictionary[String, int] = {}
## Role, last travel state and place -> deaths.
var deaths: Dictionary[String, int] = {}
var _doing: Dictionary[int, String] = {}
var _moves: Dictionary[int, int] = {}
## Metres to the nearest living teammate, summed.
var _company: float = 0.0
var _company_samples: int = 0


## Call once the navigation map is ready.
func survey(tree: SceneTree) -> void:
	for node: Node in tree.get_nodes_in_group(&"vantage_point"):
		_markers[node.name] = (node as Node3D).global_position
	for team: int in 2:
		var spawns: Array[Node] = tree.get_nodes_in_group("spawn_team%d" % team)
		for node: Node in spawns:
			_home[team] += (node as Node3D).global_position / spawns.size()
	var start: Node3D = tree.get_first_node_in_group(&"spawn_team0") as Node3D
	var region: NavigationRegion3D = null
	for node: Node in tree.root.find_children("*", "NavigationRegion3D", true, false):
		region = node as NavigationRegion3D
	if start == null or region == null or region.navigation_mesh == null:
		return
	var map: RID = region.get_navigation_map()
	var mesh: NavigationMesh = region.navigation_mesh
	var corners: PackedVector3Array = mesh.get_vertices()
	var reachable: Dictionary[Vector3i, bool] = {}
	var levels: Array[Vector2] = [] # Height, area.
	for i: int in mesh.get_polygon_count():
		var polygon: PackedInt32Array = mesh.get_polygon(i)
		for k: int in range(2, polygon.size()):
			var a: Vector3 = region.global_transform * corners[polygon[0]]
			var ab: Vector3 = region.global_transform * corners[polygon[k - 1]] - a
			var ac: Vector3 = region.global_transform * corners[polygon[k]] - a
			var area: float = ab.cross(ac).length() * 0.5
			var steps: int = clampi(ceili(sqrt(area) * 1.5), 1, 24)
			for u: int in steps:
				for v: int in steps - u:
					var p: Vector3 = a + ab * ((u + 0.33) / steps) + ac * ((v + 0.33) / steps)
					var cell: Vector3i = cell_of(p)
					if not reachable.has(cell):
						var path: PackedVector3Array = NavigationServer3D.map_get_path(map, start.global_position, p, true)
						reachable[cell] = not path.is_empty() and path[-1].distance_to(p) < 0.6
						if reachable[cell]:
							ground[cell] = p
					if reachable[cell]:
						levels.append(Vector2(p.y, area / (steps * (steps + 1) * 0.5)))
	levels.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var total: float = 0.0
	for level: Vector2 in levels:
		total += level.y
	var below: float = 0.0
	for level: Vector2 in levels:
		below += level.y
		if below >= total * 0.5:
			high_level = level.x + HIGH_ABOVE
			break
	for level: Vector2 in levels:
		high_ground_share += level.y / total if level.x >= high_level else 0.0


func cell_of(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), floori((p.y + 0.3) / STOREY), floori(p.z / CELL))


## A living bot, now.
func add(c: Character) -> void:
	var cell: Vector3i = cell_of(c.global_position)
	visits[cell] = visits.get(cell, 0) + 1
	samples += 1
	high_samples += int(c.global_position.y >= high_level)
	var axis: Vector3 = _home[1 - c.team] - _home[c.team]
	var depth: float = (c.global_position - _home[c.team]).dot(axis) / maxf(1.0, axis.length_squared())
	thirds[clampi(floori(depth * 3.0), 0, 2)] += 1
	for marker: StringName in _markers:
		if _markers[marker].distance_to(c.global_position) < VANTAGE_REACH:
			vantages[marker] = vantages.get(marker, 0) + 1
			vantage_samples += 1
			break
	var nearest: float = INF
	for other: Character in Game.characters:
		if other != c and other.alive and other.team == c.team:
			nearest = minf(nearest, other.global_position.distance_to(c.global_position))
	if nearest < INF:
		_company += nearest
		_company_samples += 1


func add_role(brain: BotBrain) -> void:
	if brain.perch == null:
		return
	_count(brain.role, "samples")
	if not brain.get_state_name() in ["fight", "cover", "idle"]:
		_doing[brain.id] = brain.get_state_name()
	if brain.character.global_position.y >= high_level:
		_count(brain.role, "high")
	if brain.role == BotRole.Kind.LONG and brain.perch.is_holding():
		_count(brain.role, "holding")
	if BotRole.is_armed_for(brain.role, brain.character.weapons):
		_count(brain.role, "armed")
	if brain.perch.moves != _moves.get(brain.id, 0):
		_moves[brain.id] = brain.perch.moves
		left[brain.perch.last_reason] = left.get(brain.perch.last_reason, 0) + 1


func add_role_kill(role: BotRole.Kind, weapon: StringName) -> void:
	_count(role, "kills")
	_count(role, "with " + weapon)


## What it was doing, and how far from home.
func add_death(brain: BotBrain) -> void:
	var depth: float = brain.world.get_depth_at(brain.character.global_position)
	depth = depth if brain.character.team == 0 else 1.0 - depth
	var where: String = "own third" if depth < 0.33 else ("middle" if depth < 0.67 else "enemy third")
	var key: String = "%s %s, %s" % [BotRole.NAMES[brain.role], _doing.get(brain.id, "?"), where]
	deaths[key] = deaths.get(key, 0) + 1


func _count(role: BotRole.Kind, what: String) -> void:
	roles[role][what] = roles[role].get(what, 0) + 1


func add_kill(distance: float) -> void:
	var i: int = 0
	while i < RANGES.size() and distance > RANGES[i]:
		i += 1
	kill_ranges[i] += 1


func add_pad(weapon: StringName) -> void:
	pads[weapon] = pads.get(weapon, 0) + 1


## 0..1 of the squares that anybody set foot in.
func get_coverage() -> float:
	var seen: int = 0
	for cell: Vector3i in ground:
		seen += int(visits.has(cell))
	return float(seen) / maxi(1, ground.size())


func get_high_time() -> float:
	return float(high_samples) / maxi(1, samples)


## 0..1 of the time that is spent in the busiest tenth of the squares. An even spread gives 0.1.
func get_crowding() -> float:
	var counts: Array = visits.values()
	counts.sort()
	counts.reverse()
	var sum: int = 0
	for n: int in counts.slice(0, ceili(ground.size() * BUSY_SHARE)):
		sum += n
	return float(sum) / maxi(1, samples)


func get_vantage_time() -> float:
	return float(vantage_samples) / maxi(1, samples)


## Metres to the nearest teammate, on average.
func get_company() -> float:
	return _company / maxi(1, _company_samples)


func get_report() -> String:
	var lines: PackedStringArray = []
	lines.append("MAP USE %.0f %% of %d squares visited, %.0f %% of the time in the busiest tenth, nearest teammate %.1f m, high ground (from %.1f m, %.0f %% of the map) %.1f %% of the time" % [
			100.0 * get_coverage(), ground.size(), 100.0 * get_crowding(), get_company(), high_level, 100.0 * high_ground_share, 100.0 * get_high_time()])
	lines.append("DEPTH own third %.0f %%, middle %.0f %%, enemy third %.0f %% of the time; on vantage points %.1f %%, %d of %d used: %s" % [
			100.0 * thirds[0] / maxi(1, samples), 100.0 * thirds[1] / maxi(1, samples), 100.0 * thirds[2] / maxi(1, samples),
			100.0 * vantage_samples / maxi(1, samples), vantages.size(), _markers.size(), vantages])
	var kills: int = 0
	for n: int in kill_ranges:
		kills += n
	var parts: PackedStringArray = []
	for i: int in kill_ranges.size():
		var to: String = "to %.0f m" % RANGES[i] if i < RANGES.size() else "beyond"
		parts.append("%s %.0f %%" % [to, 100.0 * kill_ranges[i] / maxi(1, kills)])
	lines.append("KILL RANGES %s" % ", ".join(parts))
	for role: int in roles.size():
		var r: Dictionary = roles[role]
		var n: float = maxf(1.0, r.get("samples", 0))
		var with: Array = r.keys().filter(func(k: String) -> bool: return k.begins_with("with "))
		lines.append("ROLE %s: %.0f %% of the bots, %.0f %% armed for it, %.0f %% on high ground, %.0f %% holding a vantage point, %d kills: %s" % [
				BotRole.NAMES[role], 100.0 * r.get("samples", 0) / maxi(1, samples), 100.0 * r.get("armed", 0) / n, 100.0 * r.get("high", 0) / n,
				100.0 * r.get("holding", 0) / n, r.get("kills", 0), ", ".join(with.map(func(k: String) -> String: return "%s %d" % [k.substr(5), r[k]]))])
	var worst: Array[String] = deaths.keys()
	worst.sort_custom(func(a: String, b: String) -> bool: return deaths[a] > deaths[b])
	lines.append("DEATHS after %s" % "; ".join(worst.map(func(k: String) -> String: return "%s %d" % [k, deaths[k]])))
	lines.append("VANTAGE POINTS left: %s" % left)
	lines.append("PADS %s" % pads)
	var cells: Array[Vector3i] = visits.keys()
	cells.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return visits[a] > visits[b])
	for cell: Vector3i in cells.slice(0, SPOTS_SHOWN):
		lines.append("  busy: %4.1f %% near %s" % [100.0 * visits[cell] / maxi(1, samples), ground.get(cell, Vector3(cell) * Vector3(CELL, STOREY, CELL)).snappedf(0.1)])
	return "\n".join(lines)
