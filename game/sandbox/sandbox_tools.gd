class_name SandboxTools
extends Node
## The toolbox behind the sandbox, the console and the recipes: one per MatchSession, as its child. A SandboxSession always has
## one; a normal match gets one with the first cheat (`SandboxTools.of`). Freeing it ends every cheat, order and time change.
## Methods that can fail return an error text, or null with the reason in `last_error`.

signal recipe_applied(recipe: SandboxRecipe)
## One of `SandboxRecipe.OVERLAYS` was switched. `SandboxOverlays` draws them.
signal overlay_changed(flag: StringName, on: bool)

const CROSSHAIR_RANGE: float = 200.0
## A recipe that starts frozen runs this long first, so that everybody stands on the ground in a proper pose.
const SETTLE_TICKS: int = 6

var session: MatchSession
var bots: SandboxBots
var clock: SandboxClock
var log: SandboxLog
var notice: SandboxNotice
var freecam: SandboxFreecam
## Cheats of the player: `god`, `infinite_ammo`, `infinite_stamina`, `noclip`.
var cheats: SandboxCheats
var player_kit: SandboxKit = SandboxKit.new()
var player: Character:
	get: return session.player
var overlays: Dictionary[StringName, bool] = {}
## Where the player returns after dying: "death" (the last safe ground), "start" or a place.
var respawn_at: Variant = "death"
## The recipe set up last.
var recipe: SandboxRecipe
var last_error: String = ""
## Where the recipe puts the player, and how it names that place.
var start: Transform3D
var start_spec: Variant = "start"
## Pickups placed here: {spec, pickup, holder}.
var things: Array[Dictionary] = []

var _footing: Transform3D


## The toolbox of a session; makes one if there is none yet.
static func of(match_session: MatchSession) -> SandboxTools:
	for child: Node in match_session.get_children():
		if child is SandboxTools:
			return child
	var tools: SandboxTools = SandboxTools.new(match_session)
	match_session.add_child(tools)
	return tools


func _init(of_session: MatchSession) -> void:
	session = of_session
	name = "SandboxTools"
	for flag: String in SandboxRecipe.OVERLAYS:
		overlays[StringName(flag)] = false


func _ready() -> void:
	bots = SandboxBots.new(self)
	clock = SandboxClock.new()
	log = SandboxLog.new()
	notice = SandboxNotice.new(session)
	freecam = SandboxFreecam.new(session)
	cheats = SandboxCheats.new(player)
	for node: Node in [cheats, bots, clock, log, notice, freecam, SandboxOverlays.new(self)]:
		add_child(node)
	start = player.global_transform
	start_spec = to_spec(start.origin)
	_footing = start
	player.respawned.connect(player_kit.top_up.bind(player))


func _exit_tree() -> void:
	HealthDrop.mode = HealthDrop.Mode.USUAL
	SandboxHammer.reset()
	SandboxSmg.use_old(false)


func _physics_process(_delta: float) -> void:
	if player.alive and player.is_on_floor() and not cheats.noclip:
		_footing = player.global_transform


# --- Player -------------------------------------------------------------------------------------

func give_weapon(id: StringName) -> String:
	if WeaponDef.find(id) == null:
		return "unknown weapon \"%s\" (%s)" % [id, ", ".join(SandboxKit.get_weapon_ids())]
	player_kit.add(player, id)
	return ""


## `weapons` as in a recipe; [] is the normal loadout. The player starts every life with them.
func set_loadout(weapons: Array, hold: StringName = &"") -> String:
	var error: String = SandboxKit.check_weapons(weapons) if not weapons.is_empty() else ""
	if error.is_empty():
		player_kit.weapons = weapons.duplicate(true)
		player_kit.hold = hold
		player_kit.give_to(player)
	return error


func refill_ammo() -> void:
	cheats.refill_ammo()


func set_health(value: float) -> void:
	player.health = maxf(1.0, value)
	player.health_changed.emit(player.health)


## To a marker, a point or "crosshair". Keeps health, weapons and, for a bare point, the view.
func teleport(place: Variant) -> String:
	var to: Variant = find_place(place)
	if to == null:
		return last_error
	var at: Transform3D = to
	if not (place is String and place != "crosshair"):
		at.basis = Basis(Vector3.UP, player.yaw)
	_put_player(at)
	return ""


## Back to where the recipe starts.
func reset_position() -> void:
	_put_player(start)


func get_respawn_transform(c: Character) -> Transform3D:
	if c != player:
		return bots.get_home(c)
	if respawn_at is String and respawn_at == "death":
		return _footing
	var place: Variant = null if respawn_at is String and respawn_at == "start" else find_place(respawn_at)
	return place if place != null else start


# --- Places and pickups -------------------------------------------------------------------------

