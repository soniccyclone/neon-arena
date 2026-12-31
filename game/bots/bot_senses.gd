class_name BotSenses
extends RefCounted
## Sight and hearing. Everything a bot knows about enemies comes from here: `contacts` holds only
## enemies that were seen (view cone + line of sight), heard, or that hurt the bot.

const PERIPHERAL_GRACE: float = 0.26
const TOUCH_RANGE: float = 1.6
## How long two characters share it that one does not see the other: a tenth of a second.
const SHARED_TICKS: int = 6

## Set by `Perf`, see there.
static var perf_deep: bool = false
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted

var contacts: Dictionary[int, BotContact] = {}

## The next look round, on the clock of the brain.
var due: float = 0.0

var _brain: BotBrain
var _heard: Dictionary[int, int] = {}
var _ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func _init(brain: BotBrain) -> void:
	_brain = brain
	_ray.collision_mask = Layers.WORLD


func reset() -> void:
	contacts.clear()
	for c: Character in Game.characters:
		_heard[c.get_instance_id()] = _brain.world.noise_of(c).shots


func forget(id: int) -> void:
	contacts.erase(id)
	_heard.erase(id)


func delay(seconds: float) -> void:
	due = _brain.now + seconds


func tick() -> void:
	var now: float = _brain.now
	if now < due:
		return
	due = now + _brain.tuning.sense_interval
	var me: Character = _brain.character
	var team: int = me.team
	var world: BotWorld = _brain.world
	var skill: BotSkill = _brain.skill
	var eye: Vector3 = me.get_eye_position()
	var facing: Vector3 = Basis.from_euler(Vector3(me.pitch, me.yaw, 0.0)) * Vector3.FORWARD
	var sight_range: float = _brain.get_sight_range()
	var half_view: float = deg_to_rad(skill.fov_deg) * 0.5
	if _brain.fast != null:
		_brain.fast.look_round(eye, facing, sight_range, half_view, team)
		return
	var steps_range: float = skill.hear_steps_range
	var guns_range: float = skill.hear_guns_range
	for c: Character in Game.characters:
		if c.team == team:
			continue
		var id: int = c.get_instance_id()
		var noise: BotWorld.Ear = world.noise_of(c)
		var contact: BotContact = contacts.get(id)
		var alive: bool = c.alive
		if contact != null and (not alive or contact.life != noise.life):
			contacts.erase(id)
			contact = null
		if not alive:
			_heard[id] = noise.shots
			continue
		var chest: Vector3 = c.get_aim_point()
		# Too far off to be seen, and not in view so far: nothing to look at.
		if chest.distance_to(eye) < sight_range or (contact != null and contact.visible):
			if perf_deep: perf_core.enter(PerfZones.Id.LOOK)
			_look(c, id, contact, noise, eye, chest, facing, sight_range, half_view)
			if perf_deep: perf_core.leave()
		var shots: int = noise.shots
		var heard: int = _heard.get(id, -1)
		var fired: bool = heard >= 0 and heard != shots
		if heard != shots:
			_heard[id] = shots
		var distance: float = eye.distance_to(c.get_global_position())
		if (fired and distance < guns_range) or (distance < steps_range and (not c.crouching or c.sliding or c.dodging) and c.get_horizontal_speed() > 4.0):
			_hear(c, distance)


## Damage always reveals the direction it came from.
func on_damaged(attacker: Character, from: Vector3) -> void:
	if attacker == null or attacker.team == _brain.character.team or not attacker.alive:
		return
	var contact: BotContact = _get_or_add(attacker)
	contact.last_hurt_me = _brain.now
	contact.last_known = _brain.now
	if not contact.visible:
		contact.position = from + Vector3.DOWN * 1.6


## The most urgent enemy the bot can shoot at, or null.
func pick_target(current: BotContact) -> BotContact:
	var best: BotContact = null
	var best_score: float = -INF
	var from: Vector3 = _brain.character.get_global_position()
	for contact: BotContact in contacts.values():
		if not contact.is_engageable():
			continue
		var score: float = -from.distance_to(contact.position)
		if contact == current:
			score += 10.0
		if _brain.now - contact.last_hurt_me < 2.0:
			score += 12.0
		if contact.head_only:
			score -= 6.0
		if score > best_score:
			best_score = score
			best = contact
	return best


