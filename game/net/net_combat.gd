class_name NetCombat
extends RefCounted
## The fight in a net match. Every machine moves and shoots with its own character as if it were alone and tells the others what they should
## see and hear of it. Whether a shot hit is for the shooter's machine to say, on what it saw; what the hit does is for the host, which
## owns health, deaths, respawns and the score, and tells everybody. Nobody else changes any of them.
##
## The messages: `NetMessages`. Shots of others are shown when their puppet gets to that moment, damage and deaths at once.

## Metres that somebody may have come nearer between the shot on their machine and its claim here.
const CLAIM_SLACK: float = 10.0

var _session: NetSession
## Where the last shot or cut of the own character ended: the claim that follows in the same moment is about it.
var _last_end: Vector3 = Vector3.ZERO
## And that shot, if it had pellets.
var _last_shot: ShotResult = null
## Host: whom the last hit brought down to nothing. A death that does not follow one is the world's doing.
var _struck: Character = null


func _init(session: NetSession) -> void:
	_session = session
	Net.match_message_received.connect(_on_message)
	Game.knock_claimed.connect(_tell_knock)
	if Net.is_host():
		Game.kill_reported.connect(_tell_death)
	else:
		Game.damage_claimed.connect(_claim_damage)
		Game.world_death_claimed.connect(_claim_world_death)


## Client: what the host says about life and death. Host: what the clients say they did.
func _on_message(from_seat: int, bytes: PackedByteArray) -> void:
	var kind: int = NetCodec.get_kind(bytes)
	if kind == NetCodec.Kind.ACTION:
		_on_action(from_seat, NetMessages.Action.unpack(bytes))
	elif Net.is_host():
		match kind:
			NetCodec.Kind.CLAIM: _on_claim(from_seat, NetMessages.Claim.unpack(bytes))
			NetCodec.Kind.KNOCK: _on_knock_claim(from_seat, NetMessages.Knock.unpack(bytes))
			NetCodec.Kind.WORLD_DEATH: _on_world_death(from_seat, NetMessages.WorldDeath.unpack(bytes))
	else:
		match kind:
			NetCodec.Kind.DAMAGE: _on_damage(NetMessages.Damage.unpack(bytes))
			NetCodec.Kind.KNOCK: _on_knock(NetMessages.Knock.unpack(bytes))
			NetCodec.Kind.DEATH: _on_death(NetMessages.Death.unpack(bytes))
			NetCodec.Kind.RESPAWN: _on_respawn(NetMessages.Respawn.unpack(bytes))
			NetCodec.Kind.MATCH: _on_match_news(NetMessages.MatchNews.unpack(bytes))


# --- What others see and hear -------------------------------------------------------------------

## Tells the others about the weapon of a character that is moved on this machine.
func announce(c: Character) -> void:
	c.fired.connect(func(w: WeaponInstance, shot: ShotResult) -> void: _tell(c, w, NetMessages.Action.What.FIRED, shot))
	c.melee_swung.connect(func(w: WeaponInstance) -> void: _tell(c, w, NetMessages.Action.What.SWUNG))
	c.melee_landed.connect(func(w: WeaponInstance, shot: ShotResult) -> void: _tell(c, w, NetMessages.Action.What.LANDED, shot))
	c.dry_fired.connect(func(w: WeaponInstance) -> void: _tell(c, w, NetMessages.Action.What.DRY_FIRED))
	c.reload_started.connect(func(w: WeaponInstance) -> void: _tell(c, w, NetMessages.Action.What.RELOAD_STARTED))
	c.reload_finished.connect(func(w: WeaponInstance) -> void: _tell(c, w, NetMessages.Action.What.RELOAD_FINISHED))
	c.round_ejected.connect(func(w: WeaponInstance, slot: int) -> void: _tell(c, w, NetMessages.Action.What.ROUND_EJECTED, null, slot))
	c.round_loaded.connect(func(w: WeaponInstance, slot: int) -> void: _tell(c, w, NetMessages.Action.What.ROUND_LOADED, null, slot))
	c.weapon_picked_up.connect(func(w: WeaponInstance) -> void: _tell(c, w, NetMessages.Action.What.TOOK_WEAPON))
	c.ammo_picked_up.connect(func(w: WeaponInstance, _n: int) -> void: _tell(c, w, NetMessages.Action.What.TOOK_ROUNDS))
	c.shockwave_released.connect(func(w: WeaponInstance, centre: Vector3, _v: Array[Character]) -> void:
		var wave: ShotResult = ShotResult.new()
		wave.end = centre
		_tell(c, w, NetMessages.Action.What.SHOCKWAVE, wave))


