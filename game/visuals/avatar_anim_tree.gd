class_name AvatarAnimTree
extends RefCounted
## Prepares the avatar clips and builds the layered AnimationTree (see docs/ARCHITECTURE.md).
##   gait (directional <-> sprint)                 = what `stand` moves with, one time scale for both so that they stay in step
##   stand (idle <-> gait) -> crouch -> slide -> air  = lower/full body
##   hold pose -> fire / swing / reload one-shots  = upper body, bone filtered over the above
##   roll (dodge)                                  = full body over both, position set by `seek_roll`
##   the swings once more                          = arms only over that, so that a cut shows in a roll
##   alive / death_back / death_forward            = final switch

const LOOPS: Array[String] = ["idle", "run", "sprint", "sprint_rifle", "sprint_melee", "sprint_hammer", "run_back",
	"strafe_left", "strafe_right", "crouch_idle", "crouch_walk", "slide", "jump", "hold_rifle", "hold_pistol", "hold_melee", "hold_hammer"]
const UPPER: Array[String] = ["hold_rifle", "hold_pistol", "hold_melee", "fire_rifle", "fire_pistol",
	"melee_swing", "hold_hammer", "hammer_swing", "reload"]
const LEGS: Array[String] = ["root", "pelvis", "thigh", "calf", "foot", "ball"]
const HOLDS: Array[String] = ["rifle", "pistol", "melee", "hammer"]
## The sprint clip for each hold (`WeaponDef.get_hold_pose`): pumping arms, or both hands on the weapon. The legs are the same in all.
const SPRINTS: Dictionary[String, String] = {"rifle": "sprint_rifle", "pistol": "sprint", "melee": "sprint_melee", "hammer": "sprint_hammer"}
## From one of them to another, for a change of weapons in a sprint.
const CARRY_XFADE_SEC: float = 0.15
const ONE_SHOTS: Array[String] = ["fire_rifle", "fire_pistol", "melee_swing", "hammer_swing", "reload"]
## A second one-shot of each swing above the roll, called `<clip>_arms`. Fired together with the first; with no roll it changes nothing.
const SWINGS: Array[String] = ["melee_swing", "hammer_swing"]
const OVER_ROLL: String = "_arms"
const TORSO: Array[String] = ["spine", "neck", "head"]


## Shows `share` (0..1) of the roll clip on the next frame.
static func seek_roll(tree: AnimationTree, player: AnimationPlayer, share: float) -> void:
	tree[&"parameters/seek_roll/seek_request"] = share * player.get_animation("roll").length


## Puts the sprint clip for `hold` at the step the run cycle is at: all are equally long, begin with the left foot coming down and go on together.
static func start_sprint(tree: AnimationTree, hold: String, xfade_sec: float) -> void:
	((tree.tree_root as AnimationNodeBlendTree).get_node(&"carry") as AnimationNodeTransition).xfade_time = xfade_sec
	tree[&"parameters/carry/transition_request"] = hold
	tree[&"parameters/seek_sprint/seek_request"] = tree[&"parameters/directions/run/current_position"]
	tree.advance(0.0)


## Sets loop flags and removes leg tracks from the upper-body clips. Safe to call repeatedly.
static func prepare(player: AnimationPlayer) -> void:
	for n: String in LOOPS:
		player.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	for n: String in UPPER:
		var animation: Animation = player.get_animation(n)
		for i: int in range(animation.get_track_count() - 1, -1, -1):
			var bone: String = animation.track_get_path(i).get_concatenated_subnames()
			if LEGS.any(func(p: String) -> bool: return bone.begins_with(p)):
				animation.remove_track(i)


