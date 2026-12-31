class_name BotBrain
extends Node
## Bot AI. Usage:
##     var brain := BotBrain.new()
##     brain.difficulty = Game.config.difficulty
##     character.add_child(brain)
## It only writes `character.intent`. Free it to stop the bot. Idle unless a match is PLAYING.

const TUNING: BotTuning = preload("res://game/bots/bot_tuning.tres")
const JUMP_HOLD_SEC: float = 0.05

## Whether a dear search has to wait for its turn (`BotTurns`).
enum Search { NONE, WAITING, GRANTED }

## Set by `Perf`, see there.
static var perf_on: bool = false
static var perf_deep: bool = false
static var perf_counting: bool = false
static var perf_asks: bool = false
static var perf_core: RefCounted
static var _in_zone: bool = false

## Set by the user arg `--bot-debug`: state labels over heads, path lines, state changes printed.
static var debug: bool = OS.get_cmdline_user_args().has("--bot-debug") # Not from `CmdArgs`, which may be loading this very script.

@export var difficulty: MatchConfig.Difficulty = MatchConfig.Difficulty.NORMAL
## Seeds personality and behaviour. 0 = personality from the display name, behaviour random.
@export var seed_value: int = 0
## Replaces the skill of `difficulty` when set (simulated players).
var skill_override: BotSkill = null

var tuning: BotTuning = TUNING
var skill: BotSkill
var personality: BotPersonality
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var character: Character
var world: BotWorld
var senses: BotSenses
var aim: BotAim
var gun: BotGun
var nav: BotNav
## This bot's own clock, seconds. Stops while paused.
var now: float = 0.0
## Instance id of the Character: the key for claims and lanes.
var id: int = 0
## The enemy being fought, or null. Always in view and noticed.
var target: BotContact = null
var lane: int = 0
## For this life, given out by `BotSquad`.
var role: BotRole.Kind = BotRole.Kind.MID
var perch: BotPerch
var behaviour: BotBehaviour

# --- Written by the behaviour each tick ---
var move: Vector3 = Vector3.ZERO
var sprint: bool = false
var crouch: bool = false

var _behaviours: Array[BotBehaviour] = []
var _cover: BotCover
var _roam: BotRoam
var _grab: BotGrab
var _heal: BotHeal
## `NeonBot` (native/src/neon_bot.cpp), which does the ordinary ticks in C++ and calls the functions here for all that is not (`PerfSwitches.native_bots`).
## Null: the scripts do it. Change one, change the other.
var fast: RefCounted = null

var _next_think: float = 0.0
var _search: Search = Search.NONE
## The next decision answers something that has happened, and waits for nobody.
var _urgent: bool = false
var _jump_until: float = 0.0
## World direction of a roll to make this tick, or zero.
var _roll: Vector3 = Vector3.ZERO
var _last_hurt: float = -100.0
## Down to the stamina reserve: no travel sprints until it has mostly refilled.
var _saving_stamina: bool = false
var _active: bool = false
var _label: Label3D


func _init() -> void:
	process_physics_priority = -10


func _enter_tree() -> void:
	character = get_parent() as Character
	if character == null:
		push_error("BotBrain must be a child of a Character")
		set_physics_process(false)
		return
	id = character.get_instance_id()
	add_to_group(&"bot_brains")
	character.damaged.connect(_on_damaged)
	character.respawned.connect(_on_respawned)
	character.knocked_back.connect(_on_knocked_back)
	character.weapon_picked_up.connect(_on_weapon_picked_up)
	Game.character_unregistered.connect(_on_character_unregistered)
	Game.match_state_changed.connect(_on_match_state_changed)


func _exit_tree() -> void:
	if character == null:
		return
	character.damaged.disconnect(_on_damaged)
	character.respawned.disconnect(_on_respawned)
	character.knocked_back.disconnect(_on_knocked_back)
	character.weapon_picked_up.disconnect(_on_weapon_picked_up)
	Game.character_unregistered.disconnect(_on_character_unregistered)
	Game.match_state_changed.disconnect(_on_match_state_changed)
	character.intent.clear()
	if nav != null:
		nav.dispose()
		world.leave(id)
	if _label != null:
		_label.queue_free()
	fast = null
	nav = null
	target = null
	behaviour = null
	_behaviours.clear()
	_active = false