func _tell(c: Character, weapon: WeaponInstance, what: NetMessages.Action.What, shot: ShotResult = null, slot: int = 0) -> void:
	if not Net.has_listeners():
		return
	var a: NetMessages.Action = NetMessages.Action.new()
	a.seat = c.seat
	a.what = what
	a.stamp = Engine.get_physics_frames()
	a.weapon = weapon.def.id
	a.magazine = weapon.magazine
	a.reserve = weapon.reserve
	a.reloading = c.weapons.is_reloading()
	a.slot = slot
	if shot != null:
		_last_end = shot.end
		a.end = shot.end
		a.normal = shot.normal
		a.victim = shot.victim.seat if shot.victim != null else NetMessages.NOBODY
		a.headshot = shot.headshot
		a.hit_world = shot.hit_world
		if not shot.pellets.is_empty():
			_last_shot = shot
			for hit: ShotResult in shot.pellets:
				var pellet: NetMessages.Pellet = NetMessages.Pellet.new()
				pellet.end = hit.end
				pellet.victim = _get_seat(hit.victim)
				pellet.headshot = hit.headshot
				pellet.hit_world = hit.hit_world
				a.pellets.append(pellet)
	Net.post(a.pack())


func _on_action(from_seat: int, action: NetMessages.Action) -> void:
	if action == null:
		return
	if Net.is_host():
		action.seat = from_seat
	var c: Character = _session.by_seat.get(action.seat)
	if c == null or c.puppet == null or not c.alive:
		return
	if Net.is_host():
		if action.what == NetMessages.Action.What.FIRED or action.what == NetMessages.Action.What.SWUNG:
			c.end_spawn_protection()
		Net.post(action.pack(), from_seat)
	c.puppet.push_action(action)


# --- Host: the word on every hit ----------------------------------------------------------------

## Every character of the match, whoever moves it.
func watch(c: Character) -> void:
	c.damaged.connect(_tell_damage.bind(c))


## Whether the shot was good is not asked, only for a weapon with pellets whether it can do that at all. `take_damage` refuses team-mates, the dead and the protected, as in any other match.
func _on_claim(from_seat: int, claim: NetMessages.Claim) -> void:
	var attacker: Character = _session.by_seat.get(from_seat)
	var victim: Character = _session.by_seat.get(claim.victim) if claim != null else null
	if attacker == null or victim == null or claim.life != victim.life or Game.state != Game.MatchState.PLAYING:
		return
	var amount: float = claim.amount
	var def: WeaponDef = WeaponDef.find(claim.weapon)
	if def != null and def.pellets > 1 and not _is_possible(claim, def, attacker.global_position.distance_to(victim.global_position)):
		return
	if def != null and def.melee_lethal and amount >= def.damage: # The blow itself, not its shockwave.
		amount = maxf(amount, victim.health)
	victim.take_damage(amount, attacker, claim.weapon, claim.headshot)


## No more pellets than it fires, and no more damage than those can do from where the two are. They are seen here a moment late, so a few metres are given.
static func _is_possible(claim: NetMessages.Claim, def: WeaponDef, distance: float) -> bool:
	if claim.pellets < 1 or claim.pellets > def.pellets or claim.heads > claim.pellets:
		return false
	var each: float = def.get_damage_at(maxf(0.0, distance - CLAIM_SLACK))
	return claim.amount <= each * (claim.pellets + claim.heads * (def.headshot_multiplier - 1.0)) + 0.01


func _on_world_death(from_seat: int, death: NetMessages.WorldDeath) -> void:
	var c: Character = _session.by_seat.get(from_seat)
	if c != null and death != null and death.life == c.life:
		c.knocked_by = _session.by_seat.get(death.by) # Its own machine knows when it was thrown and whether that is over.
		c.knocked_with = death.weapon
		c.kill_by_world(death.cause)


# --- Throws ---------------------------------------------------------------------------------------

## Only the machine that moves the victim can throw it: from a client by way of the host.
func _tell_knock(victim: Character, impulse: Vector3, by: Character, weapon_id: StringName) -> void:
	var k: NetMessages.Knock = NetMessages.Knock.new()
	k.victim = victim.seat
	k.life = victim.life
	k.by = _get_seat(by)
	k.weapon = weapon_id
	k.impulse = impulse
	if Net.is_host():
		Net.post_to(victim.seat, k.pack())
	else:
		Net.post(k.pack())


## Host: the same rules as for a hit. The bots and the host's player are thrown here, others are passed on (`_tell_knock`).
func _on_knock_claim(from_seat: int, k: NetMessages.Knock) -> void:
	var by: Character = _session.by_seat.get(from_seat)
	var victim: Character = _session.by_seat.get(k.victim) if k != null else null
	if by == null or victim == null or k.life != victim.life or victim.team == by.team or victim.is_spawn_protected() \
			or Game.state != Game.MatchState.PLAYING:
		return
	victim.apply_knockback(k.impulse, by, k.weapon)


## Client: on the tick it comes, before the character moves.
func _on_knock(k: NetMessages.Knock) -> void:
	var me: Character = _session.player
	if k != null and k.victim == me.seat and k.life == me.life and me.puppet == null:
		me.apply_knockback(k.impulse, _session.by_seat.get(k.by), k.weapon)


