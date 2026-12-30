class_name BotSenses
extends RefCounted
## Sight and hearing. Everything a bot knows about enemies comes from here: `contacts` holds only
## enemies that were seen (view cone + line of sight), heard, or that hurt the bot.

const PERIPHERAL_GRACE: float = 0.26
const TOUCH_RANGE: float = 1.6

var contacts: Dictionary[int, BotContact] = {}

var _brain: BotBrain
var _next: float = 0.0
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
	_next = _brain.now + seconds


func tick() -> void:
	if _brain.now < _next:
		return
	_next = _brain.now + _brain.tuning.sense_interval
	var me: Character = _brain.character
	var eye: Vector3 = me.get_eye_position()
	var facing: Vector3 = Basis.from_euler(Vector3(me.pitch, me.yaw, 0.0)) * Vector3.FORWARD
	var sight_range: float = _brain.get_sight_range()
	var half_view: float = deg_to_rad(_brain.skill.fov_deg) * 0.5
	for c: Character in Game.characters:
		if c.team == me.team:
			continue
		var id: int = c.get_instance_id()
		var noise: BotWorld.Ear = _brain.world.noise_of(c)
		var contact: BotContact = contacts.get(id)
		if contact != null and (not c.alive or contact.life != noise.life):
			contacts.erase(id)
			contact = null
		if not c.alive:
			_heard[id] = noise.shots
			continue
		_look(c, id, contact, noise, eye, facing, sight_range, half_view)
		_listen(c, id, noise, eye)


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
	_ray.from = from
	_ray.to = to
	return not _brain.character.get_world_3d().get_direct_space_state().intersect_ray(_ray).is_empty()


func _look(c: Character, id: int, contact: BotContact, noise: BotWorld.Ear, eye: Vector3, facing: Vector3,
		sight_range: float, half_view: float) -> void:
	var chest: Vector3 = c.get_aim_point()
	var to: Vector3 = chest - eye
	var distance: float = to.length()
	var was_visible: bool = contact != null and contact.visible
	var half: float = half_view + (PERIPHERAL_GRACE if was_visible else 0.0)
	var angle: float = facing.angle_to(to)
	var seen: bool = distance < sight_range and (angle < half or distance < TOUCH_RANGE)
	var head_only: bool = false
	if seen and is_blocked(eye, chest):
		head_only = true
		seen = not is_blocked(eye, c.get_head_position())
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
	contact.position = c.get_global_position()
	contact.last_seen = now
	contact.last_known = now
	if contact.noticed:
		_brain.world.report(_brain.character.team, contact.position)


func _listen(c: Character, id: int, noise: BotWorld.Ear, eye: Vector3) -> void:
	var fired: bool = _heard.get(id, noise.shots) != noise.shots
	_heard[id] = noise.shots
	var distance: float = eye.distance_to(c.get_global_position())
	var steps: bool = distance < _brain.skill.hear_steps_range and (not c.crouching or c.sliding or c.dodging) \
			and c.get_horizontal_speed() > 4.0
	if not steps and not (fired and distance < _brain.skill.hear_guns_range):
		return
	var contact: BotContact = _get_or_add(c)
	if contact.visible or _brain.now - contact.last_seen < 0.5:
		return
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
