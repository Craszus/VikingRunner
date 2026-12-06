class_name RunState
extends RefCounted
## Speed, distance and the two-hit rule.

var tuning: GameTuning
var time := 0.0
var distance := 0.0
var coins := 0
var troll_left := 0.0 ## > 0 means one hit taken and the troll is close
var slow_left := 0.0
var grace_left := 0.0 ## after a hit, so one stumble never counts twice
var over := false
var crashed := false ## ran head-on into a big obstacle
var invincible := false
var locked_speed := -1.0
var resume_left := 0.0 ## after the 2D gate room: ramping back up to full speed
var gates_entered := 0
var shield_left := 0.0 ## after continuing: nothing can hit you or make you fall
var continues := 0 ## bought in this run
var coins_recorded := 0 ## coins of this run already added to the total
var extra_distance := 0.0 ## m earned in the 2D sections, off the track


func _init(game_tuning: GameTuning) -> void:
	tuning = game_tuning


func base_speed() -> float:
	if locked_speed >= 0.0:
		return locked_speed
	return tuning.speed_at(time)


func speed() -> float:
	var factor := tuning.hit_slow_factor if slow_left > 0.0 else 1.0
	if resume_left > 0.0:
		factor *= lerpf(tuning.gate_resume_speed, 1.0, 1.0 - resume_left / tuning.gate_resume_time)
	return base_speed() * factor


func step(delta: float) -> void:
	distance += speed() * delta
	tick(delta)


## Everything but moving along the track (the 2D village has its own road).
## advance_time false: in a 2D section, where the run's clock (and so its
## speed and difficulty) waits, but timers like the troll's still run.
func tick(delta: float, advance_time := true) -> void:
	if advance_time:
		time += delta
	slow_left = maxf(slow_left - delta, 0.0)
	troll_left = maxf(troll_left - delta, 0.0)
	grace_left = maxf(grace_left - delta, 0.0)
	resume_left = maxf(resume_left - delta, 0.0)
	shield_left = maxf(shield_left - delta, 0.0)


## Distance for the score: the track and the 2D sections together.
func total_distance() -> int:
	return int(distance + extra_distance)


## Coins it costs to continue now: doubles with each continue in this run.
func continue_price() -> int:
	return roundi(tuning.continue_price * pow(tuning.continue_price_growth, continues) * (1.0 - Settings.discount()))


## Caught, but paid to run on: the troll falls back and you get a shield.
func revive() -> void:
	over = false
	crashed = false
	troll_left = 0.0
	slow_left = 0.0
	grace_left = 0.0
	continues += 1
	shield_left = tuning.continue_shield


## Back from the placeholder 2D room.
func leave_gate_room() -> void:
	gates_entered += 1
	resume_left = tuning.gate_resume_time


## Falling off the track is an instant catch.
func fall() -> void:
	if not invincible and shield_left <= 0.0:
		over = true


## head_on_tall: ran straight into a tall obstacle.
func hit(head_on_tall: bool) -> void:
	if invincible or over or grace_left > 0.0 or shield_left > 0.0:
		return
	if head_on_tall:
		crashed = true
		over = true
		return
	if troll_left > 0.0:
		over = true
		return
	troll_left = tuning.troll_window
	grace_left = 0.5
	slow_left = tuning.hit_slow_time