func _tell_damage(amount: float, attacker: Character, _from: Vector3, headshot: bool, victim: Character) -> void:
	_struck = victim if victim.health <= 0.0 else null
	var d: NetMessages.Damage = NetMessages.Damage.new()
	d.victim = victim.seat
	d.life = victim.life
	d.attacker = _get_seat(attacker)
	d.amount = amount
	d.health_left = victim.health
	d.headshot = headshot
	Net.post(d.pack())


func _tell_death(killer: Character, victim: Character, weapon_id: StringName, headshot: bool) -> void:
	var d: NetMessages.Death = NetMessages.Death.new()
	d.victim = victim.seat
	d.life = victim.life
	d.killer = _get_seat(killer)
	d.headshot = headshot
	d.fell = killer != null and killer != victim and victim != _struck
	_struck = null
	d.scores.assign(Game.scores)
	d.cause = weapon_id
	Net.post(d.pack())


func tell_respawn(c: Character, protection_sec: float) -> void:
	var r: NetMessages.Respawn = NetMessages.Respawn.new()
	r.seat = c.seat
	r.life = c.life
	r.position = c.global_position
	r.yaw = c.yaw
	r.protection_sec = protection_sec
	Net.post(r.pack())


## How the match stands, to one player or to everybody.
func tell_match(to_seat: int = NetSeats.NONE) -> void:
	var m: NetMessages.MatchNews = NetMessages.MatchNews.new()
	m.phase = Game.state
	m.time_left = Game.time_left
	m.time_elapsed = Game.time_elapsed
	m.scores.assign(Game.scores)
	if to_seat == NetSeats.NONE:
		Net.post(m.pack())
	else:
		Net.post_to(to_seat, m.pack())


static func _get_seat(c: Character) -> int:
	return c.seat if c != null else NetMessages.NOBODY


# --- Client: claims, and what became of them ----------------------------------------------------

func _claim_damage(victim: Character, amount: float, attacker: Character, weapon_id: StringName, headshot: bool) -> void:
	var claim: NetMessages.Claim = NetMessages.Claim.new()
	claim.victim = victim.seat
	claim.life = victim.life
	claim.amount = amount
	claim.weapon = weapon_id
	claim.headshot = headshot
	claim.at = _last_end
	claim.heads = int(headshot)
	var hits: Array[ShotResult] = []
	if attacker.weapons.current.def.pellets > 1 and _last_shot != null:
		hits = _last_shot.get_hits(victim)
	if not hits.is_empty(): # One claim for everything that hit them.
		claim.pellets = hits.size()
		claim.heads = hits.reduce(func(n: int, hit: ShotResult) -> int: return n + int(hit.headshot), 0)
		claim.at = hits[0].end
	Net.post(claim.pack())


func _claim_world_death(c: Character, cause: StringName) -> void:
	var death: NetMessages.WorldDeath = NetMessages.WorldDeath.new()
	death.life = c.life
	death.cause = cause
	if is_instance_valid(c.knocked_by):
		death.by = c.knocked_by.seat
		death.weapon = c.knocked_with
	Net.post(death.pack())


func _on_damage(d: NetMessages.Damage) -> void:
	var victim: Character = _session.by_seat.get(d.victim) if d != null else null
	if victim == null:
		return
	var attacker: Character = _session.by_seat.get(d.attacker)
	if victim.alive and victim.life == d.life:
		victim.show_damage(d.amount, d.health_left, attacker, d.headshot)
	if attacker != null and attacker != victim:
		attacker.hit_landed.emit(victim, d.amount, d.headshot, d.health_left <= 0.0)


func _on_death(d: NetMessages.Death) -> void:
	if d == null:
		return
	_session.show_scores(d.scores)
	var victim: Character = _session.by_seat.get(d.victim)
	var killer: Character = _session.by_seat.get(d.killer)
	_session.count_unseen(d)
	if victim == null:
		return
	if d.fell and killer != null: # The hit marker of whoever threw them there.
		killer.hit_landed.emit(victim, victim.health, false, true)
	if victim.alive and victim.life == d.life:
		if victim.puppet != null:
			victim.puppet.finish_actions()
		victim.kill(killer, d.cause, d.headshot)
	else:
		Game.report_kill(killer, victim, d.cause, d.headshot) # A state was faster than this message: it lies there already.


func _on_respawn(r: NetMessages.Respawn) -> void:
	if r == null:
		return
	var c: Character = _session.by_seat.get(r.seat)
	if c == null and Net.roster.has(r.seat) and r.seat != Net.seat:
		c = _session.call_in(r)
	# Whoever had our seat may have died any number of times: the first order is right whatever its number.
	var first: bool = c == _session.player and not _session.called_in
	if c != null and (first or NetState.is_newer_life(r.life, c.life)):
		_session.called_in = _session.called_in or first
		_session.begin_life(c, r.life, Transform3D(Basis(Vector3.UP, r.yaw), r.position), r.protection_sec)


func _on_match_news(m: NetMessages.MatchNews) -> void:
	if m == null or _session.is_over():
		return
	_session.show_scores(m.scores)
	Game.time_left = m.time_left
	Game.time_elapsed = m.time_elapsed
	if m.phase == Game.MatchState.ENDED:
		Game.end_match()
