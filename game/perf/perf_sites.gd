class_name PerfSites
extends RefCounted
## The classes with zones in them. Each has flags of its own (`static var perf_on`) and the core (`perf_core`), because asking another class takes four times as long, and a match
## asks several hundred times a tick. Loaded only when something is measured. `tests/test_perf_off.gd` finds whoever is missing here.

const FX: GDScript = preload("res://game/fx/fx.gd")

static var _on: Array[GDScript] = [Character, BotBrain, CharacterAudio, AvatarVisual, AimPitchModifier, StrideModifier, BlobShadow, WeaponPickup, HealthDrop, FX,
		MatchSession, PlayerController, Viewmodel, PerfOverlay, PerfPanel, Crosshair, DamageIndicator, DeathNotice, KillFeed, PickupNotice, ScopeOverlay, SelectorView,
		StaminaBar, UsePrompt, Vitals, DeathOverlay, ScoreBar, Scoreboard, TeammateMarkers]
static var _deep: Array[GDScript] = [BotBrain, BotNav, BotSenses, BotVault, BotCover, BotRoam, CharacterMotor, WeaponHandler]
static var _asks: Array[GDScript] = [BotBrain, BotNav, BotSenses, BotVault, BotWorld, Character, CharacterMotor, FX, ThirdPersonCamera, BlobShadow, Hitscan]
static var _counting: Array[GDScript] = [BotBrain, BotNav, BotSenses, BotVault, BotWorld, Character, CharacterMotor, FX, ThirdPersonCamera, BlobShadow, Hitscan]


## So that every one of them has it at hand.
static func hand_out(core: RefCounted) -> void:
	for sites: Array[GDScript] in [_on, _deep, _asks, _counting]:
		for site: GDScript in sites:
			site.perf_core = core


static func turn_on(wanted: bool) -> void:
	for site: GDScript in _on:
		site.perf_on = wanted
	for site: GDScript in _counting:
		site.perf_counting = wanted


static func turn_deep(wanted: bool) -> void:
	for site: GDScript in _deep:
		site.perf_deep = wanted


static func turn_asks(wanted: bool) -> void:
	for site: GDScript in _asks:
		site.perf_asks = wanted
