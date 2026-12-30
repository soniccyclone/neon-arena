class_name WeaponPickup
extends Node3D
## A weapon lying on the map. Walking over it takes its rounds for the same weapon; `Character.intent.use` takes the
## weapon itself in exchange for the one in its slot. Either a map pickup, which comes back some time after it was
## taken, or one dropped in a swap or by someone who died, which is there once and for a limited time.
## The origin is on the floor.

## The weapon or some of its rounds.
signal taken(by: Character)

const TUNING: PickupTuning = preload("res://game/pickups/pickup_tuning.tres")

## Every pickup in the tree, also those waiting to come back.
static var all: Array[WeaponPickup] = []

## Characters may have moved this far on the tick on which a pickup looks, but not have been measured yet.
const ALONE_MARGIN: float = 1.0
## Where everybody was in the last tick, and the longest way anybody can have gone since the start. A pickup with the nearest character ten metres away need
## not look again before that has grown by almost ten.
static var _places: PackedVector3Array = []
static var _travelled: float = 0.0
static var _measured_at: int = -1

var def: WeaponDef
var magazine: int = 0
var reserve: int = 0
var available: bool = true
var dropped: bool = false
## Until a map pickup is back.
var respawn_sec: float = TUNING.respawn_sec
## Seconds until a taken map pickup is back, or until a dropped weapon is gone.
var time_left: float = 0.0
## Goes up each time it appears, so that bots can make up their minds once per appearance.
var appearance: int = 0

## Who left it here in a swap (instance id), and the seconds until they may take it back.
var _left_by: int = 0
var _retake_left: float = 0.0

var _look: Node3D
var _halo: MeshInstance3D
## Null if the model does not show its rounds.
var _rack: CellRack
var _age: float = 0.0
## Nobody is underfoot before `_travelled` gets here.
var _alone_until: float = 0.0


## A map pickup at `marker`, full, that comes back after `back_after` seconds.
static func place(marker: Node3D, weapon: WeaponDef, back_after: float = TUNING.respawn_sec) -> WeaponPickup:
	var pickup: WeaponPickup = WeaponPickup.new()
	pickup.respawn_sec = back_after
	pickup.def = weapon
	pickup._fill()
	marker.add_child(pickup)
	return pickup


## `weapon` with the rounds left in it on the ground below `from`, moved `aside` if there is room. Returns null
## if it is empty or there is no ground above the sea.
static func drop(from: Character, weapon: WeaponInstance, aside: Vector3 = Vector3.ZERO) -> WeaponPickup:
	if weapon == null or (weapon.def.uses_ammo() and weapon.get_rounds() == 0):
		return null
	var space: PhysicsDirectSpaceState3D = from.get_world_3d().direct_space_state
	var start: Vector3 = from.global_position + Vector3.UP * 0.5
	if aside != Vector3.ZERO and space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + aside * 1.5, Layers.WORLD)).is_empty():
		start += aside
	var ground: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(start, start + Vector3.DOWN * 40.0, Layers.WORLD))
	if ground.is_empty() or ground.position.y < KillZone.sea_level:
		return null
	var drops: Array[WeaponPickup] = get_drops()
	for i: int in drops.size() - TUNING.max_drops + 1:
		drops[i]._remove()
	var pickup: WeaponPickup = WeaponPickup.new()
	pickup.def = weapon.def
	pickup.magazine = weapon.magazine
	pickup.reserve = weapon.reserve
	pickup.dropped = true
	pickup.time_left = TUNING.dropped_life_sec
	# Next to the characters: whoever removes them removes this too.
	from.get_parent().add_child(pickup)
	pickup.global_position = ground.position
	pickup.reset_physics_interpolation()
	return pickup


## What someone who just died leaves behind (`WeaponHandler.death_drops`), side by side.
static func drop_all(from: Character) -> void:
	var weapons: Array[WeaponInstance] = from.weapons.death_drops
	for i: int in weapons.size():
		drop(from, weapons[i], from.global_basis.x * TUNING.drop_spacing * (i - (weapons.size() - 1) * 0.5))


