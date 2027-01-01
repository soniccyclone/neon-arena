extends TestBase
## Everything that a match draws has been drawn once behind the loading screen (`WarmUp`), and nothing is left of that. Headless there is no graphics driver, so this looks
## at what would have been drawn, not at how long it takes.

const WEAPON_FOLDER: String = "res://game/weapons/defs"
## Shaders that no match uses would go here, with the reason.
const NOT_IN_A_MATCH: Array[String] = []
const PLAY_SEC: float = 10.0

var app: App


func setup() -> void:
	get_tree().paused = false
	Game.reset_match()
	Game.config = MatchConfig.new()
	app = (load("res://game/match/app.tscn") as PackedScene).instantiate() as App
	add_child(app)
	await get_tree().process_frame


func _finish() -> void:
	app.end_session()
	app.free()
	app = null
	await get_tree().physics_frame
	await get_tree().physics_frame


## What decides which shader the engine makes for a material: the shader, or for a standard material everything but its numbers, colours and pictures.
func _describe(material: Material) -> String:
	if material is ShaderMaterial:
		return (material as ShaderMaterial).shader.resource_path
	var words: PackedStringArray = [material.get_class()]
	for property: Dictionary in material.get_property_list():
		var value: Variant = material.get(property.name)
		if property.type == TYPE_OBJECT and property.hint_string.contains("Texture"):
			value = value != null
		if property.type == TYPE_BOOL or property.hint == PROPERTY_HINT_ENUM or value is bool:
			if property.name != "resource_local_to_scene":
				words.append("%s=%s" % [property.name, value])
	return " ".join(words)


