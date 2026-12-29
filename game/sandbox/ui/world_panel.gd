class_name WorldPanel
extends DevPanel
## Time, overlays, respawns, map.

const SPEEDS: Array[float] = [0.1, 0.25, 0.5, 1.0, 2.0]
const STEPS: Array[int] = [1, 8, 64]
const DELAYS: Array[float] = [0.0, 1.5, 3.0, 5.0]


func _build() -> void:
	heading("TIME")
	slider(row(), "timescale", 0.05, 2.0, 0.05, "x %.2f")
	var speeds: HFlowContainer = row()
	for speed: float in SPEEDS:
		button(speeds, "x " + str(speed), "timescale " + str(speed))
	var frozen: HFlowContainer = row()
	toggle(frozen, "PAUSE", "pause")
	for ticks: int in STEPS:
		button(frozen, "STEP %d" % ticks, "step %d" % ticks)
	toggle(frozen, "FREE CAMERA", "freecam")
	heading("SHOW")
	var overlays: HFlowContainer = row()
	for overlay: String in words_of("show").call():
		toggle(overlays, overlay.to_upper(), "show", overlay)
	button(overlays, "RESET DAMAGE COUNT", "damage_reset")
	heading("YOU RETURN AT")
	var respawn: HFlowContainer = row()
	var at: WordChoice = choice(respawn, words_of("respawn_at"), 170.0)
	at.chosen.connect(func(word: String) -> void: run("respawn_at " + word))
	_claim(["respawn_at"], at)
	var delay: HFlowContainer = row()
	label(delay, "AFTER")
	for seconds: float in DELAYS:
		button(delay, str(seconds) + " s", "respawn_delay " + str(seconds))
	var now: Label = label(delay, "")
	_refreshers.append(func() -> void: now.text = "now %s s" % console.commands["respawn_delay"].state.call(""))
	_refreshers.append(func() -> void:
		var place: Variant = SandboxTools.of(console.session).respawn_at
		if not at.get_popup().visible:
			at.show_word(place if place is String else ",".join((place as Array).map(func(v: float) -> String: return str(v)))))
