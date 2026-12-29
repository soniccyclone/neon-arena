class_name PickupsPanel
extends DevPanel
## Weapons on the ground.

## Until a pad has the next one.
var seconds: LineEdit


func _build() -> void:
	heading("WEAPON AND PLACE")
	var what: HFlowContainer = row()
	var weapon: WordChoice = choice(what, words_of("pickup"))
	var place: WordChoice = choice(what, words_of("pickup", 1), 170.0)
	heading("LAY IT DOWN")
	var once: HFlowContainer = row()
	button(once, "ONCE", func() -> String: return "pickup %s %s" % [weapon.get_word(), place.get_word()], ["pickup"])
	button(once, "AS A PAD", func() -> String: return "pad %s %s %s" % [weapon.get_word(), seconds.text, place.get_word()], ["pad"])
	label(once, "back after")
	seconds = field(once, "seconds", 80.0)
	seconds.text = "10"
	label(once, "s")
	heading("CLEAR")
	button(row(), "REMOVE ALL WEAPONS ON THE GROUND", "pickup_clear")

