class_name WeaponPickup
extends Node3D
## A weapon lying on the map. Walking over it takes its rounds for the same weapon; `Character.intent.use` takes the
## weapon itself in exchange for the one in its slot. Either a map pickup, which comes back some time after it was
## taken, or one dropped in a swap or by someone who died, which is there once and for a limited time.
## The origin is on the floor.

## The weapon or some of its rounds.
signal taken(by: Character)

const TUNING: PickupTuning = preload("res://game/pickups/pickup_tuning.tres")

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_core: RefCounted

## Every pickup in the tree, also those waiting to come back.
static var all: Array[WeaponPickup] = []
## In a net match: tells the others, or on a client asks the host. Null otherwise.
static var net: NetItems = null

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
## Its number in a net match, the same on every machine.
var net_id: int = -1

## Who left it here in a swap (instance id), and the seconds until they may take it back.
var _left_by: int = 0
var _retake_left: float = 0.0

## On a client: what the host says, and whether our own `use` has taken it in advance (`set_hidden`).
var _offered: bool = true
var _hidden: bool = false

var _look: Node3D
var _halo: MeshInstance3D
## Null if the model does not show its rounds.
var _rack: CellRack
var _age: float = 0.0
## Nobody is underfoot before `_travelled` gets here.
var _alone_until: float = 0.0
## `NeonPickupWatch`, which does `_physics_process` in C++ and calls the clocks and `_look_underfoot` when they are due. Null: the script does it.
var _watch: Node = null


## A map pickup at `marker`, full, that comes back after `back_after` seconds.
static func place(marker: Node3D, weapon: WeaponDef, back_after: float = TUNING.respawn_sec) -> WeaponPickup:
	var pickup: WeaponPickup = WeaponPickup.new()
	pickup.respawn_sec = back_after
	pickup.def = weapon
	pickup._fill()
	marker.add_child(pickup)
	return pickup


## `weapon` with the rounds left in it on the ground below `from`, moved `aside` if there is room. Returns null
## if there is no ground above the sea or the drop (`KillZone.drop_level`). `left_by` left it in a swap and has to wait for it.
static func drop(from: Character, weapon: WeaponInstance, aside: Vector3 = Vector3.ZERO, left_by: Character = null) -> WeaponPickup:
	if weapon == null:
		return null
	var ground: Vector3 = find_ground(from, from.get_global_position(), aside)
	return lay(from.get_parent(), weapon.def, weapon.magazine, weapon.reserve, ground, left_by) if ground.is_finite() else null


## The ground below `at`, moved `aside` if there is room. Infinite if there is none above the sea or the drop: what fell off a roof stays gone.
static func find_ground(anyone: Character, at: Vector3, aside: Vector3 = Vector3.ZERO) -> Vector3:
	var start: Vector3 = at + Vector3.UP * 0.5
	if aside != Vector3.ZERO and Hitscan.is_open(anyone, start, start + aside * 1.5):
		start += aside
	var ground: Dictionary = Hitscan.cast_world(anyone, start, start + Vector3.DOWN * 40.0)
	if ground.is_empty() or ground.position.y < maxf(KillZone.sea_level, KillZone.drop_level):
		return Vector3.INF
	return ground.position


## A dropped weapon at a place on the ground, next to the characters: whoever removes `parent` removes it too. `left_by` left it in a swap.
static func lay(parent: Node, weapon: WeaponDef, rounds_in: int, rounds_left: int, at: Vector3, left_by: Character = null) -> WeaponPickup:
	var drops: Array[WeaponPickup] = get_drops()
	for i: int in drops.size() - TUNING.max_drops + 1:
		drops[i]._remove()
	var pickup: WeaponPickup = make_drop(parent, weapon, rounds_in, rounds_left, at)
	if left_by != null:
		pickup._hold_back(left_by)
	if net != null:
		net.tell(pickup)
	return pickup


static func make_drop(parent: Node, weapon: WeaponDef, rounds_in: int, rounds_left: int, at: Vector3) -> WeaponPickup:
	var pickup: WeaponPickup = WeaponPickup.new()
	pickup.def = weapon
	pickup.magazine = rounds_in
	pickup.reserve = rounds_left
	pickup.dropped = true
	pickup.time_left = TUNING.dropped_life_sec
	parent.add_child(pickup)
	pickup.global_position = at
	pickup.reset_physics_interpolation()
	return pickup


