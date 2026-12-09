class_name PlayerStats
extends Resource
## Every movement, feel and heat parameter for the miner (docs/MOVEMENT_SPEC.md §6).
## Calibrated for 16 px = 1 tile, a 14 x 26 px hitbox and 60 Hz physics.
## Tune live in the Inspector via res://resources/stats/default_player_stats.tres.

@export_group("Horizontal")
## ~10.3 tiles/sec.
@export var max_run_speed: float = 165.0
@export var ground_accel: float = 1400.0
@export var ground_friction: float = 1600.0
## Acceleration while reversing direction on the ground.
@export var ground_turn_accel: float = 2000.0
## Gentle ground decay above max_run_speed (Soft Momentum Preservation).
@export var over_speed_drag: float = 260.0
@export var air_accel: float = 1050.0
## Acceleration while reversing direction in the air.
@export var air_turn_accel: float = 1050.0
@export var air_drag: float = 450.0
## Preserves slide / wall / dash speed across gaps.
@export var air_over_speed_drag: float = 120.0
## Below this |vx| with no input, Run settles into Idle.
@export var idle_speed_threshold: float = 5.0

@export_group("Goop Surface")
## Ground speed multiplier while standing on GoopSurface. Drill Dash ignores it.
@export var goop_speed_mult: float = 0.55
## Over-speed bleed on goop, so entering goop fast actually bogs you down.
@export var goop_over_speed_drag: float = 900.0

@export_group("Slide")
@export var slide_speed: float = 250.0
@export var slide_duration: float = 0.38
## Speed bleed during a slide (px/s^2).
@export var slide_decel: float = 110.0
## Minimum crawl speed while forced to stay crouched under a low ceiling.
@export var slide_crawl_speed: float = 70.0
## Ceiling on |vx| when jumping out of a slide.
@export var slide_jump_vx_cap: float = 235.0

@export_group("Jump & Gravity")
## ~3.8 tiles max jump height.
@export var jump_velocity: float = -345.0
@export var jump_cut_multiplier: float = 0.45
@export var rise_gravity: float = 980.0
@export var fall_gravity: float = 1350.0
@export var apex_gravity_mult: float = 0.60
## |vy| below this uses apex_gravity_mult for hang time.
@export var apex_threshold: float = 45.0
@export var max_fall_speed: float = 410.0

@export_group("Feel & Buffers")
@export var coyote_time: float = 0.10
@export var wall_coyote_time: float = 0.10
@export var wall_kick_lock_time: float = 0.08
## Multiplier on input pointing back into the wall you just kicked off (0 = ignored).
@export var wall_kick_lock_input_mult: float = 0.0
@export var jump_buffer_time: float = 0.12
## Universal buffer for Dash, Dive, Pickaxe, Slide and Drill presses.
@export var action_buffer_time: float = 0.10
## Ceiling & dash ledge-lip nudge tolerance.
@export var corner_correction_px: float = 4.0
## Extra length added to the upward corner-correction rays.
@export var corner_ray_margin: float = 2.0
@export var drop_through_time: float = 0.15
@export var drop_through_nudge_px: float = 1.0

@export_group("Wall Mechanics")
@export var wall_bite_duration: float = 0.50
@export var wall_slide_speed: float = 55.0
## How hard the wall slide brakes a fast fall down to wall_slide_speed.
@export var wall_slide_grip_decel: float = 2400.0
@export var wall_jump_velocity: Vector2 = Vector2(210.0, -320.0)
## Boosted Wall Jump (jumping during a Bite): horizontal multiplier.
@export var wall_bite_jump_mult_x: float = 1.25
## Boosted Wall Jump (jumping during a Bite): vertical multiplier.
@export var wall_bite_jump_mult_y: float = 1.25
@export var wall_bite_heat_rate: float = 12.0
@export var wall_slide_heat_rate: float = 12.0
## Small push into the wall that keeps contact while anchored.
@export var wall_stick_push: float = 20.0

@export_group("Ledge Grab")
## Ledge grab only triggers when vy is above this (i.e. not rising fast).
@export var ledge_grab_min_vy: float = -60.0
## Height above the feet of the ray that must be CLEAR.
@export var ledge_upper_ray_height: float = 28.0
## Height above the feet of the ray that must HIT the ledge wall. Keep it BELOW the
## low wall ray (5 px) so a ledge is seen before the wall slide can claim the contact.
@export var ledge_lower_ray_height: float = 3.0
@export var ledge_ray_reach: float = 10.0
## How far past the wall face the downward probe looks for the ledge top.
@export var ledge_probe_inset: float = 3.0
## How far onto the ledge (beyond the body half-width) the mantle places the miner.
@export var ledge_mantle_overlap: float = 2.0
@export var ledge_mantle_time: float = 0.16
## Fraction of the mantle spent rising before stepping over.
@export var ledge_mantle_rise_portion: float = 0.6

@export_group("Drill Thrust")
@export var drill_thrust_move_mult: float = 0.35
@export var drill_thrust_tick_rate: float = 0.10
@export var drill_thrust_heat_rate: float = 28.0

@export_group("Drill Dash")
@export var drill_dash_speed: float = 350.0
@export var drill_dash_duration: float = 0.22
@export var drill_dash_cooldown: float = 0.30
@export var drill_dash_exit_mult: float = 0.70
## 2 frames at 60 Hz.
@export var drill_dash_windup_time: float = 0.0333
## Final fraction of the dash in which a grounded jump-cancel is allowed.
@export var drill_dash_jump_cancel_window: float = 0.30
## vx multiplier applied when jump-cancelling out of a dash.
@export var drill_dash_jump_vx_mult: float = 0.85
@export var drill_dash_heat: float = 30.0

@export_group("Drill Dive")
@export var drill_dive_stall_time: float = 0.07
@export var drill_dive_speed: float = 470.0
@export var drill_dive_bounce_vy: float = -325.0
@export var drill_dive_goop_bounce_vy: float = -390.0
@export var drill_dive_hitstop: float = 0.06
@export var drill_dive_miss_lag: float = 0.12
@export var drill_dive_heat: float = 20.0
@export var drill_dive_hit_refund: float = 10.0
## Maximum steering speed during the plunge.
@export var drill_dive_steer_speed: float = 120.0
@export var drill_dive_steer_accel: float = 700.0
## Fraction of pre-dive horizontal drift kept after the stall.
@export var drill_dive_drift_keep: float = 1.0

@export_group("Laser Pickaxe")
@export var pickaxe_active_time: float = 0.10
@export var pickaxe_cooldown: float = 0.24
## Upward pop from a down-slash hit; keep weaker than drill_dive_bounce_vy.
@export var pickaxe_pogo_velocity: float = -200.0
@export var pickaxe_pogo_resets_air_dash: bool = false

@export_group("Heat")
@export var max_heat: float = 100.0
@export var heat_cool_delay: float = 0.45
@export var heat_cool_rate: float = 55.0
@export var overheat_lockout: float = 1.50

@export_group("Health & Hurt")
@export var max_health: float = 5.0
@export var hurt_knockback: Vector2 = Vector2(150.0, -180.0)
@export var hurt_stun_duration: float = 0.30
@export var hurt_iframes: float = 1.0
@export var hurt_hitstop: float = 0.08
@export var hurt_screenshake: float = 0.45

@export_group("Camera Juice")
@export var land_shake_min_speed: float = 380.0
@export var land_shake_trauma: float = 0.15
@export var dive_miss_shake_trauma: float = 0.25
@export var dive_bounce_shake_trauma: float = 0.2
@export var wall_bite_shake_trauma: float = 0.08
@export var dash_shake_trauma: float = 0.1
