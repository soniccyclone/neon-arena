extends Node3D
## Writes what the animation tree makes of a sprint, frame by frame, for `scenes/sprint_strip.py` in the Blender repo to draw: this machine
## has no window to look at. Also prints how far the foot on the ground slides.
##   tools/heavy.sh godot --headless --path . tools/pose_dump.tscn -- --out=/some/file.json

const FPS: float = 60.0
## name, avatar, weapon, look pitch, what happens: seconds -> what
const TAKES: Array[Array] = [
	["cycle_smg", &"male", &"smg", 0.0, {}],
	["cycle_smg_f", &"female", &"smg", 0.0, {}],
	["cycle_pistol", &"male", &"pistol", 0.0, {}],
	["cycle_katana", &"male", &"katana", 0.0, {}],
	["cycle_hammer", &"male", &"hammer", 0.0, {}],
	["cycle_sniper", &"male", &"sniper", 0.0, {}],
	["cycle_volt", &"female", &"volt_rifle", 0.0, {}],
	["cycle_heavy", &"male", &"heavy_pistol", 0.0, {}],
	["cycle_sniper_f", &"female", &"sniper", 0.0, {}],
	["cycle_katana_f", &"female", &"katana", 0.0, {}],
	["cycle_hammer_f", &"female", &"hammer", 0.0, {}],
	["before", &"male", &"smg", 0.0, {0.0: "no_clip"}],
	["run_smg", &"male", &"smg", 0.0, {0.0: "run"}],
	["start_smg", &"male", &"smg", 0.0, {0.0: "run", 1.0: "sprint"}],
	["stop_smg", &"male", &"smg", 0.0, {1.0: "run"}],
	["fire_smg", &"male", &"smg", 0.0, {1.0: "fire"}],
	["reload_smg", &"male", &"smg", 0.0, {0.9: "reload"}],
	["diagonal_smg", &"male", &"smg", 0.0, {0.0: "diagonal"}],
	["look_up", &"male", &"smg", 0.5, {}],
]


func _ready() -> void:
	var takes: Array[Dictionary] = []
	for take: Array in TAKES:
		takes.append(await _take(take))
	var file: FileAccess = FileAccess.open(CmdArgs.extra.get("out", "user://poses.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(takes))
	file.close()
	get_tree().quit()


func _take(take: Array) -> Dictionary:
	var c: Character = (load("res://game/character/character.tscn") as PackedScene).instantiate() as Character
	c.avatar_id = take[1]
	add_child(c)
	c.set_physics_process(false)
	await get_tree().process_frame
	c.respawn(Transform3D.IDENTITY)
	c.weapons.take(WeaponDef.find(take[2]), 5, 5)
	c.weapons.equip(take[2])
	c.pitch = take[3]
	var v: AvatarVisual = c.visual as AvatarVisual
	v.set_process(false)
	v.animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	v.skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	c.puppet = CharacterPuppet.new(c, null, 0.0) # Which is on the ground if it says so.
	c.sprinting = true
	c.velocity = Vector3(0, 0, -c.tuning.sprint_speed)
	# Only then do the bones have what the modifiers (aim, stride) add; afterwards they are put back.
	var seen: Array[Dictionary] = [{}]
	v.skeleton.skeleton_updated.connect(func() -> void: seen[0] = _pose(v))
	var events: Dictionary = take[4].duplicate()
	var frames: Array = []
	var slides: PackedFloat32Array = []
	var last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i: int in 90:
		for at: float in events.keys():
			if i / FPS >= at:
				_do(c, events[at])
				events.erase(at)
		v._update_state(1.0 / FPS)
		v.animation_tree.advance(1.0 / FPS)
		v.skeleton.advance(1.0 / FPS)
		await get_tree().process_frame
		for side: int in 2:
			var ball: Array = seen[0].bones[["ball_l", "ball_r"][side]]
			var at: Vector3 = Vector3(ball[3], ball[7], ball[11])
			if i > 30 and at.y < 0.05 and last[side].y < 0.05:
				slides.append(((at - last[side]) * FPS + c.velocity).length())
			last[side] = at
		if i >= 50:
			frames.append(seen[0])
	var sum: float = 0.0
	for s: float in slides:
		sum += s
	print("%-14s foot on the ground in %d frames, slides at %.2f m/s on average" % [take[0], slides.size(), sum / maxf(1.0, slides.size())])
	var result: Dictionary = {"name": take[0], "avatar": take[1], "weapon": take[2], "frames": frames}
	c.free()
	return result


func _do(c: Character, what: String) -> void:
	match what:
		"run":
			c.sprinting = false
			c.velocity = Vector3(0, 0, -c.tuning.run_speed)
		"sprint":
			c.sprinting = true
			c.velocity = Vector3(0, 0, -c.tuning.sprint_speed)
		"no_clip": c.visual._sprint.rate = 0.0 # The run cycle played faster, as it was before ticket #73.
		"diagonal": c.velocity = Vector3(1, 0, -1).normalized() * c.tuning.sprint_speed
		"fire": c.visual._on_fired(c.weapons.current, null)
		"reload": c.visual._on_reload_started(c.weapons.current)


func _pose(v: AvatarVisual) -> Dictionary:
	var bones: Dictionary = {}
	for i: int in v.skeleton.get_bone_count():
		bones[v.skeleton.get_bone_name(i)] = _list(v.model.transform * v.skeleton.get_bone_global_pose(i))
	# Computed by hand: the attachment of the weapon follows only with the next frame.
	var hand: Transform3D = v.model.transform * v.skeleton.get_bone_global_pose(v.skeleton.find_bone("weapon_r"))
	return {"bones": bones, "weapon": _list(hand * v.weapon_model.transform * (v.weapon_model.get_child(0) as Node3D).transform)}


func _list(t: Transform3D) -> Array:
	return [t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
			t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z]
