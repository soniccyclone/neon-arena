extends TestBase
## Weapons on the ground: swapping for them, taking their rounds, what lies there after a swap and a death and for
## how long, running dry, and bots that fetch and use them.

const SNIPER: WeaponDef = preload("res://game/weapons/defs/sniper.tres")
const SMG: WeaponDef = preload("res://game/weapons/defs/smg.tres")
var katana: WeaponDef = preload("res://game/weapons/defs/katana.tres")
const MOVEMENT: MovementTuning = preload("res://game/tuning/movement.tres")
const SPOT: Vector3 = Vector3(0, 0, 8)
var rules: PickupTuning = WeaponPickup.TUNING
var _retake_delay: float = rules.retake_delay_sec


func _pad(at: Vector3 = SPOT, def: WeaponDef = SNIPER) -> WeaponPickup:
	var marker: Marker3D = Marker3D.new()
	add_child(marker)
	marker.global_position = at
	var pickup: WeaponPickup = WeaponPickup.place(marker, def)
	pickup.set_physics_process(false)
	return pickup


## Characters and pickups together, as on physics frames.
func _run(characters: Array[Character], ticks: int) -> void:
	for i: int in ticks:
		step(characters, 1)
		for pickup: WeaponPickup in WeaponPickup.all.duplicate():
			if not pickup.is_queued_for_deletion():
				pickup.tick(DT)


func _ids(c: Character) -> Array:
	return c.weapons.weapons.map(func(w: WeaponInstance) -> StringName: return w.def.id)


func _dropped() -> Array[WeaponPickup]:
	return WeaponPickup.get_drops()


## A dropped weapon at `at`.
func _lay(def: WeaponDef, magazine: int, reserve: int, at: Vector3) -> WeaponPickup:
	var from: Character = spawn(at)
	var weapon: WeaponInstance = WeaponInstance.new(def)
	weapon.magazine = magazine
	weapon.reserve = reserve
	var pickup: WeaponPickup = WeaponPickup.drop(from, weapon)
	pickup.set_physics_process(false)
	from.free()
	return pickup


func _use(c: Character) -> void:
	c.intent.use = true
	_run([c], 1)


func _primary(c: Character) -> WeaponInstance:
	return c.weapons.get_in_slot(WeaponDef.Slot.PRIMARY)


func _exit_tree() -> void:
	katana.death_drop_chance = 0.35
	rules.auto_switch = true
	rules.retake_delay_sec = _retake_delay


func test_swapping_takes_a_press_of_use() -> void:
	var pad: WeaponPickup = _pad()
	var c: Character = spawn(Vector3(0, 0, 12))
	c.weapons.current.magazine = 7
	c.weapons.current.reserve = 31
	_use(c)
	check(pad.available and _primary(c).def == SMG, "not from 4 m away")
	c.global_position = SPOT
	_run([c], 20)
	check(pad.available and _primary(c).def == SMG, "nor by walking over it, and the press before is forgotten")
	c.intent.use = true
	step([c], 1)
	check(_primary(c).def == SNIPER and c.weapons.current == _primary(c), "on the tick of the press, into the hands")
	check(c.weapons.current.magazine == 4 and c.weapons.current.reserve == 8, "full")
	check(_ids(c) == [&"sniper", &"pistol", &"katana"], "in place of the machine gun: %s" % [_ids(c)])
	check(not pad.available and not pad._look.visible, "gone from the pad")
	var lying: Array[WeaponPickup] = _dropped()
	check(lying.size() == 1 and lying[0].def == SMG and lying[0].magazine == 7 and lying[0].reserve == 31, "the machine gun lies there with its rounds")
	check(lying[0].global_position.distance_to(SPOT) < 0.05, "at the feet")
	_run([c], seconds(rules.retake_delay_sec) + 1)
	check(_dropped().size() == 1 and _primary(c).def == SNIPER, "and stays there")
	c.weapons.current.magazine = 2
	_use(c)
	check(_primary(c).def == SMG and _primary(c).magazine == 7 and _primary(c).reserve == 31, "and can be taken back as it was")
	check(_dropped().size() == 1 and _dropped()[0].def == SNIPER and _dropped()[0].get_rounds() == 10, "for the rifle as it is")


