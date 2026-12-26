class_name MatchHud
extends CanvasLayer
## Teammate markers, score and clock, notices, warm-up countdown, death overlay and the hold-Tab scoreboard.
## A child of the MatchSession, so it pauses and is freed with it.

var session: MatchSession
var score_bar: ScoreBar
var scoreboard: Scoreboard
var death_overlay: DeathOverlay
var markers: TeammateMarkers


func _init(match_session: MatchSession) -> void:
	session = match_session
	layer = 6


func _ready() -> void:
	score_bar = ScoreBar.new(session)
	death_overlay = DeathOverlay.new(session)
	scoreboard = Scoreboard.new(session)
	markers = TeammateMarkers.new(session)
	for node: Control in [markers, death_overlay, score_bar, scoreboard]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(node)
	scoreboard.visible = false


func _process(_delta: float) -> void:
	if session.is_over():
		visible = false
		return
	var forced: bool = CmdArgs.extra.has("scoreboard")
	scoreboard.visible = forced or Input.is_action_pressed(&"scoreboard")
