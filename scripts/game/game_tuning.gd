class_name GameTuning
extends Resource
## Every tunable number in phase 1. Edit config/game_tuning.tres, not this file.

@export_group("Speed")
@export var start_speed := 10.0 ## m/s
@export var max_speed := 28.0 ## m/s
## s: the speed rises fast at first and levels out towards max_speed; after
## this long it has come 63% of the way (200: ~15 m/s at 1 min, ~20 at 3, ~24 at 5).
@export var speed_curve_time := 200.0

## Normal speed at `time` s into the run (no hits, no slow-downs).
func speed_at(time: float) -> float:
	return start_speed + (max_speed - start_speed) * (1.0 - exp(-time / speed_curve_time))


## How far the speed has come from start_speed to max_speed, 0 to 1.
func speed_share(time: float) -> float:
	return (speed_at(time) - start_speed) / (max_speed - start_speed)


@export_group("Movement")
@export var lane_width := 2.5
@export var lane_change_time := 0.15
@export var jump_height := 1.6
@export var jump_airtime := 0.6
@export var fast_drop_speed := 14.0
@export var slide_duration := 0.7
@export var input_buffer := 0.15
@export var player_height := 1.8

@export_group("Health")
@export var hit_slow_factor := 0.85
@export var hit_slow_time := 3.0
@export var troll_window := 8.0
@export var stagger_time := 1.5 ## s of staggering after bumping into the side of something
@export var stagger_lane_change := 2.0 ## lane changes take this many times longer meanwhile

@export_group("Camera")
@export var camera_back := 6.0
@export var camera_up := 3.5
@export var camera_look_ahead := 10.0
@export var camera_lag := 0.15
@export_group("Camera held upright")
## Used instead of the camera values above when the screen is taller than wide.
## Can be tuned in the debug panel; the panel keeps its values in user://camera.cfg.
@export var portrait_fov := 40.0 ## horizontal degrees
@export var portrait_up := 3.4 ## m above the player
@export var portrait_back := 9.2 ## m behind the player
@export var portrait_look_ahead := 14.2 ## m ahead of the player that it aims at
@export var portrait_shift := 0.0 ## share of half the screen the view is shifted down
@export var portrait_side := 1.0 ## how much it follows the player sideways
@export_group("")

@export_group("Track")
@export var chunks_ahead := 6
@export var chunks_behind := 2
@export var origin_shift_distance := 500.0
@export var safe_start_distance := 60.0
@export var row_gap_seconds := 1.0
@export var min_row_gap := 9.0
@export var curve_clear := 0.5 ## s without obstacles at the start of a curve
@export var side_entry_chance := 0.6 ## barrels and carts that come out of a side street

@export_group("Difficulty")
@export var warmup_time := 30.0 ## s of difficulty 1 at the start
@export var read_time := 15.0 ## s, difficulty <= 2
@export var pressure_min := 35.0 ## s
@export var pressure_max := 60.0 ## s
@export var breather_time := 6.0 ## s, coins only
## Difficulty follows the speed: the max goes up by 1 each time the speed has
## come this share of the way from start_speed to max_speed (0.2: 5 at 80%).
@export var difficulty_speed_step := 0.2

@export_group("Gate")
@export var gate_first := 180.0 ## s into the run
@export var gate_interval_min := 180.0
@export var gate_interval_max := 300.0
@export var gate_show_ahead := 3.0 ## s; not used since gates got their own road
@export var gate_clear := 2.5 ## s of empty track after a gate (you are back on the road a while before you steer again)
@export var gate_run_in := 0.6 ## s from the gate, still on its road, to where the 2D level starts
@export var gate_resume_speed := 0.6 ## of normal speed, after the room
@export var gate_resume_time := 3.0 ## s to ramp back to full speed
@export_group("")

@export_group("Continue")
@export var continue_price := 100 ## coins for the first continue in a run (about a minute of coins)
@export var continue_price_growth := 2.0 ## each further continue in the same run costs this much more
@export var continue_shield := 1.5 ## s you pass through everything after continuing
@export var continue_countdown := 3.0 ## s of 3-2-1 before the run goes on