## A pad and a dropped weapon, each approached along the floor, from above and below, and both at once: `use` and the
## prompt work up to `reach` in a straight line and no further.
func test_reach_of_use_and_prompt() -> void:
	check_near(rules.reach, 1.5, 0.001, "reach")
	for kind: String in ["pad", "dropped"]:
		var pickup: WeaponPickup = _pad() if kind == "pad" else _lay(SNIPER, 4, 8, SPOT)
		var c: Character = spawn(SPOT + Vector3(0, 0, 4))
		var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
		c.add_child(rig)
		rig.set_physics_process(false)
		var prompt: UsePrompt = rig.hud.use_prompt
		for way: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0.6, 0.8), Vector3(0.6, -0.8, 0)]:
			for inside: bool in [false, true]:
				c.global_position = pickup.global_position + way * (rules.reach + (-0.02 if inside else 0.02))
				prompt._process(DT)
				check((WeaponPickup.find_usable(c) == pickup) == inside, "%s %s, inside %s" % [kind, way, inside])
				check(prompt.text.is_empty() != inside, "%s %s, the prompt, inside %s: '%s'" % [kind, way, inside, prompt.text])
		c.global_position = pickup.global_position + Vector3(0, 0, rules.reach + 0.02)
		check(not WeaponPickup.use(c) and pickup.available, "%s: not from just outside" % kind)
		c.global_position = pickup.global_position + Vector3(0, 0, rules.reach - 0.02)
		c.intent.use = true
		step([c], 1)
		check(_primary(c).def == SNIPER, "%s: taken from just inside, on the tick" % kind)
		check(_dropped().back().def == SMG and _dropped().back().global_position.distance_to(c.global_position) < 0.05,
				"%s: the old one stays where they stand" % kind)
		c.free()
		for left: WeaponPickup in WeaponPickup.all.duplicate():
			left.free()


func test_rounds_need_walking_over() -> void:
	for kind: String in ["pad", "dropped"]:
		var pickup: WeaponPickup = _pad(SPOT, SMG) if kind == "pad" else _lay(SMG, 10, 14, SPOT)
		var c: Character = spawn(SPOT + Vector3(0, 0, 4))
		c.weapons.current.reserve = 0
		c.global_position = SPOT + Vector3(0, 0, rules.walk_over_reach + 0.02)
		pickup.tick(DT)
		check(pickup.is_in_reach(c) and c.weapons.current.reserve == 0, "%s: no rounds from the reach of E" % kind)
		c.global_position = SPOT + Vector3(0, rules.walk_over_height + 0.02, 0)
		pickup.tick(DT)
		check(c.weapons.current.reserve == 0, "%s: nor from high above" % kind)
		c.global_position = SPOT + Vector3(0, 0, rules.walk_over_reach - 0.02)
		pickup.tick(DT)
		check(c.weapons.current.reserve > 0, "%s: but from just inside the old distance" % kind)
		c.free()
		for left: WeaponPickup in WeaponPickup.all.duplicate():
			left.free()


## With a longer reach two are often in it: the one nearest the centre of the view, even if it is farther off.
func test_the_one_looked_at_beats_the_nearer_one() -> void:
	var other: WeaponDef = SNIPER.duplicate() as WeaponDef
	other.id = &"other"
	var near: WeaponPickup = _lay(SNIPER, 4, 8, SPOT + Vector3(-0.7, 0, -0.3))
	var far: WeaponPickup = _lay(other, 4, 8, SPOT + Vector3(0.6, 0, -1.2))
	var c: Character = spawn(SPOT)
	aim(c, far.get_centre())
	step([c], 1)
	check(near.is_in_reach(c) and far.is_in_reach(c) and WeaponPickup.find_usable(c) == far, "the farther one, looked at")
	aim(c, near.get_centre())
	step([c], 1)
	check(WeaponPickup.find_usable(c) == near, "the nearer one, looked at")


func test_the_one_looked_at_is_taken() -> void:
	var other: WeaponDef = SNIPER.duplicate() as WeaponDef
	other.id = &"other"
	var left: WeaponPickup = _lay(SNIPER, 4, 8, SPOT + Vector3(-0.6, 0, -0.6))
	var right: WeaponPickup = _lay(other, 4, 8, SPOT + Vector3(0.6, 0, -0.6))
	var c: Character = spawn(SPOT)
	aim(c, right.get_centre())
	step([c], 1)
	check(WeaponPickup.find_usable(c) == right, "right")
	aim(c, left.get_centre())
	step([c], 1)
	check(WeaponPickup.find_usable(c) == left, "left")
	c.intent.use = true
	step([c], 1)
	check(_primary(c).def == SNIPER and right.available, "takes that one only")


func test_comes_back_after_its_time() -> void:
	var pad: WeaponPickup = _pad()
	var c: Character = spawn(SPOT)
	_use(c)
	check(not pad.available, "taken")
	c.global_position = Vector3(0, 0, 16)
	_run([c], seconds(rules.respawn_sec) - 2)
	check(not pad.available, "not yet back")
	_run([c], 3)
	check(pad.available and pad._look.visible and pad.get_rounds() == 12, "back and full after %.0f s" % rules.respawn_sec)


