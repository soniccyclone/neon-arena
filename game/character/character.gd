class_name Character
extends CharacterBody3D
## A combatant, human or bot. It never reads input itself: a controller writes `intent` each
## physics tick (from a node with process_physics_priority < 0) and the Character executes it.
## The origin is at the feet; the body turns with yaw, so -global_basis.z is the facing direction.

signal damaged(amount: float, attacker: Character, from_position: Vector3, headshot: bool)
signal died(killer: Character, weapon_id: StringName, headshot: bool)
signal respawned()
signal health_changed(health: float)
## Got health back, so much of it (`HealthDrop`).
signal healed(amount: float)
## Only on a client of a net match: the health just picked up went to somebody else.
signal heal_refused()
## Team, avatar or display name changed.
signal identity_changed()
## This character hurt someone (hit markers).
signal hit_landed(victim: Character, amount: float, headshot: bool, killed: bool)
signal weapon_changed(weapon: WeaponInstance, previous: WeaponInstance)
## Took a weapon from the ground, in place of the one in its slot.
signal weapon_picked_up(weapon: WeaponInstance)
## Only on a client of a net match: the weapon just picked up went to somebody else, and the old one is back.
signal weapon_refused(weapon: WeaponInstance)
## Took rounds from the ground for a weapon already carried.
signal ammo_picked_up(weapon: WeaponInstance, rounds: int)
signal fired(weapon: WeaponInstance, shot: ShotResult)
signal dry_fired(weapon: WeaponInstance)
signal melee_swung(weapon: WeaponInstance)
## A swing aimed at `target` begins with a surge towards them, so many metres on top of its own movement (`WeaponDef.lunge_distance`). Right after `melee_swung`.
signal lunged(target: Character, distance: float)
## Once per victim, or once for a wall.
signal melee_landed(weapon: WeaponInstance, shot: ShotResult)
## A swing came down and its shockwave threw `victims` (not those that the swing itself hit).
signal shockwave_released(weapon: WeaponInstance, centre: Vector3, victims: Array[Character])
## Thrown by something. `by` may be null.
signal knocked_back(by: Character)
signal reload_started(weapon: WeaponInstance)
signal reload_finished(weapon: WeaponInstance)
## The spent cell at `slot` has flown off with its last shot (`WeaponDef.round_nodes`), or a half-used one by the fresh one that takes its place.
signal round_ejected(weapon: WeaponInstance, slot: int)
## A reload round by round (`WeaponDef.reload_per_round`): a fresh cell is in at `slot`.
signal round_loaded(weapon: WeaponInstance, slot: int)
signal crouch_changed(crouching: bool)
## A crouch slide began or ended.
signal slide_changed(sliding: bool)
## A dodge roll began (also when it cut another one short, without an end in between) or ended.
signal dodge_changed(dodging: bool)
signal jumped()
signal landed(fall_speed: float)
signal footstep()
## Fell into the sea of the map, at this point of its surface.
signal splashed(at: Vector3)

const MAX_HEALTH: float = 100.0

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted
static var _in_zone: bool = false

@export var tuning: MovementTuning = preload("res://game/tuning/movement.tres")
@export var visual_scene: PackedScene
@export var team: int = 0: set = set_team
@export var avatar_id: StringName = &"male": set = set_avatar_id
@export var display_name: String = "Player"

## From 1, in the order of joining, for measurements (`Perf`) only.
var number: int = 0
## Its place in a net match (`NetSeats`), the same on every machine. -1 in all other matches.
var seat: int = -1
## Which of its lives this is (0..255, going round), counted by the host of a net match. What was said about an earlier one is out of date.
var life: int = 0
## Set by `follow` on a character that another machine moves. Null for everybody who is moved here.
var puppet: CharacterPuppet = null
## Like `is_on_floor()`, but also right for a puppet, which never collides with anything.
var on_ground: bool:
	get: return puppet.on_ground if puppet != null else is_on_floor()
