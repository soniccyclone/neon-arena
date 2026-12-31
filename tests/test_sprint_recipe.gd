extends SandboxTestBase
## The recipe to judge the sprint by: bots that run through their own motor and brain, in a running game.


func test_its_bots_sprint_and_the_jogger_does_not() -> void:
	PerfSwitches.turn("pose_only_seen", false)
	var tools: SandboxTools = await _open_recipe(SandboxRecipe.load_id("sprint_animation"))
	var legs: Dictionary[String, float] = {"Smg": 0.0, "Katana": 0.0, "Hammer": 0.0, "Pistol": 0.0, "Towards you": 0.0, "Jogger": 0.0}
	for i: int in 100:
		await _ticks(1)
		for who: String in legs:
			var bot: Character = tools.bots.find(who)
			legs[who] = maxf(legs[who], (bot.visual as AvatarVisual).animation_tree["parameters/gait/blend_amount"])
	for who: String in legs:
		if who == "Jogger":
			check(legs[who] == 0.0, "the jogger runs as ever")
		else:
			check(legs[who] > 0.8, "%s sprints: %.2f" % [who, legs[who]])
	var carried: Dictionary[String, String] = {"Smg": "rifle", "Katana": "melee", "Hammer": "hammer", "Pistol": "pistol"}
	for who: String in carried:
		var tree: AnimationTree = (tools.bots.find(who).visual as AvatarVisual).animation_tree
		check(tree[&"parameters/carry/current_state"] == carried[who], "%s carries it as %s" % [who, tree[&"parameters/carry/current_state"]])
	PerfSwitches.turn("pose_only_seen", true)
	await _close()
