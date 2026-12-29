class_name PlayerPanel
extends DevPanel
## What you carry, what you can do, where you are.

const HEALTHS: Array[int] = [1, 25, 50, 100, 200]


func _build() -> void:
	heading("WEAPON")
	var weapons: HFlowContainer = row()
	for id: String in words_of("give").call():
		button(weapons, id.to_upper(), "give " + id)
	button(weapons, "REFILL AMMO", "ammo")
	heading("HEALTH")
	var health: HFlowContainer = row()
	for value: int in HEALTHS:
		button(health, str(value), "health %d" % value)
	var now: Label = label(health, "")
	_refreshers.append(func() -> void: now.text = "now %d" % ceili(console.commands["health"].state.call("")))
	heading("CHEATS")
	var cheats: HFlowContainer = row()
	for cheat: Array in [["GOD", "god"], ["NOCLIP", "noclip"], ["ENDLESS AMMO", "infinite_ammo"], ["ENDLESS STAMINA", "infinite_stamina"]]:
		toggle(cheats, cheat[0], cheat[1])
	heading("PLACE")
	var places: HFlowContainer = row()
	var place: WordChoice = choice(places, words_of("tp"), 170.0)
	button(places, "GO THERE", func() -> String: return "tp " + place.get_word(), ["tp"])
	button(places, "TO CROSSHAIR", "tp crosshair")
	button(places, "BACK TO START", "reset")