func test_hands_that_are_busy_keep_their_weapon() -> void:
	for busy: String in ["firing", "just fired", "aiming", "reloading"]:
		var pad: WeaponPickup = _pad()
		var c: Character = spawn(SPOT)
		equip(c, &"pistol")
		_run([c], 40)
		match busy:
			"firing": c.intent.fire = true
			"aiming": c.intent.aim = true
			"just fired": c.intent.fire_pressed = true
			"reloading":
				c.weapons.current.magazine = 3
				c.intent.reload = true
		_run([c], 3)
		_use(c)
		check(_primary(c).def == SNIPER and c.weapons.current.def.id == &"pistol", "%s: takes it and keeps the pistol" % busy)
		check(c.weapons.last == _primary(c), "%s: Q leads to the new one" % busy)
		c.free()
		pad.get_parent().free()
	rules.auto_switch = false
	_pad()
	var other: Character = spawn(SPOT)
	equip(other, &"katana")
	_use(other)
	check(_primary(other).def == SNIPER and other.weapons.current.def.id == &"katana", "never with the rule switched off")
	rules.auto_switch = true
	var third: Character = spawn(Vector3(6, 0, 8))
	_pad(Vector3(6, 0, 8))
	third.intent.fire = true
	_run([third], 5)
	_use(third)
	check(third.weapons.current.def == SNIPER, "but the replaced weapon cannot stay in the hands")


func test_q_after_a_swap() -> void:
	_pad()
	var c: Character = spawn(SPOT)
	equip(c, &"pistol")
	equip(c, &"smg")
	_use(c)
	c.intent.select_last = true
	step([c], 1)
	check(c.weapons.current.def.id == &"pistol", "still the pistol")
	c.intent.select_last = true
	step([c], 1)
	check(c.weapons.current.def == SNIPER, "and back")


func test_rounds_are_taken_by_walking_over_them() -> void:
	var c: Character = spawn(Vector3(0, 0, 11))
	var got: Array[int] = []
	c.ammo_picked_up.connect(func(_w: WeaponInstance, n: int) -> void: got.append(n))
	var held: WeaponInstance = c.weapons.current
	held.magazine = 5
	held.reserve = 100
	_lay(SMG, 10, 14, SPOT)
	c.intent.move = Vector2(0, 1)
	_run([c], seconds(0.7))
	check(got == [24] and held.reserve == 124 and held.magazine == 5, "24 rounds into the reserve: %s" % [got])
	check(_dropped().is_empty(), "nothing left of it")
	c.intent.move = Vector2.ZERO
	c.global_position = SPOT
	held.reserve = 190
	var rest: WeaponPickup = _lay(SMG, 10, 14, SPOT)
	_run([c], 1)
	check(held.reserve == SMG.get_max_reserve() and rest.available and rest.reserve == 4 and rest.magazine == 10, "10 fit, 14 stay")
	_run([c], 5)
	check(got == [24, 10] and rest.get_rounds() == 14, "left alone by someone with a full reserve")
	held.reserve = 195
	_run([c], 1)
	check(rest.reserve == 0 and rest.magazine == 9, "then from its magazine")
	held.reserve = 0
	equip(c, &"pistol")
	_run([c], 1)
	check(held.reserve == 9 and not rest.available, "also with another weapon in hand")
	var pistol: WeaponPickup = _lay(load("res://game/weapons/defs/pistol.tres") as WeaponDef, 9, 0, SPOT)
	_run([c], 5)
	check(pistol.available, "nothing to gain from a pistol: its reserve never ends")


## A pickup with nobody near sleeps until somebody can be. The match may put its weapons down long before the first character.
func test_rounds_from_a_pad_that_was_there_first() -> void:
	var pad: WeaponPickup = _pad(SPOT, SMG)
	pad.set_physics_process(true)
	for i: int in 5:
		await get_tree().physics_frame
	var c: Character = spawn(SPOT + Vector3(12, 0, 0))
	c.weapons.current.reserve = 0
	for i: int in 5:
		await get_tree().physics_frame
	check(pad.available and _primary(c).reserve == 0, "too far away")
	c.global_position = SPOT
	for i: int in 3:
		await get_tree().physics_frame
	check(_primary(c).reserve > 0, "rounds for whoever comes later: %d" % _primary(c).reserve)


func test_rounds_from_a_pad() -> void:
	var pad: WeaponPickup = _pad()
	var c: Character = spawn(SPOT)
	c.weapons.take(SNIPER, 1, 5)
	_run([c], 1)
	check(_primary(c).reserve == 8 and pad.available and pad.get_rounds() == 9, "3 of its rounds, the rest stays")
	c.global_position = Vector3(0, 0, 16)
	_run([c], seconds(rules.respawn_sec) + 1)
	check(pad.available and pad.get_rounds() == 12, "full again after %.0f s" % rules.respawn_sec)


