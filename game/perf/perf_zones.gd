class_name PerfZones
extends RefCounted
## Everything that `Perf` can time or count, in one table: a number, a name, a level. Numbers and not names on the way through the game, because a name costs
## time in every call and hides a slip of the pen. C++ has the numbers it needs in native/src/neon_zones.h.
##
## The tree is made while the game runs: the same zone under two others is two lines, `tick/bots/bot/decide/ray: sight` and `.../sense/ray: sight`.

## MARK: cuts the frame and the tick into parts without gaps, always. ZONE: inside those, in one tick and frame of `Perf.EVERY`. DEEP: inside zones, only with
## the switch `detail`. QUERY: one question to the engine; counted always, timed only with the switch `queries`.
enum Level { MARK, ZONE, DEEP, QUERY }
## What a question to the engine is.
enum Kind { NONE, BODY_MOVE, SHAPE, RAY, NAVIGATION }

enum Id {
	FRAME = 0, ## The whole frame.
	TICK = 1, ## One physics tick.
	RECORDER = 2, ## This recorder's own work.
	EFFECTS = 3, ## Effects, the map, everything before the player.
	PLAYER = 4, ## Camera and view model.
	HUD = 5, ## The player's HUD, not yet its drawing.
	OTHERS = 6, ## Pickups, markers, match HUD.
	AVATARS = 7, ## Which characters are seen, and what they do.
	ANIMATION = 8, ## Animation trees, blob shadows.
	DEFERRED = 9, ## Skeletons, HUD drawing, what was put off.
	SETTLE = 10, ## Timers, tweens, transforms on their way to the renderer.
	DRAW = 11, ## The engine's drawing call.
	OUTSIDE = 12, ## Frame limit, input, sound, start of the first tick.
	T_NET = 13, ## Packets, input, before the bots.
	T_BOTS = 14, ## Bot brains and the player's input.
	T_WORLD = 15, ## Characters, pickups, rules of the match.
	T_SEND = 16, ## What a net match sends.
	T_NAVIGATION = 17, ## Navigation, and what scripts put off.
	T_PHYSICS = 18, ## The physics engine's step.
	SETUP = 19, ## Skeletons, particles and changed objects, as the engine says.
	DRIVER = 20, ## Culling and handing it to the graphics driver, as the engine says.
	WAITING = 21, ## This thread did not work.
	T_POOLS = 22, ## Sound players and particles, before the match itself.
	INPUT = 28, ## The player's keys.
	BOT = 29, ## One bot.
	MOVE = 30, ## Moving the body.
	WEAPON = 31, ## Trigger, shot, sights, recoil.
	WATER_EYE = 32, ## Eye height, sea.
	STEP = 33, ## Over a kerb or down it.
	CHARACTER = 34, ## One character.
	SOUNDS = 35, ## Steps, reloads, heartbeat.
	RULES = 36, ## Clock, respawns.
	STATE = 37, ## Fetching and storing what lasts from tick to tick.
	SENSE = 40, ## Who can be seen and heard.
	DECIDE = 41, ## What to do next.
	ACT = 42, ## What it does in every tick.
	AIM = 43, ## Turning the view.
	STEER = 44, ## Stuck, too close, no ground ahead.
	BLADE = 45, ## Taking the blade.
	LOOK = 46, ## Enemy by enemy.
	FOLLOW = 47, ## Along the path.
	SEPARATE = 48, ## Away from team mates.
	ASHORE = 49, ## Is there ground ahead.
	SCORES = 50, ## What could be done.
	THINK = 51, ## How to do it.
	SQUAD = 52, ## Who does what in the team.
	COVER = 53, ## Looking for cover.
	PLACE = 54, ## Looking for a place to go.
	VAULT = 55, ## Measuring a jump over cover.
	PICKUP = 60, ## One weapon or cross on the ground.
	SHOT = 61, ## Where a shot ends, and what it does.
	AVATAR = 70, ## One character's look.
	SHADOW = 71, ## One blob shadow.
	LEGS = 72, ## Longer steps.
	SPINE = 73, ## Leaning with the view.
	DRAW_HUD = 74, ## One part of the HUD.
	CAMERA = 75, ## The player's camera.
	VIEW_MODEL = 76, ## The weapon in the hands.
	FX = 77, ## Tracers, flashes, shockwaves.
	SPIN = 78, ## Pickups turning.
	DISPLAY = 79, ## These numbers on the screen.
	ASK_SLIDE = 90, ## The engine moves a body.
	ASK_SWEEP = 91, ## The hull along its way.
	ASK_FLOOR = 92, ## What the hull stands on.
	ASK_FLOOR_RAY = 93, ## Is it still the same floor.
	ASK_STEP = 94, ## Over a kerb or down it.
	ASK_STAND = 95, ## Room above the head.
	ASK_EDGE = 96, ## Is there ground ahead.
	ASK_PATH = 97, ## Makes the path anew when it has to.
	ASK_SIGHT = 98, ## Does the bot see it.
	ASK_SHOT = 99, ## What a shot hits.
	ASK_LINE = 100, ## Open between two places.
	ASK_VAULT_ROOM = 101, ## Does the hull fit there.
	ASK_VAULT_CAST = 102, ## How far the hull gets.
	ASK_VAULT_LINE = 103, ## Is something in the way.
	ASK_ROLL = 104, ## Room for a dodge roll.
	ASK_SHORE = 105, ## The nearest ground.
	ASK_ON_MESH = 106, ## Is this place on the mesh.
	ASK_SHADOW = 107, ## The ground under a character.
	ASK_CAMERA = 108, ## Room for the third person camera.
	ASK_CELL = 109, ## Where a thrown cell lands.
	ASK_POINTS = 110, ## The list of cover, once a match.
}