## -> an example of who wears it. Particles count apart: they are drawn with another version of the shader.
func _collect(things: Array, into: Dictionary[String, String]) -> void:
	for thing: GeometryInstance3D in things:
		var mesh: Mesh = null
		if thing is GPUParticles3D:
			mesh = (thing as GPUParticles3D).draw_pass_1
			into["worked out by " + _describe((thing as GPUParticles3D).process_material)] = str(thing.get_path())
		elif thing is MeshInstance3D:
			mesh = (thing as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i: int in mesh.get_surface_count():
			var material: Material = thing.material_override
			if material == null and thing is MeshInstance3D:
				material = (thing as MeshInstance3D).get_active_material(i)
			if material == null:
				material = mesh.surface_get_material(i)
			if material != null:
				into[("particles " if thing is GPUParticles3D else "") + _describe(material)] = str(thing.get_path())


## What `WarmUp.draw_all` draws.
func _get_drawn(session: MatchSession) -> Dictionary[String, String]:
	var samples: Node3D = Node3D.new()
	session.add_child(samples)
	WarmUp.add_samples(samples, session.controller)
	var drawn: Dictionary[String, String] = {}
	_collect(WarmUp.get_things(session), drawn)
	samples.free()
	return drawn


## Not by `WarmUp.get_things`, which could be what is wrong.
func _get_all(session: MatchSession) -> Array[Node]:
	return session.find_children("*", "GeometryInstance3D", true, false) + Fx.find_children("*", "GeometryInstance3D", true, false)


func _find_files(folder: String, ending: String) -> PackedStringArray:
	var found: PackedStringArray = []
	for file: String in DirAccess.get_files_at(folder):
		if file.ends_with(ending):
			found.append(folder.path_join(file))
	for inner: String in DirAccess.get_directories_at(folder):
		found.append_array(_find_files(folder.path_join(inner), ending))
	return found


func test_every_weapon_is_in_the_list() -> void:
	var listed: Array = WarmUp.WEAPONS.map(func(w: WeaponDef) -> String: return w.resource_path)
	var files: PackedStringArray = _find_files(WEAPON_FOLDER, ".tres")
	check(not files.is_empty(), "there are weapons")
	for file: String in files:
		check(listed.has(file), "%s is missing in WarmUp.WEAPONS" % file)
	await _finish()


func test_every_shader_is_drawn() -> void:
	var drawn: Dictionary[String, String] = {}
	for map: StringName in MapList.SCENES:
		app.set_option(&"map", map)
		app.start_match()
		drawn.merge(_get_drawn(app.session))
		app.end_session()
		await get_tree().process_frame
	for file: String in _find_files("res://game", ".gdshader"):
		check(drawn.has(file) or NOT_IN_A_MATCH.has(file), "%s is drawn by WarmUp on one of the maps: if not, add what wears it to WarmUp.add_samples" % file)
	await _finish()


## Whatever turns up while 16 bots play.
func test_nothing_new_while_playing() -> void:
	app.start_match()
	var session: MatchSession = app.session
	session.warmup_left = 0.001
	var drawn: Dictionary[String, String] = _get_drawn(session)
	var later: Dictionary[String, String] = {}
	for i: int in int(PLAY_SEC * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		if i % 16 == 0:
			_collect(_get_all(session), later)
	for i: int in 3: # More than may have happened by themselves.
		var c: Character = Game.characters[i + 1]
		for weapon: WeaponDef in WarmUp.WEAPONS:
			WeaponPickup.make_drop(session, weapon, 1, 0, c.global_position)
			c.weapons.take(weapon, weapon.magazine_size, 0)
			c.weapon_changed.emit(c.weapons.current, null)
			session.player.weapons.take(weapon, weapon.magazine_size, 0)
			for k: int in 8:
				await get_tree().process_frame
			_collect(_get_all(session), later)
	check(later.size() > 8, "something was seen: %d" % later.size())
	for look: String in later:
		check(drawn.has(look), "%s is drawn for the first time while playing: %s" % [later[look], look])
	await _finish()


func test_leaves_everything_as_it_was() -> void:
	app.start_match()
	var session: MatchSession = app.session
	var things: Array[GeometryInstance3D] = WarmUp.get_things(session)
	var places: Array = things.map(func(t: GeometryInstance3D) -> Array: return [t.global_transform, t.visible])
	var nodes: int = session.get_child_count()
	var camera: Camera3D = session.get_viewport().get_camera_3d()
	seed(7)
	var next: int = randi()
	seed(7)
	var tick: int = Engine.get_physics_frames()
	WarmUp.draw_all(session)
	check(randi() == next, "no dice rolled")
	check(Engine.get_physics_frames() == tick, "no tick went by")
	check(things == WarmUp.get_things(session) and session.get_child_count() == nodes, "nothing added, nothing gone")
	check(places == things.map(func(t: GeometryInstance3D) -> Array: return [t.global_transform, t.visible]), "all where and as it was")
	check(session.get_viewport().get_camera_3d() == camera, "the same camera")
	for thing: GeometryInstance3D in things:
		if thing is GPUParticles3D:
			check(not (thing as GPUParticles3D).emitting, "no sparks flying: %s" % thing.get_path())
	await _finish()


func test_can_be_switched_off() -> void:
	app.start_match()
	check(WarmUp.last_ms > 0.0, "took %.1f ms" % WarmUp.last_ms)
	PerfSwitches.turn("draw_ahead", false)
	app.end_session()
	await get_tree().process_frame
	app.start_match()
	check(WarmUp.last_ms == 0.0, "nothing was drawn ahead")
	PerfSwitches.turn("draw_ahead", true)
	await _finish()


## The bots' chart of the ground is begun while the match loads, and is the one that they use.
func test_the_chart_is_begun_while_loading() -> void:
	app.start_match()
	var session: MatchSession = app.session
	var region: NavigationRegion3D = session.level.find_children("*", "NavigationRegion3D", true, false)[0] as NavigationRegion3D
	var ground: BotGround = BotGround.get_begun()
	check(ground.is_ready(true) and ground.get_known_count() > 1000, "it is there")
	session.warmup_left = 0.001
	for i: int in 5:
		await get_tree().physics_frame
	check(BotWorld.acquire().ground == ground, "the bots have that one")
	var known: int = ground.get_known_count()
	ground.survey(region)
	check(ground.get_known_count() == known, "and it is not made twice")
	app.end_session()
	await get_tree().process_frame
	app.start_match()
	check(BotGround.get_begun() != ground, "the next match has its own")
	await _finish()