@export_group("Platformer")
@export var pf_run_speed := 6.0 ## m/s
@export var pf_accel := 45.0 ## m/s² on the ground
@export var pf_air_accel := 28.0 ## m/s² in the air
@export var pf_gravity := 32.0 ## m/s²
@export var pf_jump_height := 2.3 ## m, holding the button
@export var pf_jump_cut := 0.4 ## share of the jump speed kept when the button is let go early
@export var pf_coyote := 0.1 ## s after leaving an edge when a jump still counts
@export var pf_jump_buffer := 0.12 ## s a jump press is remembered before landing
@export var pf_max_fall := 18.0 ## m/s
@export var pf_climb_speed := 4.0 ## m/s on ladders and ropes
@export var pf_push_speed := 2.5 ## m/s while pushing a crate
@export var pf_hearts := 3
@export var pf_hurt_time := 0.8 ## s you blink and cannot be hurt after a hit
@export var pf_enemy_speed := 1.5 ## m/s
@export var pf_attack_time := 0.3 ## s an axe swing lasts
@export var pf_camera_distance := 14.0 ## m from the play plane
@export var pf_fov := 38.0 ## degrees across the short side, lying down
@export var pf_fov_upright := 40.0
## s for the camera to swing round from behind to the side while the road
## turns into the level, and the same back at the way out.
@export var pf_turn := 1.2
@export var pf_fall_gravity := 1.5 ## gravity times this when falling: snappier, less floaty
@export var pf_axe_windup := 0.08 ## s into a swing before it hits
@export var pf_axe_reach := 1.1 ## m in front of you
@export var pf_block_speed := 0.35 ## walking speed times this with the shield up
@export var pf_block_push := 4.0 ## m/s you slide back when something hits the shield
@export var pf_combo_window := 0.3 ## s after a swing in which a press still continues the combo
@export var pf_finisher_time := 0.46 ## s the combo's third swing lasts
@export var pf_finisher_windup := 0.16 ## s into it before it hits
@export var pf_finisher_reach := 0.3 ## m further than pf_axe_reach
@export var pf_parry_window := 0.18 ## s after the shield comes up in which a blow is parried
@export var pf_parry_rest := 0.2 ## s the shield must have been down for that
@export var pf_parry_stagger := 1.4 ## s a parried attacker reels, wide open
@export var pf_guard_break := 0.6 ## s the shield cannot be raised after a shield bash
@export var pf_hit_stop := 0.07 ## s everything stands still when a hit lands
@export var pf_hit_stop_heavy := 0.12 ## ... on a heavy hit, a kill, a parry
@export var pf_kill_slow := 0.25 ## s of slow motion after a killing blow
@export var pf_kill_slow_scale := 0.4 ## how fast time runs meanwhile
@export var pf_attack_gap := 0.35 ## s between one enemy's attack and the next one's
@export var pf_trap_fuse := 0.9 ## s a rune trap glows before it goes off: your warning
@export var pf_trap_time := 0.3 ## s it burns
@export var pf_rune_coins := 25 ## coins per rune found, paid at the way out
@export var pf_all_runes_bonus := 100 ## coins for finding all three
@export var pf_exit_distance := 200.0 ## m added to the score for finishing a section
@export_subgroup("Platformer feel")
## Gravity times this near the top of a jump while the button is held: a
## moment of hang time at the apex.
@export var pf_apex_gravity := 0.55
@export var pf_apex_band := 2.2 ## m/s: how close to standing still (up or down) counts as the apex
@export var pf_fast_fall := 1.7 ## gravity times this (on top of pf_fall_gravity) holding down in the air
@export var pf_fast_fall_max := 24.0 ## m/s: the fall speed then
@export var pf_air_jumps := 1 ## jumps in the air before landing (double jump)
@export var pf_double_jump_height := 1.7 ## m, holding the button
@export var pf_wall_slide_speed := 2.4 ## m/s: the most you slide down a wall you press into
@export var pf_wall_jump_x := 6.8 ## m/s away from the wall
@export var pf_wall_jump_height := 2.0 ## m
@export var pf_wall_lock := 0.16 ## s after a wall jump in which you cannot steer back into the wall
@export var pf_wall_coyote := 0.1 ## s after letting go of a wall when a wall jump still counts
@export var pf_crouch_height := 0.95 ## m: the player's box crouched
@export var pf_crouch_speed := 2.4 ## m/s crouch-walking
@export var pf_push_accel := 5.0 ## m/s²: how slowly a crate gets going (its weight)
@export var pf_climb_snap := 9.0 ## m/s you slide sideways onto the middle of a ladder you grab
@export var pf_stomp_bounce := 1.3 ## m bounce off an enemy you land on
@export var pf_stomp_bounce_high := 3.0 ## m ... holding jump
@export var pf_stomp_stun := 1.1 ## s an enemy you land on (and do not beat) reels
@export var pf_shove_time := 0.28 ## s a shield shove (shield up + axe) lasts
@export var pf_shove_speed := 9.0 ## m/s it throws an enemy back (light ones further, a draug barely)
@export var pf_shove_cool := 0.55 ## s between shoves