## Counted besides the questions: those by Kind in a tick come first, then those in the rest of a frame.
enum Count {
	THOUGHTS = 8, ## Bots that decided.
	LOOKS, ## Bots that looked round.
	SHOTS,
	SOUNDS,
	MESSAGES_IN,
	BYTES_IN,
	MESSAGES_OUT,
	BYTES_OUT,
	POSED, ## Characters whose skeleton was moved.
	DRAW_CALLS,
	DRAWN_OBJECTS,
	PRIMITIVES,
}

## Name, whether it is counted per tick (else per frame), and whether always: what is asked or done for everybody is counted only in ticks and frames with timed zones
## (`Perf.counting`), because even counting costs something. By index.
const COUNTERS: Array[Array] = [
	["body moves (move_and_slide)", true, false], ["shape tests", true, false], ["rays", true, false], ["navigation questions", true, false],
	["body moves outside ticks", false, false], ["shape tests outside ticks", false, false], ["rays outside ticks", false, false], ["navigation questions outside ticks", false, false],
	["bots that decided", true, false], ["bots that looked round", true, false], ["shots", true, true], ["sounds started", true, true],
	["net messages in", true, true], ["net bytes in", true, true], ["net messages out", true, true], ["net bytes out", true, true],
	["characters posed", false, false], ["draw calls", false, true], ["objects drawn", false, true], ["triangles, lines, points", false, true],
]