func test_prompt_and_notice() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	var rig: PlayerController = PLAYER_RIG.instantiate() as PlayerController
	c.add_child(rig)
	rig.set_physics_process(false)
	var prompt: UsePrompt = rig.hud.use_prompt
	var notice: PickupNotice = rig.hud.pickup_notice
	_pad()
	prompt._process(DT)
	check(prompt.text.is_empty(), "nothing in reach")
	c.global_position = SPOT
	prompt._process(DT)
	check(prompt.text == "SWAP FOR SNIPER RIFLE" and prompt._key == "E", "%s  %s" % [prompt._key, prompt.text])
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_E
	key.pressed = true
	rig.selector.press_slot(1)
	rig._unhandled_input(key)
	rig._physics_process(DT)
	step([c], 1)
	check(c.weapons.current.def == SNIPER, "E takes it on the next tick")
	check(not rig.selector.is_open, "and closes a selector that still shows the old one")
	check(notice.is_showing() and notice.text == "SNIPER RIFLE", "the HUD tells")
	prompt._process(DT)
	check(prompt.text.is_empty(), "the one just left is not offered: %s" % prompt.text)
	_run([c], seconds(rules.retake_delay_sec) + 1)
	prompt._process(DT)
	check(prompt.text == "SWAP FOR MACHINE GUN", "back again? %s" % prompt.text)
	c.weapons.current.reserve = 2
	_lay(SNIPER, 1, 2, SPOT)
	_run([c], 1)
	check(notice.text == "+3", "rounds: %s" % notice.text)
	rig.selector.press_slot(1)
	check(rig.selector.highlighted.def == SNIPER, "1 is the rifle now")
	c.kill()
	prompt._process(DT)
	check(prompt.text.is_empty(), "not for the dead")


func test_running_dry() -> void:
	var c: Character = spawn(Vector3(0, 0, 12))
	c.weapons.take(SNIPER, 1, 0)
	step([c], seconds(SNIPER.draw_time) + 1)
	c.intent.fire_pressed = true
	step([c], 1)
	check(c.weapons.current.def == SNIPER and c.weapons.current.is_depleted(), "still up while the last shot rings")
	step([c], seconds(SNIPER.fire_interval) + 1)
	check(c.weapons.current.def.id == &"pistol" and _primary(c).def == SNIPER, "then the pistol; the rifle stays in its slot")
	equip(c, &"sniper")
	step([c], 100)
	check(c.weapons.current.def == SNIPER, "can be drawn empty")
	_lay(SNIPER, 2, 1, c.global_position)
	_run([c], 1)
	check(_primary(c).reserve == 3, "restocked")
	step([c], seconds(SNIPER.reload_time) + 3)
	check(c.weapons.current.magazine == 3, "and reloads by itself")
	# The pistol runs dry too.
	var pistol: WeaponInstance = c.weapons.get_weapon(&"pistol")
	pistol.magazine = 0
	pistol.reserve = 0
	c.weapons.current.magazine = 1
	c.weapons.current.reserve = 0
	c.intent.fire_pressed = true
	step([c], seconds(SNIPER.fire_interval) + 2)
	check(c.weapons.current.def.id == &"katana", "past an empty pistol to the katana")


## Every weapon of the game: emptied by using it, it stays in its slot, and is left and taken like any other.
func test_no_weapon_leaves_by_itself() -> void:
	for file: String in ResourceLoader.list_directory("res://game/weapons/defs"):
		var def: WeaponDef = load("res://game/weapons/defs".path_join(file)) as WeaponDef
		if not def.uses_ammo():
			continue
		var c: Character = spawn(SPOT)
		if c.weapons.get_weapon(def.id) == null:
			c.weapons.take(def, 1, 0)
		var held: WeaponInstance = c.weapons.get_weapon(def.id)
		held.magazine = 1
		held.reserve = 0
		equip(c, def.id)
		c.intent.fire_pressed = true
		step([c], 1)
		step([c], seconds(def.fire_interval) + 30)
		check(held.is_depleted() and c.weapons.weapons.has(held), "%s: spent and still carried" % def.id)
		check(c.weapons.current != held, "%s: another one came up" % def.id)
		equip(c, def.id)
		step([c], seconds(3.0))
		check(c.weapons.current == held, "%s: can be drawn" % def.id)
		var other: WeaponDef = def.duplicate() as WeaponDef
		other.id = &"other"
		var pickup: WeaponPickup = _lay(other, maxi(1, def.magazine_size), 0, c.global_position)
		_use(c)
		check(not pickup.available and c.weapons.get_weapon(def.id) == null, "%s: swapped" % def.id)
		var left: Array[WeaponPickup] = _dropped()
		check(left.size() == 1 and left[0].def == def and left[0].is_spent(), "%s: lies there" % def.id)
		_run([c], seconds(rules.retake_delay_sec) + 1)
		_use(c)
		check(c.weapons.get_weapon(def.id) != null and c.weapons.get_weapon(def.id).is_depleted(), "%s: and is taken again" % def.id)
		for p: WeaponPickup in _dropped():
			p._remove()
		c.free()