var intent: CharacterIntent = CharacterIntent.new()
var health: float = MAX_HEALTH
var alive: bool = true
## Debug: hits land as usual but cost no health (`SandboxCheats.god`).
var invulnerable: bool = false
var kills: int = 0
var deaths: int = 0
var yaw: float = 0.0
var pitch: float = 0.0
var crouching: bool = false
## Moving at sprint, not merely asking to. Stays true through a jump that carries sprint speed.
var sprinting: bool = false
## On the ground, asking to sprint and able to, whatever the speed yet. Lowers the iron sights.
var wants_sprint: bool = false
## In a crouch slide. `crouching` is true as well.
var sliding: bool = false
## In a dodge roll. `crouching` is true as well.
var dodging: bool = false
## Where the last roll went: horizontal, in world space.
var dodge_direction: Vector3 = Vector3.BACK
## Whether the last roll was left early, by a jump.
var dodge_cut_short: bool = false
## Drained by sprinting; other moves pay with `stamina.spend(amount)`.
var stamina: CharacterStamina
## Eye above the feet, metres. Moves smoothly between stances.
var eye_height: float = 1.62
## Decaying camera offset that hides instant step-ups.
var view_step_offset: float = 0.0
var visual: CharacterVisual
## Who threw this character last, and with what. They get the kill if the world finishes it. Null once that is over.
var knocked_by: Character = null
var knocked_with: StringName = &""
## Fell into the sea of the map (`KillZone.sea_level`), alive or dead.
var in_sea: bool = false
## Physics frame of the last `respawn`.
var placed_at_frame: int = -100

## `NeonMotor` while it does the whole tick of a living character (`PerfSwitches.native_characters`), else null. `_physics_process` below is the same in
## script: change one, change the other (native/src/neon_motor_run.cpp).
var fast: RefCounted = null

var _motor: CharacterMotor
var _hull: CylinderShape3D = CylinderShape3D.new()
var _protection_left: float = 0.0
var _knock_left: float = 0.0
var _knock_grounded: float = 0.0
var _previous_view_height: float = 1.62
var _previous_dodge: float = 1.0
var _previous_recoil: Vector2 = Vector2.ZERO
var _previous_aim: float = 0.0

@onready var weapons: WeaponHandler = $WeaponHandler
@onready var head_hitbox: Hitbox = $HeadHitbox
@onready var body_hitbox: Hitbox = $BodyHitbox
@onready var _collision: CollisionShape3D = $Hull
@onready var _body_hitbox_shape: CylinderShape3D = $BodyHitbox/Shape.shape


func _ready() -> void:
	stamina = CharacterStamina.new(tuning)
	_motor = CharacterMotor.new(self)
	_hull.radius = tuning.hull_radius
	add_to_group(&"characters")
	update_hull_rim()
	_collision.shape = _hull
	weapons.character = self
	head_hitbox.character = self
	body_hitbox.character = self
	yaw = rotation.y
	intent.yaw = yaw
	Game.register_character(self)
	if visual_scene != null:
		visual = visual_scene.instantiate() as CharacterVisual
		add_child(visual)
		visual.bind(self)
	_reset_state()


func _exit_tree() -> void:
	_motor.leave()
	Game.unregister_character(self)


func _physics_process(delta: float) -> void:
	if perf_on and not _in_zone: # Once more, as a zone.
		_in_zone = true
		perf_core.enter_for(PerfZones.Id.CHARACTER, number)
		_physics_process(delta)
		perf_core.leave()
		_in_zone = false
		return
	if fast != null and alive and puppet == null:
		fast.run(delta)
		return
	# The same as `NeonMotor::run`: change one, change the other.
	var timed: bool = perf_on
	if timed: perf_core.enter(PerfZones.Id.STATE)
	_previous_view_height = eye_height + view_step_offset
	_previous_recoil = weapons.recoil
	_previous_aim = weapons.aim.progress
	_previous_dodge = _motor.dodge.progress
	if puppet != null:
		_protection_left = maxf(0.0, _protection_left - delta)
		if timed: perf_core.leave()
		puppet.tick(delta)
		_update_sea()
		_update_eye(delta)
		return
	if _protection_left > 0.0:
		_protection_left = maxf(0.0, _protection_left - delta)
	if timed: perf_core.leave()
	if alive:
		yaw = wrapf(intent.yaw, -PI, PI)
		pitch = clampf(intent.pitch, -PI * 0.494, PI * 0.494)
		rotation.y = yaw
		if timed: perf_core.enter(PerfZones.Id.MOVE)
		_motor.tick(intent, delta)
		if timed: perf_core.leave()
		if _knock_left > 0.0:
			_tick_knock_credit(delta)
		if _motor.dodge.progress < _previous_dodge:
			_previous_dodge = 0.0 # A new roll.
		elif dodge_cut_short and not dodging:
			_previous_dodge = 1.0 # The rest is skipped, not hurried through.
		if intent.use:
			_take_from_ground()
		if timed: perf_core.enter(PerfZones.Id.WEAPON)
		weapons.tick(intent, delta)
		if timed: perf_core.leave()
	elif in_sea:
		_motor.tick_afloat(KillZone.sea_level, delta)
		weapons.lower_sights(delta)
	else:
		_motor.tick_dead(delta)
		weapons.lower_sights(delta)
	if timed: perf_core.enter(PerfZones.Id.WATER_EYE)
	_update_sea()
	_update_eye(delta)
	if timed: perf_core.leave()
	intent.clear_one_shots()