## The freshest known enemy that is out of sight, or null.
func pick_lead() -> BotContact:
	var best: BotContact = null
	var best_score: float = -INF
	var from: Vector3 = _brain.character.get_global_position()
	for contact: BotContact in contacts.values():
		var age: float = _brain.now - contact.last_known
		if contact.is_engageable() or age > _brain.skill.memory_sec:
			continue
		var distance: float = from.distance_to(contact.position)
		var hurt_me: bool = _brain.now - contact.last_hurt_me < 3.0
		var seen_lately: bool = _brain.now - contact.last_seen < _brain.skill.memory_sec
		if not hurt_me and distance > _brain.tuning.chase_range:
			continue
		if not hurt_me and not seen_lately and distance > _brain.tuning.chase_sound_range:
			continue
		var score: float = -age * 4.0 - distance + (25.0 if hurt_me else 0.0)
		if score > best_score:
			best_score = score
			best = contact
	return best


func is_blocked(from: Vector3, to: Vector3) -> bool:
	if perf_counting: # Once more, as a zone.
		perf_counting = false
		perf_core.ask(PerfZones.Id.ASK_SIGHT)
		var told: bool = is_blocked(from, to)
		if perf_asks: perf_core.leave()
		perf_counting = true
		return told
	_ray.from = from
	_ray.to = to
	return not _brain.character.get_world_3d().get_direct_space_state().intersect_ray(_ray).is_empty()


func _look(c: Character, id: int, contact: BotContact, noise: BotWorld.Ear, eye: Vector3, chest: Vector3,
		facing: Vector3, sight_range: float, half_view: float) -> void:
	var to: Vector3 = chest - eye
	var distance: float = to.length()
	var was_visible: bool = contact != null and contact.visible
	var half: float = half_view + (PERIPHERAL_GRACE if was_visible else 0.0)
	var angle: float = facing.angle_to(to)
	var seen: bool = distance < sight_range and (angle < half or distance < TOUCH_RANGE)
	var head_only: bool = false
	if seen and PerfSwitches.bots_share_sight and _brain.world.is_unseen(_brain.character, c, SHARED_TICKS):
		seen = false
	elif seen and is_blocked(eye, chest):
		head_only = true
		seen = not is_blocked(eye, c.get_head_position())
		if not seen and PerfSwitches.bots_share_sight:
			_brain.world.note_unseen(_brain.character, c)
	var now: float = _brain.now
	if not seen:
		if was_visible:
			contact.visible = false
			if not contact.noticed:
				contacts.erase(id) # A glimpse too short to register.
		return
	if contact == null:
		contact = _get_or_add(c)
		contact.life = noise.life
	if not was_visible:
		# Things at the edge of view or far away take longer to register.
		var wait: float = _brain.skill.reaction_sec * _brain.personality.reaction_scale
		wait *= _brain.rng.randf_range(0.85, 1.2) + 0.5 * angle / half + 0.4 * distance / sight_range
		if now - contact.last_known < 3.0:
			wait *= 0.6 # Already alert to this one.
		contact.noticed = false
		contact.notice_at = now + wait
	contact.visible = true
	contact.head_only = head_only
	if not contact.noticed and now >= contact.notice_at:
		contact.noticed = true
		_brain.react()
	contact.position = c.get_global_position()
	contact.last_seen = now
	contact.last_known = now
	if contact.noticed:
		_brain.world.report(_brain.character.team, contact.position)


func _hear(c: Character, distance: float) -> void:
	var contact: BotContact = _get_or_add(c)
	if contact.visible or _brain.now - contact.last_seen < 0.5:
		return
	if _brain.now - contact.last_known > 1.0:
		_brain.think_soon()
	# Hearing gives a direction and a rough distance, not a position.
	var blur: float = distance * 0.12
	contact.position = c.get_global_position() + Vector3(
			_brain.rng.randf_range(-blur, blur), 0.0, _brain.rng.randf_range(-blur, blur))
	contact.last_known = _brain.now


func _get_or_add(c: Character) -> BotContact:
	var id: int = c.get_instance_id()
	var contact: BotContact = contacts.get(id)
	if contact == null:
		contact = BotContact.new()
		contact.who = c
		contact.life = _brain.world.noise_of(c).life
		contact.position = c.get_global_position()
		contacts[id] = contact
	return contact