## What someone who just died leaves behind (`WeaponHandler.death_drops`), side by side. In a net match their own machine says what that is.
static func drop_all(from: Character) -> void:
	if from.puppet != null:
		return
	if is_shown_only():
		net.drop_all(from)
		return
	var weapons: Array[WeaponInstance] = from.weapons.death_drops
	for i: int in weapons.size():
		drop(from, weapons[i], get_aside(from.get_global_basis().x, i, weapons.size()))


static func get_aside(right: Vector3, index: int, count: int) -> Vector3:
	return right * TUNING.drop_spacing * (index - (count - 1) * 0.5)


## On a client of a net match: the pickups here are pictures of those of the host.
static func is_shown_only() -> bool:
	return net != null and not Game.authority


## Dropped weapons lying around now, oldest first.
static func get_drops() -> Array[WeaponPickup]:
	return all.filter(func(p: WeaponPickup) -> bool: return p.dropped and p.available)


## The weapon that `use` would take: in reach, of another kind than the one in its slot, and not one that `c` has only just left
## in a swap (`is_held_back`). Of several, the one
## nearest to the centre of the view, but a plain katana in place of a better melee weapon that is not spent only if there is nothing else.
## Null if there is none.
static func find_usable(c: Character) -> WeaponPickup:
	if net != null and net.is_waiting():
		return null
	var best: WeaponPickup = null
	var best_angle: float = INF
	var melee: WeaponInstance = c.weapons.get_in_slot(WeaponDef.Slot.MELEE)
	for pickup: WeaponPickup in all:
		if not pickup.available or not pickup.is_in_reach(c) or pickup.is_held_back(c) or c.weapons.get_weapon(pickup.def.id) != null:
			continue
		var angle: float = c.get_aim_direction().angle_to(pickup.get_centre() - c.get_eye_position())
		if pickup.def.slot == WeaponDef.Slot.MELEE and c.weapons.loadout.weapons.has(pickup.def) and melee != null and not melee.is_depleted():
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
	if is_shown_only():
		net.ask_for(c, pickup)
		return true
	var old: WeaponInstance = c.weapons.take(pickup.def, pickup.magazine, pickup.reserve)
	pickup._on_taken(c)
	drop(c, old, Vector3.ZERO, c)
	return true


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)


func _ready() -> void:
	_build_look()
	_choose_watch()


## C++ or script, by the switches (`PerfSwitches`).
static func update_watches() -> void:
	for pickup: WeaponPickup in all:
		pickup._choose_watch()
	for drop: HealthDrop in HealthDrop.all:
		drop.choose_watch()


func _choose_watch() -> void:
	var wanted: bool = PerfSwitches.native_pickups and PerfSwitches.native_motor and Native.is_available()
	if wanted and _watch == null:
		_watch = Native.make_node(&"NeonPickupWatch")
		add_child(_watch)
		_watch.setup(TUNING.walk_over_reach, TUNING.walk_over_height)
	elif not wanted and _watch != null:
		_watch.free()
		_watch = null
		_alone_until = 0.0
	set_physics_process(_watch == null)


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
	_measure_travel()
	if _places.is_empty():
		return # Whoever comes first may come from anywhere: no telling how long that takes.
	if _travelled < _alone_until:
		return # Nobody can be here yet.
	_alone_until = _travelled + get_nearest_to(global_position) - TUNING.walk_over_reach - ALONE_MARGIN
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
	if time_left == 0.0:
		return
	if is_shown_only():
		time_left = maxf(0.0, time_left - delta) # What happens then the host says.
	elif time_left > 0.0:
		time_left -= delta
		if time_left <= 0.0:
			if dropped:
				_remove()
			else:
				_appear()


func _look_underfoot() -> void:
	var here: Vector3 = get_global_position()
	for c: Character in Game.characters:
		if absf(c.get_global_position().y - here.y) < TUNING.walk_over_height and c.alive and c.puppet == null and is_underfoot(c) \
				and _give_ammo(c): # Other machines ask for theirs.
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
		var at: Vector3 = Game.characters[i].get_global_position()
		most = maxf(most, at.distance_squared_to(_places[i]))
		_places[i] = at
	_travelled += sqrt(most)