# --- Life cycle ---------------------------------------------------------------------------------

## Applies damage and returns the amount dealt (0 for teammates, the dead and the spawn-protected).
func take_damage(amount: float, attacker: Character, weapon_id: StringName, headshot: bool = false) -> float:
	if not alive or amount <= 0.0:
		return 0.0
	if attacker != null and attacker != self and attacker.team == team:
		return 0.0
	if not Game.authority:
		Game.damage_claimed.emit(self, amount, attacker, weapon_id, headshot)
		return 0.0
	if is_spawn_protected():
		return 0.0
	if not invulnerable:
		health = maxf(0.0, health - amount)
	var from_position: Vector3 = attacker.get_eye_position() if attacker != null else global_position
	health_changed.emit(health)
	damaged.emit(amount, attacker, from_position, headshot)
	if attacker != null and attacker != self:
		attacker.hit_landed.emit(self, amount, headshot, health <= 0.0)
	if health <= 0.0:
		_die(attacker, weapon_id, headshot)
	return amount


## Gives back up to `amount` of lost health, never more than was lost. Returns how much.
func heal(amount: float) -> float:
	var given: float = clampf(amount, 0.0, MAX_HEALTH - health)
	if not alive or given <= 0.0:
		return 0.0
	health += given
	health_changed.emit(health)
	healed.emit(given)
	return given


## Throws the character: off the ground, out of a slide or a dodge roll. It can act at once, but not brake the throw for the
## first moment (`MovementTuning.knockback_hold_sec`). Speed it already has in that direction is added, speed against it is lost.
## The attack of `by` with `weapon_id` gets the credit if the world kills the character soon after.
func apply_knockback(impulse: Vector3, by: Character = null, weapon_id: StringName = &"world") -> void:
	if not alive:
		return
	if puppet != null:
		Game.knock_claimed.emit(self, impulse, by, weapon_id)
		return
	if by != null and by != self:
		knocked_by = by
		knocked_with = weapon_id
		_knock_left = tuning.knockback_credit_sec
		_knock_grounded = 0.0
	_motor.knock_back(impulse)
	knocked_back.emit(by)


## Moves this much faster for the next `ticks` moves, on top of whatever it does (`CharacterMotor.lunge`).
func lunge(surge: Vector3, ticks: int) -> void:
	_motor.lunge(surge, ticks)


## Death by the level (the sea, a pit). Counts for whoever threw the character there.
func kill_by_world(cause: StringName = &"world") -> void:
	if not alive:
		return
	if not Game.authority:
		if puppet == null: # Else its own machine says so.
			Game.world_death_claimed.emit(self, cause)
		return
	if is_instance_valid(knocked_by) and knocked_by.team != team:
		knocked_by.hit_landed.emit(self, health, false, true)
		kill(knocked_by, knocked_with)
	else:
		kill(null, cause)


## Unconditional death (team switches). `killer` may be null.
func kill(killer: Character = null, weapon_id: StringName = &"world", headshot: bool = false) -> void:
	if alive:
		health = 0.0
		health_changed.emit(health)
		_die(killer, weapon_id, headshot)


## Brings the character back (or teleports it, if alive) with full health and a fresh loadout.
func respawn(at: Transform3D, protection_sec: float = 0.0) -> void:
	global_position = at.origin
	placed_at_frame = Engine.get_physics_frames()
	yaw = at.basis.get_euler().y
	pitch = 0.0
	rotation.y = yaw
	intent.clear()
	intent.yaw = yaw
	intent.pitch = 0.0
	_reset_state()
	_protection_left = protection_sec
	reset_physics_interpolation()
	respawned.emit()


func is_spawn_protected() -> bool:
	return _protection_left > 0.0


func end_spawn_protection() -> void:
	_protection_left = 0.0


func set_spawn_protection(sec: float) -> void:
	_protection_left = sec


# --- Net matches --------------------------------------------------------------------------------

