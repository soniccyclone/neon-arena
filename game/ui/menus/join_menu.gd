class_name JoinMenu
extends SetupMenu
## Which net match to join, and which team to ask for: the matches found on the local network, and the address of one that is not.

const WIDTH: float = 780.0
const ROW_FONT: int = 18
## Rows of the list that are seen at once; more are scrolled to.
const ROWS_SHOWN: int = 3
const ROW_HEIGHT: float = 46.0
const ROW_GAP: int = 8
const PHASES: PackedStringArray = ["warm-up", "playing", "results"]

var address: LineEdit
## Null where there is no looking (`LanBeacon.is_available`).
var finder: LanBeacon
## The buttons of the list, by the key of `LanBeacon.entries`.
var found: Dictionary[String, Button] = {}
var _list: VBoxContainer
var _empty: Label
var _notice: String
var _refresh: Button
var _next: Button
## The focus has been taken to a match, once.
var _led: bool = false


func _init(options: Dictionary[StringName, Variant], notice: String = "") -> void:
	super(options)
	_notice = notice


func _build() -> void:
	add_heading("JOIN A MATCH")
	if not _notice.is_empty():
		body.add_child(MenuStyle.label(_notice, 20, MenuStyle.AMBER))
	if LanBeacon.is_available():
		_add_list()
	body.add_child(MenuStyle.label("Or type the host's address, on this network or on the internet", 18, HudStyle.DIM))
	address = LineEdit.new()
	address.text = UserSettings.join_address
	address.placeholder_text = "192.168.1.20  or  play.example.org"
	address.alignment = HORIZONTAL_ALIGNMENT_CENTER
	address.max_length = NetAddress.LONGEST
	address.custom_minimum_size = Vector2(510, 46)
	address.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	address.text_submitted.connect(func(_text: String) -> void: _go_on())
	body.add_child(address)
	body.add_child(_name_row())
	body.add_child(_option_row(ROWS[ROWS.find_custom(func(row: Dictionary) -> bool: return row.key == &"team")]))
	add_gap(8)
	var actions: HBoxContainer = MenuStyle.row(16)
	body.add_child(actions)
	add_button("BACK", &"back", actions, 180.0, &"back")
	if finder != null:
		_refresh = MenuStyle.button("REFRESH", func() -> void: finder.refresh(), 180.0)
		actions.add_child(_refresh)
	_next = MenuStyle.button("CHOOSE CHARACTER", _go_on)
	actions.add_child(_next)
	first_focus = _next if not address.text.is_empty() else _refresh if finder != null else address
	if finder != null:
		finder.search()
		_show_found()


func _add_list() -> void:
	body.add_child(MenuStyle.label("ON THIS NETWORK", 18, MenuStyle.CYAN))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(WIDTH + 12.0, ROWS_SHOWN * ROW_HEIGHT + (ROWS_SHOWN - 1) * ROW_GAP + 8.0)
	scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	body.add_child(scroll)
	var margin: MarginContainer = MarginContainer.new() # Room for the frame of the focus.
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 4)
	scroll.add_child(margin)
	_list = MenuStyle.column(ROW_GAP)
	margin.add_child(_list)
	_empty = MenuStyle.label("No matches found on this network yet.\nTyping the host's address below still works.", 18, HudStyle.DIM)
	_list.add_child(_empty)
	finder = LanBeacon.new()
	add_child(finder)
	finder.changed.connect(_show_found)


## Rows stay where they are and keep the focus; only what has changed is touched.
func _show_found() -> void:
	for key: String in found.keys():
		if finder.entries.has(key):
			continue
		var gone: Button = found[key]
		found.erase(key)
		var had_focus: bool = gone.has_focus()
		_list.remove_child(gone)
		gone.queue_free()
		if had_focus:
			_refresh.grab_focus()
	for key: String in finder.entries:
		var entry: LanBeacon.Entry = finder.entries[key]
		var fresh: bool = not found.has(key)
		if fresh:
			found[key] = MenuStyle.button("", _pick.bind(key), WIDTH)
			found[key].clip_text = true
			found[key].add_theme_font_size_override("font_size", ROW_FONT)
			found[key].size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			_list.add_child(found[key])
		var problem: String = entry.get_problem()
		found[key].text = get_line(entry)
		found[key].tooltip_text = entry.get_address()
		found[key].disabled = not problem.is_empty()
		# Straight to the first match, unless the player has moved on or is about to type.
		if fresh and problem.is_empty() and not _led and first_focus != address and first_focus.has_focus():
			_led = true
			found[key].grab_focus()
	_empty.visible = found.is_empty()


## One row of the list.
static func get_line(entry: LanBeacon.Entry) -> String:
	var parts: PackedStringArray = [entry.name, String(entry.map).to_upper(), "%d/%d" % [entry.humans, entry.seats]]
	var problem: String = entry.get_problem()
	if not problem.is_empty():
		parts.append(problem)
	else:
		parts.append(PHASES[entry.phase])
		if entry.ping_ms >= 0:
			parts.append("%d ms" % entry.ping_ms)
	return "   ·   ".join(parts)


func _pick(key: String) -> void:
	var entry: LanBeacon.Entry = finder.entries.get(key)
	if entry == null or not entry.get_problem().is_empty():
		return
	address.text = entry.get_address(CmdArgs.extra.has("port"))
	_go_on()


func _go_on() -> void:
	if address.text.strip_edges().is_empty():
		address.grab_focus()
		return
	option_chosen.emit(&"address", address.text.strip_edges())
	action.emit(&"to_character")