## Switching the brain off through `process_mode` must not leave the trigger held.
func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED and _active:
		_deactivate()


func _physics_process(delta: float) -> void:
	if perf_on and not _in_zone: # Once more, as a zone.
		_in_zone = true
		perf_core.enter_for(PerfZones.Id.BOT, character.number)
		_physics_process(delta)
		perf_core.leave()
		_in_zone = false
		return
	now += delta
	if Game.state != Game.MatchState.PLAYING or not character.alive:
		if _active:
			_deactivate()
		return
	if nav == null:
		_set_up()
	if not _active:
		if world.points.is_empty() and not world.prepare(get_tree(), nav.agent.get_navigation_map()):
			return
		_activate()
	if fast != null:
		fast.tick(now, delta, Net.is_active())
		return
	var timed: bool = perf_on
	if now >= senses.due:
		if timed: perf_core.enter(PerfZones.Id.SENSE)
		_sense()
		if timed: perf_core.leave()
	if target != null:
		_check_target()
	if now >= _next_think:
		if timed: perf_core.enter(PerfZones.Id.DECIDE)
		_decide()
		if timed: perf_core.leave()
	move = Vector3.ZERO
	sprint = false
	crouch = false
	var intent: CharacterIntent = character.intent
	intent.fire = false
	intent.aim = false
	if timed: perf_core.enter(PerfZones.Id.ACT)
	behaviour.tick(delta)
	if timed: perf_core.leave()
	if target == null and now >= gun.next_blade_check:
		if timed: perf_core.enter(PerfZones.Id.BLADE)
		gun.pick_up_blade()
		if timed: perf_core.leave()
	if timed: perf_core.enter(PerfZones.Id.AIM)
	aim.tick(delta)
	if timed: perf_core.leave()
	# What all of it comes to for the body.
	if timed: perf_core.enter(PerfZones.Id.STEER)
	var direction: Vector3 = nav.adjust(move)
	if Net.is_active():
		direction = nav.keep_apart(direction)
	direction = nav.keep_ashore(direction)
	if timed: perf_core.leave()
	if _roll != Vector3.ZERO:
		intent.dodge = true
		direction = _roll
		_roll = Vector3.ZERO
	else:
		intent.dodge = false
	# Small pushes would only fight friction.
	if direction.length_squared() < 0.09:
		intent.move = Vector2.ZERO
	else:
		intent.move_towards(direction)
	intent.sprint = sprint
	intent.crouch = crouch
	intent.jump = now < _jump_until


func _sense() -> void:
	if perf_on: perf_core.count(PerfZones.Count.LOOKS, 1)
	senses.tick()


## Whether the enemy being fought is still there to be fought.
func _check_target() -> void:
	if not (target.is_engageable() and senses.contacts.has(target.who.get_instance_id())):
		target = null
		_next_think = minf(_next_think, now)
		_urgent = true


## A decision is due.
func _decide() -> void:
	if not _has_turn():
		return
	if perf_on: perf_core.count(PerfZones.Count.THOUGHTS, 1)
	_think()


# --- For behaviours -----------------------------------------------------------------------------

func jump() -> void:
	if character.is_on_floor() and not character.dodging and now > _jump_until + 0.2:
		_jump_until = now + JUMP_HOLD_SEC


## Dodge roll along a flat world direction, unless in the air or with a wall or a ledge in the way.
func roll(direction: Vector3) -> bool:
	if not character.is_on_floor():
		return false
	var distance: float = character.tuning.dodge_distance
	for share: float in [0.25, 0.5, 0.75, 1.0]:
		if not nav.is_walkable(direction, distance * share):
			return false
	var raised: Transform3D = character.get_global_transform().translated(Vector3.UP * character.tuning.step_height)
	if perf_counting: perf_core.ask(PerfZones.Id.ASK_ROLL)
	var blocked: bool = character.test_move(raised, direction * distance)
	if perf_asks: perf_core.leave()
	if blocked:
		return false
	_roll = direction
	return true