## From now on another machine moves this character, and `with` shows it. Its body is not solid any more: it is a moment behind, and
## what is put somewhere without a move would push the people here about. The hitboxes stay.
func follow(with: CharacterPuppet) -> void:
	puppet = with
	_update_collision_layers()


## What the host says a hit did. Death is another message.
func show_damage(amount: float, health_left: float, attacker: Character, headshot: bool) -> void:
	health = health_left
	health_changed.emit(health)
	damaged.emit(amount, attacker, attacker.get_eye_position() if attacker != null else global_position, headshot)


## What the host says about health that was picked up. `amount` 0: this machine has shown it already.
func show_heal(amount: float, health_now: float) -> void:
	health = health_now
	health_changed.emit(health)
	if amount > 0.0:
		healed.emit(amount)


## Down on the ground, without a report: it died before this machine came, or the news of how is still on its way.
func lie_dead() -> void:
	if alive:
		health = 0.0
		health_changed.emit(health)
		_die(null, &"world", false, false)


func get_dodge_progress() -> float:
	return _motor.dodge.progress


## The dodge roll of a puppet: whether it is in one, where to, and how far (0..1). Starts and ends are announced like those of others.
func show_dodge(rolling: bool, direction: Vector3, progress: float) -> void:
	var another: bool = rolling and (not dodging or progress < _motor.dodge.progress)
	_previous_dodge = 0.0 if another else _motor.dodge.progress
	_motor.dodge.progress = progress if rolling else 1.0
	if rolling:
		dodge_direction = direction
	if another or dodging != rolling:
		dodging = rolling
		dodge_changed.emit(rolling)


# --- Aim and queries ----------------------------------------------------------------------------

## Where shots start; equals the camera position on physics ticks.
func get_eye_position() -> Vector3:
	return get_global_position() + Vector3.UP * (eye_height + view_step_offset)


func get_view_height() -> float:
	return eye_height + view_step_offset


## Orientation of the real aim: look angles plus recoil. -Z is the shot direction before spread.
func get_aim_basis() -> Basis:
	return Basis.from_euler(Vector3(pitch + weapons.recoil.y, yaw + weapons.recoil.x, 0.0))


func get_aim_direction() -> Vector3:
	return -get_aim_basis().z


## Centre of the chest: the default thing for others to aim at.
func get_aim_point() -> Vector3:
	return get_global_position() + Vector3.UP * (tuning.crouch_height if crouching else tuning.stand_height) * 0.65


func get_head_position() -> Vector3:
	return head_hitbox.get_global_position()


func get_hull_height() -> float:
	return tuning.crouch_height if crouching else tuning.stand_height


## Whether a crouching character has the headroom to stand up on the spot.
func can_stand() -> bool:
	if perf_counting: # Once more, as a zone.
		perf_counting = false
		perf_core.ask(PerfZones.Id.ASK_STAND)
		var told: bool = can_stand()
		if perf_asks: perf_core.leave()
		perf_counting = true
		return told
	return not test_move(global_transform, Vector3.UP * (tuning.stand_height - tuning.crouch_height))


func get_horizontal_speed() -> float:
	var now: Vector3 = get_velocity()
	return Vector2(now.x, now.z).length()


## True when no level geometry blocks the line from this character's eye to `point`.
func has_line_of_sight(point: Vector3) -> bool:
	return Hitscan.cast_world(self, get_eye_position(), point).is_empty()


func get_hitbox_rids() -> Array[RID]:
	return [head_hitbox.get_rid(), body_hitbox.get_rid()]


## Pushes hitbox transforms to the physics server now; Godot otherwise defers them to the next tick.
func sync_hitboxes() -> void:
	head_hitbox.force_update_transform()
	body_hitbox.force_update_transform()


## Render-frame view height / recoil, interpolated between physics ticks for the camera.
func get_interpolated_view_height() -> float:
	return lerpf(_previous_view_height, get_view_height(), Engine.get_physics_interpolation_fraction())


func get_interpolated_recoil() -> Vector2:
	return _previous_recoil.lerp(weapons.recoil, Engine.get_physics_interpolation_fraction())


## 0 = at the hip, 1 = in the iron sights.
func get_interpolated_aim() -> float:
	return lerpf(_previous_aim, weapons.aim.progress, Engine.get_physics_interpolation_fraction())


## Magnification of the view through the iron sights, 1 at the hip.
func get_interpolated_zoom() -> float:
	return lerpf(1.0, weapons.aim.weapon.aim_zoom, get_interpolated_aim()) if weapons.aim.weapon != null else 1.0


