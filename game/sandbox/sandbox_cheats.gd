class_name SandboxCheats
extends Node
## Cheats of one character, renewed every tick just before it moves. Free the node to end them.

const NOCLIP_SPEED: float = 10.0
const NOCLIP_SPRINT: float = 25.0

var character: Character
## Hits land, are reported and throw, but cost no health. The kill zone still kills.
var god: bool = false: set = set_god
## Magazines and reserves stay full.
var infinite_ammo: bool = false
var infinite_stamina: bool = false
## Flies through walls along the view; cannot shoot or be hit by the kill zone meanwhile. Ends with a respawn.
var noclip: bool = false: set = set_noclip


func _init(who: Character) -> void:
	character = who
	process_physics_priority = -5 # After the controllers, before the characters.
	character.respawned.connect(set_noclip.bind(false))


func _exit_tree() -> void:
	if is_instance_valid(character):
		god = false
		noclip = false


func set_god(on: bool) -> void:
	god = on
	character.invulnerable = on


func set_noclip(on: bool) -> void:
	if noclip == on:
		return
	noclip = on
	character.velocity = Vector3.ZERO
	character.set_physics_process(not on)
	character._update_collision_layers()
	if on:
		character.collision_layer = 0


func refill_ammo() -> void:
	for w: WeaponInstance in character.weapons.weapons:
		w.magazine = maxi(w.magazine, w.def.magazine_size)
		w.reserve = maxi(w.reserve, w.def.reserve_ammo)


func _physics_process(delta: float) -> void:
	if not character.alive:
		return
	if infinite_ammo:
		refill_ammo()
	if infinite_stamina:
		character.stamina.reset()
	if noclip:
		_fly(delta)


func _fly(delta: float) -> void:
	var intent: CharacterIntent = character.intent
	character.yaw = intent.yaw
	character.pitch = intent.pitch
	character.rotation.y = intent.yaw
	var wish: Vector3 = Basis.from_euler(Vector3(intent.pitch, intent.yaw, 0.0)) * Vector3(intent.move.x, 0.0, -intent.move.y)
	wish.y += float(intent.jump) - float(intent.crouch)
	character.global_position += wish.limit_length(1.0) * (NOCLIP_SPRINT if intent.sprint else NOCLIP_SPEED) * delta
	intent.clear_one_shots()