func test_a_katana_drops_only_sometimes() -> void:
	check(katana.death_drop_chance == 0.35, "about one death in three")
	for def: WeaponDef in [SMG, SNIPER, load("res://game/weapons/defs/pistol.tres"), load("res://game/weapons/defs/hammer.tres")]:
		check(def.death_drop_chance == 1.0, "%s: always" % def.id)
	for chance: float in [0.0, 1.0]:
		katana.death_drop_chance = chance
		for i: int in 10:
			var c: Character = spawn(SPOT)
			equip(c, &"katana")
			c.kill()
			check(_dropped().size() == 2 + int(chance), "chance %.0f: %d lie there" % [chance, _dropped().size()])
			for pickup: WeaponPickup in _dropped():
				pickup._remove()
			c.free()
	# A swap is no death.
	katana.death_drop_chance = 0.0
	var wielder: Character = spawn(SPOT)
	_pad(SPOT, load("res://game/weapons/defs/hammer.tres"))
	_use(wielder)
	check(_dropped().size() == 1 and _dropped()[0].def == katana, "left behind in a swap in any case")


func test_death_drops_everything() -> void:
	katana.death_drop_chance = 1.0
	var c: Character = spawn(SPOT + Vector3.UP * 1.5)
	c.weapons.current.magazine = 12
	c.weapons.current.reserve = 60
	c.weapons.get_weapon(&"pistol").magazine = 5
	c.kill()
	var lying: Array[WeaponPickup] = _dropped()
	check(lying.map(func(p: WeaponPickup) -> StringName: return p.def.id) == [&"smg", &"pistol", &"katana"], "both guns and the katana")
	check(lying[0].magazine == 12 and lying[0].reserve == 60 and lying[1].magazine == 5, "with their rounds")
	for pickup: WeaponPickup in lying:
		check(absf(pickup.global_position.y - SPOT.y) < 0.05 and pickup.global_position.distance_to(SPOT) < 1.0, "on the ground below: %s" % pickup.global_position)
	check(lying[0].global_position.distance_to(lying[1].global_position) > 0.5, "side by side")
	_run([c], 5)
	check(_dropped().size() == 3, "a corpse takes nothing")
	var enemy: Character = spawn(SPOT, 1)
	enemy.weapons.current.reserve = 20
	_run([enemy], 1)
	check(enemy.weapons.current.reserve == 92, "the other team can have them")
	c.respawn(Transform3D(Basis.IDENTITY, Vector3(0, 0, 16)))
	check(_ids(c) == [&"smg", &"pistol", &"katana"] and c.weapons.current.magazine == 40 and c.weapons.current.reserve == 200, "a new life starts with the default weapons, full")


func test_what_does_not_drop() -> void:
	katana.death_drop_chance = 1.0
	var c: Character = spawn(SPOT)
	c.weapons.current.magazine = 0
	c.weapons.current.reserve = 0
	c.weapons.get_weapon(&"pistol").magazine = 0
	c.weapons.get_weapon(&"pistol").reserve = 0
	c.kill()
	check(_dropped().size() == 1 and _dropped()[0].def.id == &"katana", "guns without a round")
	_dropped()[0]._remove()
	c.respawn(Transform3D(Basis.IDENTITY, SPOT))
	var hammer: WeaponDef = c.weapons.get_weapon(&"katana").def.duplicate() as WeaponDef
	hammer.id = &"hammer"
	var old: WeaponInstance = c.weapons.take(hammer, 0, 0)
	check(old.def.id == &"katana" and c.weapons.weapons.size() == 3, "another melee weapon replaces the katana")
	c.kill()
	check(_dropped().size() == 3 and _dropped()[2].def == hammer, "and drops")


func test_drops_go_away() -> void:
	katana.death_drop_chance = 1.0
	var c: Character = spawn(SPOT)
	c.kill()
	_run([c], seconds(rules.dropped_life_sec) - 2)
	check(_dropped().size() == 3, "still there just before their time")
	_run([c], 3)
	check(_dropped().is_empty(), "gone after %.0f s" % rules.dropped_life_sec)
	var first: WeaponPickup = _lay(SMG, 1, 0, SPOT)
	var second: WeaponPickup = _lay(SMG, 2, 0, SPOT)
	for i: int in rules.max_drops - 2:
		_lay(SMG, 3, 0, SPOT)
	check(_dropped().size() == rules.max_drops and first.available, "as many as allowed")
	_lay(SMG, 4, 0, SPOT)
	check(_dropped().size() == rules.max_drops and not first.available and second.available, "one more, and the oldest goes")


func test_player_gets_a_kill_with_it() -> void:
	_pad()
	var c: Character = spawn(Vector3(0, 0, 11))
	var enemy: Character = spawn(Vector3(0, 0, -2), 1)
	var with: Array[StringName] = []
	enemy.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: with.append(id))
	c.intent.move = Vector2(0, 1)
	_run([c], seconds(0.5))
	c.intent.move = Vector2.ZERO
	_use(c)
	c.intent.aim = true
	_run([c], seconds(SNIPER.draw_time + 0.3))
	aim(c, enemy.get_head_position())
	c.intent.fire_pressed = true
	_run([c], 1)
	check(with == [&"sniper"] and c.kills == 1, "one shot from the scope: %s" % [with])