## A marker name of the map, [x, y, z], "crosshair" or a Vector3 as a Transform3D, or null.
func find_place(place: Variant) -> Variant:
	last_error = ""
	if place is Vector3:
		return Transform3D(Basis.IDENTITY, place)
	if SandboxRecipe.is_point(place):
		return Transform3D(Basis.IDENTITY, Vector3(place[0], place[1], place[2]))
	if place is String and place == "crosshair":
		return _find_crosshair()
	var markers: Dictionary[String, Node3D] = get_markers()
	if place is String or place is StringName:
		if markers.has(String(place)):
			return Transform3D(Basis(Vector3.UP, markers[String(place)].global_rotation.y), markers[String(place)].global_position)
		if place == "start" and markers.has("spawn_t0_01"): # Maps made for matches.
			return find_place("spawn_t0_01")
	last_error = "no marker \"%s\" on this map (%s)" % [place, ", ".join(markers.keys())]
	return null


func get_markers() -> Dictionary[String, Node3D]:
	var found: Dictionary[String, Node3D] = {}
	for node: Node in session.level.find_children("*", "Marker3D", true, false):
		found[String(node.name)] = node
	for extra: String in ["lighthouse_top", "map_center"]:
		var node: Node3D = session.level.find_child(extra, true, false) as Node3D
		if node != null:
			found[extra] = node
	return found


## `respawn_sec` 0: lies there once, until taken; above: a pad that fills up again. Null if there is no such place.
func place_pickup(weapon: StringName, at: Variant, respawn_sec: float = 0.0) -> WeaponPickup:
	var place: Variant = find_place(at)
	var def: WeaponDef = WeaponDef.find(weapon)
	if place == null or def == null:
		if def == null:
			last_error = "unknown weapon \"%s\"" % weapon
		return null
	var holder: Node3D = Node3D.new()
	holder.position = (place as Transform3D).origin
	session.add_child(holder)
	var pickup: WeaponPickup
	if respawn_sec > 0.0:
		pickup = WeaponPickup.place(holder, def, respawn_sec)
	else:
		pickup = WeaponPickup.new()
		pickup.def = def
		pickup.magazine = def.magazine_size
		pickup.reserve = def.reserve_ammo
		pickup.dropped = true # Without `time_left`: it stays until somebody takes it.
		holder.add_child(pickup)
	var spec: Dictionary = {"weapon": String(weapon), "at": to_spec(holder.position) if at is String and at == "crosshair" else at}
	if at is Vector3:
		spec["at"] = to_spec(at)
	if respawn_sec > 0.0:
		spec["respawn_sec"] = respawn_sec
	things.append({"spec": spec, "pickup": pickup, "holder": holder})
	return pickup


## Health as the dead leave it, until somebody takes it. Null if there is no such place.
func place_health(tier: HealthDrop.Tier, at: Variant) -> HealthDrop:
	var place: Variant = find_place(at)
	return HealthDrop.lay(session, tier, (place as Transform3D).origin, 0.0) if place != null else null


## Also everything that was dropped.
func remove_pickups() -> void:
	HealthDrop.remove_all()
	for thing: Dictionary in things:
		(thing["holder"] as Node).queue_free()
	things.clear()
	for drop: WeaponPickup in WeaponPickup.get_drops():
		drop._remove()


## The eye behind the crosshair: the player's, or the free camera.
func get_look_origin() -> Vector3:
	return freecam.global_position if freecam.active else player.get_eye_position()


func get_look_direction() -> Vector3:
	return -freecam.global_basis.z if freecam.active else player.get_aim_direction()


# --- World --------------------------------------------------------------------------------------

func set_overlay(flag: StringName, on: bool) -> void:
	assert(overlays.has(flag), "unknown overlay")
	if overlays[flag] != on:
		overlays[flag] = on
		overlay_changed.emit(flag, on)


func is_overlay_on(flag: StringName) -> bool:
	return overlays[flag]


static func to_spec(point: Vector3) -> Array:
	return [snappedf(point.x, 0.01), snappedf(point.y, 0.01), snappedf(point.z, 0.01)]


# --- Recipes ------------------------------------------------------------------------------------

## Sets the whole situation up. Only in a SandboxSession. Changes nothing but the map if the recipe has errors, which are returned.
func apply(new_recipe: SandboxRecipe, console: DevConsole = null) -> PackedStringArray:
	var sandbox: SandboxSession = session as SandboxSession
	if sandbox == null:
		return ["a recipe needs the sandbox, not a match"]
	var errors: PackedStringArray = new_recipe.errors.duplicate()
	if errors.is_empty():
		_clear()
		sandbox.set_map(new_recipe.get_map())
		errors = SandboxSnapshot.check_places(self, new_recipe)
	if errors.is_empty():
		recipe = new_recipe
		_set_up_player(new_recipe)
		for spec: Dictionary in new_recipe.get_list("bots"):
			bots.spawn(spec)
		for spec: Dictionary in new_recipe.get_list("pickups"):
			place_pickup(StringName(spec["weapon"]), spec["at"], spec.get("respawn_sec", 0.0))
		_set_up_world(new_recipe)
		errors = _run_commands(new_recipe, console)
		log.clear()
	_announce(new_recipe, errors)
	if errors.is_empty():
		recipe_applied.emit(new_recipe)
	return errors