## Sprints to get somewhere sooner, but keeps a reserve. Set `sprint` directly when it is urgent.
func sprint_to_travel() -> void:
	var left: float = character.stamina.get_fraction()
	if left <= tuning.stamina_reserve:
		_saving_stamina = true
	elif left >= tuning.stamina_resume:
		_saving_stamina = false
	sprint = not _saving_stamina


## A scope in the hands shows enemies farther away, and so does time to look from a vantage point.
func get_sight_range() -> float:
	var scale: float = tuning.scope_sight_scale if gun.is_sniping() else 1.0
	if role == BotRole.Kind.LONG and perch.is_holding() and (gun.is_sniping() or gun.is_on_rifle()):
		scale *= tuning.vantage_sight_scale
	return skill.sight_range * scale


## Another role, or none in particular: `BotSquad` decides.
func set_role(kind: BotRole.Kind) -> void:
	if kind == role:
		return
	role = kind
	_roam.forget_trip()
	_grab.think_again()
	_next_think = minf(_next_think, now)


## Something has happened that calls for a decision: as soon as it would come if the bot decided all the time at `think_interval`.
func think_soon() -> void:
	if PerfSwitches.bots_think_when_due and _next_think > now + tuning.think_interval:
		_next_think = now + rng.randf() * tuning.think_interval


## An enemy has been noticed: the same, and then without waiting for its turn (`BotTurns`).
func react() -> void:
	think_soon()
	_urgent = true


## Whether it may make one of the dear searches in this tick. If not, it decides again when it is its turn to search, a few ticks later at most.
func may_search() -> bool:
	if not PerfSwitches.bots_take_turns:
		return true
	if _search == Search.GRANTED or world.turns.may_search(id):
		_search = Search.NONE
		return true
	_search = Search.WAITING
	_next_think = now
	return false


func was_hurt_recently(seconds: float) -> bool:
	return now - _last_hurt < seconds


func flat_direction_to(point: Vector3) -> Vector3:
	var to: Vector3 = point - character.get_global_position()
	to.y = 0.0
	return to.normalized()


## Sideways relative to `point`; zero if that would leave the navmesh.
func get_strafe(point: Vector3, side: float) -> Vector3:
	var ahead: Vector3 = flat_direction_to(point)
	var direction: Vector3 = Vector3(-ahead.z, 0.0, ahead.x) * side
	return direction if nav.is_walkable(direction, 0.9) else Vector3.ZERO


## 0 at the own spawn, 1 at the enemy's.
func get_depth(position: Vector3) -> float:
	var depth: float = world.get_depth_at(position)
	return depth if character.team == 0 else 1.0 - depth


## Going round by an outer lane, not just holding one.
func is_flanking() -> bool:
	return role == BotRole.Kind.CLOSE and _roam.is_flanking()


## Middle of the living teammates (or the bot's own position without any).
func get_friends_centre() -> Vector3:
	var sum: Vector3 = Vector3.ZERO
	var count: int = 0
	for c: Character in Game.characters:
		if c != character and c.team == character.team and c.alive:
			sum += c.get_global_position()
			count += 1
	return sum / count if count > 0 else character.get_global_position()


func get_state_name() -> String:
	return behaviour.get_label() if behaviour != null else "idle"


# --- Internals ----------------------------------------------------------------------------------

func _set_up() -> void:
	skill = skill_override if skill_override != null else tuning.get_skill(difficulty)
	personality = BotPersonality.new(seed_value if seed_value != 0 else hash(character.display_name), skill)
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	world = BotWorld.acquire()
	senses = BotSenses.new(self)
	aim = BotAim.new(self)
	gun = BotGun.new(self)
	nav = BotNav.new(self)
	_roam = BotRoam.new(self)
	_cover = BotCover.new(self)
	_grab = BotGrab.new(self)
	_heal = BotHeal.new(self)
	perch = BotPerch.new(self)
	_behaviours = [_roam, perch, _grab, _heal, BotHunt.new(self), BotFight.new(self), _cover]
	if debug:
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.position.y = 2.2
		character.add_child(_label)
	update_fast()


