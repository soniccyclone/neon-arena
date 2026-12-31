extends SceneTree
## What a melee weapon does by the clock of the game, not by its file: click to blow, click to the next swing, reach and arc as bodies are really hit, a swing
## at nothing, how far a lunge goes out of each movement, how soon somebody is dead, and how a crowd fares. For the hammer as it is, as it was before
## ticket #100, and for the katana.
##   godot --headless --path . -s tools/hammer_bench.gd

const DT: float = 1.0 / 64.0
const FAR: Vector3 = Vector3(0, 100, 0)
const OLD: Dictionary[StringName, float] = {&"fire_interval": 1.0, &"melee_hit_delay": 0.178, &"melee_arc_deg": 70.0, &"lunge_distance": 0.0}

var _scene: PackedScene
var _hall: Node3D
var _weapon: Resource


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_scene = load("res://game/character/character.tscn")
	_hall = Node3D.new()
	root.add_child(_hall)
	var floor: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(120, 1, 120)
	floor.add_child(shape)
	floor.collision_layer = 1
	floor.position = FAR + Vector3.DOWN * 0.5
	_hall.add_child(floor)
	for i: int in 3:
		await physics_frame
	var hammer: Resource = load("res://game/weapons/defs/hammer.tres")
	var now: Dictionary = {}
	for field: StringName in OLD:
		now[field] = hammer.get(field)
	for what: String in ["hammer before", "hammer now", "katana"]:
		_weapon = hammer if what != "katana" else load("res://game/weapons/defs/katana.tres")
		for field: StringName in OLD:
			if hammer.get(field) != null:
				hammer.set(field, OLD[field] if what == "hammer before" else now[field])
		print("\n== %s: file says hit %.3f s, next %.2f s, reach %.1f m, arc %.0f deg" % [what, _weapon.melee_hit_delay, _weapon.fire_interval, _weapon.melee_range, _weapon.melee_arc_deg])
		_timing()
		_reach_and_arc()
		for from: float in [2.0, 3.0, 4.0, 6.0]:
			print("   an enemy %.0f m away who stands there, the wielder sprints at them from a stand: dead %s after the start" % [from, _hunt(from)])
		if _weapon != load("res://game/weapons/defs/katana.tres"):
			for way: String in ["stand", "sprint", "jump", "slide", "dodge"]:
				_lunge(way)
			_crowd()
	quit()


func _spawn(at: Vector3, team: int, yaw: float = 0.0) -> Node:
	var c: Node = _scene.instantiate()
	c.team = team
	_hall.add_child(c)
	c.set_physics_process(false)
	c.weapons.seed_spread(1)
	c.respawn(Transform3D(Basis(Vector3.UP, yaw), FAR + at))
	_step([c], 4)
	return c


func _armed(at: Vector3) -> Node:
	var c: Node = _spawn(at, 0)
	if c.weapons.get_weapon(_weapon.id) == null:
		c.weapons.take(_weapon, _weapon.magazine_size, 0)
	c.weapons.equip(_weapon.id)
	_step([c], 40)
	return c


func _step(all: Array, ticks: int) -> void:
	for i: int in ticks:
		for c: Node in all:
			c._physics_process(DT)


func _clear() -> void:
	for c: Node in get_nodes_in_group("characters"):
		c.free()


## Presses, and runs until the blow has fallen. The number of ticks after that of the press.
func _swing(c: Node, others: Array = []) -> int:
	c.intent.fire_pressed = true
	_step([c], 1)
	_step(others, 1)
	var ticks: int = 0
	while c.weapons._melee_hit_at >= 0.0:
		_step([c], 1)
		_step(others, 1)
		ticks += 1
	return ticks


func _timing() -> void:
	var c: Node = _armed(Vector3.ZERO)
	var swings: Array[int] = []
	var hits: Array[int] = []
	var rounds: Array[int] = []
	for i: int in 200:
		c.intent.fire_pressed = true
		var before: bool = c.weapons._melee_hit_at >= 0.0
		var next: float = c.weapons._next_fire
		_step([c], 1)
		if before and c.weapons._melee_hit_at < 0.0:
			hits.append(i)
			rounds.append(c.weapons.current.magazine)
		if c.weapons._next_fire != next:
			swings.append(i)
	print("   at nothing: click to blow %d ticks (%.4f s), click to next swing %d ticks (%.4f s), charges left after each: %s" % [hits[0] - swings[0],
			(hits[0] - swings[0]) * DT, swings[1] - swings[0], (swings[1] - swings[0]) * DT, rounds])
	_clear()


## Looks over their heads, so that it does not lunge.
func _is_hit(at: Vector3, lunging: bool = false) -> bool:
	var c: Node = _armed(Vector3.ZERO)
	var enemy: Node = _spawn(at, 1)
	if lunging:
		c.intent.look_at_point(c.get_eye_position(), enemy.get_aim_point())
	else:
		c.intent.pitch = 1.2
	_step([c], 1)
	var hurt: Array[bool] = [false]
	c.melee_landed.connect(func(_w: RefCounted, shot: RefCounted) -> void: hurt[0] = hurt[0] or shot.victim == enemy)
	_swing(c)
	_clear()
	return hurt[0]


