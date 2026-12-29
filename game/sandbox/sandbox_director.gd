class_name SandboxDirector
extends Node
## Carries out the directives of one bot by rewriting `character.intent` after its brain has written it and before the
## character reads it. What the directives do not mention stays as the brain wants it; a brain with no say left is off.
## A bot without directives has no director.

const TURN_DISTANCE: float = 0.25
## Walking against something for this long also turns the bot round.
const BLOCKED_SEC: float = 1.0
const PRESS_TICKS: int = 2
## Jumps over cover: how much of the way up is over when the body reaches it, and the least speed for one.
const VAULT_LEAD: float = 0.8
const MIN_VAULT_SPEED: float = 3.0

var character: Character
var brain: BotBrain
var tools: SandboxTools
var directives: Dictionary = {}: set = set_directives

var _time: float = 0.0
var _ends: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _heading: int = 1
var _blocked: float = 0.0
var _next_jump: float = 0.0
var _jump_ticks: int = 0
var _next_attack: float = 0.0


func _init(who: Character, its_brain: BotBrain, of: SandboxTools) -> void:
	character = who
	brain = its_brain
	tools = of
	process_physics_priority = -8 # The brain has -10, the characters 0.
	who.respawned.connect(_restart)


func set_directives(value: Dictionary) -> void:
	directives = value
	_restart()


## Orders for the legs: "still", "walk", "strafe", or "brain".
func get_move() -> String:
	return directives.get("move", "still" if directives.get("dummy", false) else "brain")


func is_harmless() -> bool:
	return directives.get("never_shoot", directives.get("dummy", false))


## False when the directives leave the brain nothing to decide.
func needs_brain() -> bool:
	var trigger_taken: bool = is_harmless() or directives.has("fire_every") or directives.has("melee_every")
	return get_move() == "brain" or not trigger_taken


## A new life, or new orders.
func _restart() -> void:
	_time = 0.0
	_heading = 1
	_blocked = 0.0
	_jump_ticks = 0
	_next_jump = float(directives.get("jump_every", 0.0)) * 0.5
	_next_attack = 0.3
	var home: Transform3D = tools.bots.get_home(character)
	match get_move():
		"walk":
			_ends = [_to_point(directives.get("walk_from"), home.origin), _to_point(directives.get("walk_to"), home.origin)]
		"strafe":
			var side: Vector3 = home.basis.x * float(directives.get("strafe_width", 4.0)) * 0.5
			_ends = [home.origin - side, home.origin + side]


func _physics_process(delta: float) -> void:
	if not character.alive or Game.state != Game.MatchState.PLAYING:
		return
	_time += delta
	var intent: CharacterIntent = character.intent
	var brain_on: bool = brain != null and brain.can_process()
	if brain_on:
		_steer_attention()
	else:
		intent.clear()
	_look(intent, brain_on)
	_move(intent, delta)
	if directives.has("crouch"):
		intent.crouch = directives["crouch"]
	if directives.has("jump_every"):
		_jump(intent)
	if is_harmless():
		intent.fire = false
		intent.fire_pressed = false
		intent.aim = false
	if directives.has("only_weapon"):
		intent.use = false
		intent.select_last = false
		intent.select_weapon = &""
	if directives.has("fire_every"):
		_attack(intent, float(directives["fire_every"]), false)
	elif directives.has("melee_every"):
		_attack(intent, float(directives["melee_every"]), true)


## Lets the brain know only the enemies it is meant to fight. It never reacts to one it has just met again.
func _steer_attention() -> void:
	var attack: String = directives.get("attack", "anyone")
	var player: Character = tools.player
	if attack == "anyone" or brain.senses == null or player == null:
		return
	var known: Dictionary[int, BotContact] = brain.senses.contacts
	for id: int in known.keys():
		if (known[id].who == player) != (attack == "player"):
			known.erase(id)
	if attack == "player" and player.alive and player.team != character.team:
		var contact: BotContact = brain.senses._get_or_add(player)
		if not contact.visible: # It always knows where to find the player, and minds nothing else.
			contact.position = player.global_position
			contact.last_known = brain.now
			contact.last_hurt_me = brain.now