## Metres from a place to the nearest character, dead or alive, across the ground.
static func get_nearest_to(here: Vector3) -> float:
	var nearest: float = INF
	for at: Vector3 in _places:
		nearest = minf(nearest, Vector2(at.x - here.x, at.z - here.z).length_squared())
	return sqrt(nearest)


func get_rounds() -> int:
	return magazine + reserve


## A weapon that works with rounds and has none left in it.
func is_spent() -> bool:
	return def.uses_ammo() and get_rounds() == 0


## The middle of the floating model.
func get_centre() -> Vector3:
	return global_position + Vector3.UP * (TUNING.dropped_hover_height if dropped else TUNING.hover_height)


## Near enough for `use`.
func is_in_reach(c: Character) -> bool:
	return c.get_global_position().distance_to(get_global_position()) < TUNING.reach


## Left here by `c` in a swap a moment ago: not to be taken back by them yet (`PickupTuning.retake_delay_sec`).
func is_held_back(c: Character) -> bool:
	return _retake_left > 0.0 and c != null and c.get_instance_id() == _left_by


## Near enough to take its rounds by walking over it.
func is_underfoot(c: Character) -> bool:
	var to: Vector3 = c.get_global_position() - get_global_position()
	return absf(to.y) < TUNING.walk_over_height and Vector2(to.x, to.z).length() < TUNING.walk_over_reach


func _process(delta: float) -> void:
	if perf_on: # Once more, as a zone.
		perf_on = false
		perf_core.enter(PerfZones.Id.SPIN)
		_process(delta)
		perf_core.leave()
		perf_on = true
		return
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
	if is_shown_only():
		net.ask_for_rounds(c, self)
		return false
	var given: int = c.weapons.take_ammo(def, get_rounds())
	return given > 0 and _take_out(c, given)


## So many rounds less. True once nothing is left.
func _take_out(by: Character, given: int) -> bool:
	if given == get_rounds():
		_on_taken(by)
		return true
	var from_reserve: int = mini(given, reserve)
	reserve -= from_reserve
	magazine -= given - from_reserve
	_show_rounds()
	if not dropped and time_left <= 0.0:
		time_left = respawn_sec # Full again after this, even if nobody takes the rest.
	if net != null:
		net.tell(self)
	taken.emit(by)
	return false


# --- Net matches --------------------------------------------------------------------------------

## On the host, for somebody on another machine who has asked: the weapon itself. Their machine has put it into their hands.
func give(to: Character) -> void:
	_on_taken(to)


## The same for up to `wanted` rounds. Returns how many there were.
func give_rounds(to: Character, wanted: int) -> int:
	var given: int = clampi(wanted, 0, get_rounds())
	if given > 0:
		_take_out(to, given)
	return given


## On a client: taken by our own `use`, before the host has said so, or not any more.
func set_hidden(hidden: bool) -> void:
	_hidden = hidden
	_show_available()


## On a client: how it is with the host.
func show_state(item: NetItemMessages.Item, left_by: Character) -> void:
	magazine = item.magazine
	reserve = item.reserve
	time_left = item.time_left
	_left_by = left_by.get_instance_id() if left_by != null else 0
	_retake_left = item.retake_left if left_by != null else 0.0
	if item.available and not _offered:
		appearance += 1
		Fx.play_at(SoundBank.PICKUP_RESPAWN, global_position + Vector3.UP, -4.0)
	_offered = item.available
	_show_available()
	_show_rounds()


func _show_available() -> void:
	available = _offered and not _hidden
	_look.visible = available


## Who has to wait for it now, or null.
func get_left_by() -> Character:
	return instance_from_id(_left_by) as Character if _retake_left > 0.0 and is_instance_id_valid(_left_by) else null


func get_retake_left() -> float:
	return _retake_left


func _hold_back(from: Character) -> void:
	var rules: PickupTuning = TUNING # `TUNING.x` is fixed when the script is compiled; this reads the value of now.
	_left_by = from.get_instance_id()
	_retake_left = rules.retake_delay_sec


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
	if net != null:
		net.tell(self)


func _on_taken(by: Character) -> void:
	available = false
	_look.visible = false
	taken.emit(by)
	if dropped:
		_remove()
	else:
		time_left = respawn_sec
		if net != null:
			net.tell(self)


func _remove() -> void:
	available = false
	if net != null:
		net.tell_gone(self)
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
		var part: AABB = _look.get_global_transform().affine_inverse() * mesh.get_global_transform() * mesh.get_aabb()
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
