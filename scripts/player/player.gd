class_name Player
extends Node3D
## Movement is computed in track space (distance, lateral offset, height).

var tuning: GameTuning
var lane := 0
var previous_lane := 0
var last_steer := -1 ## direction of the latest left/right press
var lateral := 0.0
var height := 0.0
var slide_left := 0.0
var jump_time := -1.0 ## seconds since take-off, -1 on the ground
var floor_y := 0.0
var layout := "full" ## "full", "narrow" or "single", see Track.layout_at
var fell_off := false
var stagger_left := 0.0 ## > 0 while staggering after a side bump
var can_fall := false ## true while actually on a bridge
var drift_lane := 0 ## gap chunk: the lane that splits off (0: none)
var drift := 0.0 ## and how far further out it is now
var gap_open := false ## that lane has open air beside it: no steering across
var _jump_base := 0.0
var _drop_velocity := 0.0 ## falling off the high route
var _move_time := 0.15
var _fall_speed := 0.0 ## > 0 while fast dropping
var _lane_from := 0.0
var _lane_t := 1.0
var _shift_z := 0.0 ## left over along the road after crossing at a fork, fades out
var _turn := 0.0 ## radians still to turn to face along the road (out of a 2D section), eases out
var speed := 10.0 ## m/s along the road, set by the game: to turn the body the way it moves
var _heading := 0.0 ## radians the body is turned towards where it is going sideways
var _last_lateral := INF
var cross := Callable() ## set by the game: steering out past the edge of a fork branch
var _body: MeshInstance3D
var _head: MeshInstance3D
var _model: Node3D ## the viking (models/characters/viking.glb), if there is one
var _anim: AnimationPlayer
## Set by the 2D section ("run", "idle", "jump"); empty: the runner picks.
var _jump_shown := -1.0 ## jump_time when the model was last posed
var anim_speed := 1.0 ## 0 holds the pose (hanging still on a ladder)
var anim_rate := 1.0 ## the 2D section's time: 0 in hit-stop, below 1 in slow motion
const ShieldGuardScript := preload("res://scripts/player/shield_guard.gd")
var _guard: SkeletonModifier3D
## The shield is up (2D sections): brought round from the back in front of the chest.
var guard := false:
	set(value):
		guard = value
		if _guard != null:
			_guard.raised = value
var anim_state := "":
	set(value):
		anim_state = value
		if value != "":
			_play(value)
		else:
			guard = false # back in the runner: shield on the back
			anim_rate = 1.0


func setup(game_tuning: GameTuning) -> void:
	tuning = game_tuning
	_body = MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = tuning.player_height
	capsule.material = Shapes.material(Shapes.PLAYER)
	_body.mesh = capsule
	add_child(_body)
	_head = Shapes.box(Vector3(0.35, 0.25, 0.5), Shapes.PLAYER.lightened(0.4))
	add_child(_head)
	_model = Props.character("viking")
	if _model != null:
		add_child(_model)
		_body.visible = false
		_head.visible = false
		_anim = _model.find_children("*", "AnimationPlayer", true, false).front()
		var skeletons := _model.find_children("*", "Skeleton3D", true, false)
		if not skeletons.is_empty():
			_guard = ShieldGuardScript.new()
			skeletons[0].add_child(_guard)
	_update_visual()


func _play(state: String, restart := false) -> void:
	if _anim == null or not _anim.has_animation(state):
		return
	if _anim.assigned_animation != state or restart:
		# Quick into a blow or a hit, softer between the rest.
		_anim.play(state, 0.05 if state.begins_with("attack") or state == "hurt" else 0.12)
		if restart:
			_anim.seek(0.0, true)
	_anim.speed_scale = (anim_speed if state == "climb" else 1.0) * (anim_rate if anim_state != "" else 1.0)


## True if the model can play `state` (the 2D section then leaves it to the model).
func has_anim(state: String) -> bool:
	return _anim != null and _anim.has_animation(state)


func is_changing_lane() -> bool:
	return _lane_t < 1.0


func body_height() -> float:
	return tuning.player_height * (0.5 if slide_left > 0.0 else 1.0)


## Returns false if the action cannot happen yet, so it stays buffered.
func try_action(action: String) -> bool:
	match action:
		"left", "right":
			_steer(-1 if action == "left" else 1)
			return true
		"jump":
			if jump_time >= 0.0 or height - floor_y > 0.3:
				return false
			slide_left = 0.0
			jump_time = 0.0
			_jump_base = height
			_fall_speed = 0.0
			return true
		"slide":
			if jump_time >= 0.0:
				_fall_speed = tuning.fast_drop_speed
				return true
			slide_left = tuning.slide_duration
			return true
	return true


func lane_x(target: int) -> float:
	var x := target * tuning.lane_width * (0.5 if layout == "narrow" else 1.0)
	if target != 0 and target == drift_lane:
		x += target * drift
	return x


## Moves the player smoothly out of lanes that no longer exist.
func set_layout(new_layout: String) -> void:
	if new_layout == layout:
		return
	layout = new_layout
	var target := lane
	if layout == "single":
		target = 0
	elif layout == "narrow" and lane == 0:
		target = previous_lane if previous_lane != 0 else -1
	_move_to_lane(target, 0.35)


## Over to the other branch of a fork: the track frame has moved under the
## player, so `now` is where the player was, in the new frame.
func step_across(target: int, now: Vector3) -> void:
	lateral = now.x
	_last_lateral = INF
	_shift_z = now.z
	_move_to_lane(target)
	previous_lane = target