## 0..1 through a dodge roll, for its camera and body motion; 1 when there is none.
func get_interpolated_dodge_progress() -> float:
	return lerpf(_previous_dodge, _motor.dodge.progress, Engine.get_physics_interpolation_fraction())


# --- Identity and stance ------------------------------------------------------------------------

func set_team(value: int) -> void:
	team = value
	_update_collision_layers()
	identity_changed.emit()


func set_avatar_id(value: StringName) -> void:
	avatar_id = value
	identity_changed.emit()


## Jolt rounds hull edges by the margin. A sharp rim is what the step-ups and the floor snap were made with; a round one is cheaper to try
## against the map (`PerfSwitches`). The size stays the same.
func update_hull_rim() -> void:
	_hull.margin = 0.04 if PerfSwitches.hull_margin else 0.0


## C++ or script, by the switches (`PerfSwitches`).
func update_motor() -> void:
	_motor.choose()


## Resizes the hull and hitboxes. Call through the motor; it checks for headroom.
func set_crouching(value: bool) -> void:
	var changed: bool = crouching != value
	crouching = value
	var height: float = get_hull_height()
	_hull.height = height
	_collision.position.y = height * 0.5
	head_hitbox.position.y = height - 0.16
	_body_hitbox_shape.height = height - 0.3
	body_hitbox.position.y = (height - 0.3) * 0.5
	if changed:
		crouch_changed.emit(crouching)


func _take_from_ground() -> void:
	WeaponPickup.use(self)


func _update_sea() -> void:
	var was_in: bool = in_sea
	if not was_in and get_velocity().y > 0.0:
		return
	in_sea = get_global_position().y < KillZone.sea_level + KillZone.SPLASH_HEIGHT
	if in_sea and not was_in:
		splashed.emit(Vector3(global_position.x, KillZone.sea_level, global_position.z))


func _tick_knock_credit(delta: float) -> void:
	_knock_left -= delta
	_knock_grounded = _knock_grounded + delta if is_on_floor() else 0.0
	if _knock_left <= 0.0 or _knock_grounded >= tuning.knockback_recover_sec:
		_clear_knock_credit()


func _clear_knock_credit() -> void:
	knocked_by = null
	knocked_with = &""
	_knock_left = 0.0


func _reset_state() -> void:
	alive = true
	in_sea = false
	_clear_knock_credit()
	health = MAX_HEALTH
	velocity = Vector3.ZERO
	eye_height = tuning.stand_eye_height
	view_step_offset = 0.0
	_previous_view_height = eye_height
	set_crouching(false)
	sprinting = false
	wants_sprint = false
	stamina.reset()
	_motor.reset()
	_update_collision_layers()
	weapons.reset_loadout()
	_previous_recoil = Vector2.ZERO
	_previous_aim = 0.0
	_previous_dodge = 1.0
	health_changed.emit(health)


func _die(killer: Character, weapon_id: StringName, headshot: bool, report: bool = true) -> void:
	alive = false
	sprinting = false
	_motor.reset()
	intent.clear()
	_update_collision_layers()
	weapons.roll_death_drops()
	died.emit(killer, weapon_id, headshot)
	if report:
		Game.report_kill(killer, self, weapon_id, headshot)
	WeaponPickup.drop_all(self)
	HealthDrop.on_death(self, killer)


func _update_collision_layers() -> void:
	collision_layer = Layers.body_layer(team) if alive and puppet == null else 0
	collision_mask = Layers.body_mask(team) if alive else Layers.WORLD
	if is_node_ready():
		_motor.note_side()
		head_hitbox.collision_layer = Layers.HITBOXES if alive else 0
		body_hitbox.collision_layer = Layers.HITBOXES if alive else 0


func _update_eye(delta: float) -> void:
	var target: float = tuning.dead_eye_height
	if alive:
		target = tuning.crouch_eye_height if crouching else tuning.stand_eye_height
		if sliding:
			target = tuning.slide_eye_height
		elif dodging:
			target = tuning.dodge_eye_height
	if eye_height != target:
		var rate: float = (tuning.stand_eye_height - tuning.crouch_eye_height) / tuning.crouch_time
		eye_height = move_toward(eye_height, target, rate * delta)
	if view_step_offset != 0.0:
		view_step_offset = clampf(view_step_offset, -0.7, 0.7) * exp(-tuning.step_smooth_rate * delta)