## [number, name, level, kind, channel of `PerfRecorder`, what it is]
const TABLE: Array[Array] = [
	[Id.FRAME, "frame", Level.MARK, Kind.NONE, 0, "the whole frame"],
	[Id.TICK, "tick", Level.MARK, Kind.NONE, 9, "one physics tick"],
	[Id.RECORDER, "measuring", Level.MARK, Kind.NONE, 1, "this recorder's own work"],
	[Id.EFFECTS, "effects", Level.MARK, Kind.NONE, 1, "effects, the map, everything before the player"],
	[Id.PLAYER, "player", Level.MARK, Kind.NONE, 1, "camera and view model"],
	[Id.HUD, "hud", Level.MARK, Kind.NONE, 1, "the player's HUD, not yet its drawing"],
	[Id.OTHERS, "others", Level.MARK, Kind.NONE, 2, "pickups, markers, match HUD"],
	[Id.AVATARS, "avatars", Level.MARK, Kind.NONE, 2, "which characters are seen, and what they do"],
	[Id.ANIMATION, "animation", Level.MARK, Kind.NONE, 2, "animation trees, blob shadows"],
	[Id.DEFERRED, "deferred", Level.MARK, Kind.NONE, 3, "skeletons, HUD drawing, what was put off"],
	[Id.SETTLE, "settle", Level.MARK, Kind.NONE, 3, "timers, tweens, transforms on their way to the renderer"],
	[Id.DRAW, "draw", Level.MARK, Kind.NONE, 4, "the engine's drawing call"],
	[Id.OUTSIDE, "outside", Level.MARK, Kind.NONE, 5, "frame limit, input, sound, start of the first tick"],
	[Id.T_NET, "net", Level.MARK, Kind.NONE, 6, "packets, input, before the bots"],
	[Id.T_BOTS, "bots", Level.MARK, Kind.NONE, 6, "bot brains and the player's input"],
	[Id.T_WORLD, "world", Level.MARK, Kind.NONE, 7, "characters, pickups, rules of the match"],
	[Id.T_SEND, "send", Level.MARK, Kind.NONE, 7, "what a net match sends"],
	[Id.T_NAVIGATION, "navigation", Level.MARK, Kind.NONE, 8, "navigation, and what scripts put off"],
	[Id.T_PHYSICS, "physics", Level.MARK, Kind.NONE, 8, "the physics engine's step"],
	[Id.SETUP, "prepare", Level.MARK, Kind.NONE, -1, "skeletons, particles and changed objects, as the engine says"],
	[Id.DRIVER, "driver", Level.MARK, Kind.NONE, -1, "culling and handing it to the graphics driver, as the engine says"],
	[Id.WAITING, "waiting", Level.ZONE, Kind.NONE, -1, "this thread did not work"],
	[Id.T_POOLS, "sound, sparks", Level.MARK, Kind.NONE, 7, "the engine's sound players and particles, waiting or not"],
	[Id.INPUT, "input", Level.ZONE, Kind.NONE, -1, "the player's keys"],
	[Id.BOT, "bot", Level.ZONE, Kind.NONE, -1, "one bot"],
	[Id.MOVE, "move", Level.ZONE, Kind.NONE, -1, "moving the body"],
	[Id.WEAPON, "weapon", Level.ZONE, Kind.NONE, -1, "trigger, shot, sights, recoil"],
	[Id.WATER_EYE, "eye", Level.ZONE, Kind.NONE, -1, "eye height, sea"],
	[Id.STEP, "step", Level.DEEP, Kind.NONE, -1, "over a kerb or down it"],
	[Id.CHARACTER, "character", Level.ZONE, Kind.NONE, -1, "one character"],
	[Id.SOUNDS, "sounds", Level.ZONE, Kind.NONE, -1, "steps, reloads, heartbeat"],
	[Id.RULES, "rules", Level.ZONE, Kind.NONE, -1, "clock, respawns"],
	[Id.STATE, "state", Level.ZONE, Kind.NONE, -1, "fetching and storing what lasts from tick to tick"],
	[Id.SENSE, "sense", Level.ZONE, Kind.NONE, -1, "who can be seen and heard"],
	[Id.DECIDE, "decide", Level.ZONE, Kind.NONE, -1, "what to do next"],
	[Id.ACT, "act", Level.ZONE, Kind.NONE, -1, "what it does in every tick"],
	[Id.AIM, "aim", Level.ZONE, Kind.NONE, -1, "turning the view"],
	[Id.STEER, "steer", Level.ZONE, Kind.NONE, -1, "stuck, too close, no ground ahead"],
	[Id.BLADE, "blade", Level.ZONE, Kind.NONE, -1, "taking the blade"],
	[Id.LOOK, "look", Level.DEEP, Kind.NONE, -1, "enemy by enemy"],
	[Id.FOLLOW, "follow", Level.DEEP, Kind.NONE, -1, "along the path"],
	[Id.SEPARATE, "separate", Level.DEEP, Kind.NONE, -1, "away from team mates"],
	[Id.ASHORE, "ashore", Level.DEEP, Kind.NONE, -1, "is there ground ahead"],
	[Id.SCORES, "scores", Level.DEEP, Kind.NONE, -1, "what could be done"],
	[Id.THINK, "think", Level.DEEP, Kind.NONE, -1, "how to do it"],
	[Id.SQUAD, "squad", Level.DEEP, Kind.NONE, -1, "who does what in the team"],
	[Id.COVER, "cover", Level.DEEP, Kind.NONE, -1, "looking for cover"],
	[Id.PLACE, "place", Level.DEEP, Kind.NONE, -1, "looking for a place to go"],
	[Id.VAULT, "vault", Level.DEEP, Kind.NONE, -1, "measuring a jump over cover"],
	[Id.PICKUP, "pickup", Level.ZONE, Kind.NONE, -1, "one weapon or cross on the ground"],
	[Id.SHOT, "shot", Level.DEEP, Kind.NONE, -1, "where a shot ends, and what it does"],
	[Id.AVATAR, "avatar", Level.ZONE, Kind.NONE, -1, "one character's look"],
	[Id.SHADOW, "shadow", Level.ZONE, Kind.NONE, -1, "one blob shadow"],
	[Id.LEGS, "legs", Level.ZONE, Kind.NONE, -1, "longer steps"],
	[Id.SPINE, "spine", Level.ZONE, Kind.NONE, -1, "leaning with the view"],
	[Id.DRAW_HUD, "draw hud", Level.ZONE, Kind.NONE, -1, "one part of the HUD"],
	[Id.CAMERA, "camera", Level.ZONE, Kind.NONE, -1, "the player's camera"],
	[Id.VIEW_MODEL, "view model", Level.ZONE, Kind.NONE, -1, "the weapon in the hands"],
	[Id.FX, "fx", Level.ZONE, Kind.NONE, -1, "tracers, flashes, shockwaves"],
	[Id.SPIN, "spin", Level.ZONE, Kind.NONE, -1, "pickups turning"],
	[Id.DISPLAY, "display", Level.ZONE, Kind.NONE, -1, "these numbers on the screen"],
	[Id.ASK_SLIDE, "move_and_slide", Level.QUERY, Kind.BODY_MOVE, -1, "the engine moves a body"],
	[Id.ASK_SWEEP, "sweep: straight on", Level.QUERY, Kind.SHAPE, -1, "the hull along its way"],
	[Id.ASK_FLOOR, "shape: floor", Level.QUERY, Kind.SHAPE, -1, "what the hull stands on"],
	[Id.ASK_FLOOR_RAY, "ray: floor", Level.QUERY, Kind.RAY, -1, "is it still the same floor"],
	[Id.ASK_STEP, "sweep: step", Level.QUERY, Kind.SHAPE, -1, "over a kerb or down it"],
	[Id.ASK_STAND, "sweep: stand up", Level.QUERY, Kind.SHAPE, -1, "room above the head"],
	[Id.ASK_EDGE, "ray: edge", Level.QUERY, Kind.RAY, -1, "is there ground ahead"],
	[Id.ASK_PATH, "next path point", Level.QUERY, Kind.NAVIGATION, -1, "makes the path anew when it has to"],
	[Id.ASK_SIGHT, "ray: sight", Level.QUERY, Kind.RAY, -1, "does the bot see it"],
	[Id.ASK_SHOT, "ray: shot", Level.QUERY, Kind.RAY, -1, "what a shot hits"],
	[Id.ASK_LINE, "ray: line", Level.QUERY, Kind.RAY, -1, "open between two places"],
	[Id.ASK_VAULT_ROOM, "shape: vault room", Level.QUERY, Kind.SHAPE, -1, "does the hull fit there"],
	[Id.ASK_VAULT_CAST, "sweep: vault", Level.QUERY, Kind.SHAPE, -1, "how far the hull gets"],
	[Id.ASK_VAULT_LINE, "ray: vault", Level.QUERY, Kind.RAY, -1, "is something in the way"],
	[Id.ASK_ROLL, "sweep: roll", Level.QUERY, Kind.SHAPE, -1, "room for a dodge roll"],
	[Id.ASK_SHORE, "mesh: way back", Level.QUERY, Kind.NAVIGATION, -1, "the nearest ground"],
	[Id.ASK_ON_MESH, "mesh: here", Level.QUERY, Kind.NAVIGATION, -1, "is this place on the mesh"],
	[Id.ASK_SHADOW, "ray: shadow", Level.QUERY, Kind.RAY, -1, "the ground under a character"],
	[Id.ASK_CAMERA, "sweep: camera", Level.QUERY, Kind.SHAPE, -1, "room for the third person camera"],
	[Id.ASK_CELL, "ray: cell", Level.QUERY, Kind.RAY, -1, "where a thrown cell lands"],
	[Id.ASK_POINTS, "mesh: points", Level.QUERY, Kind.NAVIGATION, -1, "the list of cover, once a match"],
]
## What is not inside a zone of theirs has no name. In any other zone it is the work of the zone itself.
const GROUPS: Array[Id] = [Id.FRAME, Id.TICK, Id.EFFECTS, Id.PLAYER, Id.HUD, Id.OTHERS, Id.AVATARS, Id.ANIMATION, Id.DEFERRED, Id.DRAW, Id.OUTSIDE, Id.T_NET, Id.T_BOTS,
		Id.T_WORLD, Id.T_SEND, Id.T_NAVIGATION, Id.BOT, Id.CHARACTER]


static func get_size() -> int:
	return TABLE[-1][0] + 1


## Names by number. Empty where there is none.
static func get_names() -> PackedStringArray:
	var names: PackedStringArray = []
	names.resize(get_size())
	for row: Array in TABLE:
		names[row[0]] = row[1]
	return names


static func get_level(id: int) -> Level:
	for row: Array in TABLE:
		if row[0] == id:
			return row[2]
	return Level.MARK


## One column of TABLE by number, `missing` where there is no such zone.
static func get_column(column: int, missing: int) -> PackedInt32Array:
	var values: PackedInt32Array = []
	values.resize(get_size())
	values.fill(missing)
	for row: Array in TABLE:
		values[row[0]] = row[column]
	return values


static func get_counter_scopes() -> PackedInt32Array:
	var scopes: PackedInt32Array = []
	for row: Array in COUNTERS:
		scopes.append(int(row[1]))
	return scopes