## Dropped weapons lying around now, oldest first.
static func get_drops() -> Array[WeaponPickup]:
	return all.filter(func(p: WeaponPickup) -> bool: return p.dropped and p.available)


## The weapon that `use` would take: in reach, of another kind than the one in its slot, and not one that `c` has only just left
## in a swap (`is_held_back`). Of several, the one
## nearest to the centre of the view, but a plain katana in place of a better melee weapon only if there is nothing else.
## Null if there is none.
static func find_usable(c: Character) -> WeaponPickup:
	var best: WeaponPickup = null
	var best_angle: float = INF
	for pickup: WeaponPickup in all:
		if not pickup.available or not pickup.is_in_reach(c) or pickup.is_held_back(c) or c.weapons.get_weapon(pickup.def.id) != null:
			continue
		var angle: float = c.get_aim_direction().angle_to(pickup.get_centre() - c.get_eye_position())
		if pickup.def.slot == WeaponDef.Slot.MELEE and c.weapons.loadout.weapons.has(pickup.def) and c.weapons.get_in_slot(pickup.def.slot) != null:
			angle += TAU
		if angle < best_angle:
			best = pickup
			best_angle = angle
	return best


## Takes the weapon in reach, if any, and leaves the one it replaces where `c` stands.
static func use(c: Character) -> bool:
	var pickup: WeaponPickup = find_usable(c)
	if pickup == null:
		return false
	var old: WeaponInstance = c.weapons.take(pickup.def, pickup.magazine, pickup.reserve)
	pickup._on_taken(c)
	var left: WeaponPickup = drop(c, old)
	if left != null:
		var rules: PickupTuning = TUNING # `TUNING.x` is fixed when the script is compiled; this reads the value of now.
		left._left_by = c.get_instance_id()
		left._retake_left = rules.retake_delay_sec
	return true


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


func _ready() -> void:
	_build_look()


func _physics_process(delta: float) -> void:
	_tick_clocks(delta)
	if not available:
		return
	_measure_travel()
	if _places.is_empty():
		return # Whoever comes first may come from anywhere: no telling how long that takes.
	if _travelled < _alone_until:
		return # Nobody can be here yet.
	_alone_until = _travelled + _get_nearest() - TUNING.walk_over_reach - ALONE_MARGIN
	if _travelled >= _alone_until:
		_look_underfoot()


## Everything of one tick, whether somebody can be near or not.
func tick(delta: float) -> void:
	_tick_clocks(delta)
	if available:
		_look_underfoot()


func _tick_clocks(delta: float) -> void:
	if _retake_left > 0.0:
		_retake_left = maxf(0.0, _retake_left - delta)
	if time_left > 0.0:
		time_left -= delta
		if time_left <= 0.0:
			if dropped:
				_remove()
			else:
				_appear()


func _look_underfoot() -> void:
	for c: Character in Game.characters:
		if c.alive and is_underfoot(c) and _give_ammo(c):
			return


## Once per tick, by whichever pickup comes first: how far the fastest character has moved since the last one, teleports included.
static func _measure_travel() -> void:
	var tick_now: int = Engine.get_physics_frames()
	if tick_now == _measured_at:
		return
	_measured_at = tick_now
	var count: int = Game.characters.size()
	if _places.size() != count:
		_places.resize(count)
		_travelled += 1000.0 # Somebody new may be anywhere.
	var most: float = 0.0
	for i: int in count:
		var at: Vector3 = Game.characters[i].global_position
		most = maxf(most, at.distance_squared_to(_places[i]))
		_places[i] = at
	_travelled += sqrt(most)


## Metres to the nearest character, dead or alive, across the ground.
func _get_nearest() -> float:
	var here: Vector3 = global_position
	var nearest: float = INF
	for at: Vector3 in _places:
		nearest = minf(nearest, Vector2(at.x - here.x, at.z - here.z).length_squared())
	return sqrt(nearest)


func get_rounds() -> int:
	return magazine + reserve


