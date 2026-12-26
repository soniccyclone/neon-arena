class_name Layers
extends RefCounted
## Physics layer bit masks. Names match project settings > Layer Names > 3D Physics.

const WORLD: int = 1 << 0
const TEAM0_BODIES: int = 1 << 1
const TEAM1_BODIES: int = 1 << 2
const HITBOXES: int = 1 << 3
const TRIGGERS: int = 1 << 4
const ALL_BODIES: int = TEAM0_BODIES | TEAM1_BODIES


static func body_layer(team: int) -> int:
	return TEAM0_BODIES if team == 0 else TEAM1_BODIES


## Characters bump into the world and enemies, and walk through teammates (no doorway jams).
static func body_mask(team: int) -> int:
	return WORLD | (TEAM1_BODIES if team == 0 else TEAM0_BODIES)
