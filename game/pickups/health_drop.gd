class_name HealthDrop
extends Node3D
## Health that somebody who was killed left behind, in one of three sizes. Whoever is hurt takes it by walking over it, either team, from as near as rounds
## are taken from a weapon on the ground (`PickupTuning`). It is there once and for a limited time. The origin is on the floor.
## Whether something falls, and what, is drawn once per kill from the victim's kills and deaths: numbers and odds are in `HealthDropTuning`.

signal taken(by: Character)

enum Tier { SMALL, MEDIUM, LARGE }
## What a kill leaves: by the odds, nothing, by the odds between the tiers but always something, or always that one. All but the first are for the sandbox.
enum Mode { USUAL, OFF, ALWAYS, SMALL, MEDIUM, LARGE }

const REACH: PickupTuning = WeaponPickup.TUNING
## Lower or higher than the ground under the body by more than this, the place in front of it is another floor.
const SAME_FLOOR: float = 0.6

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

static var tuning: HealthDropTuning = preload("res://game/pickups/health_drop_tuning.tres")
## Those lying there now, the oldest first.
static var all: Array[HealthDrop] = []
static var mode: Mode = Mode.USUAL
## Its own stream, so that neither pictures and sounds nor the bots draw from it.
static var dice: RandomNumberGenerator = _make_dice()
## In a net match: tells the others, or on a client asks the host. Null otherwise.
static var net: NetHealth = null
static var _meshes: Dictionary[Tier, ArrayMesh] = {}

var tier: Tier = Tier.SMALL
## False once it is taken; on a client of a net match also while the host is asked.
var available: bool = true
## Seconds until it is gone. 0 = it stays.
var time_left: float = 0.0
## Its number in a net match, the same on every machine.
var net_id: int = -1

## `NeonPickupWatch` reads it: weapons left in a swap have a wait, this has none.
var _retake_left: float = 0.0
var _look: Node3D
var _age: float = 0.0
## Nobody is underfoot before `WeaponPickup._travelled` gets here.
var _alone_until: float = 0.0
## As in `WeaponPickup`: watches in C++ whether anybody is near. Null: `_physics_process` does it.
var _watch: Node = null


## `victim` has just died and its death is counted. Only somebody else's kill leaves anything, and only on the machine that decides.
static func on_death(victim: Character, killer: Character) -> void:
	if not Game.authority or killer == null or killer == victim or killer.team == victim.team:
		return
	var what: int = _draw(victim)
	if what < 0:
		return
	var at: Vector3 = find_place(victim)
	if at.is_finite():
		lay(victim.get_parent(), what as Tier, at, tuning.life_sec)


static func _draw(victim: Character) -> int:
	match mode:
		Mode.USUAL: return tuning.pick(victim.kills, victim.deaths, dice.randf()) if tuning.enabled else -1
		Mode.ALWAYS: return tuning.pick(victim.kills, victim.deaths, dice.randf(), true)
		Mode.OFF: return -1
	return mode - Mode.SMALL


## On the ground below the body, a little in front of it if that is the same floor. Infinite over the sea, a pit or nothing at all.
static func find_place(victim: Character) -> Vector3:
	var from: Vector3 = victim.get_global_position()
	var below: Vector3 = WeaponPickup.find_ground(victim, from)
	if not below.is_finite() or below.y < KillZone.drop_level:
		return Vector3.INF
	var ahead: Vector3 = WeaponPickup.find_ground(victim, from, -victim.get_global_basis().z * tuning.aside_metres)
	return ahead if ahead.is_finite() and absf(ahead.y - below.y) < SAME_FLOOR else below


## Next to the characters: whoever removes `parent` removes it too. `for_sec` 0: until somebody takes it.
static func lay(parent: Node, what: Tier, at: Vector3, for_sec: float) -> HealthDrop:
	while all.size() >= maxi(1, tuning.max_drops):
		all[0].remove()
	var drop: HealthDrop = make(parent, what, at, for_sec)
	if net != null:
		net.tell(drop)
	return drop


static func make(parent: Node, what: Tier, at: Vector3, for_sec: float) -> HealthDrop:
	var drop: HealthDrop = HealthDrop.new()
	drop.tier = what
	drop.time_left = for_sec
	parent.add_child(drop)
	drop.global_position = at
	drop.reset_physics_interpolation()
	return drop


static func remove_all() -> void:
	for drop: HealthDrop in all.duplicate():
		drop.remove()


static func _make_dice() -> RandomNumberGenerator:
	var made: RandomNumberGenerator = RandomNumberGenerator.new()
	made.randomize()
	return made


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


func _ready() -> void:
	_build_look()
	choose_watch()


## C++ or script, by the switches (`PerfSwitches`). Called for all of them by `WeaponPickup.update_watches`.
func choose_watch() -> void:
	var wanted: bool = PerfSwitches.native_pickups and PerfSwitches.native_motor and Native.is_available()
	if wanted and _watch == null:
		_watch = Native.make_node(&"NeonPickupWatch")
		add_child(_watch)
		_watch.setup(REACH.walk_over_reach, REACH.walk_over_height)
	elif not wanted and _watch != null:
		_watch.free()
		_watch = null
		_alone_until = 0.0
	set_physics_process(_watch == null)