## C++ or script, by the switches (`PerfSwitches`). All that lasts is in the scripts, so it can change in the middle of anything.
func update_fast() -> void:
	if nav == null:
		return
	if not PerfSwitches.native_bots:
		fast = null
	elif fast == null:
		fast = Native.make(&"NeonBot")
		if fast != null:
			fast.setup(self, Game, KillZone, WeaponDef.Slot.MELEE)
	if fast != null:
		fast.set_switches(PerfSwitches.bots_think_when_due)


## Start of a life or a match.
func _activate() -> void:
	if fast != null:
		fast.refresh()
	_active = true
	target = null
	_roll = Vector3.ZERO
	_search = Search.NONE
	_urgent = false
	senses.reset()
	aim.reset()
	gun.reset()
	nav.reset()
	_cover.reset()
	_grab.reset()
	_heal.reset()
	perch.reset()
	world.squads[character.team].join(self)
	# Random phases keep the expensive work of many bots on different ticks.
	senses.delay(rng.randf() * tuning.sense_interval)
	_next_think = now + rng.randf() * tuning.think_interval
	_switch(_roam)


func _deactivate() -> void:
	_active = false
	target = null
	if behaviour != null:
		behaviour.exit()
		behaviour = null
	world.leave(id)
	character.intent.clear()


func _think() -> void:
	var wobble: float = rng.randf_range(0.9, 1.1)
	_next_think = INF
	_urgent = false
	if perf_deep: perf_core.enter(PerfZones.Id.SQUAD)
	world.squads[character.team].review_when_due(tuning, world.turns)
	if perf_deep: perf_core.leave()
	target = senses.pick_target(target)
	var best: BotBehaviour = _roam
	var best_score: float = 0.0
	if perf_deep: perf_core.enter(PerfZones.Id.SCORES)
	for b: BotBehaviour in _behaviours:
		var value: float = b.score()
		if value > best_score:
			best_score = value
			best = b
	if perf_deep: perf_core.leave()
	if best != behaviour:
		_switch(best)
	if perf_deep: perf_core.enter(PerfZones.Id.THINK)
	behaviour.think()
	if perf_deep: perf_core.leave()
	if _search == Search.GRANTED: # It has thought better of it.
		_search = Search.NONE
	if _next_think == INF: # Else it could not finish, and goes on in the next tick.
		var calm: bool = PerfSwitches.bots_think_when_due and target == null and behaviour.is_calm()
		_next_think = now + (tuning.calm_think_interval if calm else tuning.think_interval) * wobble


## `PerfSwitches.bots_take_turns`: whether it is this bot's turn to decide.
func _has_turn() -> bool:
	if not PerfSwitches.bots_take_turns:
		return true
	if _urgent:
		world.turns.think_at_once(id)
		return true
	if _search != Search.WAITING:
		return world.turns.may_think(id)
	if not world.turns.may_search(id):
		return false
	_search = Search.GRANTED
	return true


func _switch(next: BotBehaviour) -> void:
	if behaviour != null:
		behaviour.exit()
	nav.stop()
	behaviour = next
	behaviour.enter()
	if debug:
		_label.text = "%s\n%s" % [character.display_name, get_state_name()]
		print("[bot] %6.1f %s -> %s" % [now, character.display_name, get_state_name()])


func _on_damaged(_amount: float, attacker: Character, from: Vector3, _headshot: bool) -> void:
	_last_hurt = now
	if not _active:
		return
	think_soon()
	senses.on_damaged(attacker, from)
	var contact: BotContact = senses.contacts.get(attacker.get_instance_id()) if attacker != null else null
	if contact != null and not contact.visible:
		perch.on_hurt_unseen()


func _on_knocked_back(_by: Character) -> void:
	if _active:
		nav.on_thrown()


## A weapon that belongs to a role may change the role.
func _on_weapon_picked_up(weapon: WeaponInstance) -> void:
	if _active and BotRole.of_weapon(weapon.def) != BotRole.Kind.MID:
		world.squads[character.team].review(tuning)


func _on_respawned() -> void:
	if _active:
		_deactivate()


func _on_match_state_changed(state: Game.MatchState) -> void:
	if _active and state != Game.MatchState.PLAYING:
		_deactivate()


func _on_character_unregistered(c: Character) -> void:
	if senses == null:
		return
	if target != null and target.who == c:
		target = null
	senses.forget(c.get_instance_id())
	aim.forget(c)