## The middle of the floating model.
func get_centre() -> Vector3:
	return global_position + Vector3.UP * (TUNING.dropped_hover_height if dropped else TUNING.hover_height)


## Near enough for `use`.
func is_in_reach(c: Character) -> bool:
	return c.global_position.distance_to(global_position) < TUNING.reach


## Left here by `c` in a swap a moment ago: not to be taken back by them yet (`PickupTuning.retake_delay_sec`).
func is_held_back(c: Character) -> bool:
	return _retake_left > 0.0 and c != null and c.get_instance_id() == _left_by


## Near enough to take its rounds by walking over it.
func is_underfoot(c: Character) -> bool:
	var to: Vector3 = c.global_position - global_position
	return absf(to.y) < TUNING.walk_over_height and Vector2(to.x, to.z).length() < TUNING.walk_over_reach


func _process(delta: float) -> void:
	if not _look.visible:
		return
	# For the one who has to wait it lies still and without its glow until they can take it back.
	var waiting: bool = is_held_back(Game.local_player)
	_halo.visible = not waiting
	if not waiting:
		_age += delta
	var height: float = TUNING.dropped_hover_height if dropped else TUNING.hover_height
	_look.position.y = height + sin(_age * 2.0) * TUNING.bob_height
	_look.rotation.y = _age * deg_to_rad(TUNING.turn_deg_per_sec)


## Rounds for someone who carries this weapon. What does not fit stays. True once nothing is left.
func _give_ammo(c: Character) -> bool:
	var given: int = c.weapons.take_ammo(def, get_rounds())
	if given == 0:
		return false
	if given == get_rounds():
		_on_taken(c)
		return true
	var from_reserve: int = mini(given, reserve)
	reserve -= from_reserve
	magazine -= given - from_reserve
	_show_rounds()
	if not dropped and time_left <= 0.0:
		time_left = respawn_sec # Full again after this, even if nobody takes the rest.
	taken.emit(c)
	return false


func _fill() -> void:
	magazine = def.magazine_size
	reserve = def.reserve_ammo


func _appear() -> void:
	_fill()
	available = true
	appearance += 1
	_look.visible = true
	_show_rounds()
	Fx.play_at(SoundBank.PICKUP_RESPAWN, global_position + Vector3.UP, -4.0)


func _on_taken(by: Character) -> void:
	available = false
	_look.visible = false
	taken.emit(by)
	if dropped:
		_remove()
	else:
		time_left = respawn_sec


func _remove() -> void:
	available = false
	queue_free()


func _show_rounds() -> void:
	if _rack == null:
		return
	for slot: int in _rack.rounds.size():
		_rack.show_round(slot, CellRack.get_look(def, magazine, slot))


## The weapon itself, turning about its middle in a soft glow. No lights, nothing solid.
func _build_look() -> void:
	_look = Node3D.new()
	_look.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_look)
	var model: Node3D = def.instantiate_model()
	_look.add_child(model)
	CheapMaterials.apply_lit(model, TUNING.color)
	_rack = CellRack.of(model, def, CheapMaterials.glow_color(TUNING.color))
	_show_rounds()
	var box: AABB = AABB()
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node as MeshInstance3D
		var part: AABB = _look.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		box = part if box.size == Vector3.ZERO else box.merge(part)
	model.basis = Basis(Vector3.RIGHT, deg_to_rad(12.0)).scaled(Vector3.ONE * TUNING.model_scale)
	model.position = model.basis * -box.get_center()
	_halo = Fx.make_halo(TUNING.dropped_halo_size if dropped else TUNING.halo_size,
			Color(TUNING.color, TUNING.dropped_halo_strength if dropped else TUNING.halo_strength))
	(_halo.material_override as ShaderMaterial).set_shader_parameter(&"pull_metres", 0.0)
	_look.add_child(_halo)
	if dropped:
		for node: Node in _look.find_children("*", "GeometryInstance3D", true, false):
			(node as GeometryInstance3D).visibility_range_end = TUNING.dropped_visible_range
	_look.visible = available
