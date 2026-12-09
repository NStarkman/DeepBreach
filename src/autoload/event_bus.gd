extends Node
## Global decoupled signal hub (autoload "EventBus").
## Systems emit and listen here instead of holding references to each other, so
## Phase 2+ modules (HUD, audio, save pods, bosses) can hook in without touching
## the player or combat code.

@warning_ignore_start("unused_signal")

# --- Game juice -------------------------------------------------------------
## Freeze the game for [param duration] seconds (handled by GameJuice).
signal hitstop_requested(duration: float)
## Add camera trauma in the 0..1 range (handled by GameCamera).
signal screenshake_requested(trauma: float)

# --- Drill heat -------------------------------------------------------------
signal heat_changed(heat: float, max_heat: float, overheated: bool)
signal overheat_started
signal overheat_ended

# --- Combat -----------------------------------------------------------------
## A hitbox connected with a hurtbox.
signal damage_dealt(target: Node, amount: float, source: Node)
signal player_damaged(amount: float, source: Node)
signal entity_destroyed(entity: Node)

# --- Player lifecycle -------------------------------------------------------
signal player_state_changed(previous: StringName, current: StringName)
signal player_respawned

# TODO [Phase 2+]: checkpoint_rested (Bio-Sync Pods), ore_collected, salvage_pack_dropped,
# ability_unlocked, room_entered / room_exited, lore_terminal_read, supervisor_comms.

@warning_ignore_restore("unused_signal")
