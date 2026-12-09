class_name WeaponStats
extends Resource
## Damage, knockback, impact juice and tags for each attack. Timing and heat values
## live in PlayerStats; hitbox shapes live in player.tscn.
## Tags are read by receivers: &"armor_shred" strips armor, &"brittle" breaks
## BrittleTerrain, &"pogo" marks downward bounce attacks.

@export_group("Laser Pickaxe")
@export var pickaxe_damage: float = 1.0
@export var pickaxe_knockback: Vector2 = Vector2(90.0, -40.0)
@export var pickaxe_hitstop: float = 0.035
@export var pickaxe_screenshake: float = 0.12
@export var pickaxe_tags: Array[StringName] = [&"pickaxe"]

@export_group("Drill Thrust")
## Damage per tick (ticks every PlayerStats.drill_thrust_tick_rate).
@export var drill_thrust_damage: float = 0.5
@export var drill_thrust_knockback: Vector2 = Vector2(30.0, 0.0)
@export var drill_thrust_hitstop: float = 0.0
@export var drill_thrust_screenshake: float = 0.06
@export var drill_thrust_tags: Array[StringName] = [&"drill", &"armor_shred", &"brittle"]

@export_group("Drill Dash")
@export var drill_dash_damage: float = 2.0
@export var drill_dash_knockback: Vector2 = Vector2(200.0, -80.0)
@export var drill_dash_hitstop: float = 0.05
@export var drill_dash_screenshake: float = 0.25
@export var drill_dash_tags: Array[StringName] = [&"drill"]

@export_group("Drill Dive")
## Dive hitstop comes from PlayerStats.drill_dive_hitstop.
@export var drill_dive_damage: float = 1.5
@export var drill_dive_knockback: Vector2 = Vector2(0.0, 80.0)
@export var drill_dive_screenshake: float = 0.22
@export var drill_dive_tags: Array[StringName] = [&"drill", &"brittle", &"pogo"]