## An AnimationTree for `player`; add it as a sibling of the player.
static func build(player: AnimationPlayer) -> AnimationTree:
	var graph: AnimationNodeBlendTree = AnimationNodeBlendTree.new()

	var directions: AnimationNodeBlendSpace2D = AnimationNodeBlendSpace2D.new()
	directions.add_blend_point(_clip("run"), Vector2(0, 1), -1, &"run")
	directions.add_blend_point(_clip("strafe_right"), Vector2(1, 0), -1, &"strafe_right")
	directions.add_blend_point(_clip("run_back"), Vector2(0, -1), -1, &"run_back")
	directions.add_blend_point(_clip("strafe_left"), Vector2(-1, 0), -1, &"strafe_left")
	_add(graph, "idle", _clip("idle"))
	_add(graph, "directions", directions)
	var carry: AnimationNodeTransition = AnimationNodeTransition.new()
	var carry_inputs: Array[String] = []
	for n: String in HOLDS:
		_add(graph, "clip_" + SPRINTS[n], _clip(SPRINTS[n]))
		carry.add_input(n)
		carry_inputs.append("clip_" + SPRINTS[n])
	_add(graph, "carry", carry, carry_inputs)
	_add(graph, "seek_sprint", AnimationNodeTimeSeek.new(), ["carry"])
	_add(graph, "gait", AnimationNodeBlend2.new(), ["directions", "seek_sprint"])
	_add(graph, "move_speed", AnimationNodeTimeScale.new(), ["gait"])
	_add(graph, "stand", AnimationNodeBlend2.new(), ["idle", "move_speed"])
	_add(graph, "crouch_idle", _clip("crouch_idle"))
	_add(graph, "crouch_walk", _clip("crouch_walk"))
	_add(graph, "crouch_speed", AnimationNodeTimeScale.new(), ["crouch_walk"])
	_add(graph, "crouch", AnimationNodeBlend2.new(), ["crouch_idle", "crouch_speed"])
	_add(graph, "stance", AnimationNodeBlend2.new(), ["stand", "crouch"])
	_add(graph, "clip_slide", _clip("slide"))
	_add(graph, "slide", AnimationNodeBlend2.new(), ["stance", "clip_slide"])
	_add(graph, "jump", _clip("jump"))
	_add(graph, "air", AnimationNodeBlend2.new(), ["slide", "jump"])

	var hold: AnimationNodeTransition = AnimationNodeTransition.new()
	hold.xfade_time = 0.15
	var hold_inputs: Array[String] = []
	for n: String in HOLDS:
		_add(graph, "hold_" + n, _clip("hold_" + n))
		hold.add_input(n)
		hold_inputs.append("hold_" + n)
	_add(graph, "hold", hold, hold_inputs)
	var below: String = "hold"
	for n: String in ONE_SHOTS:
		_add_one_shot(graph, n, n, below)
		below = n

	var upper: AnimationNodeBlend2 = AnimationNodeBlend2.new()
	upper.filter_enabled = true
	var rifle: Animation = player.get_animation("hold_rifle")
	for i: int in rifle.get_track_count():
		upper.set_filter_path(rifle.track_get_path(i), true)
	_add(graph, "upper", upper, ["air", below])

	_add(graph, "clip_roll", _clip("roll"))
	_add(graph, "seek_roll", AnimationNodeTimeSeek.new(), ["clip_roll"])
	_add(graph, "roll", AnimationNodeBlend2.new(), ["upper", "seek_roll"])
	below = "roll"
	for n: String in SWINGS:
		var arms: AnimationNodeOneShot = _add_one_shot(graph, n + OVER_ROLL, n, below)
		below = n + OVER_ROLL
		arms.filter_enabled = true
		for i: int in rifle.get_track_count():
			var bone: String = rifle.track_get_path(i).get_concatenated_subnames()
			if not TORSO.any(func(p: String) -> bool: return bone.begins_with(p)):
				arms.set_filter_path(rifle.track_get_path(i), true)

	var life: AnimationNodeTransition = AnimationNodeTransition.new()
	life.xfade_time = 0.12
	for n: String in ["alive", "death_back", "death_forward"]:
		life.add_input(n)
	_add(graph, "death_back", _clip("death_back"))
	_add(graph, "death_forward", _clip("death_forward"))
	_add(graph, "life", life, [below, "death_back", "death_forward"])
	graph.connect_node("output", 0, "life")

	var tree: AnimationTree = AnimationTree.new()
	tree.tree_root = graph
	tree.root_node = player.root_node
	# A Blend2 starts at 0, which would leave out the holds and freeze every one-shot on top of them.
	tree[&"parameters/upper/blend_amount"] = 1.0
	return tree


static func _clip(animation: String) -> AnimationNodeAnimation:
	var node: AnimationNodeAnimation = AnimationNodeAnimation.new()
	node.animation = animation
	return node


## A one-shot of `clip` called `name` over the node `below`, with its own `speed_<name>`.
static func _add_one_shot(graph: AnimationNodeBlendTree, name: String, clip: String, below: String) -> AnimationNodeOneShot:
	_add(graph, "clip_" + name, _clip(clip))
	_add(graph, "speed_" + name, AnimationNodeTimeScale.new(), ["clip_" + name])
	var shot: AnimationNodeOneShot = AnimationNodeOneShot.new()
	shot.fadein_time = 0.1 if clip == "reload" else 0.02
	shot.fadeout_time = 0.15 if clip == "reload" else 0.05
	_add(graph, name, shot, [below, "speed_" + name])
	return shot


static func _add(graph: AnimationNodeBlendTree, name: String, node: AnimationNode, inputs: Array = []) -> void:
	graph.add_node(name, node)
	for i: int in inputs.size():
		graph.connect_node(name, i, inputs[i])
