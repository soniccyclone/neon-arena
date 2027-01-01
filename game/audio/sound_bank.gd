class_name SoundBank
## Every gameplay stream that is not part of a WeaponDef, and which streams count as gunfire.

const SMG_FIRE: AudioStream = preload("res://assets/audio/streams/smg_fire.tres")
const PISTOL_FIRE: AudioStream = preload("res://assets/audio/streams/pistol_fire.tres")
const SMG_FAR: AudioStream = preload("res://assets/audio/streams/smg_far.tres")
const PISTOL_FAR: AudioStream = preload("res://assets/audio/streams/pistol_far.tres")
const SNIPER_FIRE: AudioStream = preload("res://assets/audio/streams/sniper_fire.tres")
const SNIPER_FAR: AudioStream = preload("res://assets/audio/streams/sniper_far.tres")
const VOLT_FIRE: AudioStream = preload("res://assets/audio/streams/volt_fire.tres")
const VOLT_FAR: AudioStream = preload("res://assets/audio/streams/volt_far.tres")
const HAMMER_SLAM: AudioStream = preload("res://assets/audio/streams/hammer_slam.tres")
const HAMMER_FAR: AudioStream = preload("res://assets/audio/streams/hammer_far.tres")
const HEAVY_PISTOL_FIRE: AudioStream = preload("res://assets/audio/streams/heavy_pistol_fire.tres")
const HEAVY_PISTOL_FAR: AudioStream = preload("res://assets/audio/streams/heavy_pistol_far.tres")
const SHOTGUN_FIRE: AudioStream = preload("res://assets/audio/streams/shotgun_fire.tres")
const SHOTGUN_FAR: AudioStream = preload("res://assets/audio/streams/shotgun_far.tres")
const PICKUP: AudioStream = preload("res://assets/audio/pickup.wav")
const PICKUP_RESPAWN: AudioStream = preload("res://assets/audio/pickup_respawn.wav")
const IMPACT: AudioStream = preload("res://assets/audio/streams/impact.tres")
const WHIZ: AudioStream = preload("res://assets/audio/streams/whiz.tres")
const STEP_HARD: AudioStream = preload("res://assets/audio/streams/step_hard.tres")
const STEP_SOFT: AudioStream = preload("res://assets/audio/streams/step_soft.tres")
const JUMP: AudioStream = preload("res://assets/audio/jump.wav")
const SLIDE: AudioStream = preload("res://assets/audio/slide.wav")
const ROLL: AudioStream = preload("res://assets/audio/roll.wav")
const LAND_SOFT: AudioStream = preload("res://assets/audio/land_soft.wav")
const LAND_HARD: AudioStream = preload("res://assets/audio/land_hard.wav")
const SPLASH: AudioStream = preload("res://assets/audio/splash.wav")
const HURT: AudioStream = preload("res://assets/audio/hurt.wav")
const SUIT_ZAP: AudioStream = preload("res://assets/audio/suit_zap.wav")
const DEATH: AudioStream = preload("res://assets/audio/death.wav")
const RESPAWN: AudioStream = preload("res://assets/audio/respawn.wav")
const HEARTBEAT: AudioStream = preload("res://assets/audio/heartbeat.wav")


## Low-passed, echoing replacement used for shots far from the listener, else null.
static func far_version(stream: AudioStream) -> AudioStream:
	if stream == SMG_FIRE:
		return SMG_FAR
	if stream == PISTOL_FIRE:
		return PISTOL_FAR
	if stream == SNIPER_FIRE:
		return SNIPER_FAR
	if stream == VOLT_FIRE:
		return VOLT_FAR
	if stream == HAMMER_SLAM:
		return HAMMER_FAR
	if stream == HEAVY_PISTOL_FIRE:
		return HEAVY_PISTOL_FAR
	if stream == SHOTGUN_FIRE:
		return SHOTGUN_FAR
	return null


## Which voice pool a positional sound uses: &"gun", &"step" or &"sfx".
static func category(stream: AudioStream) -> StringName:
	if stream in [SMG_FIRE, PISTOL_FIRE, SNIPER_FIRE, VOLT_FIRE, HAMMER_SLAM, HEAVY_PISTOL_FIRE, SHOTGUN_FIRE]:
		return &"gun"
	if stream in [STEP_HARD, STEP_SOFT, SLIDE, ROLL]:
		return &"step"
	return &"sfx"
