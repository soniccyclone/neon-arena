class_name ResultsScreen
extends MenuScreen
## Winner, the player's numbers, the final scoreboard and what to do next.

## Buttons arm after this long, so a click still held from the fight cannot skip the screen.
const ARM_SEC: float = 0.8

var winning_team: int
var headline: String = ""
var armed: bool = false
var _session: MatchSession
var _buttons: Array[Button] = []


func _init(session: MatchSession, winner: int) -> void:
	_session = session
	winning_team = winner


func _add_background() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(MenuStyle.BACKGROUND, 0.86)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)


func _build() -> void:
	body.add_theme_constant_override("separation", 10)
	var own: int = _session.player.team
	var color: Color = HudStyle.TEXT
	headline = "DRAW"
	if winning_team >= 0:
		headline = "VICTORY" if winning_team == own else "DEFEAT"
		color = Game.team_color(winning_team)
	body.add_child(MenuStyle.label(headline, 60, color))
	var winner: String = "Neither team" if winning_team < 0 else Game.TEAM_NAMES[winning_team]
	body.add_child(MenuStyle.label("%s wins   %d - %d" % [winner, Game.scores[0], Game.scores[1]]
			if winning_team >= 0 else "Tied at %d" % Game.scores[0], 22))
	body.add_child(MenuStyle.label(_player_line(), 18, HudStyle.DIM))
	body.add_child(Scoreboard.new(_session, true))
	var actions: HBoxContainer = MenuStyle.row(16)
	body.add_child(actions)
	if not Net.is_active() or Net.is_host():
		_buttons.append(add_button("REMATCH", &"rematch", actions, 220.0, &"start"))
	else:
		actions.add_child(MenuStyle.label("The host starts the next match", 18, HudStyle.DIM))
	if not Net.is_active():
		_buttons.append(add_button("CHANGE SETUP", &"change_setup", actions, 220.0))
	_buttons.append(add_button("MAIN MENU", &"menu", actions, 220.0, &"back"))
	_buttons.append(add_button("PERFORMANCE REPORT", &"perf", actions, 250.0))
	first_focus = null
	for button: Button in _buttons:
		button.disabled = true
	get_tree().create_timer(ARM_SEC).timeout.connect(_arm)


func _arm() -> void:
	for button: Button in _buttons:
		button.disabled = false
	armed = true
	first_focus = _buttons[0]
	_focus_first()


func _player_line() -> String:
	for row: Dictionary in _session.get_rows(_session.player.team):
		if row.you:
			var ratio: float = float(row.kills) / maxf(1.0, row.deaths)
			return "Your match:   Kills %d    Deaths %d    Headshots %d    K/D %.2f" % [
					row.kills, row.deaths, row.headshots, ratio]
	return ""