## A bot with a pickup nearby and an enemy down the range, on real frames.
func test_bot_fetches_it_and_gets_a_kill() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Engine.time_scale = 8.0
	Engine.physics_ticks_per_second = 512
	Engine.max_physics_steps_per_frame = 32
	var pad: WeaponPickup = _pad(Vector3(-16, 0, 14))
	pad.set_physics_process(true)
	var bot: Character = spawn(Vector3(-16, 0, 6), 0)
	bot.set_physics_process(true)
	var brain: BotBrain = BotBrain.new()
	brain.difficulty = MatchConfig.Difficulty.HARD
	brain.seed_value = 3
	bot.add_child(brain)
	Game.config.time_limit_sec = 0.0
	Game.start_match()
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain._grab._verdicts[pad.get_instance_id()] = Vector2i(0, 1) # This one does care.
	var grabbed: bool = false
	for i: int in seconds(8.0):
		await get_tree().physics_frame
		grabbed = grabbed or brain.get_state_name() == "grab"
		if not pad.available:
			break
	check(grabbed and _primary(bot).def == SNIPER, "goes and swaps for it")
	check(_dropped().size() == 1 and _dropped()[0].def == SMG, "leaves the machine gun")
	bot.respawn(Transform3D(Basis.IDENTITY, Vector3(16, 0, 18)))
	bot.weapons.take(SNIPER, 4, 8)
	var with: Array[StringName] = []
	var scoped: bool = true
	bot.fired.connect(func(w: WeaponInstance, _s: ShotResult) -> void: scoped = scoped and (w.def != SNIPER or bot.weapons.aim.progress == 1.0))
	var enemy: Character = spawn(Vector3(16, 0, -4), 1)
	enemy.died.connect(func(_k: Character, id: StringName, _h: bool) -> void: with.append(id))
	for i: int in seconds(20.0):
		await get_tree().physics_frame
		if not enemy.alive:
			break
	check(with == [&"sniper"], "kills from a distance with it: %s" % [with])
	check(scoped, "only through the scope")
	enemy.respawn(Transform3D(Basis.IDENTITY, bot.global_position + bot.global_basis * Vector3(0, 0, -5)))
	enemy.health = 10000.0
	var switched: bool = false
	for i: int in seconds(3.0):
		await get_tree().physics_frame
		switched = switched or bot.weapons.current.def != SNIPER
	check(switched, "puts it away up close")
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 64
	Engine.max_physics_steps_per_frame = 8


func test_what_bots_go_for() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.start_match()
	var bot: Character = spawn(Vector3(-16, 0, 6))
	var brain: BotBrain = BotBrain.new()
	bot.add_child(brain)
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain.set_physics_process(false)
	var smg: WeaponPickup = _lay(SMG, 40, 100, Vector3(-16, 0, 9))
	check(not brain._grab._is_better(smg), "no detour with enough rounds")
	bot.weapons.current.reserve = 20
	check(brain._grab._is_better(smg) and brain._grab.score() > 0.0, "low on rounds: goes there")
	bot.weapons.take(SNIPER, 4, 0)
	check(not brain._grab._is_better(smg), "a rifle with rounds is not given up for a machine gun")
	bot.weapons.current.magazine = 0
	check(brain._grab._is_better(smg) and brain._grab.score() > 0.0, "an empty one is")
	brain._grab.think()
	brain.set_physics_process(true)
	bot.set_physics_process(true)
	for i: int in seconds(4.0):
		await get_tree().physics_frame
		if _primary(bot).def == SMG:
			break
	check(_primary(bot).def == SMG and _primary(bot).get_rounds() == 140, "and swapped")


func test_only_one_bot_per_team_goes() -> void:
	await BotSim.wait_for_navigation(get_tree())
	var pad: WeaponPickup = _pad(Vector3(-16, 0, 14))
	var brains: Array[BotBrain] = []
	Game.start_match()
	for i: int in 3:
		var bot: Character = spawn(Vector3(-16 + i * 2, 0, 6), 0 if i < 2 else 1)
		var brain: BotBrain = BotBrain.new()
		bot.add_child(brain)
		brains.append(brain)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for brain: BotBrain in brains:
		brain.set_physics_process(false)
		brain._grab.exit() # One of them may have had its first thought already, and have set out.
		brain._grab._verdicts[pad.get_instance_id()] = Vector2i(0, 1)
	check(brains[0]._grab.score() > 0.0, "the first goes")
	brains[0]._grab.think()
	check(brains[1]._grab.score() == 0.0, "a teammate leaves it to them")
	check(brains[0]._grab.score() > 0.0 and brains[2]._grab.score() > 0.0, "the other team may contest it")
	brains[0]._grab.exit()
	check(brains[1]._grab.score() > 0.0, "free again")


