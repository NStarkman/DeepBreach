class_name AbilityFlags
extends Resource
## Which abilities the miner has. Everything defaults to true in the Movement Gym.
## TODO [Phase 2+]: the upgrade / ability-gating matrix (docs/WORLD_AND_BOSSES.md) will
## flip these at runtime through pickups and Bio-Sync Pods, via EventBus.ability_unlocked.

@export_group("Traversal")
@export var can_slide: bool = true
@export var can_wall_slide: bool = true
@export var can_wall_jump: bool = true
@export var can_ledge_grab: bool = true

@export_group("Drill")
@export var can_wall_bite: bool = true
@export var can_drill_thrust: bool = true
@export var can_drill_dash: bool = true
## Allows one Drill Dash per airtime (reset by landing, walls and dive bounces).
@export var can_air_dash: bool = true
@export var can_drill_dive: bool = true
## TODO [Phase 2+]: Drill Wall-Climb / Auger Overdrive. Flag reserved, not implemented.
@export var can_wall_climb: bool = true

@export_group("Combat")
@export var can_pickaxe: bool = true
