class_name UsePrompt
extends Control
## "E  SWAP FOR SNIPER RIFLE" ("X" with a gamepad), or "E  TAKE KATANA" for an empty slot, below the crosshair while `CharacterIntent.use` would take a weapon from the ground.
## One without a round left says "(EMPTY)" behind its name.

## Middle of the prompt, as a share of the screen height.
const AT: float = 0.66
const HEIGHT: float = 34.0
const FONT_SIZE: int = 17

var text: String = ""
## The key or button it names.
var _key: String = ""

var _hud: Hud


func bind(hud: Hud) -> void:
	_hud = hud
	InputDevice.changed.connect(_update_key)
	_update_key()


func _update_key() -> void:
	_key = InputDevice.get_prompt(&"use")
	queue_redraw()


func _process(_delta: float) -> void:
	if _hud == null:
		return
	var usable: WeaponPickup = WeaponPickup.find_usable(_hud.character) if _hud.character.alive else null
	var wanted: String = ""
	if usable != null:
		wanted = ("TAKE " if _hud.character.weapons.get_in_slot(usable.def.slot) == null else "SWAP FOR ") + usable.def.display_name
		if usable.is_spent():
			wanted += " (EMPTY)"
	if wanted != text:
		text = wanted
		queue_redraw()


func _draw() -> void:
	if text.is_empty():
		return
	var width: float = HudStyle.text_width(text, FONT_SIZE)
	var box: Rect2 = Rect2((size.x - width - HEIGHT - 24.0) * 0.5, size.y * AT - HEIGHT * 0.5, width + HEIGHT + 24.0, HEIGHT)
	HudStyle.draw_panel(self, box, _hud.get_accent(), true)
	var key_box: Rect2 = Rect2(box.position + Vector2(6, 6), Vector2.ONE * (HEIGHT - 12.0))
	draw_rect(key_box, Color(_hud.get_accent(), 0.9))
	HudStyle.text_centered(self, key_box.position + Vector2(key_box.size.x * 0.5, 17), _key, FONT_SIZE, Color.WHITE)
	HudStyle.text(self, box.position + Vector2(HEIGHT + 6.0, 23), text, FONT_SIZE, HudStyle.TEXT)