## The same as `NeonPickupWatch`: change one, change the other.
func _physics_process(delta: float) -> void:
	if perf_on: # Once more, as a zone.
		perf_on = false
		perf_core.enter(PerfZones.Id.PICKUP)
		_physics_process(delta)
		perf_core.leave()
		perf_on = true
		return
	_tick_clocks(delta)
	if not available:
		return
	WeaponPickup._measure_travel()
	if WeaponPickup._places.is_empty() or WeaponPickup._travelled < _alone_until:
		return
	_alone_until = WeaponPickup._travelled + WeaponPickup.get_nearest_to(global_position) - REACH.walk_over_reach - WeaponPickup.ALONE_MARGIN
	if WeaponPickup._travelled >= _alone_until:
		_look_underfoot()


## Everything of one tick, whether somebody can be near or not.
func tick(delta: float) -> void:
	_tick_clocks(delta)
	if available:
		_look_underfoot()


func _tick_clocks(delta: float) -> void:
	if time_left <= 0.0:
		return
	time_left = maxf(0.0, time_left - delta)
	if time_left == 0.0 and not is_shown_only(): # Else it goes when the host says so.
		remove()


func _look_underfoot() -> void:
	for c: Character in Game.characters:
		if c.alive and c.puppet == null and c.health < Character.MAX_HEALTH and is_underfoot(c): # Other machines ask for theirs.
			if is_shown_only():
				net.ask_for(c, self)
			else:
				give(c)
			return


func is_underfoot(c: Character) -> bool:
	var to: Vector3 = c.get_global_position() - get_global_position()
	return absf(to.y) < REACH.walk_over_height and Vector2(to.x, to.z).length() < REACH.walk_over_reach


func get_heal() -> float:
	return tuning.get_heal(tier)


## Heals `to` as far as full health, and is gone. What is too much is lost.
func give(to: Character) -> void:
	var given: float = to.heal(get_heal())
	if net != null:
		net.tell_heal(to, given, self)
	taken.emit(to)
	remove()


## On a client of a net match: what lies here are pictures of what lies on the host.
static func is_shown_only() -> bool:
	return net != null and not Game.authority


## On a client: taken before the host has said so, or not any more.
func set_hidden(hidden: bool) -> void:
	available = not hidden
	_look.visible = available


func remove() -> void:
	if not all.has(self):
		return
	all.erase(self)
	available = false
	_look.visible = false
	if net != null:
		net.tell_gone(self)
	queue_free()


func _process(delta: float) -> void:
	if perf_on: # Once more, as a zone.
		perf_on = false
		perf_core.enter(PerfZones.Id.SPIN)
		_process(delta)
		perf_core.leave()
		perf_on = true
		return
	_age += delta
	_look.position.y = REACH.dropped_hover_height + sin(_age * 2.0) * REACH.bob_height
	_look.rotation.y = _age * deg_to_rad(REACH.turn_deg_per_sec)


# --- Look ---------------------------------------------------------------------------------------

## A floating cross that turns in a soft glow, like the weapons on the ground: no lights, nothing solid.
func _build_look() -> void:
	_look = Node3D.new()
	_look.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_look.position.y = REACH.dropped_hover_height
	add_child(_look)
	var cross: MeshInstance3D = make_cross(tier)
	_look.add_child(cross)
	var halo: MeshInstance3D = Fx.make_halo(tuning.get_size(tier) * tuning.halo_scale, Color(tuning.get_color(tier), tuning.halo_strength))
	(halo.material_override as ShaderMaterial).set_shader_parameter(&"pull_metres", 0.0)
	_look.add_child(halo)
	for part: GeometryInstance3D in [cross, halo]:
		part.visibility_range_end = REACH.dropped_visible_range


static func make_cross(of: Tier) -> MeshInstance3D:
	var cross: MeshInstance3D = MeshInstance3D.new()
	cross.mesh = _get_mesh(of)
	CheapMaterials.apply_lit(cross, tuning.get_color(of))
	return cross


## A neon cross set into a dark one, which gives it an outline against bright walls. Made once per tier.
static func _get_mesh(of: Tier) -> ArrayMesh:
	if not _meshes.has(of):
		var size: float = tuning.get_size(of)
		var mesh: ArrayMesh = ArrayMesh.new()
		_add_cross(mesh, size, 0.38 * size, 0.24 * size, "M_Armor_Weapon", Color(0.1, 0.11, 0.14))
		_add_cross(mesh, 0.84 * size, 0.22 * size, 0.3 * size, CheapMaterials.GLOW_PREFIX + "_Health", Color.WHITE)
		_meshes[of] = mesh
	return _meshes[of]


static func _add_cross(to: ArrayMesh, length: float, width: float, depth: float, material_name: String, color: Color) -> void:
	var tool: SurfaceTool = SurfaceTool.new()
	for size: Vector3 in [Vector3(length, width, depth), Vector3(width, length, depth)]:
		var box: BoxMesh = BoxMesh.new()
		box.size = size
		tool.append_from(box, 0, Transform3D.IDENTITY)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.resource_name = material_name
	material.albedo_color = color
	tool.set_material(material)
	tool.commit(to)