func _reach_and_arc() -> void:
	var reach: float = 0.8
	while _is_hit(Vector3(0, 0, -reach - 0.02)):
		reach += 0.02
	var angle: float = 0.0
	while angle < 180.0 and _is_hit(Vector3(0, 0, -2.0).rotated(Vector3.UP, deg_to_rad(angle + 1.0))):
		angle += 1.0
	var far: float = reach
	while _is_hit(Vector3(0, 0, -far - 0.02), true):
		far += 0.02
	var body: float = load("res://game/tuning/movement.tres").hull_radius
	print("   reach, middle to middle: %.2f m (%.2f to their near side), aimed at them %.2f m (%.2f). Bodies 2 m away are hit up to %.0f deg to each side" % [
			reach, reach - body, far, far - body, angle])


## Sprints and swings as soon as the blow will land. For the katana as often as it takes.
func _hunt(from: float) -> String:
	var c: Node = _armed(Vector3.ZERO)
	var enemy: Node = _spawn(Vector3(0, 0, -from), 1)
	var hits: Array[int] = []
	var tick: Array[int] = [0]
	c.melee_landed.connect(func(_w: RefCounted, _s: RefCounted) -> void: hits.append(tick[0]))
	for i: int in 200:
		tick[0] = i
		c.intent.look_at_point(c.get_eye_position(), enemy.get_aim_point())
		var gap: float = c.global_position.distance_to(enemy.global_position)
		c.intent.move = Vector2(0, 1) if gap > 1.0 else Vector2.ZERO
		c.intent.sprint = true
		var after: float = gap - 0.38 - c.get_horizontal_speed() * _weapon.melee_hit_delay
		var lunge: float = _weapon.get(&"lunge_reach") if _weapon.get(&"lunge_reach") != null and _weapon.lunge_distance > 0.0 else 0.0
		c.intent.fire_pressed = after < _weapon.melee_range or gap - 0.35 < lunge
		_step([c], 1)
		if not enemy.alive:
			break
	var told: String = "%.3f s" % (tick[0] * DT) + (" (%d blows)" % hits.size() if hits.size() > 1 else "") if not enemy.alive else "never"
	_clear()
	return told


func _lunge(way: String) -> void:
	var result: Array[String] = []
	for aimed: bool in [false, true]:
		var c: Node = _armed(Vector3(0, 0, 0))
		c.intent.move = Vector2(0, 1) if way != "stand" else Vector2.ZERO
		c.intent.sprint = true
		_step([c], 40 if way != "stand" else 0)
		if way == "jump":
			c.intent.jump = true
			_step([c], 10)
		elif way == "slide":
			c.intent.crouch = true
			_step([c], 10)
		elif way == "dodge":
			c.intent.dodge = true
			_step([c], 12)
		var enemy: Node = _spawn(c.global_position - FAR + Vector3(0, -c.global_position.y + FAR.y, -3.75), 1)
		c.intent.look_at_point(c.get_eye_position(), enemy.get_aim_point() if aimed else enemy.get_aim_point() + Vector3(0, 9, 0))
		var from: Vector3 = c.global_position
		var speed: float = c.get_horizontal_speed()
		var tank: float = c.stamina.value
		_swing(c)
		result.append("%.2f m, speed %.2f -> %.2f, stamina %+.2f, %s" % [Vector2(c.global_position.x - from.x, c.global_position.z - from.z).length(), speed,
				c.get_horizontal_speed(), c.stamina.value - tank, "dead" if not enemy.alive else "alive"])
		_clear()
	print("   %-6s past them: %s\n          at them:   %s" % [way, result[0], result[1]])


## 24 who stand there 2.2 m apart. The wielder runs at the nearest one and swings whenever that will kill, until the charges are gone.
func _crowd() -> void:
	var c: Node = _armed(Vector3(0, 0, 4.0))
	var all: Array = []
	for x: int in 6:
		for z: int in 4:
			all.append(_spawn(Vector3((x - 2.5) * 2.2, 0, -z * 2.2), 1))
	var kills: Array[float] = []
	var by_blow: Array[int] = [0]
	var now: Array[float] = [0.0]
	c.hit_landed.connect(func(_v: Node, amount: float, _h: bool, dead: bool) -> void:
		if dead:
			kills.append(now[0])
			by_blow[0] += int(amount >= 100.0))
	while c.weapons.current.def == _weapon and c.weapons.current.magazine > 0 and now[0] < 30.0:
		now[0] += DT
		var next: Node = null
		for enemy: Node in all:
			if enemy.alive and (next == null or enemy.global_position.distance_to(c.global_position) < next.global_position.distance_to(c.global_position)):
				next = enemy
		if next == null:
			break
		c.intent.look_at_point(c.get_eye_position(), next.get_aim_point())
		var to: Vector3 = next.global_position - c.global_position
		c.intent.move = Vector2(0, 1) if to.length() > 1.0 else Vector2.ZERO
		c.intent.sprint = true
		var after: float = to.length() - 0.38 - c.get_horizontal_speed() * _weapon.melee_hit_delay
		var lunge: bool = _weapon.get(&"lunge_reach") != null and _weapon.lunge_distance > 0.0 and c.weapons.find_lunge_target(_weapon) == next
		c.intent.fire_pressed = c.weapons.is_ready_to_fire() and (after < _weapon.melee_range - 0.2 or lunge)
		_step([c], 1)
		_step(all.filter(func(e: Node) -> bool: return e.alive), 1)
	print("   crowd of 24: %d dead with 5 charges, %d of them by the blow, in %.2f s; at %s" % [kills.size(), by_blow[0], now[0], kills.map(func(t: float) -> float: return snappedf(t, 0.01))])
	_clear()
