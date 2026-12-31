extends Control
## The last swing of the player's melee weapon by the clock of the game: when the blow came, when the next swing was ready, how far the lunge went. Above
## the line of `show_speed`. Counted in ticks from the click, not taken from the weapon's data.

const EXTENT: Vector2 = Vector2(620, 32)
## Above the bottom edge.
const BOTTOM: float = 140.0

var text: String = "NO SWING YET"
## Seconds after the click; -1 = not yet, or never (the weapon was put away).
var hit_sec: float = -1.0
var ready_sec: float = -1.0
## Metres on top of the own movement, and all the way over the ground from the click to the blow. The first is 0 without a lunge.
var lunge: float = 0.0
var moved: float = 0.0
var killed: int = 0

var _tools: SandboxTools
var _weapon: WeaponInstance = null
var _ticks: int = 0
var _from: Vector3 = Vector3.ZERO


func _init(of: SandboxTools) -> void:
	_tools = of
	process_physics_priority = 50 # After the characters.
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_tools.player.melee_swung.connect(_on_swung)
	_tools.player.lunged.connect(func(_target: Character, distance: float) -> void: lunge = distance)
	_tools.player.hit_landed.connect(func(_victim: Character, _amount: float, _headshot: bool, dead: bool) -> void: killed += int(dead))


func _on_swung(weapon: WeaponInstance) -> void:
	_weapon = weapon
	_ticks = -1 # The tick of the click is 0.
	_from = _tools.player.global_position
	hit_sec = -1.0
	ready_sec = -1.0
	lunge = 0.0
	moved = 0.0
	killed = 0


func _physics_process(delta: float) -> void:
	if _weapon == null:
		return
	_ticks += 1
	var hands: WeaponHandler = _tools.player.weapons
	if hands.current != _weapon:
		_weapon = null
	else:
		if hit_sec < 0.0 and hands._melee_hit_at < 0.0:
			hit_sec = _ticks * delta
			var way: Vector3 = _tools.player.global_position - _from
			moved = Vector2(way.x, way.z).length()
		if ready_sec < 0.0 and hands._time >= hands._next_fire:
			ready_sec = _ticks * delta
	_write()
	if ready_sec >= 0.0:
		_weapon = null


func _write() -> void:
	var now: String = "HIT %s    NEXT SWING %s    LUNGE %s    MOVED %.2f m    KILLED %d" % [_say(hit_sec), _say(ready_sec),
			"%.2f m" % lunge if lunge > 0.0 else "none", moved, killed]
	if now != text:
		text = now
		queue_redraw()


func _say(sec: float) -> String:
	return "%.3f s" % sec if sec >= 0.0 else "..."


func get_text_rect() -> Rect2:
	return Rect2(Vector2((size.x - EXTENT.x) * 0.5, size.y - BOTTOM - EXTENT.y), EXTENT)


func _draw() -> void:
	var rect: Rect2 = get_text_rect()
	HudStyle.draw_panel(self, rect, Game.team_color(_tools.player.team))
	HudStyle.text_centered(self, rect.position + Vector2(rect.size.x * 0.5, 22), text, 16, HudStyle.TEXT)