func test_the_arena_has_all_three() -> void:
	level.free()
	level = (load("res://game/maps/arena/arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(level)
	var points: Array[Node] = get_tree().get_nodes_in_group(&"pickup_point")
	# These three by name; tickets add more. Every marker needs a weapon, and every weapon is on its marker.
	var wanted: Dictionary[String, StringName] = {"pickup_01": &"sniper", "pickup_02": &"sniper", "pickup_03": &"hammer", "pickup_05": &"volt_rifle", "pickup_06": &"volt_rifle",
			"pickup_17": &"shotgun", "pickup_18": &"shotgun"}
	var found: Dictionary[String, StringName] = {}
	for pickup: WeaponPickup in WeaponPickup.all:
		check(not pickup.dropped and not found.has(String(pickup.get_parent().name)), "one on each pad: %s" % pickup.get_parent().name)
		found[String(pickup.get_parent().name)] = pickup.def.id
	for spot: String in wanted:
		check(found.get(spot) == wanted[spot], "%s is the %s" % [spot, wanted[spot]])
	for node: Node in points:
		check(found.has(String(node.name)), "%s has a weapon" % node.name)
	check(found.size() == (level as Arena).pickups.size(), "every spot in arena.tscn has its marker on the map: %s" % [found])
	await BotSim.wait_for_navigation(get_tree())
	var map: RID = get_world_3d().navigation_map
	var ways: Dictionary[String, Array] = {}
	# Mirrored pads, one on each side: one team is as near to the first as the other is to the second.
	var pairs: Dictionary[String, String] = {"pickup_05": "pickup_06", "pickup_06": "pickup_05",
			"pickup_13": "pickup_14", "pickup_14": "pickup_13", "pickup_15": "pickup_16", "pickup_16": "pickup_15",
			"pickup_17": "pickup_18", "pickup_18": "pickup_17"}
	for node: Node in points:
		var at: Vector3 = (node as Node3D).global_position
		var ray: Dictionary = get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN, Layers.WORLD))
		check(not ray.is_empty() and (ray.position as Vector3).distance_to(at) < 0.1, "%s is on the floor" % node.name)
		var lengths: Array[float] = []
		for team: int in 2:
			var from: Vector3 = (get_tree().get_nodes_in_group("spawn_team%d" % team)[0] as Node3D).global_position
			var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, at, true)
			check(not path.is_empty() and path[-1].distance_to(at) < 0.7, "%s can be reached by team %d" % [node.name, team])
			var length: float = 0.0
			for i: int in path.size() - 1:
				length += path[i].distance_to(path[i + 1])
			lengths.append(length)
		ways[String(node.name)] = lengths
	for spot: String in ways:
		var other: String = pairs.get(spot, spot)
		check(absf(ways[spot][0] - ways[other][1]) < 4.0, "%s is as far for both teams: %s" % [spot, ways[spot]])


func test_pistol_rounds_are_finite_and_restocked() -> void:
	var c: Character = spawn(SPOT)
	var pistol: WeaponInstance = c.weapons.get_weapon(&"pistol")
	check(not pistol.def.infinite_reserve and pistol.reserve == 60, "60 in reserve, got %d" % pistol.reserve)
	pistol.reserve = 10
	var drop: WeaponPickup = _lay(pistol.def, 15, 60, SPOT)
	_run([c], 2)
	check(pistol.reserve == 60, "walking over a dropped pistol fills the reserve, got %d" % pistol.reserve)
	check(drop.available, "what did not fit stays on the ground")


## Someone who wants to bring two weapons down the range as fast as it goes: ahead until the one on the ground is only just
## in reach, `use` on every single tick. Returns how fast the pair gets ahead, in metres per second.
func _juggle(sprint: bool) -> float:
	var start: Vector3 = Vector3(0, 0, 18)
	var c: Character = spawn(start)
	_lay(SNIPER, 4, 8, start)
	var ticks: int = seconds(4.0)
	for i: int in ticks:
		var gap: float = c.global_position.distance_to(_dropped()[0].global_position)
		# Braking at the edge of the reach, and a step back after running past it.
		var room: float = rules.reach - 0.05 - gap + c.velocity.z * 0.12
		c.intent.move = Vector2(0, 1.0 if rules.retake_delay_sec == 0.0 else clampf(room * 4.0, -1.0, 1.0))
		c.intent.sprint = sprint
		c.intent.use = true
		_run([c], 1)
	var speed: float = (start.z - _dropped()[0].global_position.z) / (ticks * DT)
	check(_dropped().size() == 1, "still a pair")
	c.free()
	for left: WeaponPickup in WeaponPickup.all.duplicate():
		left.free()
	return speed


func test_juggling_two_weapons_is_slow() -> void:
	var walking: float = MOVEMENT.run_speed
	var run: float = _juggle(false)
	var sprint: float = _juggle(true)
	for speed: float in [run, sprint]:
		check(speed > rules.reach / rules.retake_delay_sec * 0.6, "the test does juggle: %.2f m/s" % speed)
		check(speed < walking * 0.5, "%.2f m/s, walking is %.2f" % [speed, walking])
		check(speed <= rules.reach / rules.retake_delay_sec + 0.1, "one reach per wait at most: %.2f m/s" % speed)
	print("      juggling: %.2f m/s running, %.2f sprinting" % [run, sprint])
	rules.retake_delay_sec = 0.0
	run = _juggle(false)
	check(run > walking * 0.9, "without the wait the pair keeps up with the runner: %.2f m/s" % run)


