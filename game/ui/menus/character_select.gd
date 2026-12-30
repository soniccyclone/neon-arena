class_name CharacterSelect
extends MenuScreen
## Pick the male or female avatar, then deploy.

const CARD: Vector2i = Vector2i(300, 400)
const AVATARS: Array[StringName] = [&"male", &"female"]

var _options: Dictionary[StringName, Variant]
var _team: int
## The host decides on the team, unless one was asked for.
var _joining: bool
var cards: Dictionary[StringName, Button] = {}


func _init(options: Dictionary[StringName, Variant], team: int, joining: bool = false) -> void:
	_options = options
	_team = team
	_joining = joining


func _build() -> void:
	add_heading("CHOOSE YOUR CHARACTER", 38)
	var auto: String = "  (auto)" if _options[&"team"] < 0 else ""
	if _joining and _options[&"team"] < 0:
		body.add_child(MenuStyle.label("TEAM: THE SMALLER ONE", 20, HudStyle.DIM))
	else:
		body.add_child(MenuStyle.label("TEAM %s%s" % [Game.TEAM_NAMES[_team], auto], 20, Game.team_color(_team)))
	var line: HBoxContainer = MenuStyle.row(36)
	body.add_child(line)
	var group: ButtonGroup = ButtonGroup.new()
	for avatar: StringName in AVATARS:
		line.add_child(_card(avatar, group))
	var actions: HBoxContainer = MenuStyle.row(16)
	body.add_child(actions)
	add_button("BACK", &"back", actions, 180.0, &"back")
	var deploy: Button = add_button("JOIN" if _joining else "DEPLOY", &"deploy", actions, 300.0, &"start")
	first_focus = deploy


func _card(avatar: StringName, group: ButtonGroup) -> Button:
	var card: Button = MenuStyle.button("", func() -> void: option_chosen.emit(&"avatar", avatar), CARD.x + 20)
	card.custom_minimum_size.y = CARD.y + 50
	card.toggle_mode = true
	card.button_group = group
	card.button_pressed = _options[&"avatar"] == avatar
	cards[avatar] = card
	if AvatarPreview.is_available(avatar):
		var preview: AvatarPreview = AvatarPreview.new(avatar, Game.team_color(_team), CARD)
		preview.position = Vector2(10, 6)
		card.add_child(preview)
	var title: Label = MenuStyle.label(String(avatar).to_upper(), 24)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	title.offset_top = -40
	title.offset_bottom = -8
	card.add_child(title)
	return card
