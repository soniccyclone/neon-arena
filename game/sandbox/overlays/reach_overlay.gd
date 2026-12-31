extends Node3D
## On the ground: how far and how wide the melee weapon in the player's hand cuts (measured to the nearest side of a body), where its
## shockwave would spread, and for a moment where the last shockwave of anybody really did. The meshes change only with the weapon.

const REACH_COLOR: Color = Color(1.0, 0.75, 0.2, 0.9)
const WAVE_COLOR: Color = Color(0.3, 0.95, 1.0, 0.8)
const LAST_COLOR: Color = Color(1.0, 0.3, 0.25, 1.0)
const WIDTH: float = 0.045
const LIFT: float = 0.03
const LAST_SEC: float = 3.0
const CROSS: float = 0.25

var reach: MeshInstance3D = SandboxOverlays.make_instance(null, SandboxOverlays.make_material(REACH_COLOR, false))
var wave: MeshInstance3D = SandboxOverlays.make_instance(null, SandboxOverlays.make_material(WAVE_COLOR, false))
var last: MeshInstance3D = SandboxOverlays.make_instance(null, SandboxOverlays.make_material(LAST_COLOR, false))

var _tools: SandboxTools
var _def: WeaponDef
## Of the meshes: the console can change it (`hammer arc`).
var _arc: float = 0.0
var _last_left: float = 0.0


func _init(of: SandboxTools) -> void:
	_tools = of
	for node: MeshInstance3D in [reach, wave, last]:
		node.visible = false
		add_child(node)
	of.log.shockwave_recorded.connect(_on_shockwave)


func _process(delta: float) -> void:
	_show_last(delta)
	var player: Character = _tools.player
	var weapon: WeaponInstance = player.weapons.current
	var melee: bool = player.alive and weapon != null and weapon.def.kind == WeaponDef.Kind.MELEE
	reach.visible = melee
	wave.visible = melee and weapon.def.shockwave_radius > 0.0
	if not melee:
		return
	if weapon.def != _def or weapon.def.melee_arc_deg != _arc:
		_def = weapon.def
		_arc = _def.melee_arc_deg
		_make_meshes()
	var feet: Vector3 = player.get_global_transform_interpolated().origin
	reach.global_transform = Transform3D(Basis(Vector3.UP, _tools.session.controller.get_view().x), feet + Vector3.UP * LIFT)
	if wave.visible:
		wave.global_position = player.weapons._get_smash_point(_def) + Vector3.UP * LIFT


func _make_meshes() -> void:
	var half: float = deg_to_rad(_def.melee_arc_deg) * 0.5
	var edge: PackedVector3Array = SandboxOverlays.make_arc(_def.melee_range, -half, half, 24)
	var outline: PackedVector3Array = [edge[0] * 0.2]
	outline.append_array(edge)
	outline.append(edge[-1] * 0.2)
	reach.mesh = SandboxOverlays.make_stripes([outline], WIDTH)
	if _def.shockwave_radius > 0.0:
		wave.mesh = SandboxOverlays.make_stripes([SandboxOverlays.make_arc(_def.shockwave_radius, 0.0, TAU, 64)], WIDTH)


func _on_shockwave(event: Dictionary) -> void:
	var radius: float = event["radius"]
	last.mesh = SandboxOverlays.make_stripes([SandboxOverlays.make_arc(radius, 0.0, TAU, 64), # and a small cross at the centre
			PackedVector3Array([Vector3.LEFT * CROSS, Vector3.RIGHT * CROSS]), PackedVector3Array([Vector3.FORWARD * CROSS, Vector3.BACK * CROSS])], WIDTH * 1.5)
	last.global_position = event["centre"] + Vector3.UP * LIFT * 2.0
	_last_left = LAST_SEC
	last.visible = true


## Stands still with a frozen game.
func _show_last(delta: float) -> void:
	if not last.visible:
		return
	if not get_tree().paused:
		_last_left -= delta
	last.visible = _last_left > 0.0
	(last.material_override as StandardMaterial3D).albedo_color.a = clampf(_last_left, 0.0, 1.0)
