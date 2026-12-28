class_name Hud
extends CanvasLayer
## In-game HUD for one PlayerController. Children draw themselves and read `controller`.

var controller: PlayerController
var character: Character

@onready var scope_overlay: ScopeOverlay = $ScopeOverlay
@onready var pickup_notice: PickupNotice = $PickupNotice
@onready var use_prompt: UsePrompt = $UsePrompt
@onready var crosshair: Crosshair = $Crosshair
@onready var damage_indicator: DamageIndicator = $DamageIndicator
@onready var vitals: Vitals = $Vitals
@onready var stamina_bar: StaminaBar = $StaminaBar
@onready var kill_feed: KillFeed = $KillFeed
@onready var selector_view: SelectorView = $SelectorView
@onready var death_notice: DeathNotice = $DeathNotice


func bind(player_controller: PlayerController) -> void:
	controller = player_controller
	character = controller.character
	scope_overlay.bind(self)
	pickup_notice.bind(self)
	use_prompt.bind(self)
	crosshair.bind(self)
	damage_indicator.bind(self)
	vitals.bind(self)
	stamina_bar.bind(self)
	kill_feed.bind(self)
	selector_view.bind(self)
	death_notice.bind(self)


func get_accent() -> Color:
	return Game.team_color(character.team)