## Straight into a lane, with no lane change (back from the 2D room).
func place_in_lane(target: int) -> void:
	lane = target
	previous_lane = target
	_lane_t = 1.0
	lateral = lane_x(target)
	_last_lateral = INF
	_heading = 0.0
	_update_visual()


## Faces `angle` radians off the road's direction now, and turns to it
## quickly: out of a 2D section while facing another way.
func turn_from(angle: float) -> void:
	_turn = angle


## Standing still in the middle lane, on the ground: into and out of a 2D section.
func reset_pose() -> void:
	_turn = 0.0
	_heading = 0.0
	_last_lateral = INF
	height = 0.0
	floor_y = 0.0
	jump_time = -1.0
	_fall_speed = 0.0
	_drop_velocity = 0.0
	slide_left = 0.0
	stagger_left = 0.0
	_shift_z = 0.0
	place_in_lane(0)


## Back to the lane you came from, staggering.
func bounce_back() -> void:
	_move_to_lane(previous_lane)
	stagger()


## Rocks from side to side for a while, and changes lane more slowly.
func stagger() -> void:
	stagger_left = tuning.stagger_time


func step(delta: float, floor_height := 0.0) -> void:
	floor_y = floor_height
	_shift_z = move_toward(_shift_z, 0.0, delta * 6.0)
	_turn = move_toward(_turn, 0.0, delta * PI / 0.25)
	if _lane_t < 1.0:
		_lane_t = minf(_lane_t + delta / _move_time, 1.0)
		lateral = lerpf(_lane_from, lane_x(lane), smoothstep(0.0, 1.0, _lane_t))
	else:
		lateral = lane_x(lane)
	# Facing the way the feet go: along a side lane as it swings out and back
	# in, the whole way; a little into a lane change.
	if _last_lateral != INF and delta > 0.0:
		var across := (lateral - _last_lateral) / delta
		var aim := -atan2(across, maxf(speed, 4.0))
		if _lane_t < 1.0:
			aim *= 0.3
		_heading = lerpf(_heading, clampf(aim, -0.7, 0.7), 1.0 - exp(-delta * 10.0))
	_last_lateral = lateral
	slide_left = maxf(slide_left - delta, 0.0)
	stagger_left = maxf(stagger_left - delta, 0.0)
	if jump_time >= 0.0:
		jump_time += delta
		var u := jump_time / tuning.jump_airtime
		if _fall_speed > 0.0:
			height -= _fall_speed * delta
		else:
			height = _jump_base + 4.0 * tuning.jump_height * u * (1.0 - u)
		if (_fall_speed > 0.0 or u > 0.5) and height <= floor_y + 0.001:
			if _fall_speed > 0.0:
				slide_left = tuning.slide_duration
			_land()
	elif height > floor_y + 0.05:
		_drop_velocity += 30.0 * delta
		height = maxf(floor_y, height - _drop_velocity * delta)
	else:
		height = floor_y
		_drop_velocity = 0.0
	_update_visual()


func _land() -> void:
	height = floor_y
	jump_time = -1.0
	_fall_speed = 0.0


func _steer(direction: int) -> void:
	last_steer = direction
	if layout == "single":
		return
	var target := lane + direction
	if layout == "full" and absi(target) > 1 and cross.is_valid():
		cross.call(direction)
		return
	# No way across the open air beside the lane that split off.
	if gap_open and drift_lane != 0 and (lane == drift_lane or target == drift_lane):
		return
	if layout == "narrow":
		# Two lanes (-1 and 1); steering outwards leaves the bridge.
		target = direction
		if lane == direction:
			if can_fall:
				fell_off = true
			return
	if absi(target) <= 1 and target != lane:
		_move_to_lane(target)


func _move_to_lane(target: int, duration := -1.0) -> void:
	_move_time = duration if duration > 0.0 else tuning.lane_change_time
	if duration <= 0.0 and stagger_left > 0.0:
		_move_time *= tuning.stagger_lane_change
	if target != lane:
		previous_lane = lane
	lane = target
	_lane_from = lateral
	_lane_t = 0.0


func _update_visual() -> void:
	var h := body_height()
	# Staggering: a fading sway and tilt from side to side, about the feet.
	var fade := stagger_left / tuning.stagger_time
	var wobble := sin(stagger_left * 14.0) * fade
	var sway := wobble * 0.25
	var tilt := Basis(Vector3.BACK, wobble * 0.35)
	var feet := Vector3(lateral + sway, height, _shift_z)
	_body.scale.y = h / tuning.player_height
	_body.basis = tilt.scaled(Vector3(1.0, h / tuning.player_height, 1.0))
	_body.position = feet + tilt * Vector3(0.0, h * 0.5, 0.0)
	_head.basis = tilt
	_head.position = feet + tilt * Vector3(0.0, h - 0.1, -0.3)
	if _model != null:
		# The model faces +Z; the runner runs towards -Z.
		_model.basis = tilt * Basis(Vector3.UP, PI + _turn + _heading)
		_model.position = feet
		var state := anim_state
		if state == "":
			state = "jump" if jump_time >= 0.0 else ("slide" if slide_left > 0.0 else "run")
		# A new jump straight after landing starts the leap again.
		var again := state == "jump" and jump_time >= 0.0 and jump_time < _jump_shown
		_jump_shown = jump_time
		_play(state, again)