## The present situation as a recipe: the player where they stand with what they carry, the bots at their spots.
func to_recipe(id: String = "", title: String = "", notes: Array = []) -> SandboxRecipe:
	return SandboxSnapshot.take(self, id, title, notes)


func _clear() -> void:
	bots.remove_all()
	remove_pickups()
	HealthDrop.mode = HealthDrop.Mode.USUAL
	SandboxHammer.reset()
	SandboxSmg.use_old(false)
	freecam.active = false
	clock.frozen = false
	clock.time_scale = 1.0
	cheats.god = false
	cheats.infinite_ammo = false
	cheats.infinite_stamina = false
	cheats.noclip = false
	for flag: StringName in overlays:
		set_overlay(flag, false)


func _set_up_player(r: SandboxRecipe) -> void:
	var spec: Dictionary = r.get_section("player")
	start_spec = spec.get("at", "start")
	start = find_place(start_spec)
	if spec.has("yaw"):
		start.basis = Basis(Vector3.UP, deg_to_rad(spec["yaw"]))
	_footing = start
	player.team = SandboxRecipe.TEAMS.find(spec.get("team", "cyan"))
	player.avatar_id = StringName(spec.get("avatar", "male"))
	player_kit.weapons = (spec.get("weapons", []) as Array).duplicate(true)
	player_kit.hold = StringName(spec.get("hold", ""))
	player_kit.health = spec.get("health", Character.MAX_HEALTH)
	player.respawn(start)
	player_kit.give_to(player)
	var on: Dictionary = r.get_section("cheats")
	for cheat: String in on:
		cheats.set(cheat, on[cheat])


func _set_up_world(r: SandboxRecipe) -> void:
	var world: Dictionary = r.get_section("world")
	respawn_at = world.get("respawn", "death")
	Game.config.respawn_delay_sec = maxf(0.0, world.get("respawn_delay_sec", 0.0))
	clock.time_scale = world.get("time_scale", 1.0)
	if world.get("paused", false):
		clock.step(SETTLE_TICKS)
	for flag: String in r.get_section("overlays"):
		set_overlay(StringName(flag), r.get_section("overlays")[flag])


func _run_commands(r: SandboxRecipe, console: DevConsole) -> PackedStringArray:
	var errors: PackedStringArray = []
	if r.get_commands().is_empty():
		return errors
	var runner: DevConsole = console if console != null else DevConsole.new()
	var before: MatchSession = runner.session
	runner.session = session
	runner.in_recipe = true
	for i: int in r.get_commands().size():
		var result: DevConsole.Result = runner.execute(r.get_commands()[i])
		if not result.ok:
			errors.append(r.describe_error("commands[%d]" % i, result.text))
	runner.in_recipe = false
	runner.session = before
	if console == null:
		runner.free()
	return errors


func _announce(r: SandboxRecipe, errors: PackedStringArray) -> void:
	for error: String in errors:
		printerr("Sandbox: " + error)
	if not errors.is_empty():
		notice.display("RECIPE PROBLEM", errors, true)
		return
	if r.id.is_empty() and r.get_notes().is_empty():
		return
	print(InputDevice.fill_keys("\n  ".join(PackedStringArray(["Sandbox: %s (%s)" % [r.get_title(), r.id]]) + r.get_notes())))
	notice.display(r.get_title(), r.get_notes())


func _put_player(at: Transform3D) -> void:
	player.global_position = at.origin
	player.velocity = Vector3.ZERO
	player._motor.reset()
	player.reset_physics_interpolation()
	_footing = at
	session.controller.set_view(Vector2(at.basis.get_euler().y, session.controller.get_view().y))
	player.yaw = at.basis.get_euler().y
	player.rotation.y = player.yaw


## The ground at, or below, the point of the level the player looks at.
func _find_crosshair() -> Variant:
	var eye: Vector3 = get_look_origin()
	var hit: Dictionary = Hitscan.cast_world(player, eye, eye + get_look_direction() * CROSSHAIR_RANGE)
	if not hit.is_empty() and (hit.normal as Vector3).y < 0.7: # A wall: just in front of it.
		var front: Vector3 = hit.position + hit.normal * 0.5
		hit = Hitscan.cast_world(player, front, front + Vector3.DOWN * CROSSHAIR_RANGE)
	if hit.is_empty():
		last_error = "no ground under the crosshair"
		return null
	return Transform3D(Basis(Vector3.UP, player.yaw), hit.position)
