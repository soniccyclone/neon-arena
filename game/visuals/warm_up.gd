class_name WarmUp
extends RefCounted
## Draws everything that a match can show once, while the loading screen is still up. The Compatibility renderer gets a shader ready (from its cache on the
## disk, or by compiling it) when something is first drawn with it, in the middle of that frame, and the graphics driver does its own share then too. Without
## this the first shot, the first lightning and so on each cost a long frame.
##
## Nobody sees it: `RenderingServer.force_draw(false)` draws a whole picture, waits until the graphics card is done with it, and does not put it on the screen.
## No tick and no frame of the game goes by meanwhile. It has to be the real picture of the game and not one on the side, because a shader has versions: for
## the fog of the map, its lights, how the picture is toned.
##
## What is drawn: all that is in the tree, hidden or not (the map, everybody, the pools of `Fx`), and `add_samples` for what comes only later. A new weapon
## goes into WEAPONS; a new effect that is not in a pool of `Fx` into `add_samples`. `tests/test_warm_up.gd` fails if one is missing.

## Also keeps them loaded.
const WEAPONS: Array[WeaponDef] = [
	preload("res://game/weapons/defs/smg.tres"), preload("res://game/weapons/defs/sniper.tres"), preload("res://game/weapons/defs/volt_rifle.tres"),
	preload("res://game/weapons/defs/shotgun.tres"), preload("res://game/weapons/defs/pistol.tres"), preload("res://game/weapons/defs/heavy_pistol.tres"),
	preload("res://game/weapons/defs/katana.tres"), preload("res://game/weapons/defs/hammer.tres"),
]
## Particles that are switched on in one picture are worked out in the next, and drawn with that.
const PICTURES: int = 3
## Seconds that each picture moves particles and shaders on. Particles take steps of a thirtieth.
const STEP_SEC: float = 0.04
## Everything is shrunk and laid out in rows and columns this far in front of a camera of its own, high above the map.
const PLACE: Vector3 = Vector3(0, 500, 0)
const DISTANCE: float = 5.0
const FOV: float = 60.0

## How long it took for this match, for the performance report. 0: switched off.
static var last_ms: float = 0.0


static func draw_all(session: MatchSession) -> void:
	last_ms = 0.0
	if not PerfSwitches.draw_ahead:
		return
	var began: int = Time.get_ticks_usec()
	var samples: Node3D = Node3D.new()
	session.add_child(samples)
	add_samples(samples, session.controller)
	var things: Array[GeometryInstance3D] = get_things(session)
	_lay_out(things)
	var particles: Array[RID] = []
	for thing: GeometryInstance3D in things:
		if thing is GPUParticles3D:
			particles.append(thing.get_base())
	# Not with `restart()`, which rolls the dice and tells the node.
	for one: RID in particles:
		RenderingServer.particles_restart(one)
		RenderingServer.particles_set_emitting(one, true)
	_draw(session.get_viewport())
	for one: RID in particles:
		RenderingServer.particles_set_emitting(one, false)
		RenderingServer.particles_restart(one)
	samples.free()
	_put_back(things)
	last_ms = (Time.get_ticks_usec() - began) / 1000.0


## Everything with a shape that is in the tree for this match, hidden or not.
static func get_things(session: MatchSession) -> Array[GeometryInstance3D]:
	var things: Array[GeometryInstance3D] = []
	for root: Node in [session, Fx]:
		things.append_array(root.find_children("*", "GeometryInstance3D", true, false))
	return things


## What is made only during the match. Its materials are shared (`CheapMaterials`), so they are made here, once.
static func add_samples(to: Node3D, controller: PlayerController) -> void:
	for weapon: WeaponDef in WEAPONS:
		_add_weapon(to, weapon, WeaponPickup.TUNING.color)
		_add_weapon(to, weapon, Game.team_color(controller.character.team), false, controller.tuning)
		for team: int in Game.TEAM_COUNT:
			_add_weapon(to, weapon, Game.team_color(team), true)
	for avatar: PackedScene in AvatarVisual.MODELS.values():
		for team: int in Game.TEAM_COUNT:
			var model: Node3D = avatar.instantiate() as Node3D
			to.add_child(model)
			CheapMaterials.apply_lit(model, Game.team_color(team), true)
	for tier: HealthDrop.Tier in HealthDrop.Tier.values():
		to.add_child(HealthDrop.make_cross(tier))
	to.add_child(Fx.make_halo(1.0, WeaponPickup.TUNING.color))


