class_name PhysicsLayers
extends RefCounted
## Named 2D physics layers. Indices are 1-based and match [layer_names] in project.godot.

const WORLD_SOLID: int = 1
const ONE_WAY: int = 2
const PLAYER: int = 3
const ENEMIES: int = 4
const HITBOXES: int = 5
const HURTBOXES: int = 6
const GOOP: int = 7
const BRITTLE: int = 8

## Everything the player can stand on or bump into, except one-way platforms.
const SOLID_MASK: int = (1 << (WORLD_SOLID - 1)) | (1 << (GOOP - 1)) | (1 << (BRITTLE - 1))
## Bodies that a respawning block must not appear inside.
const ACTOR_MASK: int = (1 << (PLAYER - 1)) | (1 << (ENEMIES - 1))


static func bit(layer: int) -> int:
	return 1 << (layer - 1)
