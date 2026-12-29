class_name PadRumble
extends RefCounted
## Vibration for what happens to the player's character. Whether the pad really shakes is up to `InputDevice.rumble`.

var _tuning: PadTuning = InputDevice.tuning


func _init(character: Character) -> void:
	character.fired.connect(_on_fired)
	character.melee_landed.connect(_on_melee_landed)
	character.shockwave_released.connect(_on_shockwave)
	character.damaged.connect(_on_damaged)


func _on_fired(weapon: WeaponInstance, _shot: ShotResult) -> void:
	var recoil: float = weapon.def.recoil_pitch
	InputDevice.rumble(minf(recoil * _tuning.fire_weak_per_recoil, _tuning.fire_max),
			minf(recoil * _tuning.fire_strong_per_recoil, _tuning.fire_max), _tuning.fire_sec)


func _on_melee_landed(weapon: WeaponInstance, _shot: ShotResult) -> void:
	if weapon.def.shockwave_radius <= 0.0:
		InputDevice.rumble(_tuning.melee_weak, 0.0, _tuning.melee_sec)


func _on_shockwave(_weapon: WeaponInstance, _at: Vector3, _victims: Array[Character]) -> void:
	InputDevice.rumble(_tuning.shockwave_weak, _tuning.shockwave_strong, _tuning.shockwave_sec)


func _on_damaged(amount: float, _attacker: Character, _from: Vector3, _headshot: bool) -> void:
	var share: float = clampf(amount / _tuning.hurt_full_damage, 0.3, 1.0)
	InputDevice.rumble(_tuning.hurt_weak * share, _tuning.hurt_strong * share, _tuning.hurt_sec)