static func _add_weapon(to: Node3D, weapon: WeaponDef, color: Color, figure: bool = false, view: ViewTuning = null) -> void:
	var model: Node3D = weapon.instantiate_model()
	to.add_child(model)
	CheapMaterials.apply_lit(model, color, figure, view)
	CellRack.of(model, weapon, CheapMaterials.glow_color(color)) # Makes the material of a spent cell.


## Only the renderer is told; the nodes stay where and as they are.
static func _lay_out(things: Array[GeometryInstance3D]) -> void:
	var columns: int = ceili(sqrt(things.size()))
	var room: float = 1.8 * DISTANCE * tan(deg_to_rad(FOV * 0.5)) / columns
	for i: int in things.size():
		var box: AABB = things[i].get_aabb()
		if things[i].custom_aabb.has_volume():
			box = things[i].custom_aabb
		var size: float = 0.5 * room / maxf(0.01, box.size.length())
		@warning_ignore("integer_division")
		var cell: Vector2 = Vector2(i % columns, i / columns) - Vector2.ONE * (columns - 1) * 0.5
		var at: Vector3 = PLACE + Vector3(cell.x * room, cell.y * room, -DISTANCE)
		RenderingServer.instance_set_transform(things[i].get_instance(), Transform3D(Basis.from_scale(Vector3.ONE * size), at - box.get_center() * size))
		RenderingServer.instance_set_visible(things[i].get_instance(), true)


static func _put_back(things: Array[GeometryInstance3D]) -> void:
	for thing: Variant in things:
		if is_instance_valid(thing): # The samples are gone.
			RenderingServer.instance_set_transform(thing.get_instance(), thing.global_transform)
			RenderingServer.instance_set_visible(thing.get_instance(), thing.is_visible_in_tree())


static func _draw(viewport: Viewport) -> void:
	var camera: RID = RenderingServer.camera_create()
	RenderingServer.camera_set_perspective(camera, FOV, 0.05, 100.0)
	RenderingServer.camera_set_transform(camera, Transform3D(Basis.IDENTITY, PLACE))
	RenderingServer.viewport_attach_camera(viewport.get_viewport_rid(), camera)
	var flat: RID = _make_flat(viewport)
	for i: int in PICTURES:
		RenderingServer.force_draw(false, STEP_SEC)
	RenderingServer.free_rid(flat)
	var own: Camera3D = viewport.get_camera_3d()
	RenderingServer.viewport_attach_camera(viewport.get_viewport_rid(), own.get_camera_rid() if own != null else RID())
	RenderingServer.free_rid(camera)


## One of each kind of drawing that the HUD does: they have versions of their shader too.
static func _make_flat(viewport: Viewport) -> RID:
	var item: RID = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(item, viewport.find_world_2d().canvas)
	var corners: PackedVector2Array = [Vector2.ZERO, Vector2(8, 0), Vector2(8, 8)]
	RenderingServer.canvas_item_add_rect(item, Rect2(0, 0, 8, 8), Color.WHITE)
	RenderingServer.canvas_item_add_line(item, corners[0], corners[2], Color.WHITE, 2.0)
	RenderingServer.canvas_item_add_line(item, corners[0], corners[2], Color.WHITE, 2.0, true)
	RenderingServer.canvas_item_add_polyline(item, corners, [Color.WHITE], 2.0, true)
	RenderingServer.canvas_item_add_polygon(item, corners, [Color.WHITE])
	RenderingServer.canvas_item_add_circle(item, corners[2], 4.0, Color.WHITE)
	return item