func _look(intent: CharacterIntent, brain_on: bool) -> void:
	var at: Variant = directives.get("fire_at", "player") if directives.has("fire_every") else directives.get("face")
	if at != null:
		if at is String and at == "player":
			if tools.player != null:
				intent.look_at_point(character.get_eye_position(), tools.player.get_aim_point())
		else:
			intent.look_at_point(character.get_eye_position(), _to_point(at, Vector3.ZERO) + Vector3.UP * 1.2)
	elif not brain_on:
		intent.pitch = 0.0
		if get_move() == "walk":
			intent.look_at_point(_flat(character.global_position), _flat(_ends[_heading]))


func _move(intent: CharacterIntent, delta: float) -> void:
	var move: String = get_move()
	if move == "brain":
		return
	intent.move = Vector2.ZERO
	intent.jump = false
	intent.dodge = false
	intent.sprint = directives.get("sprint", false)
	if brain != null and brain.nav != null:
		brain.nav._check_at = brain.now + 10.0 # Held in place on purpose, not stuck.
	if move == "still":
		return
	var line: Vector3 = _flat(_ends[_heading] - _ends[1 - _heading])
	if line.length() < TURN_DISTANCE:
		return
	var left: Vector3 = _flat(_ends[_heading] - character.global_position)
	_blocked = _blocked + delta if character.get_horizontal_speed() < 0.3 else 0.0
	if left.length() < TURN_DISTANCE or left.dot(line) <= 0.0 or _blocked > BLOCKED_SEC:
		_heading = 1 - _heading
		_blocked = 0.0
		left = _flat(_ends[_heading] - character.global_position)
	intent.move_towards(left)
	if directives.get("vault", false):
		_vault(intent)


## Presses jump so that the feet are above the cover ahead when the body gets there. Nothing that is higher than a jump.
func _vault(intent: CharacterIntent) -> void:
	if not character.is_on_floor():
		return
	var tuning: MovementTuning = character.tuning
	var way: Vector3 = _flat(character.velocity)
	var ahead: Vector3 = way * tuning.get_jump_velocity() / tuning.gravity * VAULT_LEAD + way.normalized() * tuning.hull_radius
	var knee: Vector3 = character.global_position + Vector3.UP * (tuning.step_height + 0.15)
	var over: Vector3 = character.global_position + Vector3.UP * tuning.jump_height
	intent.jump = way.length() > MIN_VAULT_SPEED and not Hitscan.is_open(character, knee, knee + ahead) \
			and Hitscan.is_open(character, over, over + ahead)


func _jump(intent: CharacterIntent) -> void:
	if _jump_ticks > 0:
		_jump_ticks -= 1
	elif _time >= _next_jump and character.is_on_floor():
		_next_jump = _time + float(directives["jump_every"])
		_jump_ticks = PRESS_TICKS
	intent.jump = _jump_ticks > 0


func _attack(intent: CharacterIntent, every: float, melee: bool) -> void:
	intent.fire = false
	intent.fire_pressed = false
	var held: WeaponInstance = character.weapons.current
	if (held.def.kind == WeaponDef.Kind.MELEE) != melee:
		for w: WeaponInstance in character.weapons.weapons:
			if (w.def.kind == WeaponDef.Kind.MELEE) == melee:
				intent.select_weapon = w.def.id
				return
		return
	intent.select_weapon = &""
	if _time >= _next_attack and character.weapons.is_ready_to_fire():
		_next_attack = _time + every
		intent.fire_pressed = true


func _to_point(place: Variant, fallback: Vector3) -> Vector3:
	var found: Variant = tools.find_place(place) if place != null else null
	return (found as Transform3D).origin if found != null else fallback


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