func test_the_one_just_left_has_to_wait() -> void:
	_pad()
	var c: Character = spawn(SPOT)
	_use(c)
	var left: WeaponPickup = _dropped()[0]
	left.set_physics_process(false)
	check(left.is_held_back(c) and WeaponPickup.find_usable(c) == null, "not for the one who left it")
	_use(c)
	check(_primary(c).def == SNIPER and left.available, "E does nothing")
	_run([c], seconds(rules.retake_delay_sec) - 4)
	_use(c)
	check(_primary(c).def == SNIPER and left.available, "nor just before the time is over")
	_run([c], 4)
	check(_primary(c).def == SNIPER, "an early press is not remembered")
	_use(c)
	check(_primary(c).def == SMG, "then it can be taken back")
	check(_dropped().size() == 1 and _dropped()[0].is_held_back(c), "and the rifle has to wait in turn")
	var other: Character = spawn(SPOT)
	check(not _dropped()[0].is_held_back(other) and WeaponPickup.use(other), "someone else takes it at once")
	check(_primary(other).def == SNIPER, "the rifle")
	rules.retake_delay_sec = 0.0
	c.global_position = SPOT + Vector3(8, 0, 0)
	_lay(SNIPER, 4, 8, c.global_position)
	check(WeaponPickup.use(c) and _primary(c).def != SMG and WeaponPickup.use(c) and _primary(c).def == SMG, "0: back and forth without a wait")


func test_another_weapon_can_be_taken_meanwhile() -> void:
	var heavy: WeaponDef = load("res://game/weapons/defs/heavy_pistol.tres") as WeaponDef
	_pad()
	var c: Character = spawn(SPOT)
	_use(c)
	var left: WeaponPickup = _dropped()[0]
	var far: WeaponPickup = _lay(heavy, 5, 5, SPOT + Vector3(0, 0, -rules.reach * 0.8))
	aim(c, left.get_centre())
	step([c], 1)
	check(left.is_held_back(c) and WeaponPickup.find_usable(c) == far, "the other one, even when looking at the one just left")
	_use(c)
	check(c.weapons.get_in_slot(heavy.slot).def == heavy and _primary(c).def == SNIPER, "and E takes it")


func test_weapons_of_the_dead_have_no_wait() -> void:
	var c: Character = spawn(SPOT)
	c.weapons.take(SNIPER, 4, 8)
	c.kill()
	var finder: Character = spawn(SPOT, 1)
	var found: WeaponPickup = WeaponPickup.find_usable(finder)
	check(found != null and found.def == SNIPER, "offered on the tick of the death")
	check(_dropped().all(func(p: WeaponPickup) -> bool: return not p.is_held_back(c) and not p.is_held_back(finder)), "nobody has to wait")
	_use(finder)
	check(_primary(finder).def == SNIPER, "and taken")


## Lying still and dark tells the one who has to wait; for everybody else it looks as always.
func test_the_one_just_left_is_dark_for_who_left_it() -> void:
	_pad()
	var c: Character = spawn(SPOT)
	Game.local_player = c
	_use(c)
	var left: WeaponPickup = _dropped()[0]
	left._process(DT)
	check(not left._halo.visible and left._look.visible and left._age == 0.0, "no glow, no turning, but there")
	Game.local_player = null
	left._process(DT)
	check(left._halo.visible and left._age > 0.0, "as always for others")
	Game.local_player = c
	_run([c], seconds(rules.retake_delay_sec) + 1)
	left._process(DT)
	check(left._halo.visible, "and for them once they can take it")
	Game.local_player = null


## The worst case: a bot that wants the weapon it has only just left, because the new one is empty.
func test_a_bot_does_not_wait_for_the_one_it_just_left() -> void:
	await BotSim.wait_for_navigation(get_tree())
	Game.start_match()
	var spot: Vector3 = Vector3(-16, 0, 6)
	var bot: Character = spawn(spot)
	var brain: BotBrain = BotBrain.new()
	bot.add_child(brain)
	await get_tree().physics_frame
	await get_tree().physics_frame
	brain.set_physics_process(false)
	_lay(SNIPER, 4, 0, spot)
	check(WeaponPickup.use(bot), "swapped")
	var left: WeaponPickup = _dropped()[0]
	left.set_physics_process(false)
	_primary(bot).magazine = 0
	check(brain._grab._is_better(left) and brain._grab.score() == 0.0, "wants it, but has nothing to fetch")
	brain._grab.tick(DT)
	check(not bot.intent.use, "and does not press")
	for i: int in seconds(rules.retake_delay_sec) + 1:
		left.tick(DT)
	check(brain._grab.score() > 0.0, "goes for it once it can have it")
	brain._grab.think()
	brain._grab.tick(DT)
	check(bot.intent.use, "and presses")
